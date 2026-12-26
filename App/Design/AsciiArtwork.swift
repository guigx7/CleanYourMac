import AppKit
import SwiftUI

/// Cena do módulo em ASCII. Módulos ainda sem animação gravada usam o disco antigo.
struct ModuleScene: View {
    var module: AppModule
    var stage: AsciiStage

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let url = AsciiMovie.url(for: module) {
            AsciiLayerView(url: url, stage: stage,
                           animate: !reduceMotion && ProcessInfo.processInfo.environment["CYM_STATIC_ART"] == nil)
                .aspectRatio(1.12, contentMode: .fit)
                .frame(maxWidth: 700)
                .accessibilityHidden(true)
        } else {
            ModuleArtwork(module: module, isAnimating: stage == .scan)
        }
    }
}

private struct AsciiLayerView: NSViewRepresentable {
    let url: URL
    let stage: AsciiStage
    let animate: Bool

    func makeNSView(context: Context) -> AsciiNSView { AsciiNSView(url: url) }

    func updateNSView(_ view: AsciiNSView, context: Context) { view.show(stage, animate: animate) }

    static func dismantleNSView(_ view: AsciiNSView, coordinator: ()) { view.stop() }
}

final class AsciiNSView: NSView {
    private let player: AsciiPlayer
    private var animate = true
    private var occlusion: NSObjectProtocol?

    init(url: URL) {
        player = AsciiPlayer(url: url)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(player.layer)
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ stage: AsciiStage, animate: Bool) {
        self.animate = animate
        player.show(stage)
        updatePlayback()
    }

    func stop() {
        player.setPlaying(false)
        if let occlusion { NotificationCenter.default.removeObserver(occlusion) }
        occlusion = nil
    }

    /// Sem janela visível, a animação para e não gasta processador.
    private func updatePlayback() {
        player.setPlaying(animate && window?.occlusionState.contains(.visible) == true)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let occlusion { NotificationCenter.default.removeObserver(occlusion) }
        occlusion = nil
        if let window {
            occlusion = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification,
                                                               object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updatePlayback() }
            }
        }
        needsLayout = true
        updatePlayback()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    override func layout() {
        super.layout()
        player.resize(to: bounds.size, scale: window?.backingScaleFactor ?? 2)
    }
}

/// Desenha os quadros numa fila própria, para o movimento seguir fluido com o app ocupado na análise.
/// `@unchecked Sendable`: todo o estado mutável só é tocado em `queue`; a camada recebe a imagem numa transação do CoreAnimation.
private final class AsciiPlayer: @unchecked Sendable {
    let layer = CALayer()
    private let url: URL
    private let queue = DispatchQueue(label: "io.github.guigx7.CleanYourMac.ascii", qos: .userInteractive)
    private var movie: AsciiMovie?
    private var loaded = false
    private var raster: AsciiRaster?
    private var timer: DispatchSourceTimer?
    private var stage: AsciiStage?
    private var index = 0
    private var shown: AsciiMovie.Frame?
    private var old: AsciiMovie.Frame?
    private var progress = 1.0
    private var size = CGSize.zero
    private var scale: CGFloat = 2

    init(url: URL) { self.url = url }

    deinit { timer?.cancel() }

    func show(_ new: AsciiStage) {
        queue.async { [self] in
            guard stage != new else { return }
            old = shown
            progress = old == nil ? 1 : 0
            stage = new
            index = 0
            // Parada (Reduzir Movimento): vai direto para a cena nova.
            if timer == nil { progress = 1; draw() }
        }
    }

    func resize(to newSize: CGSize, scale newScale: CGFloat) {
        queue.async { [self] in
            guard size != newSize || scale != newScale else { return }
            size = newSize
            scale = newScale
            raster = nil
            draw()
        }
    }

    func setPlaying(_ playing: Bool) {
        queue.async { [self] in
            guard playing != (timer != nil) else { return }
            if playing {
                load()
                guard let movie else { return }
                let t = DispatchSource.makeTimerSource(queue: queue)
                t.schedule(deadline: .now(), repeating: 1 / Double(movie.fps), leeway: .milliseconds(4))
                t.setEventHandler { [weak self] in self?.advance() }
                timer = t
                t.resume()
            } else {
                timer?.cancel()
                timer = nil
                progress = 1
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        movie = (try? Data(contentsOf: url)).flatMap(AsciiMovie.init(data:))
    }

    private func advance() {
        guard let movie else { return }
        index += 1
        progress = min(1, progress + 1 / (0.6 * Double(movie.fps)))
        draw()
    }

    private func draw() {
        load()
        guard let movie, let stage, let clip = movie.clips[stage], size.width > 20, size.height > 20 else { return }
        if raster == nil {
            raster = AsciiRaster(movie: movie, pixels: CGSize(width: size.width * scale, height: size.height * scale))
        }
        var frame = clip[index % clip.count]
        if progress < 1, let old { frame = AsciiMovie.dissolve(from: old, to: frame, progress: progress) } else { old = nil }
        shown = frame
        guard let raster, let image = raster.image(frame) else { return }
        // Tamanho exato em pixels e centralizado: as letras não são reamostradas.
        let w = CGFloat(image.width) / scale, h = CGFloat(image.height) / scale
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contentsScale = scale
        layer.contents = image
        layer.frame = CGRect(x: ((size.width - w) / 2 * scale).rounded() / scale,
                             y: ((size.height - h) / 2 * scale).rounded() / scale, width: w, height: h)
        CATransaction.commit()
        CATransaction.flush()
    }
}

/// Transforma um quadro em imagem: as letras são desenhadas uma vez e depois só copiadas com a cor de cada célula.
struct AsciiRaster {
    private let columns: Int, rows: Int
    private let cellW: Int, cellH: Int
    /// Cobertura de 0 a 15 de cada pixel, letra após letra.
    private let masks: [UInt8]
    /// Pixel pronto (BGRA pré-multiplicado) para cada cor e cobertura.
    private let inks: [UInt32]

    init?(movie: AsciiMovie, pixels: CGSize) {
        columns = movie.columns
        rows = movie.rows
        cellW = min(Int(pixels.width) / columns, Int(pixels.height * 0.58) / rows)
        cellH = Int((Double(cellW) / 0.58).rounded())
        guard cellW >= 2 else { return nil }

        let width = cellW, height = cellH
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        let probe = NSFont.monospacedSystemFont(ofSize: 100, weight: .semibold)
        let advance = NSAttributedString(string: "0", attributes: [.font: probe]).size().width
        let font = NSFont.monospacedSystemFont(ofSize: 100 * CGFloat(width) / advance, weight: .semibold)
        var masks: [UInt8] = []
        masks.reserveCapacity(AsciiMovie.glyphCount * width * height)
        for code in 0..<AsciiMovie.glyphCount {
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            let line = CTLineCreateWithAttributedString(NSAttributedString(
                string: String(UnicodeScalar(UInt8(32 + code))), attributes: [.font: font, .foregroundColor: NSColor.white]))
            // A célula é mais baixa que a linha da fonte: a folga vai para baixo, para g, y e _ saírem inteiros.
            context.textPosition = CGPoint(x: 0, y: (-font.descender * 0.9).rounded())
            CTLineDraw(line, context)
            guard let data = context.data else { return nil }
            let gray = data.assumingMemoryBound(to: UInt8.self)
            for i in 0..<width * height { masks.append(gray[i] >> 4) }
        }
        self.masks = masks

        var inks = [UInt32](repeating: 0, count: 256 * 16)
        for color in 0..<256 where color >> 3 < movie.palette.count {
            let rgb = movie.palette[color >> 3], level = 0.42 + 0.58 * Double(color & 7) / 7
            for cover in 0..<16 {
                let a = level * Double(cover) / 15
                func channel(_ v: Double) -> UInt32 { UInt32((v * a).rounded()) }
                inks[color << 4 | cover] = channel(255) << 24 | channel(Double(rgb[0])) << 16 | channel(Double(rgb[1])) << 8 | channel(Double(rgb[2]))
            }
        }
        self.inks = inks
    }

    func image(_ frame: AsciiMovie.Frame) -> CGImage? {
        let width = columns * cellW, height = rows * cellH
        guard frame.glyphs.count == columns * rows else { return nil }
        var data = Data(count: width * height * 4)
        data.withUnsafeMutableBytes { raw in
            let out = raw.bindMemory(to: UInt32.self).baseAddress!
            masks.withUnsafeBufferPointer { masks in
                inks.withUnsafeBufferPointer { inks in
                    for cell in 0..<columns * rows where frame.glyphs[cell] != 0 {
                        var mask = Int(frame.glyphs[cell]) * cellW * cellH
                        let ink = Int(frame.colors[cell]) << 4
                        var line = (cell / columns) * cellH * width + (cell % columns) * cellW
                        for _ in 0..<cellH {
                            for x in 0..<cellW { out[line + x] = inks[ink | Int(masks[mask + x])] }
                            mask += cellW
                            line += width
                        }
                    }
                }
            }
        }
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
