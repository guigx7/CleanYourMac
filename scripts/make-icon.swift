// Gera o AppIcon a partir de App/Resources/Source/AppIcon-source.png:
// recorta a área desenhada (fundo branco), redesenha a vassoura em ASCII sobre o rosa, aplica a máscara
// arredondada do macOS e centraliza numa tela transparente (824/1024, como o template da Apple).
// Uso: swift scripts/make-icon.swift
import AppKit

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let out = root.appendingPathComponent("App/Resources/Assets.xcassets/AppIcon.appiconset")
let source = NSImage(contentsOf: root.appendingPathComponent("App/Resources/Source/AppIcon-source.png"))!
let rep = NSBitmapImageRep(data: source.tiffRepresentation!)!

// Caixa do conteúdo: pixels que não são quase brancos.
var minX = rep.pixelsWide, minY = rep.pixelsHigh, maxX = 0, maxY = 0
for y in stride(from: 0, to: rep.pixelsHigh, by: 2) {
    for x in stride(from: 0, to: rep.pixelsWide, by: 2) {
        guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
        if c.redComponent < 0.96 || c.greenComponent < 0.96 || c.blueComponent < 0.96 {
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        }
    }
}
// Margem pequena para não pegar a sombra clara ao redor.
let inset = Int(Double(maxX - minX) * 0.012)
// Quadrado centrado na caixa (evita achatar o desenho).
let side = min(maxX - minX, maxY - minY) - 2 * inset
let centerX = (minX + maxX) / 2, centerY = rep.pixelsHigh - (minY + maxY) / 2
let crop = NSRect(x: centerX - side / 2, y: centerY - side / 2, width: side, height: side)

// A arte vira um mapa de luz: o verde separa o branco da vassoura do rosa do fundo.
let mapSide = 960
func bitmap(_ w: Int, _ h: Int, _ draw: (CGFloat, CGFloat) -> Void) -> NSBitmapImageRep {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                             hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: w * 4, bitsPerPixel: 32)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    NSGraphicsContext.current!.imageInterpolation = .high
    draw(CGFloat(w), CGFloat(h))
    NSGraphicsContext.restoreGraphicsState()
    return r
}
let map = bitmap(mapSide, mapSide) { w, h in
    let box = NSRect(x: 0, y: 0, width: w, height: h)
    NSColor(red: 1, green: 0, blue: 0.5, alpha: 1).setFill()
    box.fill()
    NSBezierPath(roundedRect: box, xRadius: w * 0.2237, yRadius: w * 0.2237).addClip()
    source.draw(in: box, from: crop, operation: .copy, fraction: 1)
}
let mapPixels = map.bitmapData!
func light(_ x: Int, _ y: Int) -> Double {
    guard x > 24, y > 24, x < mapSide - 24, y < mapSide - 24 else { return 0 }
    let g = Double(mapPixels[(y * mapSide + x) * 4 + 1]) / 255
    return g < 0.52 ? 0 : 0.3 + 0.7 * pow(min(1, (g - 0.52) / 0.46), 1.9)
}

func hex(_ v: Int) -> NSColor {
    NSColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
}
let background = [hex(0xC2006B), hex(0xFF1690), hex(0xFF4DB8)], shade = hex(0xFFB3DC), dust = NSColor.white.withAlphaComponent(0.2)

// Cada caractere é descrito por quanto preenche seis regiões da célula (2×3); vence o mais parecido com a arte.
let characters = (33..<127).map { String(UnicodeScalar($0)) }
let advance = NSAttributedString(string: "0", attributes: [.font: NSFont.monospacedSystemFont(ofSize: 100, weight: .bold)]).size().width
func draw(_ s: String, at center: NSPoint, width: CGFloat, _ color: NSColor) {
    let font = NSFont.monospacedSystemFont(ofSize: 100 * width / advance, weight: .bold)
    let text = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color]), size = text.size()
    text.draw(at: NSPoint(x: center.x - size.width / 2, y: center.y - size.height / 2))
}
var shapes: [[Double]] = characters.map { c in
    let r = bitmap(36, 60) { w, h in draw(c, at: NSPoint(x: w / 2, y: h / 2), width: w, .white) }, d = r.bitmapData!
    var v = [Double](repeating: 0, count: 6)
    for y in 0..<60 { for x in 0..<36 { v[(y / 20) * 2 + x / 18] += Double(d[(y * 36 + x) * 4 + 3]) / 255 / 360 } }
    return v
}
let fullest = (0..<6).map { k in shapes.map { $0[k] }.max()! }
shapes = shapes.map { v in v.enumerated().map { $1 / fullest[$0] } }

/// Quanto menor o ícone, menos caracteres e mais sólida a vassoura; em 16 px ela é só a silhueta.
func plan(_ px: Int) -> (columns: Int, base: CGFloat) {
    px >= 512 ? (54, 0) : px >= 256 ? (40, 0.1) : px >= 128 ? (28, 0.24) : px >= 64 ? (20, 0.5) : px >= 32 ? (13, 0.8) : (0, 1)
}

func silhouette(_ px: Int, opacity: CGFloat) -> NSImage {
    let r = bitmap(px, px) { _, _ in }, d = r.bitmapData!
    for y in 0..<px { for x in 0..<px {
        let l = light(x * mapSide / px, y * mapSide / px)
        guard l > 0 else { continue }
        let c = shade.blended(withFraction: l, of: .white)!.usingColorSpace(.deviceRGB)!, i = (y * px + x) * 4
        for (k, v) in [c.redComponent, c.greenComponent, c.blueComponent, 1].enumerated() { d[i + k] = UInt8(v * 255 * opacity) }
    } }
    let image = NSImage(size: NSSize(width: px, height: px))
    image.addRepresentation(r)
    return image
}

func render(_ px: Int) -> Data {
    let (columns, base) = plan(px)
    let canvas = bitmap(px, px) { w, h in
        let side = w * 824 / 1024, origin = (w - side) / 2, box = NSRect(x: origin, y: origin, width: side, height: side)
        NSBezierPath(roundedRect: box, xRadius: side * 0.2237, yRadius: side * 0.2237).addClip()
        NSGradient(colors: background)!.draw(in: box, angle: 60)
        if base > 0 { silhouette(px >= 64 ? px : px * 4, opacity: base).draw(in: box) }
        guard columns > 0 else { return }
        let cellW = side / CGFloat(columns), cellH = cellW / 0.6, rows = Int((side / cellH).rounded(.up))
        let top = (side - CGFloat(rows) * cellH) / 2
        for row in 0..<rows { for column in 0..<columns {
            var v = [Double](repeating: 0, count: 6)
            for k in 0..<6 { for j in 0..<5 { for i in 0..<5 {
                let fx = (Double(column) + (Double(k % 2) + (Double(i) + 0.5) / 5) / 2) / Double(columns)
                let fy = (Double(top) + (Double(row) + (Double(k / 2) + (Double(j) + 0.5) / 5) / 3) * Double(cellH)) / Double(side)
                v[k] += light(Int(fx * Double(mapSide)), Int(fy * Double(mapSide))) / 25
            } } }
            let center = NSPoint(x: origin + (CGFloat(column) + 0.5) * cellW, y: h - (origin + top + (CGFloat(row) + 0.5) * cellH))
            let peak = v.max()!
            guard peak >= 0.05 else {
                // Poeira: poucos sinais claros no fundo.
                if columns >= 28, (column * 7 + row * 13) % 11 == 0 {
                    draw([".", ":", "+", "'"][(column * 3 + row * 5) % 4], at: center, width: cellW, dust)
                }
                continue
            }
            let wanted = v.map { pow($0 / peak, 1.8) * peak }
            let best = shapes.indices.min { a, b in
                func distance(_ s: [Double]) -> Double { zip(s, wanted).reduce(0) { $0 + ($1.0 - $1.1) * ($1.0 - $1.1) } }
                return distance(shapes[a]) < distance(shapes[b])
            }!
            draw(characters[best], at: center, width: cellW * 1.04,
                 shade.blended(withFraction: min(1, pow(v.reduce(0, +) / 6, 1.1) * 1.15), of: .white)!)
        } }
    }
    return canvas.representation(using: .png, properties: [:])!
}

var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try! render(points * scale).write(to: out.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
try! JSONSerialization.data(withJSONObject: ["images": images, "info": ["version": 1, "author": "xcode"]],
                            options: [.prettyPrinted, .sortedKeys]).write(to: out.appendingPathComponent("Contents.json"))
print("crop:", crop)
