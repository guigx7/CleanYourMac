import SwiftUI
import AppKit
import CleanYourMacCore

/// Resultados, no arranjo do CleanMyMac: barra de navegação com o caminho; à esquerda a pasta atual (cabeçalho,
/// "Selecionar:" e a lista); à direita o mapa de bolhas; embaixo o uso do disco e a seleção.
struct SpaceLensResultsView: View {
    var model: SpaceLensFlowModel
    @Environment(\.locale) private var locale
    @State private var hovered: String?

    var body: some View {
        VStack(spacing: 14) {
            ResultsTopBar(title: "module.spaceLens", onBack: model.back, onRestart: model.restart)
            navigationBar.padding(.horizontal, 28)
            HStack(alignment: .top, spacing: 24) {
                folderPanel.frame(width: 360)
                BubbleMap(model: model, hovered: $hovered)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.horizontal, 28)
            bottomBar.padding(.horizontal, 28).padding(.bottom, 16)
        }
    }

    // MARK: - Barra de navegação

    private var navigationBar: some View {
        ZStack {
            HStack(spacing: 6) {
                NavButton(symbol: "chevron.left", enabled: model.canGoBack, label: "lens.nav.back") { model.goBack() }
                NavButton(symbol: "chevron.right", enabled: model.canGoForward, label: "lens.nav.forward") { model.goForward() }
                Spacer()
            }
            HStack(spacing: 6) {
                ForEach(Array((model.current?.ancestry ?? []).enumerated()), id: \.offset) { i, node in
                    if i > 0 { PixelIcon(symbol: "chevron.compact.right").foregroundStyle(Theme.secondaryText) }
                    Button { model.jump(to: node) } label: {
                        HStack(spacing: 6) {
                            if node === model.current { SpaceNodeIcon(node: node).frame(width: 18, height: 18) }
                            Text(node.displayName).lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                    .font(Theme.mono(12.5, weight: node === model.current ? .semibold : .regular))
                    .foregroundStyle(node === model.current ? .white : Theme.secondaryText)
                }
            }
            .padding(.horizontal, 90)
        }
        .padding(8)
        .overlay { Rectangle().strokeBorder(Theme.line, lineWidth: 1).allowsHitTesting(false) }
    }

    // MARK: - Pasta atual

    private var folderPanel: some View {
        AsciiBox {
            VStack(alignment: .leading, spacing: 14) {
                if let current = model.current {
                    HStack(spacing: 14) {
                        SpaceNodeIcon(node: current).frame(width: 52, height: 52)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(current.displayName).font(Theme.mono(14, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                            HStack(spacing: 8) {
                                Text(SizeFormatter.string(model.displayedSize(current), locale: locale))
                                Divider().frame(height: 12)
                                Text(String(format: NSLocalizedString("lens.items", comment: ""),
                                            current.items.formatted(.number.notation(.compactName).locale(locale))))
                            }
                            .font(Theme.mono(12.5))
                            .foregroundStyle(Theme.secondaryText)
                        }
                    }
                }
                Menu {
                    Button("perf.select.none") { model.clearSelection() }
                    Button("perf.select.all") { model.selectAllVisible() }
                } label: {
                    Text(verbatim: NSLocalizedString("perf.select", comment: "") + ": "
                         + NSLocalizedString(model.allVisibleSelected ? "perf.select.all" : "perf.select.none", comment: ""))
                        .font(Theme.mono(13, weight: .semibold))
                }
                .asciiMenu()
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(model.entries) { entry in
                            SpaceEntryRow(entry: entry, model: model, isHovered: hovered == entry.id)
                                .onHover { hovered = $0 ? entry.id : (hovered == entry.id ? nil : hovered) }
                        }
                        if model.othersExpanded {
                            Button { model.collapseOthers() } label: { IconLabel("lens.others.collapse", symbol: "chevron.up") }
                                .buttonStyle(.plain)
                                .foregroundStyle(Theme.secondaryText)
                                .padding(.top, 8)
                        }
                        if model.current?.isUnreadable == true {
                            IconLabel("lens.unreadable", symbol: "lock.fill")
                                .font(Theme.mono(11))
                                .foregroundStyle(Theme.secondaryText)
                                .padding(.top, 8)
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
    }

    // MARK: - Rodapé

    private var bottomBar: some View {
        HStack(alignment: .bottom, spacing: 24) {
            if let report = model.report {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(report.volumeName).font(Theme.mono(13, weight: .semibold))
                        Spacer()
                        Text(String(format: NSLocalizedString("lens.volume.used", comment: ""), SizeFormatter.string(report.used, locale: locale),
                                    SizeFormatter.string(report.capacity, locale: locale)))
                            .font(Theme.mono(12))
                            .foregroundStyle(Theme.secondaryText)
                    }
                    AsciiBar(value: Double(report.used) / Double(max(report.capacity, 1)),
                             marked: Double(model.selectionSize) / Double(max(report.capacity, 1)))
                }
                .frame(width: 360)
            }
            Spacer()
            HStack(spacing: 12) {
                PixelIcon(symbol: "info.circle").foregroundStyle(Theme.secondaryText)
                Text(String(format: NSLocalizedString(model.selection.count == 1 ? "review.selection.one" : "review.selection.other", comment: ""),
                            model.selection.count))
                Divider().frame(height: 16)
                Text(SizeFormatter.string(model.selectionSize, locale: locale))
            }
            .font(Theme.mono(13, weight: .medium))
            Spacer()
            Button("lens.action.review") { model.review() }
                .buttonStyle(AsciiButtonStyle(prominent: true, size: .large))
                .disabled(model.selection.isEmpty)
        }
    }
}

/// Botão quadrado de voltar/avançar.
struct NavButton: View {
    var symbol: String
    var enabled: Bool
    var label: LocalizedStringKey
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            PixelIcon(symbol: symbol)
                .frame(width: 34, height: 30)
                .background(.white.opacity(enabled ? 0.14 : 0.04))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(enabled ? .white : Theme.secondaryText.opacity(0.5))
        .disabled(!enabled)
        .accessibilityLabel(Text(label))
    }
}

/// Linha da lista: caixa (ou "i" nos protegidos), ícone do Finder, nome e tamanho. Clique duplo entra na pasta.
struct SpaceEntryRow: View {
    var entry: SpaceLensFlowModel.Entry
    var model: SpaceLensFlowModel
    var isHovered: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 12) {
            switch entry {
            case .node(let node):
                if model.isProtected(node) {
                    Text(verbatim: " - ").font(Theme.mono(14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .help(Text("lens.protected"))
                        .accessibilityLabel(Text("lens.protected"))
                } else {
                    let on = Binding(get: { model.isSelected(node) }, set: { _ in model.toggle(node) })
                    Toggle(isOn: on) { EmptyView() }
                        .toggleStyle(AsciiCheckboxStyle())
                        .disabled(!model.canToggle(node))
                        .accessibilityLabel(Text(node.displayName))
                }
                SpaceNodeIcon(node: node).frame(width: 30, height: 30)
                Text(node.displayName)
                    .font(Theme.mono(13, weight: .medium))
                    .foregroundStyle(node.name.hasPrefix(".") ? Theme.secondaryText : .white)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if node.hasUnreadable { PixelIcon(symbol: "lock.fill").font(Theme.mono(10.5)).foregroundStyle(Theme.secondaryText) }
                Spacer()
                Text(SizeFormatter.string(node.size, locale: locale)).font(Theme.mono(12.5))
            case .others(let size, _):
                Button { model.expandOthers() } label: {
                    HStack(spacing: 12) {
                        PixelIcon(.right).frame(width: 26)
                        Text("lens.others").font(Theme.mono(13, weight: .medium))
                        Spacer()
                        Text(SizeFormatter.string(size, locale: locale)).font(Theme.mono(12.5))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("lens.others.expand"))
            case .purgeable(let size):
                PixelIcon(.sparkle).frame(width: 26)
                PixelIcon(.disk, size: 26).frame(width: 30, height: 30)
                Text("lens.purgeable").font(Theme.mono(13, weight: .medium))
                Spacer()
                Text(SizeFormatter.string(size, locale: locale)).font(Theme.mono(12.5))
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 8)
        .background(.white.opacity(isHovered ? 0.1 : 0))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { if case .node(let n) = entry { model.open(n) } }
    }
}

/// Mapa de bolhas da pasta atual: raio por potência do tamanho (como o CleanMyMac); um clique numa bolha entra na
/// pasta (ou abre "Outros itens"); clique duplo no fundo sobe um nível.
struct BubbleMap: View {
    var model: SpaceLensFlowModel
    @Binding var hovered: String?

    var body: some View {
        GeometryReader { geo in
            let entries = model.entries
            let area = CGSize(width: max(geo.size.width - 20, 1), height: max(geo.size.height - 20, 1))
            let layout = BubbleLayout.packAdaptive(entries.map { Double($0.size) }, in: area, minDiameter: 70, padding: 10)
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { if let parent = model.current?.parent { model.jump(to: parent) } }
                ForEach(Array(entries.enumerated()), id: \.element.id) { i, entry in
                    if !layout.hidden.contains(i) {
                        let c = layout.circles[i]
                        BubbleView(entry: entry, circle: c, isHovered: hovered == entry.id, isSelected: isSelected(entry))
                            .position(x: c.x + 10, y: c.y + 10)
                            .onHover { hovered = $0 ? entry.id : (hovered == entry.id ? nil : hovered) }
                            .onTapGesture { open(entry) }
                    }
                }
            }
        }
        .animation(.smooth(duration: 0.4), value: model.entries.map(\.id))
    }

    private func isSelected(_ entry: SpaceLensFlowModel.Entry) -> Bool {
        if case .node(let n) = entry { return model.isSelected(n) }
        return false
    }

    private func open(_ entry: SpaceLensFlowModel.Entry) {
        switch entry {
        case .node(let node): model.open(node)
        case .others: model.expandOthers()
        case .purgeable: break
        }
    }
}

/// Bolha de letras com o ícone do item, o nome e o tamanho.
struct BubbleView: View {
    var entry: SpaceLensFlowModel.Entry
    var circle: BubbleLayout.Circle
    var isHovered: Bool
    var isSelected: Bool
    @Environment(\.locale) private var locale
    @Environment(\.palette) private var palette

    private var title: String {
        switch entry {
        case .node(let n): n.displayName
        case .others: NSLocalizedString("lens.others", comment: "")
        case .purgeable: NSLocalizedString("lens.purgeable", comment: "")
        }
    }

    var body: some View {
        let d = circle.r * 2
        let iconSize = min(d * 0.36, 130)
        ZStack {
            AsciiDisc(strength: isSelected || isHovered ? 1 : 0.7, color: isSelected ? .white : palette.accent)
            VStack(spacing: d * 0.03) {
                icon.frame(width: iconSize, height: iconSize)
                if d > 110 {
                    Text(title).font(Theme.mono(min(16, max(11, d / 16)), weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    Text(SizeFormatter.string(entry.size, locale: locale)).font(Theme.display(min(28, max(13, d / 10))))
                } else {
                    Text(title).font(Theme.mono(10.5, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, d * 0.14)
        }
        .frame(width: d, height: d)
        .contentShape(Circle())
        .help(Text(verbatim: "\(title) — \(SizeFormatter.string(entry.size, locale: locale))"))
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: "\(title), \(SizeFormatter.string(entry.size, locale: locale))"))
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private var icon: some View {
        switch entry {
        case .node(let node): SpaceNodeIcon(node: node)
        case .others:
            PixelIcon(.apps, size: 26).foregroundStyle(.white.opacity(0.75))
        case .purgeable:
            PixelIcon(.sparkle, size: 26).foregroundStyle(.white.opacity(0.8))
        }
    }
}

extension SpaceNode {
    /// Nome que o Finder mostra (pastas do sistema traduzidas, ex.: "Usuários").
    var displayName: String {
        parent == nil && path == "/" ? FileManager.default.displayName(atPath: "/") : FileManager.default.displayName(atPath: path)
    }
}
