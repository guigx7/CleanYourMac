import SwiftUI
import AppKit
import CleanYourMacCore

struct AppsResultsView: View {
    var model: AppsFlowModel
    @State private var confirmRestart = false
    @State private var confirmAct = false
    @Environment(\.locale) private var locale

    private var headline: String {
        let count = model.report?.apps.filter { $0.kind == .application }.count ?? 0
        return String(format: NSLocalizedString(count == 1 ? "apps.results.header.one" : "apps.results.header.other", comment: ""), count)
    }

    var body: some View {
        ResultsPage(module: "module.applications", headline: headline,
                    onBack: model.back, onRestart: { confirmRestart = true }) {
            if model.report?.updates.offline == true { IconLabel("apps.updates.offline", symbol: "wifi.slash") }
        } actions: {
            Button("apps.results.manage") { model.openManager(.uninstaller, filter: .all) }
            HelperButton()
        } cards: {
            ForEach(model.report.map(AppsTile.tiles(for:)) ?? []) { card($0) }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            HelperManager.shared.refresh()
            Task { await HelperManager.shared.checkVersion() }
        }
        .appsPrompts(model, confirmAct: $confirmAct)
        .asciiAlert("results.restart.confirm.title", isPresented: $confirmRestart) {
            DialogButton("common.cancel", role: .cancel) {}
            DialogButton("results.restart") { model.restart() }
        } message: {
            Text("apps.restart.confirm.message")
        }
    }

    private func section(_ kind: AppsTile.Kind) -> AppsFlowModel.Section {
        switch kind {
        case .uninstaller, .bit32: .uninstaller
        case .macOSUpdates, .appUpdates: .updater
        case .leftovers, .installers: .leftovers
        }
    }

    private func card(_ tile: AppsTile) -> some View {
        ResultCard(name: LocalizedStringKey.dynamic("apps.section.\(section(tile.kind).rawValue)"), headline: title(tile),
                   detail: NSLocalizedString("apps.tile.\(tile.kind.rawValue).description", comment: "")) {
            ForEach(tile.actions, id: \.self) { button($0, tile: tile) }
        }
    }

    @ViewBuilder private func button(_ action: AppsTile.Action, tile: AppsTile) -> some View {
        switch action {
        case .review(let section, let focus):
            Button("results.action.review") { model.openManager(section, filter: .all, focus: focus) }
                .buttonStyle(AsciiButtonStyle())
        case .openSoftwareUpdate:
            Button("apps.tile.macOSUpdates.open") { model.perform(.openSoftwareUpdate) }
                .buttonStyle(AsciiButtonStyle(prominent: true))
        case .removeRecommended:
            Button(tile.kind == .bit32 ? "apps.action.uninstall" : "apps.action.remove") {
                guard let report = model.report else { return }
                model.prepare(AppsTile.recommendedItems(for: tile.kind, in: report),
                              scope: tile.kind == .bit32 ? [.appUninstall] : [.appLeftovers])
                confirmAct = true
            }
            .buttonStyle(AsciiButtonStyle(prominent: true))
        }
    }

    private func title(_ tile: AppsTile) -> String {
        let plural = (tile.kind == .macOSUpdates || tile.kind == .appUpdates) && tile.count == 1 ? ".one" : ""
        let format = NSLocalizedString("apps.tile.\(tile.kind.rawValue).title\(plural)", comment: "")
        switch tile.kind {
        case .leftovers, .installers, .bit32: return String(format: format, SizeFormatter.string(tile.size, locale: locale))
        case .macOSUpdates, .appUpdates: return String(format: format, tile.count)
        case .uninstaller: return format
        }
    }
}


/// Confirmação geral, pedido para fechar apps e confirmação extra do Redefinir (removal.md, reset.md).
struct AppsPrompts: ViewModifier {
    var model: AppsFlowModel
    @Binding var confirmAct: Bool
    @State private var confirmForce = false
    @Environment(\.locale) private var locale

    private var requirements: Set<CleanupFlowModel.CleanRequirement> { model.requirements(model.pendingLeaves) }

    private var confirmMessage: String {
        let leaves = model.pendingLeaves
        var text = String(format: NSLocalizedString(leaves.contains { $0.removal.isDelete } ? "apps.confirm.message.mixed" : "apps.confirm.message",
                                                    comment: ""), SizeFormatter.string(leaves.reduce(0) { $0 + $1.size }, locale: locale))
        // Apps que serão desinstalados, por nome (a seleção pode vir de outra seção).
        let apps = Set(leaves.filter { AppItemID.isBundle($0.id) && AppItemID.mode(of: $0.id) == .uninstall }.map(\.name)).sorted()
        if !apps.isEmpty { text += "\n\n" + NSLocalizedString("apps.confirm.apps", comment: "") + " " + apps.joined(separator: ", ") }
        if requirements.contains(.appManagement) { text += "\n\n" + NSLocalizedString("apps.permissions.appManagement", comment: "") }
        if requirements.contains(.admin) { text += "\n\n" + NSLocalizedString("permissions.admin.message", comment: "") }
        return text
    }

    func body(content: Content) -> some View {
        content
            .asciiAlert(Text(String(format: NSLocalizedString(AppsFlowModel.confirmTitleKey(model.pendingLeaves), comment: ""), model.pendingLeaves.count)),
                   isPresented: $confirmAct) {
                DialogButton("common.cancel", role: .cancel) { model.cancelPrepared() }
                if requirements.contains(.appManagement) {
                    DialogButton("permissions.openSettings", secondary: true) { PermissionsService.openSettings(.appManagement) }
                }
                DialogButton("apps.confirm.action") { model.act() }
            } message: {
                Text(confirmMessage)
            }
            .sheet(isPresented: Binding(get: { model.quitPrompt != nil }, set: { if !$0 { model.cancelQuit() } })) {
                QuitAppsSheet(model: model, confirmForce: $confirmForce)
            }
            .asciiAlert("apps.reset.confirm.title", isPresented: Binding(get: { model.resetConfirmation != nil },
                                                                     set: { if !$0 && model.resetConfirmation != nil { model.cancelReset() } })) {
                DialogButton("common.cancel", role: .cancel) { model.cancelReset() }
                DialogButton("apps.reset.confirm.action", role: .destructive) { model.confirmReset() }
            } message: {
                let list = (model.resetConfirmation?.leaves ?? []).map {
                    "• \($0.url?.path ?? $0.name) (\(SizeFormatter.string($0.size, locale: locale)))"
                }.joined(separator: "\n")
                Text(NSLocalizedString("apps.reset.confirm.message", comment: "") + "\n\n" + list)
            }
    }
}

extension View {
    func appsPrompts(_ model: AppsFlowModel, confirmAct: Binding<Bool>) -> some View {
        modifier(AppsPrompts(model: model, confirmAct: confirmAct))
    }
}

extension Optional where Wrapped == RemovalAction {
    /// Apaga na hora em vez de mandar para o Lixo (instaladores).
    var isDelete: Bool {
        if case .deleteDiskImage = self { return true }
        return false
    }
}

/// Lista os apps abertos e pede para fechá-los antes de desinstalar.
struct QuitAppsSheet: View {
    var model: AppsFlowModel
    @Binding var confirmForce: Bool
    @State private var quitting = false

    var body: some View {
        DialogFrame(width: 480) {
            PixelTitle("apps.quit.title", size: 22)
            Text(model.quitPrompt?.canContinue == true ? "apps.quit.message.reset" : "apps.quit.message").foregroundStyle(Theme.secondaryText)
            ForEach(model.quitPrompt?.apps ?? [], id: \.self) { app in
                IconLabel(verbatim: app.name, symbol: "app.fill")
            }
            if model.quitPrompt?.offerForce == true {
                Text("apps.quit.notResponding").foregroundStyle(Theme.warning)
            }
            if model.quitPrompt?.canContinue == true {
                Text("apps.quit.resetWarning").font(Theme.mono(12)).foregroundStyle(Theme.secondaryText)
            }
            HStack {
                Spacer()
                Button("common.cancel", role: .cancel) { model.cancelQuit() }
                    .buttonStyle(AsciiButtonStyle(size: .large))
                    .keyboardShortcut(.cancelAction)
                if model.quitPrompt?.offerForce == true {
                    Button("apps.quit.force", role: .destructive) { confirmForce = true }.buttonStyle(AsciiButtonStyle(danger: true, size: .large))
                }
                if model.quitPrompt?.canContinue == true {
                    Button("apps.quit.continue") { model.continueWithoutQuitting() }.buttonStyle(AsciiButtonStyle(size: .large))
                }
                Button {
                    quitting = true
                    Task {
                        await model.quitAndContinue(force: false)
                        quitting = false
                    }
                } label: {
                    if quitting { AsciiSpinner() } else { Text("apps.quit.action") }
                }
                .buttonStyle(AsciiButtonStyle(prominent: true, size: .large))
                .keyboardShortcut(.defaultAction)
                .disabled(quitting)
            }
        }
        .asciiAlert("apps.quit.force.confirm.title", isPresented: $confirmForce) {
            DialogButton("common.cancel", role: .cancel) {}
            DialogButton("apps.quit.force", role: .destructive) { Task { await model.quitAndContinue(force: true) } }
        } message: {
            Text("apps.quit.force.confirm.message")
        }
    }
}
