import SwiftUI
import AppKit
import CleanYourMacCore

/// Gerenciador de Agentes de IA: seções | conteúdo da seção, com busca, seleção e rodapé.
struct AgentsManagerView: View {
    var model: AgentsFlowModel
    @State private var search = ""
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: 0) {
            ManagerTopBar(title: "agents.manager.title", search: $search, onBack: model.closeManager) {
                EmptyView()
            }
            Divider()
            HStack(spacing: 0) {
                NavColumn {
                    ForEach(AgentsFlowModel.Section.allCases, id: \.self) { s in
                        NavRow(selected: model.section == s) { model.section = s } label: {
                            HStack {
                                IconLabel(LocalizedStringKey.dynamic("agents.section.\(s.rawValue)"), symbol: s.symbol)
                                Spacer()
                                Text(verbatim: SizeFormatter.string(size(of: s), locale: locale)).opacity(0.75)
                            }
                        }
                    }
                }
                .frame(width: 270)
                Divider()
                switch model.section {
                case .worktrees: AgentsWorktreesSection(model: model, search: search)
                case .sessions: AgentsSessionsSection(model: model, search: search)
                }
            }
            Divider()
            footer
        }
        .moduleSurface()
        .agentsPrompts(model)
    }

    private func size(of section: AgentsFlowModel.Section) -> Int64 {
        guard let r = model.report else { return 0 }
        switch section {
        case .worktrees: return r.worktrees.reduce(0) { $0 + $1.totalSize }
        case .sessions: return r.sessions.reduce(0) { $0 + $1.size }
        }
    }


    private var footer: some View {
        ManagerFooter(count: model.selectedCount, bytes: model.selectedSize) {
            Button("agents.action.remove") { model.requestRemoval() }
                .buttonStyle(AsciiButtonStyle(prominent: true, size: .large))
                .disabled(!model.canRemove)
        }
    }
}

/// Selo pequeno ao lado do nome ("em uso", "repositório principal não encontrado").
struct AgentsBadge: View {
    var text: LocalizedStringKey
    var color: Color
    var filled = false
    var help: LocalizedStringKey

    var body: some View {
        AsciiTag(text: Text(text), color: color, filled: filled)
            .help(Text(help))
    }
}

// MARK: - Worktrees

/// Repositório → worktree → pastas recriáveis.
struct AgentsWorktreesSection: View {
    var model: AgentsFlowModel
    var search: String
    /// Repositórios começam abertos; worktrees, fechadas.
    @State private var collapsedRepos: Set<String> = []
    @State private var expandedWorktrees: Set<URL> = []

    private struct RepoGroup: Identifiable {
        let id: String
        let repo: URL?
        let entries: [WorktreeEntry]
        var size: Int64 { entries.reduce(0) { $0 + $1.totalSize } }
    }

    private func matches(_ e: WorktreeEntry) -> Bool {
        let w = e.worktree
        if let filter = model.statusFilter, e.inspection?.status != filter { return false }
        return [w.branch ?? "", w.url.path, w.repo?.lastPathComponent ?? ""].contains { ClutterSearch.matches($0, search) }
    }

    private var groups: [RepoGroup] {
        let entries = (model.report?.worktrees ?? []).filter(matches)
        return Dictionary(grouping: entries) { $0.worktree.repo?.path ?? "" }
            .map { key, list in
                RepoGroup(id: key, repo: list[0].worktree.repo,
                          entries: list.sorted { $0.totalSize > $1.totalSize })
            }
            .sorted { ($0.repo == nil ? 1 : 0, -$0.size) < ($1.repo == nil ? 1 : 0, -$1.size) }
    }

    var body: some View {
        VStack(spacing: 0) {
            ModuleSectionHeader(title: "agents.section.worktrees", description: "agents.section.worktrees.description") {
                HStack(spacing: 10) {
                    if !model.easyFinishedIDs.isEmpty {
                        Button("agents.finished.select") { model.selectFinished() }.buttonStyle(AsciiButtonStyle()).help(Text("agents.finished.selectHelp"))
                    }
                    Menu {
                        Button("agents.filter.all") { model.statusFilter = nil }
                        ForEach(WorktreeStatus.allCases, id: \.self) { status in
                            Button(AgentsText.status(status)) { model.statusFilter = status }
                        }
                    } label: {
                        Text("agents.filter") + Text(verbatim: ": ") + Text(model.statusFilter.map(AgentsText.status) ?? "agents.filter.all")
                    }
                    .asciiMenu()
                }
                .fixedSize()
            }
            if model.report?.buildFoldersSkipped == true {
                IconLabel("agents.noGit", symbol: "exclamationmark.triangle.fill")
                    .font(Theme.mono(12))
                    .foregroundStyle(Theme.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
            }
            Divider()
            list
        }
    }

    @ViewBuilder private var list: some View {
        let groups = groups
        if groups.isEmpty {
            ModuleEmptyView(symbol: "arrow.triangle.branch", text: "agents.empty")
        } else {
            AsciiList {
                ForEach(groups) { g in
                    let all = g.entries.flatMap(\.items).map(\.url.path)
                    // A caixa do repositório marca só as worktrees paradas (a em uso se marca na linha dela); com algo
                    // marcado fora delas fica mista, e desmarcar tira todas as pastas do repositório.
                    let idle = g.entries.filter { !$0.isRecent && $0.inspection?.status != .inUse }.flatMap(\.items).map(\.url.path)
                    let idleState = SelectionModel.State.of(idle, selected: model.isSelected)
                    let wholes = g.entries.compactMap(\.wholeID)
                    let otherMarked = wholes.contains(where: model.isSelected) || all.contains { model.isSelected($0) && !idle.contains($0) }
                    let state: SelectionModel.State = otherMarked && idleState != .mixed ? .mixed : idleState
                    ModuleGroupRow(title: g.repo?.lastPathComponent ?? NSLocalizedString("agents.repo.unknown", comment: ""),
                                   size: g.size, count: g.entries.count,
                                   selectedCount: (all + wholes).filter(model.isSelected).count,
                                   expanded: !collapsedRepos.contains(g.id),
                                   checkState: idle.isEmpty ? nil : state,
                                   onCheck: {
                                       if idleState == .on { model.setAll(all, selected: false) } else { model.setAll(idle, selected: true) }
                                   },
                                   onExpand: { collapsedRepos.formSymmetricDifference([g.id]) }) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: g.repo?.path ?? "/")).resizable().interpolation(.high)
                    }
                    .help(Text(verbatim: g.repo.map { ($0.path as NSString).abbreviatingWithTildeInPath } ?? ""))
                    if !collapsedRepos.contains(g.id) {
                        ForEach(g.entries, id: \.worktree.url) { e in
                            AgentsWorktreeRow(entry: e, model: model, expanded: expandedWorktrees.contains(e.worktree.url)) {
                                expandedWorktrees.formSymmetricDifference([e.worktree.url])
                            }
                            .padding(.leading, 34)
                            if expandedWorktrees.contains(e.worktree.url) {
                                if let whole = e.wholeID {
                                    ModuleFileRow(url: e.worktree.url, size: e.totalSize, date: nil, dateHelp: "agents.date.modified",
                                                  selected: model.isSelected(whole),
                                                  subtitle: NSLocalizedString("agents.whole.subtitle", comment: "")) { model.toggle(whole) }
                                        .padding(.leading, 68)
                                }
                                ForEach(e.inspection?.uniqueFiles ?? [], id: \.path) { file in
                                    AgentsUniqueFileRow(file: file).padding(.leading, 96)
                                }
                                ForEach(e.items, id: \.url) { item in
                                    ModuleFileRow(url: item.url, size: item.size, date: item.modified, dateHelp: "agents.date.modified",
                                                  selected: wholeSelected(e) || model.isSelected(item.url.path),
                                                  subtitle: relativeParent(item)) { model.toggle(item.url.path) }
                                        .disabled(wholeSelected(e))
                                        .padding(.leading, 68)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// A worktree sai inteira: as pastas de dentro já vão com ela.
    private func wholeSelected(_ e: WorktreeEntry) -> Bool { e.wholeID.map(model.isSelected) ?? false }

    /// Pasta-mãe da recriável dentro da worktree (`apps/web`), ou o nome da worktree se ela está na raiz.
    private func relativeParent(_ item: RebuildableItem) -> String {
        let parent = item.url.deletingLastPathComponent().path, root = item.worktree.path
        let name = item.worktree.lastPathComponent
        guard parent.hasPrefix(root + "/") else { return name }
        return name + "/" + parent.dropFirst(root.count + 1)
    }
}

/// Arquivo ignorado pelo git numa worktree encerrada: "só existe aqui" ou com cópia no projeto principal.
struct AgentsUniqueFileRow: View {
    var file: UniqueFile
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 8) {
            PixelIcon(symbol: file.hasCopyInMain ? "checkmark.circle" : "exclamationmark.triangle.fill")
                .foregroundStyle(file.hasCopyInMain ? Theme.secondaryText : Theme.warning)
            Text(verbatim: file.path).lineLimit(1).truncationMode(.head).help(Text(verbatim: file.path))
            Text(file.hasCopyInMain ? "agents.unique.copy" : "agents.unique.only")
                .foregroundStyle(file.hasCopyInMain ? Theme.secondaryText : Theme.warning)
                .fixedSize()
            Spacer()
            Text(verbatim: SizeFormatter.string(file.size, locale: locale)).foregroundStyle(Theme.secondaryText)
        }
        .font(Theme.mono(12))
        .accessibilityElement(children: .combine)
    }
}

/// Uma worktree: caixa (a pasta inteira nas encerradas; as recriáveis nas outras), branch, selos, caminho, "mudou há X" e o tamanho.
struct AgentsWorktreeRow: View {
    var entry: WorktreeEntry
    var model: AgentsFlowModel
    var expanded: Bool
    var onExpand: () -> Void
    @Environment(\.locale) private var locale

    private var ids: [String] { entry.items.map(\.url.path) }
    private var size: Int64 { entry.totalSize }
    private var status: WorktreeStatus? { entry.inspection?.status }

    private var branch: String {
        entry.worktree.branch ?? NSLocalizedString("agents.worktree.detached", comment: "")
    }

    private var changed: String? {
        guard let date = entry.inspection?.lastActivity ?? entry.lastActivity else { return nil }
        let f = RelativeDateTimeFormatter()
        f.locale = locale
        f.unitsStyle = .full
        return String(format: NSLocalizedString("agents.worktree.changed", comment: ""), f.localizedString(for: date, relativeTo: Date()))
    }

    var body: some View {
        let itemsState = SelectionModel.State.of(ids, selected: model.isSelected)
        let whole = entry.wholeID
        let state: SelectionModel.State = whole.map { model.isSelected($0) ? .on : itemsState == .off ? .off : .mixed } ?? itemsState
        HStack(spacing: 10) {
            TriStateCheckbox(state: state, label: branch) {
                // Mista numa encerrada: o clique desmarca as pastas; a pasta inteira só entra a partir de "nada marcado".
                if let whole, state != .mixed { model.toggle(whole) } else { model.setAll(ids, selected: whole == nil && state != .on) }
            }
            Button(action: onExpand) {
                HStack(spacing: 10) {
                    PixelIcon(symbol: expanded ? "chevron.down" : "chevron.right").frame(width: 14).foregroundStyle(Theme.secondaryText)
                    PixelIcon(symbol: "arrow.triangle.branch").frame(width: 22).foregroundStyle(Theme.accent(for: .agents))
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(verbatim: branch).font(Theme.mono(12.5, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                            if let status {
                                AgentsStatusBadge(status: status)
                            } else if entry.isRecent {
                                AgentsBadge(text: "agents.worktree.inUse", color: Theme.warning, help: "agents.worktree.inUseHelp")
                            }
                            if entry.worktree.isOrphan {
                                AgentsBadge(text: "agents.worktree.orphan", color: Theme.secondaryText, help: "agents.worktree.orphanHelp")
                            }
                        }
                        Text(verbatim: (entry.worktree.url.path as NSString).abbreviatingWithTildeInPath)
                            .font(Theme.mono(11)).foregroundStyle(Theme.secondaryText).lineLimit(1).truncationMode(.head)
                            .help(Text(verbatim: entry.worktree.url.path))
                        if let inspection = entry.inspection {
                            Text(verbatim: AgentsText.reasons(inspection.reasons)).font(Theme.mono(11)).foregroundStyle(Theme.secondaryText).lineLimit(1)
                        }
                        if let only = entry.inspection?.onlyHere, status == .finished, !only.isEmpty {
                            IconLabel(verbatim: AgentsText.onlyHere(only.count), symbol: "exclamationmark.triangle.fill")
                                .font(Theme.mono(11)).foregroundStyle(Theme.warning)
                        }
                    }
                    Spacer()
                    if let changed {
                        Text(verbatim: changed).font(Theme.mono(12)).foregroundStyle(entry.isRecent ? Theme.warning : Theme.secondaryText).lineLimit(1)
                    }
                    Text(verbatim: SizeFormatter.string(size, locale: locale)).font(Theme.mono(12.5)).foregroundStyle(Theme.secondaryText)
                        .frame(minWidth: 70, alignment: .trailing)
                }
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(String(format: NSLocalizedString(expanded ? "apps.hide" : "apps.show", comment: ""), branch)))
            Button { NSWorkspace.shared.activateFileViewerSelecting([entry.worktree.url]) } label: { PixelIcon(symbol: "magnifyingglass") }
                .buttonStyle(.plain)
                .help(Text("apps.reveal"))
        }
    }
}

// MARK: - Sessões

/// Agente → projeto → sessão, os restos de sessões apagadas de cada agente e os agentes ainda não suportados.
struct AgentsSessionsSection: View {
    var model: AgentsFlowModel
    var search: String
    /// Agentes começam abertos; projetos e restos, fechados.
    @State private var collapsedAgents: Set<String> = []
    @State private var expandedGroups: Set<String> = []

    /// Agentes que guardam conversas em formatos que ainda não limpamos: aparecem se a pasta existir.
    static let unsupported: [(name: String, path: String)] = [
        ("OpenCode", ".local/share/opencode"), ("Cursor", ".cursor"), ("Copilot", ".copilot"),
    ]

    private var unsupportedFound: [String] {
        let home = model.report?.home ?? FileManager.default.homeDirectoryForCurrentUser
        return Self.unsupported.filter { FileManager.default.fileExists(atPath: home.appendingPathComponent($0.path).path) }.map(\.name)
    }

    private struct SubGroup: Identifiable {
        let id: String
        let title: String
        let symbol: String
        let sessions: [AgentSession]
        var size: Int64 { sessions.reduce(0) { $0 + $1.size } }
    }

    private struct AgentGroup: Identifiable {
        let id: String
        let sessions: [AgentSession]
        /// Projetos (do maior para o menor) e, no fim, os restos de sessões apagadas.
        let subgroups: [SubGroup]
        /// Sessões sem projeto (Codex), direto embaixo do agente.
        let loose: [AgentSession]
        var size: Int64 { sessions.reduce(0) { $0 + $1.size } }
    }

    private func matches(_ s: AgentSession) -> Bool {
        let project = AgentsText.projectLabel(s) ?? ""
        return [s.urls.first?.lastPathComponent ?? "", project, AgentsText.agentName(s.agent)].contains { ClutterSearch.matches($0, search) }
    }

    private var groups: [AgentGroup] {
        let all = (model.report?.sessions ?? []).filter(matches)
        return AgentsCatalog.agents.compactMap { agent in
            let mine = all.filter { $0.agent == agent.id }
            guard !mine.isEmpty else { return nil }
            let newest: (AgentSession, AgentSession) -> Bool = { $0.lastModified > $1.lastModified }
            let live = mine.filter { !$0.isOrphanRemains }
            var subgroups = Dictionary(grouping: live.filter { AgentsText.projectLabel($0) != nil }) { AgentsText.projectLabel($0)! }
                .map { label, list in
                    SubGroup(id: agent.id + "/" + label, title: label, symbol: "folder.fill", sessions: list.sorted(by: newest))
                }
                .sorted { $0.size > $1.size }
            let remains = mine.filter(\.isOrphanRemains)
            if !remains.isEmpty {
                subgroups.append(SubGroup(id: agent.id + "#remains", title: NSLocalizedString("agents.session.remains", comment: ""),
                                          symbol: "archivebox.fill", sessions: remains.sorted(by: newest)))
            }
            return AgentGroup(id: agent.id, sessions: mine, subgroups: subgroups,
                              loose: live.filter { AgentsText.projectLabel($0) == nil }.sorted(by: newest))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ModuleSectionHeader(title: "agents.section.sessions", description: "agents.section.sessions.description") { EmptyView() }
            Divider()
            list
        }
    }

    @ViewBuilder private var list: some View {
        let groups = groups, unsupported = unsupportedFound
        if groups.isEmpty && unsupported.isEmpty {
            ModuleEmptyView(symbol: "bubble.left.and.bubble.right", text: "agents.empty")
        } else {
            AsciiList {
                ForEach(groups) { g in
                    let ids = g.sessions.map(\.id)
                    let state = SelectionModel.State.of(ids, selected: model.isSelected)
                    ModuleGroupRow(title: AgentsText.agentName(g.id), size: g.size, count: ids.count,
                                   selectedCount: ids.filter(model.isSelected).count, expanded: !collapsedAgents.contains(g.id),
                                   checkState: state,
                                   onCheck: { model.setAll(ids, selected: state != .on) },
                                   onExpand: { collapsedAgents.formSymmetricDifference([g.id]) }) {
                        PixelIcon(.robot, size: 26).foregroundStyle(Theme.accent(for: .agents))
                    }
                    if !collapsedAgents.contains(g.id) {
                        ForEach(g.subgroups) { sub in subgroup(sub) }
                        ForEach(g.loose) { s in sessionRow(s).padding(.leading, 34) }
                    }
                }
                ForEach(unsupported, id: \.self) { name in
                    IconLabel(verbatim: String(format: NSLocalizedString("agents.unsupported", comment: ""), name), symbol: "info.circle")
                        .foregroundStyle(Theme.secondaryText)
                        .padding(.vertical, 4)
                        .padding(.leading, 4)
                        .help(Text("agents.unsupported.help"))
                }
            }
        }
    }

    @ViewBuilder private func subgroup(_ sub: SubGroup) -> some View {
        let ids = sub.sessions.map(\.id)
        let state = SelectionModel.State.of(ids, selected: model.isSelected)
        ModuleGroupRow(title: sub.title, size: sub.size, count: ids.count, selectedCount: ids.filter(model.isSelected).count,
                       expanded: expandedGroups.contains(sub.id), checkState: state,
                       onCheck: { model.setAll(ids, selected: state != .on) },
                       onExpand: { expandedGroups.formSymmetricDifference([sub.id]) }) {
            PixelIcon(symbol: sub.symbol, size: 26).foregroundStyle(Theme.accent(for: .agents))
        }
        .padding(.leading, 34)
        if expandedGroups.contains(sub.id) {
            ForEach(sub.sessions) { s in sessionRow(s).padding(.leading, 68) }
        }
    }

    @ViewBuilder private func sessionRow(_ s: AgentSession) -> some View {
        if let url = s.urls.first {
            ModuleFileRow(url: url, size: s.size, date: s.lastModified, dateHelp: "agents.date.modified",
                          selected: model.isSelected(s.id)) { model.toggle(s.id) }
        }
    }
}
