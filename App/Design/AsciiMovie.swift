import Foundation

/// Momento do módulo que a cena em ASCII mostra.
enum AsciiStage: String, CaseIterable, Sendable {
    case idle, scan, done
}

/// Animação em ASCII gravada por `scripts/ascii/bake.py` (o formato está descrito lá).
struct AsciiMovie: Sendable {
    /// Um quadro: por célula, o caractere (índice a partir do espaço) e a cor (`cor << 3 | brilho`).
    struct Frame: Sendable, Equatable {
        var glyphs: [UInt8]
        var colors: [UInt8]
    }

    static let glyphCount = 95

    let columns: Int
    let rows: Int
    let fps: Int
    /// RGB de cada cor.
    let palette: [[UInt8]]
    let clips: [AsciiStage: [Frame]]

    /// Quadro sem nenhuma letra.
    var blank: Frame {
        let empty = [UInt8](repeating: 0, count: columns * rows)
        return Frame(glyphs: empty, colors: empty)
    }

    init?(data: Data) {
        var bytes = [UInt8](data)[...]
        func take(_ n: Int) -> [UInt8]? {
            guard bytes.count >= n else { return nil }
            defer { bytes = bytes.dropFirst(n) }
            return Array(bytes.prefix(n))
        }
        guard take(4) == Array("CYMA".utf8), let head = take(6), head[0] == 1, head[1] > 0, head[2] > 0, head[3] > 0,
              (1...32).contains(head[4]) else { return nil }
        columns = Int(head[1])
        rows = Int(head[2])
        fps = Int(head[3])
        var order: [(AsciiStage, Int)] = []
        for _ in 0..<head[5] {
            guard let length = take(1), let name = take(Int(length[0])), let count = take(2),
                  let stage = AsciiStage(rawValue: String(decoding: name, as: UTF8.self)) else { return nil }
            order.append((stage, Int(count[0]) | Int(count[1]) << 8))
        }
        guard let rgb = take(Int(head[4]) * 3) else { return nil }
        palette = stride(from: 0, to: rgb.count, by: 3).map { Array(rgb[$0..<$0 + 3]) }

        let size = columns * rows
        guard let raw = try? (Data(bytes) as NSData).decompressed(using: .zlib),
              raw.length == order.reduce(0, { $0 + $1.1 }) * size * 2 else { return nil }
        let body = [UInt8](raw as Data)
        var clips: [AsciiStage: [Frame]] = [:]
        var at = 0
        for (stage, count) in order {
            var last = [UInt8](repeating: 0, count: size * 2)
            var frames: [Frame] = []
            frames.reserveCapacity(count)
            for _ in 0..<count {
                for i in 0..<size * 2 { last[i] &+= body[at + i] }
                at += size * 2
                frames.append(Frame(glyphs: Array(last[..<size]), colors: Array(last[size...])))
            }
            guard !frames.isEmpty, frames.allSatisfy({ f in
                f.glyphs.allSatisfy { $0 < Self.glyphCount } && f.colors.allSatisfy { Int($0 >> 3) < Int(head[4]) }
            }) else { return nil }
            clips[stage] = frames
        }
        guard clips.count == AsciiStage.allCases.count else { return nil }
        self.clips = clips
    }

    static func url(for module: AppModule) -> URL? {
        Bundle.main.url(forResource: module.rawValue, withExtension: "asciimovie")
    }

    /// Passagem entre cenas: cada célula troca num instante próprio, como letras se rearranjando.
    static func dissolve(from old: Frame, to new: Frame, progress: Double) -> Frame {
        guard progress < 1, old.glyphs.count == new.glyphs.count else { return new }
        var out = new
        for i in out.glyphs.indices where Double((i &* 7919 &+ 13) % 997) / 997 >= progress {
            out.glyphs[i] = old.glyphs[i]
            out.colors[i] = old.colors[i]
        }
        return out
    }
}
