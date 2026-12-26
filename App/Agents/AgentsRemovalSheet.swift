import SwiftUI
import CleanYourMacCore

/// Selo do estado de uma worktree.
struct AgentsStatusBadge: View {
    var status: WorktreeStatus
    @Environment(\.palette) private var palette

    private var color: Color {
        switch status {
        case .inUse: Theme.warning
        case .pending: Theme.danger
        case .finished: palette.accent
        case .idle: Theme.secondaryText
        }
    }

    var body: some View {
        AgentsBadge(text: AgentsText.status(status), color: color, filled: status == .finished, help: LocalizedStringKey.dynamic("agents.status.\(status.rawValue).help"))
    }
}

/// Confirmação da remoção: o modo (Lixo, sempre o padrão, ou permanente) e tudo o que a pessoa precisa saber antes.
struct AgentsRemovalSheet: View {
    @Bindable var model: AgentsFlowModel
    @Environment(\.locale) private var locale

    private var permanent: Bool { model.removalMode == .permanent }

    var body: some View {
        DialogFrame(width: 580) {
            Text(verbatim: title).font(Theme.display(24)).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 10) {
                AsciiRadio(title: "agents.mode.trash", selected: !permanent) { model.removalMode = .trash }
                AsciiRadio(title: "agents.mode.permanent", selected: permanent) { model.removalMode = .permanent }
            }
            IconLabel(permanent ? "agents.confirm.permanent" : "agents.confirm.trash",
                  symbol: permanent ? "exclamationmark.triangle.fill" : "trash")
                .foregroundStyle(permanent ? Theme.danger : Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if !notes.isEmpty || !onlyHere.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if !onlyHere.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                IconLabel(permanent ? "agents.confirm.onlyHere.permanent" : "agents.confirm.onlyHere",
                                      symbol: "exclamationmark.triangle.fill")
                                    .foregroundStyle(Theme.warning)
                                ForEach(onlyHere, id: \.self) { path in
                                    Text(verbatim: path).font(Theme.mono(12)).lineLimit(1).truncationMode(.middle).help(Text(verbatim: path))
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
                Button { model.confirmingRemoval = false } label: { returnLabel("common.cancel", shown: permanent) }
                    .buttonStyle(AsciiButtonStyle(size: .large))
                    // Apagar em definitivo pede um clique: ali, o Return cancela.
                    .keyboardShortcut(permanent ? .defaultAction : .cancelAction)
                    .background {
                        if permanent {
                            Button("") { model.confirmingRemoval = false }.keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
                        }
                    }
                if permanent {
                    Button("agents.action.delete", role: .destructive) { model.confirmRemoval() }
                        .buttonStyle(AsciiButtonStyle(danger: true, size: .large))
                } else {
                    Button { model.confirmRemoval() } label: { returnLabel("agents.action.trash", shown: true) }
                        .buttonStyle(AsciiButtonStyle(prominent: true, size: .large)).keyboardShortcut(.defaultAction)
                }
            }
        }
    }

    private func returnLabel(_ key: LocalizedStringKey, shown: Bool) -> some View {
        HStack(spacing: 10) {
            Text(key)
            if shown { Text(verbatim: "↵").opacity(0.6).accessibilityHidden(true) }
        }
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
