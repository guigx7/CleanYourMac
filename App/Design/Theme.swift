import SwiftUI

/// Cores de um módulo: fundo chapado, barra lateral e destaque.
struct ModulePalette: Equatable {
    let background: Color
    let side: Color
    let accent: Color
}

/// Tokens visuais do app: tudo é letra, sobre um fundo chapado na cor do módulo.
enum Theme {
    static func palette(for module: AppModule) -> ModulePalette {
        let (background, side, accent): (UInt32, UInt32, UInt32) = switch module {
        case .cleanup: (0x13351F, 0x0D2616, 0x9FE35F)
        case .performance: (0x4A1A0D, 0x351208, 0xFFB06A)
        case .applications: (0x171C6B, 0x10144F, 0x8FBCFF)
        case .clutter: (0x083E44, 0x052D32, 0x6FE9DC)
        case .agents: (0x18213F, 0x10172E, 0x9FB4FF)
        case .spaceLens: (0x271059, 0x1B0A42, 0xB79CFF)
        }
        return ModulePalette(background: Color(hex: background), side: Color(hex: side), accent: Color(hex: accent))
    }

    static func accent(for module: AppModule) -> Color { palette(for: module).accent }

    /// Texto sobre a cor de destaque.
    static let onAccent = Color(hex: 0x0B0B0E)
    static let line = Color.white.opacity(0.24)
    static let frame = Color.white.opacity(0.5)
    static let secondaryText = Color.white.opacity(0.74)
    static let warning = Color(hex: 0xFFD45E)
    static let danger = Color(hex: 0xFF8A7A)

    /// Títulos e números grandes, em pixel. A Jersey 15 é miúda para o corpo: o fator iguala à altura das outras letras.
    static func display(_ size: CGFloat) -> Font { .custom("Jersey15-Regular", fixedSize: size * 1.27) }

    /// Todo o resto.
    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let face = switch weight {
        case .medium: "Medium"
        case .semibold: "SemiBold"
        case .bold: "Bold"
        default: "Regular"
        }
        return .custom("GeistMono-" + face, fixedSize: size)
    }

    /// Largura de uma letra da Geist Mono em relação ao corpo.
    static let monoAdvance: CGFloat = 0.6
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = Theme.palette(for: .cleanup)
}

extension EnvironmentValues {
    /// Cores do módulo em que a tela está.
    var palette: ModulePalette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

/// Fundo, letra e cores do módulo numa tela, folha ou janela inteira.
private struct ModuleSurface: ViewModifier {
    @Environment(\.palette) private var palette

    func body(content: Content) -> some View {
        content
            .background(palette.background)
            .foregroundStyle(.white)
            .font(Theme.mono(12.5))
            .tint(palette.accent)
            .environment(\.colorScheme, .dark)
    }
}

extension View {
    func moduleSurface() -> some View { modifier(ModuleSurface()) }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}
