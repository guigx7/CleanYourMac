import SwiftUI
import AppKit
import CleanYourMacCore

/// Motivos técnicos de falha → texto da interface.
enum FailureText {
    static func key(for reason: String) -> String {
        let r = reason.lowercased()
        if r == "cancelled" { return "reason.cancelled" }
        if r == "in use" { return "reason.inUse" }
        if r == "timed out" { return "reason.timedOut" }
        if r == "item changed" { return "reason.changed" }
        if r == "worktree in use" { return "reason.worktree.inUse" }
        if r == "worktree has pending work" { return "reason.worktree.pending" }
        if r == "worktree not finished" { return "reason.worktree.notFinished" }
        if r.hasPrefix("partial: left") { return "reason.partial" }
        if r == "open settings" { return "reason.openSettings" }
        if r.hasPrefix("kept:") { return "reason.kept" }
        if r.hasPrefix("signature") { return "reason.signature" }
        if r.contains("operation not permitted") && r.contains(".app") { return "reason.appManagement" }
        if r.hasPrefix("path not allowed") || r.contains("permission") || r.contains("not permitted") { return "reason.permission" }
        return "reason.unknown"
    }

    static func describe(_ reason: String) -> String { NSLocalizedString(key(for: reason), comment: "") }
}

struct CleaningView: View {
    var model: CleanupFlowModel
    @State private var confirmStop = false

    var body: some View {
        ModuleStage {
            ModuleScene(module: .cleanup, stage: .scan)
        } side: {
            VStack(alignment: .leading, spacing: 16) {
                PixelTitle("cleaning.title", size: 34)
                Text(String(format: NSLocalizedString("cleaning.current", comment: ""), model.cleaningItem?.name ?? "…"))
                    .font(Theme.mono(12))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1).truncationMode(.middle)
                    .contentTransition(.opacity)
                AsciiBar(value: model.cleaningFraction)
                VStack(alignment: .leading, spacing: 2) {
                    AnimatedBytes(bytes: model.freedBytes).font(Theme.display(40))
                    Text("cleaning.freed").font(Theme.mono(12)).foregroundStyle(Theme.secondaryText)
                }
            }
        } action: {
            PrimaryButton(title: "cleanup.action.stop", secondary: true) { confirmStop = true }
        }
        .asciiAlert("cleaning.stop.confirm.title", isPresented: $confirmStop) {
            DialogButton("cleaning.stop.continue", role: .cancel) {}
            DialogButton("cleanup.action.stop", role: .destructive) { model.stopCleaning() }
        } message: {
            Text("cleaning.stop.confirm.message")
        }
    }
}

struct DoneView: View {
    var model: CleanupFlowModel
    var report: CleanReport
    @State private var showLog = false
    @Environment(\.locale) private var locale

    var body: some View {
        ModuleStage {
            // O visto já está na cena; com falhas, ela fica parada e o aviso aparece por cima.
            ModuleScene(module: .cleanup, stage: model.hasFailures ? .idle : .done)
                .overlay(alignment: .bottomTrailing) {
                    if model.hasFailures {
                        PixelIcon(.warning, size: 65).foregroundStyle(Theme.warning)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
        } side: {
            VStack(alignment: .leading, spacing: 14) {
                PixelTitle(model.hasFailures ? "failure.title" : "done.title", size: 34)
                if model.hasFailures {
                    Text("failure.message").foregroundStyle(Theme.secondaryText)
                }
                ForEach(totals, id: \.0) { key, bytes in
                    Text(String(format: NSLocalizedString(key, comment: ""), SizeFormatter.string(bytes, locale: locale)))
                        .font(Theme.mono(14, weight: .semibold))
                }
                if report.dryRun {
                    IconLabel("done.simulated", symbol: "info.circle").font(Theme.mono(12)).foregroundStyle(Theme.secondaryText)
                }
                if model.hasFailures {
                    HStack {
                        Button(showLog ? "failure.hideLog" : "failure.showLog") { withAnimation(.snappy) { showLog.toggle() } }
                        Button("failure.reviewRemaining") { model.reviewRemaining() }
                    }
                    .buttonStyle(AsciiButtonStyle())
                    if showLog { CleanupLogView(model: model).transition(.opacity.combined(with: .move(edge: .top))) }
                }
            }
        } action: {
            PrimaryButton(title: "done.ok", action: model.acknowledgeDone)
        }
    }

    private var totals: [(String, Int64)] {
        let kinds = model.freedByKind
        return [("done.junk", kinds[.junk] ?? 0), ("done.mail", kinds[.mail] ?? 0), ("done.trash", kinds[.trash] ?? 0)]
            .filter { $0.1 > 0 }
    }
}

/// Registro de Limpeza: itens que falharam ou foram parados, com o motivo.
struct CleanupLogView: View {
    var model: CleanupFlowModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(model.failedItems, id: \.0.id) { item, reason in
                        row(item, status: "log.failed", reason: FailureText.key(for: reason))
                    }
                    ForEach(model.stoppedItems) { item in
                        row(item, status: "log.stopped", reason: nil)
                    }
                }
            }
            .frame(maxHeight: 160)
            Button("log.copy") {
                let text = model.failedItems.map { "\($0.0.url?.path ?? $0.0.name): \($0.1)" }.joined(separator: "\n")
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
            .buttonStyle(AsciiButtonStyle())
        }
        .padding(12)
        .background(Color.white.opacity(0.08))
    }

    private func row(_ item: JunkItem, status: LocalizedStringKey, reason: String?) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(status).font(Theme.mono(11, weight: .semibold)).foregroundStyle(Theme.warning).frame(width: 60, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(Theme.mono(12)).lineLimit(1).truncationMode(.middle)
                if let reason { Text(LocalizedStringKey(stringLiteral: reason)).font(Theme.mono(11)).foregroundStyle(Theme.secondaryText) }
            }
            Spacer()
            if let url = item.url {
                Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: { PixelIcon(symbol: "magnifyingglass") }
                    .buttonStyle(.plain)
                    .help(Text("log.reveal"))
            }
        }
    }
}
