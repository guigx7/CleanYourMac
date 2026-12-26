import SwiftUI
import AppKit
import CleanYourMacCore

/// Progresso da ação (desinstalar, redefinir, remover sobras).
struct AppsActingView: View {
    var model: AppsFlowModel

    var body: some View {
        ModuleStage {
            ModuleScene(module: .applications, stage: .scan)
        } side: {
            VStack(alignment: .leading, spacing: 16) {
                PixelTitle("apps.acting.title", size: 34)
                Text(model.actingItem?.name ?? " ")
                    .font(Theme.mono(13, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                AsciiBar(value: Double(model.processed) / Double(max(model.toProcess, 1)))
                Text(String(format: NSLocalizedString("apps.acting.progress", comment: ""), model.processed, model.toProcess))
                    .font(Theme.mono(12))
                    .foregroundStyle(Theme.secondaryText)
            }
        } action: {
            EmptyView()
        }
    }
}

/// Fim da ação: o que foi para o Lixo, o que foi apagado e o que falhou.
struct AppsDoneView: View {
    var model: AppsFlowModel
    var report: CleanReport

    private var failed: Bool { !report.failed.isEmpty }

    var body: some View {
        ModuleStage {
            ModuleScene(module: .applications, stage: failed ? .idle : .done)
        } side: {
            VStack(alignment: .leading, spacing: 14) {
                PixelTitle(failed ? "apps.done.partial.title" : "apps.done.title", size: 38)
                Text(report.dryRun ? String(format: NSLocalizedString("apps.done.dryRun", comment: ""), report.removed.count)
                     : AppsFlowModel.doneKeys(trashed: model.lastCounts.trashed, deleted: model.lastCounts.deleted)
                        .map { String(format: NSLocalizedString($0, comment: ""), report.removed.count) }.joined(separator: " "))
                    .font(Theme.mono(13))
                    .foregroundStyle(Theme.secondaryText)
                if failed {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(report.failed.sorted { $0.key < $1.key }, id: \.key) { id, reason in
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(verbatim: (id.split(separator: "\u{1E}").last.map(String.init) ?? id))
                                        .font(Theme.mono(11.5)).lineLimit(1).truncationMode(.middle)
                                    Text(FailureText.describe(reason)).font(Theme.mono(11.5)).foregroundStyle(Theme.secondaryText)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 180)
                }
                if model.needsAppManagement {
                    IconLabel("apps.done.appManagement", symbol: "lock.shield")
                        .font(Theme.mono(12.5))
                        .foregroundStyle(Theme.secondaryText)
                    Button("apps.done.allowAppManagement") { PermissionsService.openSettings(.appManagement) }
                        .buttonStyle(AsciiButtonStyle(prominent: true, size: .large))
                }
                DoneButtons {
                    Button("apps.done.openTrash") {
                        NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
                    }
                    Button("apps.done.log") {
                        NSWorkspace.shared.open(CleanupLog.standard.directory)
                    }
                }
            }
        } action: {
            PrimaryButton(title: "results.restart", action: model.restart)
        }
    }
}
