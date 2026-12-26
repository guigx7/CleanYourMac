import SwiftUI

/// Círculo feito de letras: densas na borda, somem para o meio, onde fica o conteúdo.
struct AsciiDisc: View {
    var strength: Double
    var color: Color

    private static let ramp = Array("@#%*+=:.")

    var body: some View {
        Canvas { context, size in
            let font = Theme.mono(10, weight: .semibold), w = 6.0, h = 10.0
            let letters = Self.ramp.map { context.resolve(Text(verbatim: String($0)).font(font).foregroundColor(color)) }
            let r = min(size.width, size.height) / 2, columns = Int(size.width / w), rows = Int(size.height / h)
            // Só a borda, para o conteúdo ficar limpo: numa bolha grande são poucas centenas de letras.
            let ring = max(15, r * 0.3)
            for y in 0...rows {
                for x in 0...columns {
                    let point = CGPoint(x: (size.width - Double(columns) * w) / 2 + Double(x) * w, y: (size.height - Double(rows) * h) / 2 + Double(y) * h)
                    let edge = r - 3 - hypot(point.x - size.width / 2, point.y - size.height / 2)
                    guard edge >= 0, edge < ring else { continue }
                    // Luz de cima e da esquerda, como nas cenas.
                    let light = ((size.width / 2 - point.x) + (size.height / 2 - point.y)) / (r * 2.8)
                    let k = min(max(edge / ring - light * 0.25, 0), 0.999)
                    context.opacity = strength * (1 - k * 0.55)
                    context.draw(letters[Int(k * Double(letters.count))], at: point)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
