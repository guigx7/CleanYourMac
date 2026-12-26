import SwiftUI
import AppKit
import CleanYourMacCore

/// Gerenciador de Aplicativos: seções | conteúdo da seção, com seleção e rodapé.
struct AppsManagerView: View {
    var model: AppsFlowModel
    @State private var search = ""
    @State private var sort = UninstallerSort()
    @State private var confirmAct = false

    var body: some View {
        VStack(spacing: 0) {
            ManagerTopBar(title: "apps.manager.title", search: $search, onBack: model.closeManager) {
                if model.section == .uninstaller {
                Menu {
                        ForEach(UninstallerSort.Key.allCases, id: \.self) { key in
                            Button { sort.choose(key) } label: {
                                if sort.key == key {
                                    Label(UninstallerSort(key: key).title, systemImage: sort.ascending ? "chevron.up" : "chevron.down")
                                } else {
                                    Text(UninstallerSort(key: key).title)
                                }
                            }
                        }
                    } label: {
                        Text("review.sort") + Text(verbatim: ": ") + Text(sort.title).foregroundColor(Theme.accent(for: .applications))
                    }
                    .asciiMenu()
                }
            }
            Divider()
            HStack(spacing: 0) {
                NavColumn {
                    ForEach(AppsFlowModel.Section.allCases, id: \.self) { s in
                        NavRow(selected: model.section == s) { model.section = s } label: {
                            IconLabel(LocalizedStringKey.dynamic("apps.section.\(s.rawValue)"), symbol: s.symbol)
                        }
                    }
                }
                .frame(width: 190)
                Divider()
                switch model.section {
                case .uninstaller: UninstallerView(model: model, search: search, sort: sort)
                case .updater: UpdaterView(model: model, search: search)
                case .leftovers: LeftoversView(model: model, search: search)
                }
            }
            if model.section != .updater {
                Divider()
                footer
            }
        }
        .moduleSurface()
        .appsPrompts(model, confirmAct: $confirmAct)
    }


    /// Grupos da seção visível: a ação só leva o que é desta seção.
    private var scope: Set<GroupID> {
        model.section == .leftovers ? [.appLeftovers, .appInstallers] : [.appUninstall]
    }

    private var footer: some View {
        let leaves = model.selection.selectedLeaves.filter { scope.contains($0.group) }
        let allReset = !leaves.isEmpty && leaves.allSatisfy { AppItemID.mode(of: $0.id) == .reset }
        return ManagerFooter(count: leaves.count, bytes: leaves.reduce(0) { $0 + $1.size }) {
            Button(model.section == .leftovers ? "apps.action.remove" : (allReset ? "apps.action.reset" : "apps.action.uninstall")) {
                model.actionScope = scope
                confirmAct = true
            }
            .buttonStyle(AsciiButtonStyle(prominent: true, size: .large))
            .disabled(leaves.isEmpty)
        }
    }
}

extension AppsFlowModel.Section {
    var symbol: String {
        switch self {
        case .uninstaller: "xmark.bin"
        case .updater: "arrow.triangle.2.circlepath"
        case .leftovers: "puzzlepiece.extension"
        }
    }
}

// MARK: - Linhas em árvore (app → tipo → arquivo)

/// Uma linha com checkbox (ou cadeado), ícone, nome, detalhe e tamanho; abre os filhos.
struct AppsItemRow: View {
    var item: JunkItem
    var selection: AppsSelection
    var depth: Int
    var title: String
    var subtitle: String?
    @Binding var expanded: Set<String>
    @Environment(\.locale) private var locale

    private var selectable: Bool { !AppsSelection.selectable(item).isEmpty }
    private var hasChildren: Bool { item.children.contains { $0.removal != nil || !$0.children.isEmpty || $0.badge == .locked } }

    var body: some View {
        HStack(spacing: 10) {
            if selectable {
                TriStateCheckbox(state: selection.state(of: item), label: title) { selection.toggle(item) }
            } else {
                PixelIcon(symbol: "lock.fill").foregroundStyle(Theme.secondaryText).frame(width: 16)
                    .help(Text(item.badge == .mounted ? "apps.locked.mounted" : "apps.locked.help"))
            }
            if depth != 1 {
                ItemIcon(source: item.icon).frame(width: depth == 0 ? 30 : 22, height: depth == 0 ? 30 : 22)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(Theme.mono(12.5)).lineLimit(1).truncationMode(.middle)
                if let subtitle { Text(subtitle).font(Theme.mono(11)).foregroundStyle(Theme.secondaryText).lineLimit(1) }
            }
            .help(Text(item.url?.path ?? title))
            Spacer()
            Text(SizeFormatter.string(item.totalSize, locale: locale)).font(Theme.mono(12.5)).foregroundStyle(Theme.secondaryText)
            if depth == 2, let url = item.url, FileManager.default.fileExists(atPath: url.path) {
                Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: { PixelIcon(symbol: "magnifyingglass") }
                    .buttonStyle(.plain)
                    .help(Text("apps.reveal"))
            }
            if !item.children.isEmpty {
                Button {
                    if expanded.contains(item.id) { expanded.remove(item.id) } else { expanded.insert(item.id) }
                } label: {
                    PixelIcon(symbol: expanded.contains(item.id) ? "chevron.down" : "chevron.right").frame(width: 16)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(String(format: NSLocalizedString(expanded.contains(item.id) ? "apps.hide" : "apps.show", comment: ""), title)))
            }
        }
        .padding(.leading, CGFloat(depth) * 26)
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }
}

extension ResourceKind {
    var title: String { NSLocalizedString("apps.kind.\(rawValue)", comment: "") }
}

/// Filhos de um item (tipos e arquivos) em ordem alfabética do nome exibido.
func appsChildren(_ item: JunkItem) -> [JunkItem] {
    item.children.sorted { a, b in
        let ta = a.detail.flatMap(ResourceKind.init(rawValue:)).map(\.title) ?? a.name
        let tb = b.detail.flatMap(ResourceKind.init(rawValue:)).map(\.title) ?? b.name
        // Binários sempre primeiro, como referência do app.
        if a.detail == ResourceKind.binaries.rawValue && !a.children.isEmpty { return true }
        if b.detail == ResourceKind.binaries.rawValue && !b.children.isEmpty { return false }
        return ta.localizedCaseInsensitiveCompare(tb) == .orderedAscending
    }
}
