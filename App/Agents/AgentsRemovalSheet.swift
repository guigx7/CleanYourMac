import SwiftUI
import CleanYourMacCore

/// Selo do estado de uma worktree.
struct AgentsStatusBadge: View {
    var status: WorktreeStatus

    private var color: Color {
        switch status {
        case .inUse: .orange
        case .pending: .red
        case .finished: .green
        case .idle: .secondary
        }
    }

    var body: some View {
        AgentsBadge(text: AgentsText.status(status), color: color, help: LocalizedStringKey.dynamic("agents.status.\(status.rawValue).help"))
    }
}

/// Confirmação da remoção: o modo (Lixo, sempre o padrão, ou permanente) e tudo o que a pessoa precisa saber antes.
struct AgentsRemovalSheet: View {
    @Bindable var model: AgentsFlowModel
    @Environment(\.locale) private var locale

    private var permanent: Bool { model.removalMode == .permanent }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: title).font(.title2.weight(.semibold))
            Picker("agents.mode", selection: $model.removalMode) {
                Text("agents.mode.trash").tag(RemovalMode.trash)
                Text("agents.mode.permanent").tag(RemovalMode.permanent)
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            Label(permanent ? "agents.confirm.permanent" : "agents.confirm.trash",
                  systemImage: permanent ? "exclamationmark.triangle.fill" : "trash")
                .foregroundStyle(permanent ? Color.red : .secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !notes.isEmpty || !onlyHere.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if !onlyHere.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Label(permanent ? "agents.confirm.onlyHere.permanent" : "agents.confirm.onlyHere",
                                      systemImage: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                                ForEach(onlyHere, id: \.self) { path in
                                    Text(verbatim: path).font(.callout.monospaced()).lineLimit(1).truncationMode(.middle).help(Text(verbatim: path))
                                }
                            }
                        }
                        ForEach(notes, id: \.self) { Text(verbatim: $0).fixedSize(horizontal: false, vertical: true) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 240)
            }
            HStack {
                Spacer()
                Button("common.cancel", role: .cancel) { model.confirmingRemoval = false }.keyboardShortcut(.cancelAction)
                if permanent {
                    // Sem atalho do Return: apagar em definitivo pede um clique.
                    Button("agents.action.delete", role: .destructive) { model.confirmRemoval() }
                        .buttonStyle(.borderedProminent).tint(.red)
                } else {
                    Button("agents.action.trash") { model.confirmRemoval() }
                        .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(24)
        .frame(width: 520)
        .background(Color(nsColor: .windowBackgroundColor))
        .foregroundStyle(.primary)
        .tint(Theme.agentsTint)
    }

    private var title: String {
        let n = model.selectedCount
        return String(format: NSLocalizedString(n == 1 ? "agents.confirm.title.one" : "agents.confirm.title.other", comment: ""), n,
                      SizeFormatter.string(model.selectedSize, locale: locale))
    }

    /// `<worktree>/<arquivo>` de tudo o que não volta pela branch.
    private var onlyHere: [String] {
        model.selectedWorktrees.flatMap { e in (e.inspection?.onlyHere ?? []).map { e.worktree.url.lastPathComponent + "/" + $0.path } }
    }

    private var notes: [String] {
        var parts: [String] = []
        let worktrees = model.selectedWorktrees
        if !worktrees.isEmpty {
            let key = worktrees.count == 1 ? "agents.confirm.worktrees.one" : "agents.confirm.worktrees.other"
            parts.append(String(format: NSLocalizedString(key, comment: ""), worktrees.count))
            parts.append(NSLocalizedString("agents.confirm.fetch", comment: "") + "\n" + fetches(worktrees).joined(separator: "\n"))
        }
        let sessions = (model.report?.sessions ?? []).filter { model.isSelected($0.id) }
        let modules = model.selectedNodeModules
        if modules.folders > 0 {
            parts.append(String(format: NSLocalizedString("agents.confirm.nodeModules", comment: ""), modules.folders, modules.worktrees))
        }
        if !sessions.isEmpty {
            parts.append(String(format: NSLocalizedString("agents.confirm.sessions.count", comment: ""), sessions.count) + " "
                + NSLocalizedString("agents.confirm.sessions", comment: ""))
        }
        if sessions.contains(where: { $0.agent == "codex" }) { parts.append(NSLocalizedString("agents.confirm.codex", comment: "")) }
        let builds = model.selectedBuildFolders
        if !builds.names.isEmpty {
            var list = builds.names.map { "• " + $0 }
            if builds.more > 0 { list.append(String(format: NSLocalizedString("agents.confirm.buildFolders.more", comment: ""), builds.more)) }
            parts.append(NSLocalizedString("agents.confirm.buildFolders", comment: "") + "\n" + list.joined(separator: "\n"))
        }
        let inUse = (model.report?.worktrees ?? []).filter { $0.isRecent || $0.inspection?.status == .inUse }.flatMap(\.items)
        if inUse.contains(where: { model.isSelected($0.url.path) }) { parts.append(NSLocalizedString("agents.confirm.inUse", comment: "")) }
        if model.dryRun { parts.append(NSLocalizedString("agents.confirm.dryRun", comment: "")) }
        return parts
    }

    /// Último `git fetch` de cada repositório: "encerrada" vale até ali.
    private func fetches(_ worktrees: [WorktreeEntry]) -> [String] {
        let unknown = NSLocalizedString("agents.confirm.fetch.unknown", comment: "")
        return Dictionary(grouping: worktrees) { $0.worktree.repo?.path ?? "" }.sorted { $0.key < $1.key }.map { repo, list in
            let date = list.compactMap { $0.inspection?.lastFetch }.max()
            return "• " + (repo as NSString).lastPathComponent + ": "
                + (date?.formatted(.dateTime.day().month(.abbreviated).year().hour().minute().locale(locale)) ?? unknown)
        }
    }
}

extension View {
    func agentsPrompts(_ model: AgentsFlowModel) -> some View {
        sheet(isPresented: Binding(get: { model.confirmingRemoval }, set: { model.confirmingRemoval = $0 })) {
            AgentsRemovalSheet(model: model)
        }
    }
}
