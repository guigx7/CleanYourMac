import SwiftUI
import AppKit
import CleanYourMacCore

struct ResultsView: View {
    var model: CleanupFlowModel
    @State private var confirmRestart = false
    @State private var pendingClean: [JunkItem]?
    @Environment(\.locale) private var locale

    private var total: Int64 { model.report?.totalSize ?? 0 }

    var body: some View {
        ResultsPage(module: "module.cleanup", headline: String(format: NSLocalizedString("results.header", comment: ""), SizeFormatter.string(total, locale: locale)),
                    onBack: model.back, onRestart: { confirmRestart = true }) {
            if model.isPartial { IconLabel("results.partial", symbol: "exclamationmark.circle") }
        } actions: {
            Button("results.reviewAll") { model.openReview() }
            HelperButton()
            if model.canMeasureAdminGroups && HelperManager.shared.state != .active {
                Button {
                    Task { await model.measureAdminGroups() }
                } label: {
                    if model.adminMeasure == .measuring { AsciiSpinner() } else { IconLabel("results.measureAdmin", symbol: "lock") }
                }
                .help(Text("results.measureAdmin.hint"))
            }
        } cards: {
            ForEach(model.report.map(ResultTile.make(from:)) ?? []) { card($0) }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            let was = HelperManager.shared.state
            HelperManager.shared.refresh()
            Task { await HelperManager.shared.checkVersion() }
            // Aprovado agora nos Ajustes: já mede o Cache do Sistema.
            if was != .active, HelperManager.shared.state == .active, model.canMeasureAdminGroups {
                Task { await model.measureAdminGroups() }
            }
        }
        .modifier(CleanConfirmation(model: model, pending: $pendingClean))
        .asciiAlert("results.restart.confirm.title", isPresented: $confirmRestart) {
            DialogButton("common.cancel", role: .cancel) {}
            DialogButton("results.restart") { model.rescan() }
        } message: {
            Text("results.restart.confirm.message")
        }
    }

    private func card(_ tile: ResultTile) -> some View {
        // Limpo agora há pouco e sem nada novo: diz quanto saiu em vez de "0 KB".
        let removed = tile.size == 0 ? model.completedTiles[tile.kind].map {
            String(format: NSLocalizedString("tile.\(tile.kind.key).removed", comment: ""), SizeFormatter.string($0, locale: locale))
        } : nil
        return ResultCard(name: tile.name, headline: removed ?? SizeFormatter.string(tile.size, locale: locale), isNumber: removed == nil,
                          share: removed == nil ? Double(tile.size) / Double(max(total, 1)) : nil,
                          detail: NSLocalizedString("tile.\(tile.kind.key).description", comment: "")) {
            Button("results.action.review") { model.openReview(tile: tile.kind) }.buttonStyle(AsciiButtonStyle())
            if tile.canClean {
                Button("results.action.clean") {
                    let groups = Set(tile.kind.groups)
                    pendingClean = model.report?.recommendedItems().filter { groups.contains($0.group) } ?? []
                }
                .buttonStyle(AsciiButtonStyle(prominent: true))
            }
        }
    }
}

/// Instalar, aprovar ou atualizar o ajudante (some quando ele está ativo e atual).
struct HelperButton: View {
    var body: some View {
        let state = HelperManager.shared.state
        if state != .active, state != .unavailable {
            Button {
                state == .outdated ? HelperManager.shared.update() : HelperManager.shared.install()
            } label: {
                IconLabel(state == .needsApproval ? "helper.approve" : state == .outdated ? "helper.update" : "helper.install",
                      symbol: "shield.lefthalf.filled")
            }
            .buttonStyle(AsciiButtonStyle(size: .large))
            .help(Text("helper.install.hint"))
        }
    }
}

/// Estado "nada encontrado".
struct NothingFoundView: View {
    var model: CleanupFlowModel

    var body: some View {
        ModuleStage {
            ModuleScene(module: .cleanup, stage: .done)
        } side: {
            VStack(alignment: .leading, spacing: 14) {
                PixelTitle("results.clean.title", size: 40)
                Text("results.clean.message").font(Theme.mono(14)).foregroundStyle(Theme.secondaryText)
            }
        } action: {
            PrimaryButton(title: "results.restart", action: model.restart)
        }
    }
}
