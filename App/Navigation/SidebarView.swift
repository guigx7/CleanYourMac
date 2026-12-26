import SwiftUI

/// Abas fixas embaixo da barra lateral.
enum SidebarPage: String, CaseIterable {
    case settings, about

    var title: LocalizedStringKey { self == .settings ? "sidebar.settings" : "sidebar.about" }
    var icon: PixelArt { self == .settings ? .sliders : .info }
}

struct SidebarView: View {
    @Binding var selection: AppModule
    /// Configurações ou Sobre abertos no lugar do módulo.
    @Binding var page: SidebarPage?
    /// Só ícones, para sobrar espaço (mapa da Lupa de Espaço).
    var compact = false
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(AppModule.allCases) { module in
                row(module.icon, module.title, selected: module == selection && page == nil) {
                    selection = module
                    page = nil
                }
                .disabled(!module.isAvailable)
            }
            Spacer()
            ForEach(SidebarPage.allCases, id: \.self) { p in
                row(p.icon, p.title, selected: page == p) { page = p }
            }
        }
        .padding(.top, 56)
        .padding(.bottom, 20)
        .frame(width: compact ? 72 : 224)
        .frame(maxHeight: .infinity)
        .background(palette.side)
        .overlay(alignment: .trailing) { Theme.line.frame(width: 1) }
    }

    private func row(_ icon: PixelArt, _ title: LocalizedStringKey, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                PixelIcon(icon, size: 26).foregroundStyle(selected ? Theme.onAccent : palette.accent)
                if !compact { Text(title).font(Theme.mono(13, weight: .medium)).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: compact ? .center : .leading)
            .padding(.horizontal, compact ? 0 : 20)
            .frame(height: 44)
            .foregroundStyle(selected ? Theme.onAccent : .white)
            .background(selected ? palette.accent : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(Text(title))
    }
}
