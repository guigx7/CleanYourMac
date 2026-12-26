import SwiftUI
import CleanYourMacCore

extension AgentsTile {
    /// Seção que o botão Revisar abre.
    var section: AgentsFlowModel.Section {
        switch kind {
        case .finishedWorktrees, .worktrees: .worktrees
        case .sessions: .sessions
        }
    }

    func title(locale: Locale) -> String {
        let plural = count == 1 ? ".one" : ".other"
        switch kind {
        case .finishedWorktrees:
            return String(format: NSLocalizedString("agents.tile.finished.title" + plural, comment: ""), count)
        case .worktrees:
            return String(format: NSLocalizedString("agents.tile.worktrees.title" + plural, comment: ""), count)
        case .sessions(let agent):
            return String(format: NSLocalizedString("agents.tile.sessions.title" + plural, comment: ""), count, AgentsText.agentName(agent))
        }
    }

    func detail(locale: Locale) -> String {
        let key = kind == .finishedWorktrees ? "agents.tile.finished.detail" : section == .worktrees ? "agents.tile.worktrees.detail" : "agents.tile.sessions.detail"
        return String(format: NSLocalizedString(key, comment: ""), SizeFormatter.string(size, locale: locale))
    }
}

struct AgentsResultsView: View {
    var model: AgentsFlowModel
    @Environment(\.locale) private var locale

    private var total: Int64 { model.report?.totalSize ?? 0 }

    var body: some View {
        ResultsPage(module: "module.agents", headline: String(format: NSLocalizedString("agents.results.header", comment: ""), SizeFormatter.string(total, locale: locale)), subtitle: "agents.results.subtitle",
                    onBack: model.back, onRestart: model.restart) {
            if model.report?.buildFoldersSkipped == true { IconLabel("agents.noGit", symbol: "exclamationmark.triangle.fill") }
        } actions: {
            Button("agents.results.reviewAll") {
                model.openManager(model.report?.worktrees.isEmpty == false ? .worktrees : .sessions)
            }
        } cards: {
            ForEach(model.report?.tiles ?? [], id: \.kind) { card($0) }
        }
        .agentsPrompts(model)
    }

    private func card(_ tile: AgentsTile) -> some View {
        ResultCard(name: LocalizedStringKey.dynamic("agents.section.\(tile.section.rawValue)"),
                   headline: SizeFormatter.string(tile.size, locale: locale), isNumber: true,
                   share: Double(tile.size) / Double(max(total, 1)), title: tile.title(locale: locale), detail: tile.detail(locale: locale)) {
            if tile.kind == .finishedWorktrees {
                // Pasta inteira nunca sai em um clique: só depois da revisão.
                Button("results.action.review") { model.openFinished() }.buttonStyle(AsciiButtonStyle(prominent: true))
            } else {
                Button("results.action.review") { model.openManager(tile.section, autoselect: true) }.buttonStyle(AsciiButtonStyle())
                Button("results.action.clean") { model.cleanTile(tile) }.buttonStyle(AsciiButtonStyle(prominent: true))
            }
        }
    }
}
