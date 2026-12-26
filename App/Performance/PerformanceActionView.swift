import SwiftUI
import AppKit
import CleanYourMacCore

/// Progresso: tarefas uma a uma (com Parar) ou a ação nos itens.
struct PerformanceActingView: View {
    var model: PerformanceFlowModel

    private var tasks: [MaintenanceTask] { (model.report?.tasks ?? []).filter { model.taskStatus[$0.id] != nil } }

    var body: some View {
        ModuleStage {
            ModuleScene(module: .performance, stage: .scan)
        } side: {
            VStack(alignment: .leading, spacing: 16) {
                PixelTitle(tasks.isEmpty ? "perf.acting.items" : "perf.acting.tasks", size: 34)
                if model.stopRequested {
                    Text("perf.acting.waitingAdmin").font(Theme.mono(12.5)).foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if tasks.isEmpty {
                    AsciiSpinner()
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(tasks) { t in
                            HStack(spacing: 10) {
                                TaskStatusIcon(status: model.taskStatus[t.id] ?? .waiting)
                                Text(LocalizedStringKey.dynamic("perf.task.\(t.id.rawValue).title")).font(Theme.mono(13, weight: .semibold))
                            }
                        }
                    }
                }
            }
        } action: {
            if tasks.isEmpty || model.stopRequested {
                EmptyView()
            } else {
                PrimaryButton(title: "cleanup.action.stop", secondary: true, action: model.stopActing)
            }
        }
    }
}

struct TaskStatusIcon: View {
    var status: PerformanceFlowModel.TaskStatus

    var body: some View {
        switch status {
        case .waiting: Text(verbatim: "[ ]").foregroundStyle(Theme.secondaryText)
        case .running: AsciiSpinner()
        case .succeeded: Text(verbatim: "[x]")
        case .failed: Text(verbatim: "[!]").foregroundStyle(Theme.warning)
        }
    }
}

/// Fim da ação: quantos deram certo, o que falhou e por quê, e o registro.
struct PerformanceDoneView: View {
    var model: PerformanceFlowModel
    var outcome: PerformanceFlowModel.Outcome

    private var failed: Bool { !outcome.failed.isEmpty }

    private var kindKey: String {
        switch outcome.kind {
        case .maintenance: "tasks"
        case .startup(.disable): "disable"
        case .startup(.enable): "enable"
        case .startup(.remove): "remove"
        case .snapshots: "snapshots"
        }
    }

    var body: some View {
        ModuleStage {
            ModuleScene(module: .performance, stage: failed ? .idle : .done)
        } side: {
            VStack(alignment: .leading, spacing: 14) {
                PixelTitle(failed ? "perf.done.\(kindKey).partial" : "perf.done.\(kindKey).title", size: 38)
                Text(String(format: NSLocalizedString("perf.done.count", comment: ""), outcome.succeeded))
                    .font(Theme.mono(13))
                    .foregroundStyle(Theme.secondaryText)
                if model.dryRun {
                    IconLabel("perf.done.dryRun", symbol: "info.circle").font(Theme.mono(12.5)).foregroundStyle(Theme.secondaryText)
                }
                if failed {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(outcome.failed.sorted { $0.key < $1.key }, id: \.key) { name, reason in
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(displayName(name)).font(Theme.mono(12, weight: .semibold)).lineLimit(1)
                                    Text(FailureText.describe(reason)).font(Theme.mono(11.5)).foregroundStyle(Theme.secondaryText)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 180)
                }
                DoneButtons {
                    if outcome.kind == .startup(.remove) {
                        Button("apps.done.openTrash") {
                            NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
                        }
                    }
                    Button("apps.done.log") { NSWorkspace.shared.open(CleanupLog.standard.directory) }
                }
            }
        } action: {
            PrimaryButton(title: "results.restart", action: model.restart)
        }
    }

    /// Tarefas aparecem pelo título; itens e capturas, pelo nome.
    private func displayName(_ name: String) -> String {
        MaintenanceTaskID(rawValue: name).map { NSLocalizedString("perf.task.\($0.rawValue).title", comment: "") } ?? name
    }
}
