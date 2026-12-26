import SwiftUI
import CleanYourMacCore

// MARK: - Texto que se rearranja

/// Embaralha um texto que se assenta letra a letra, como a troca de cena das animações.
enum Scramble {
    static let duration = 0.42
    private static let letters = Array("#@%&$+=:;i|/zx")

    /// Em `progress` 1 devolve o texto certo; antes, parte das letras ainda é outra. Espaços ficam no lugar.
    static func text(_ text: String, progress: Double) -> String {
        guard progress < 1 else { return text }
        let step = Int(progress * 9)
        return String(text.enumerated().map { i, c in
            c.isWhitespace || Double((i * 37) % 97) / 97 < progress ? c : letters[(i * 7 + step) % letters.count]
        })
    }
}

/// Texto que aparece embaralhado e se assenta. Com Reduzir Movimento, aparece direto.
struct ScrambleText: View {
    var text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Date?

    var body: some View {
        // O texto certo sempre ocupa o lugar, para o embaralhado não mexer no resto da tela.
        Text(verbatim: text)
            .opacity(start == nil ? 1 : 0)
            .overlay(alignment: .topLeading) {
                if let start {
                    TimelineView(.periodic(from: start, by: 1 / 20)) { context in
                        Text(verbatim: Scramble.text(text, progress: context.date.timeIntervalSince(start) / Scramble.duration))
                    }
                    .accessibilityHidden(true)
                }
            }
            .task {
                guard !reduceMotion, ProcessInfo.processInfo.environment["CYM_STATIC_ART"] == nil else { return }
                start = Date()
                try? await Task.sleep(for: .seconds(Scramble.duration))
                start = nil
            }
    }
}

/// Título em pixel de uma tela.
struct PixelTitle: View {
    var text: String
    var size: CGFloat

    init(_ key: String, size: CGFloat = 46) { self.init(verbatim: NSLocalizedString(key, comment: ""), size: size) }

    init(verbatim: String, size: CGFloat = 46) { (text, self.size) = (verbatim, size) }

    var body: some View {
        ScrambleText(text: text)
            .font(Theme.display(size))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// As partes de um módulo, em árvore: `|-- Um` … `'-- Último`.
struct AsciiTree: View {
    var items: [String]
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                HStack(spacing: 10) {
                    Text(verbatim: i == items.count - 1 ? "'--" : "|--").foregroundStyle(palette.accent).accessibilityHidden(true)
                    ScrambleText(text: item)
                }
            }
        }
        .font(Theme.mono(14, weight: .medium))
    }
}

// MARK: - Moldura

/// Caixa de linha fina com `+` nos cantos e o título na própria linha.
struct AsciiBox<Content: View>: View {
    var title: Text?
    var padding: CGFloat = 22
    @ViewBuilder var content: Content
    @Environment(\.palette) private var palette

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .asciiFrame(title: title, palette: palette)
    }
}

extension View {
    fileprivate func corner(_ alignment: Alignment, x: CGFloat, y: CGFloat, _ palette: ModulePalette) -> some View {
        overlay(alignment: alignment) {
            Text(verbatim: "+").font(Theme.mono(14, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 12, height: 12).background(palette.background)
                .offset(x: x, y: y).accessibilityHidden(true)
        }
    }

    func asciiFrame(title: Text? = nil, palette: ModulePalette) -> some View {
        overlay { Rectangle().strokeBorder(Theme.frame, lineWidth: 1).allowsHitTesting(false) }
            .corner(.topLeading, x: -6, y: -6, palette).corner(.topTrailing, x: 6, y: -6, palette)
            .corner(.bottomLeading, x: -6, y: 6, palette).corner(.bottomTrailing, x: 6, y: 6, palette)
            .overlay(alignment: .topLeading) {
                if let title {
                    title.font(Theme.mono(12.5, weight: .semibold)).foregroundStyle(palette.accent).lineLimit(1)
                        .padding(.horizontal, 7).background(palette.background)
                        .padding(.horizontal, 14).offset(y: -9)
                }
            }
    }
}

// MARK: - Botões

/// Bloco cheio na cor de destaque (`prominent`), vermelho para apagar de vez (`danger`) ou só contornado.
struct AsciiButtonStyle: ButtonStyle {
    enum Size { case regular, large }
    var prominent = false
    var danger = false
    var size: Size = .regular

    func makeBody(configuration: Configuration) -> some View { Face(style: self, configuration: configuration) }

    private struct Face: View {
        let style: AsciiButtonStyle
        let configuration: Configuration
        @Environment(\.palette) private var palette
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            let filled = style.prominent || style.danger, large = style.size == .large
            configuration.label
                .font(Theme.mono(large ? 13 : 12, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, large ? 14 : 11)
                .frame(height: large ? 36 : 28)
                .foregroundStyle(filled ? Theme.onAccent : .white)
                .background(style.danger ? Theme.danger : style.prominent ? palette.accent : .white.opacity(hovering ? 0.12 : 0))
                .overlay { if !filled { Rectangle().strokeBorder(Theme.frame, lineWidth: 1) } }
                .brightness(filled && hovering ? 0.06 : 0)
                .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.7 : 1)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}

/// Ação principal de uma tela, com a tecla ao lado: `Analisar ↵`. `secondary` (Parar) responde ao Esc.
struct PrimaryButton: View {
    var title: LocalizedStringKey
    var secondary = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Text(title)
                Text(verbatim: secondary ? "esc" : "↵").opacity(0.6).accessibilityHidden(true)
            }
            .padding(.horizontal, 6)
            .frame(minHeight: 44)
        }
        .buttonStyle(AsciiButtonStyle(prominent: !secondary, size: .large))
        .fixedSize()
        .keyboardShortcut(secondary ? .cancelAction : .defaultAction)
    }
}

/// Uma linha de navegação (seções, filtros): marcada, fica cheia na cor de destaque.
struct NavRow<Label: View>: View {
    var selected: Bool
    var action: () -> Void
    @ViewBuilder var label: Label
    @Environment(\.palette) private var palette
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            label
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .foregroundStyle(selected ? Theme.onAccent : .white)
                .background(selected ? palette.accent : .white.opacity(hovering ? 0.08 : 0))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Coluna de navegação de um Gerenciador.
struct NavColumn<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.palette) private var palette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content }.padding(.vertical, 12)
        }
        .scrollIndicators(.never)
        .background(palette.side)
    }
}

/// Título de um grupo dentro da `NavColumn`.
struct NavHeader: View {
    var title: LocalizedStringKey
    var detail: LocalizedStringKey?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(Theme.mono(12, weight: .semibold))
            if let detail {
                Text(detail).font(Theme.mono(11)).foregroundStyle(Theme.secondaryText).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 8)
    }
}

/// Lista do sistema (linhas sob demanda) sem o fundo dela. A lista troca a fonte herdada até na raiz da linha: cada texto diz a sua.
struct AsciiList<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        List {
            Group { content }.listRowSeparatorTint(Theme.line)
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
    }
}

extension AsciiList {
    init<Item: Identifiable, Row: View>(items: [Item], @ViewBuilder row: @escaping (Item) -> Row) where Content == ForEach<[Item], Item.ID, Row> {
        self.init { ForEach(items) { row($0) } }
    }
}

/// Botão de menu: o texto e uma seta, na letra do app.
private struct MenuButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.label
            PixelIcon(.down)
        }
        .font(Theme.mono(12, weight: .medium))
        .contentShape(Rectangle())
        .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension View {
    func asciiMenu() -> some View {
        menuStyle(.button).buttonStyle(MenuButtonStyle()).menuIndicator(.hidden).fixedSize()
    }
}

// MARK: - Caixas, barras e espera

/// `[x]`, `[ ]` ou `[-]`.
struct CheckMark: View {
    var state: SelectionModel.State
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Text(verbatim: state == .on ? "[x]" : state == .mixed ? "[-]" : "[ ]")
            .font(Theme.mono(14, weight: .semibold))
            .foregroundStyle(state == .off ? .white : palette.accent)
            .opacity(isEnabled ? 1 : 0.4)
            .fixedSize()
            .contentShape(Rectangle())
    }
}

struct AsciiCheckboxStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: { CheckMark(state: configuration.isOn ? .on : .off) }
            .buttonStyle(.plain)
            .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

/// `(o) Uma opção` / `( ) Outra`.
struct AsciiRadio: View {
    var title: LocalizedStringKey
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(verbatim: selected ? "(o)" : "( )").accessibilityHidden(true)
                Text(title)
            }
            .font(Theme.mono(13, weight: .medium))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// `[######......]`: a parte cheia é `value` (0 a 1); `marked`, no fim dela, é o que está selecionado.
struct AsciiBar: View {
    var value: Double
    var marked: Double = 0
    @Environment(\.palette) private var palette

    /// Quantas letras cheias, marcadas e vazias cabem em `count`. O que não é zero ocupa ao menos uma.
    static func cells(value: Double, marked: Double, count: Int) -> (full: Int, marked: Int, empty: Int) {
        func size(_ v: Double) -> Int { v.isFinite && v > 0 ? min(count, max(1, Int((min(v, 1) * Double(count)).rounded()))) : 0 }
        let used = max(size(value), size(min(marked, value))), mark = min(size(min(marked, value)), used)
        return (used - mark, mark, count - used)
    }

    var body: some View {
        Text(verbatim: " ").frame(maxWidth: .infinity)
            .overlay {
                GeometryReader { geo in
                    let count = max(4, Int(geo.size.width / (12 * Theme.monoAdvance)) - 2)
                    let c = Self.cells(value: value, marked: marked, count: count)
                    (Text(verbatim: "[" + String(repeating: "#", count: c.full)).foregroundColor(palette.accent)
                        + Text(verbatim: String(repeating: "=", count: c.marked)).foregroundColor(.white)
                        + Text(verbatim: String(repeating: ".", count: c.empty)).foregroundColor(.white.opacity(0.4))
                        + Text(verbatim: "]").foregroundColor(palette.accent))
                        .lineLimit(1).fixedSize()
                }
            }
            .font(Theme.mono(12, weight: .medium))
            .accessibilityElement()
            .accessibilityValue(Text(value.isFinite ? value : 0, format: .percent.precision(.fractionLength(0))))
    }
}

/// Espera sem medida: `[|]` `[/]` `[-]` `[\]`.
struct AsciiSpinner: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: reduceMotion ? 1 : 0.14)) { context in
            let frames = ["[|]", "[/]", "[-]", "[\\]"]
            Text(verbatim: frames[Int(context.date.timeIntervalSinceReferenceDate / (reduceMotion ? 1 : 0.14)) % 4])
        }
        .font(Theme.mono(13, weight: .semibold))
        .accessibilityLabel(Text("a11y.working"))
    }
}

/// Selo de uma palavra, contornado na própria cor.
struct AsciiTag: View {
    var text: Text
    var color: Color
    var filled = false

    var body: some View {
        text.font(Theme.mono(11, weight: .semibold)).lineLimit(1).fixedSize()
            .foregroundStyle(filled ? Theme.onAccent : color)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(filled ? color : .clear)
            .overlay { Rectangle().strokeBorder(color, lineWidth: 1) }
    }
}
