import SwiftUI
import AppKit
import CleanYourMacCore

struct PerformanceResultsView: View {
    var model: PerformanceFlowModel

    var body: some View {
        ResultsPage(module: "module.performance", headline: NSLocalizedString("perf.results.header", comment: ""),
                    onBack: model.back, onRestart: model.restart) {
            EmptyView()
        } actions: {
            Button("perf.results.viewAll") { model.openManager(.maintenance) }
            HelperButton()
        } cards: {
            ForEach(model.report.map(PerformanceTile.tiles(for:)) ?? []) { card($0) }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            HelperManager.shared.refresh()
            Task { await HelperManager.shared.checkVersion() }
        }
        .performancePrompts(model)
    }

    private func section(_ kind: PerformanceTile.Kind) -> PerformanceFlowModel.Section {
        switch kind {
        case .maintenance, .freeUpRAM: .maintenance
        case .loginItems: .loginItems
        case .backgroundItems: .backgroundItems
        case .thinSnapshots: .snapshots
        }
    }

    private func card(_ tile: PerformanceTile) -> some View {
        ResultCard(name: LocalizedStringKey.dynamic("perf.section.\(section(tile.kind).rawValue)"),
                   headline: String(format: NSLocalizedString(titleKey(tile), comment: ""), tile.count),
                   detail: NSLocalizedString("perf.tile.\(tile.kind.rawValue).description", comment: "")) {
            ForEach(tile.actions, id: \.self) { action in
                switch action {
                case .review(let section):
                    Button("results.action.review") { model.openManager(section) }.buttonStyle(AsciiButtonStyle())
                case .run(let ids):
                    Button(LocalizedStringKey(tile.kind == .freeUpRAM ? "perf.action.freeUp" : "perf.action.runTasks")) { model.runTasks(ids) }
                        .buttonStyle(AsciiButtonStyle(prominent: true))
                }
            }
        }
    }

    private func titleKey(_ tile: PerformanceTile) -> String {
        let base = "perf.tile.\(tile.kind.rawValue).title"
        switch tile.kind {
        case .maintenance, .loginItems, .backgroundItems: return base + (tile.count == 1 ? ".one" : ".other")
        case .freeUpRAM, .thinSnapshots: return base
        }
    }
}

/// Confirmações do módulo (tarefas demoradas, itens, capturas) e o guia dos itens que só os Ajustes desligam.
struct PerformancePrompts: ViewModifier {
    var model: PerformanceFlowModel

    private var showConfirmation: Binding<Bool> {
        Binding(get: { model.confirmation != nil }, set: { if !$0 { model.cancelConfirmation() } })
    }

    private var showHint: Binding<Bool> {
        Binding(get: { model.settingsHint != nil }, set: { if !$0 { model.dismissSettingsHint() } })
    }

    func body(content: Content) -> some View {
        content
            .asciiAlert(Text(verbatim: title), isPresented: showConfirmation) {
                DialogButton("common.cancel", role: .cancel) { model.cancelConfirmation() }
                if case .startup(_, _, let owners) = model.confirmation, owners.count == 1 {
                    DialogButton("perf.confirm.openUninstaller", secondary: true) { model.openUninstaller(owners[0]) }
                }
                DialogButton(confirmButton, role: destructive ? .destructive : nil) { model.confirm() }
            } message: {
                Text(message)
            }
            .asciiAlert("perf.modern.title", isPresented: showHint) {
                DialogButton("common.ok") { model.dismissSettingsHint() }
            } message: {
                Text(String(format: NSLocalizedString("perf.modern.message", comment: ""),
                            (model.settingsHint ?? []).joined(separator: ", ")))
            }
    }

    private var destructive: Bool {
        switch model.confirmation {
        case .startup(.remove, _, _), .snapshots: true
        default: false
        }
    }

    private var title: String {
        switch model.confirmation {
        case .heavyTasks: NSLocalizedString("perf.confirm.heavy.title", comment: "")
        case .startup(let action, let items, _):
            String(format: NSLocalizedString("perf.confirm.\(Self.key(action)).title", comment: ""), items.count)
        case .snapshots(let list): String(format: NSLocalizedString("perf.confirm.snapshots.title", comment: ""), list.count)
        case nil: ""
        }
    }

    private var confirmButton: LocalizedStringKey {
        switch model.confirmation {
        case .heavyTasks: "perf.action.run"
        case .startup(let action, _, _): .dynamic("perf.action.\(Self.key(action))")
        case .snapshots: "perf.action.deleteSnapshots"
        case nil: "common.ok"
        }
    }

    private var message: String {
        switch model.confirmation {
        case .heavyTasks(let ids):
            var parts = ids.map { NSLocalizedString("perf.confirm.heavy.\($0.rawValue)", comment: "") }
            if !model.requirements(tasks: model.pendingTaskIDs).isEmpty { parts.append(NSLocalizedString("perf.confirm.admin", comment: "")) }
            return parts.joined(separator: "\n\n")
        case .startup(let action, let items, let owners):
            var parts = [items.map(\.name).joined(separator: ", "), NSLocalizedString("perf.confirm.\(Self.key(action)).message", comment: "")]
            if !owners.isEmpty {
                let names = owners.map { $0.deletingPathExtension().lastPathComponent }.joined(separator: ", ")
                parts.append(String(format: NSLocalizedString("perf.confirm.owner", comment: ""), names))
            }
            if !model.requirements(items: items, action: action).isEmpty { parts.append(NSLocalizedString("perf.confirm.admin", comment: "")) }
            return parts.joined(separator: "\n\n")
        case .snapshots: return NSLocalizedString("perf.confirm.snapshots.message", comment: "")
        case nil: return ""
        }
    }

    static func key(_ action: StartupAction) -> String {
        switch action {
        case .disable: "disable"
        case .enable: "enable"
        case .remove: "remove"
        }
    }
}

extension View {
    func performancePrompts(_ model: PerformanceFlowModel) -> some View { modifier(PerformancePrompts(model: model)) }
}
