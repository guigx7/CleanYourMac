import SwiftUI
import AppKit
import CleanYourMacCore

/// Troca as telas da Lupa de Espaço conforme a fase do fluxo.
struct SpaceLensModuleView: View {
    @State var model: SpaceLensFlowModel

    var body: some View {
        ZStack {
            switch model.phase {
            case .intro:
                SpaceLensIntroView(model: model).transition(.stage)
            case .scanning:
                SpaceLensScanningView(model: model).transition(.stage)
            case .results:
                SpaceLensResultsView(model: model).transition(.stage)
            case .reviewing:
                SpaceLensReviewView(model: model).transition(.stage)
            case .removing:
                SpaceLensRemovingView().transition(.stage)
            case .done(let outcome):
                SpaceLensDoneView(model: model, outcome: outcome).transition(.stage)
            }
        }
        .animation(.smooth(duration: 0.45), value: model.phase)
        #if DEBUG
        .task { await SpaceLensDebugAutomation.run(model) }
        #endif
    }
}

#if DEBUG
/// `CYM_LENS_AUTO=scan|results|<caminho>` leva o fluxo até a tela pedida (capturas). Com um caminho, analisa a pasta.
@MainActor
enum SpaceLensDebugAutomation {
    static func run(_ model: SpaceLensFlowModel) async {
        guard let target = ProcessInfo.processInfo.environment["CYM_LENS_AUTO"] else { return }
        if target.hasPrefix("/") { model.target = .folder(URL(fileURLWithPath: target)) }
        model.start()
        guard target != "scan" else { return }
        while model.phase == .scanning { try? await Task.sleep(for: .milliseconds(50)) }
        if let path = ProcessInfo.processInfo.environment["CYM_LENS_OPEN"], let root = model.report?.root {
            var node = root
            for part in path.split(separator: "/") {
                guard let next = node.child(String(part)) else { break }
                model.open(next)
                node = next
            }
        }
    }
}
#endif

// MARK: - Intro

struct SpaceLensIntroView: View {
    var model: SpaceLensFlowModel

    private var targetName: String {
        switch model.target {
        case .disk: SystemVolumeInfo().usage(of: URL(fileURLWithPath: "/")).name
        case .folder(let url): FileManager.default.displayName(atPath: url.path)
        }
    }

    var body: some View {
        ModuleStage {
            ModuleScene(module: .spaceLens, stage: .idle)
        } side: {
            VStack(alignment: .leading, spacing: 18) {
                PixelTitle("lens.intro.title", size: 46)
                Text("lens.intro.subtitle")
                    .font(Theme.mono(14))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                AsciiTree(items: ["map", "hidden", "folders"].map { NSLocalizedString("lens.category.\($0)", comment: "") }).padding(.top, 10)
                Menu {
                    Button {
                        model.target = .disk
                    } label: {
                        IconLabel(verbatim: SystemVolumeInfo().usage(of: URL(fileURLWithPath: "/")).name, symbol: "internaldrive")
                    }
                    Button("lens.target.choose") { chooseFolder() }
                } label: {
                    IconLabel(verbatim: targetName, symbol: model.target == .disk ? "internaldrive" : "folder")
                }
                .asciiMenu()
                .padding(.top, 8)
                .accessibilityLabel(Text("lens.target.label"))
            }
        } action: {
            PrimaryButton(title: "cleanup.action.scan", action: model.start)
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = NSLocalizedString("lens.target.choosePrompt", comment: "")
        if panel.runModal() == .OK, let url = panel.url { model.target = .folder(url) }
    }
}

struct SpaceLensScanningView: View {
    var model: SpaceLensFlowModel

    var body: some View {
        ModuleStage {
            ModuleScene(module: .spaceLens, stage: .scan)
        } side: {
            VStack(alignment: .leading, spacing: 16) {
                PixelTitle("lens.scan.title", size: 34)
                Text(String(format: NSLocalizedString("lens.scan.items", comment: ""), model.scanned.formatted()))
                    .font(Theme.mono(13, weight: .semibold))

                    .contentTransition(.numericText())
                    .animation(.snappy, value: model.scanned)
            }
        } action: {
            PrimaryButton(title: "cleanup.action.stop", secondary: true, action: model.stop)
        }
    }
}

// MARK: - Revisão, remoção e conclusão

struct SpaceLensReviewView: View {
    var model: SpaceLensFlowModel
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button { model.cancelReview() } label: { IconLabel("review.back", symbol: "chevron.left") }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.secondaryText)
                    .keyboardShortcut(.cancelAction)
                Spacer()
            }
            PixelTitle("lens.review.title", size: 30)
            Text("lens.review.subtitle").foregroundStyle(Theme.secondaryText)
            AsciiBox {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(model.selection) { node in
                            HStack(spacing: 12) {
                                SpaceNodeIcon(node: node).frame(width: 26, height: 26)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(node.name).lineLimit(1).truncationMode(.middle)
                                    Text(node.path).font(Theme.mono(11)).foregroundStyle(Theme.secondaryText).lineLimit(1).truncationMode(.middle)
                                }
                                Spacer()
                                Text(SizeFormatter.string(node.size, locale: locale))
                                Button { model.deselect(node) } label: { PixelIcon(symbol: "xmark.circle.fill") }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(Theme.secondaryText)
                                    .accessibilityLabel(Text(String(format: NSLocalizedString("lens.review.unselect", comment: ""), node.name)))
                            }
                            .padding(.vertical, 8)
                            Divider().opacity(0.3)
                        }
                    }
                }
            }
            HStack {
                Text(String(format: NSLocalizedString("lens.review.total", comment: ""), model.selection.count,
                            SizeFormatter.string(model.selectionSize, locale: locale)))
                    .font(Theme.mono(13, weight: .semibold))
                Spacer()
                Button(role: .destructive) { model.confirmRemoval() } label: {
                    IconLabel("lens.action.trash", symbol: "trash").padding(.horizontal, 8)
                }
                .buttonStyle(AsciiButtonStyle(prominent: true, size: .large))
            }
            Text("lens.review.trashNote").font(Theme.mono(12)).foregroundStyle(Theme.secondaryText)
            if model.selectionTouchesCloud {
                IconLabel("lens.review.cloud", symbol: "icloud.fill")
                    .font(Theme.mono(12, weight: .semibold))
                    .foregroundStyle(Color(hex: 0xFFD9A0))
            }
        }
        .padding(32)
    }
}

struct SpaceLensRemovingView: View {
    var body: some View {
        ModuleStage {
            ModuleScene(module: .spaceLens, stage: .scan)
        } side: {
            VStack(alignment: .leading, spacing: 16) {
                PixelTitle("lens.removing.title", size: 34)
                AsciiSpinner()
            }
        } action: {
            EmptyView()
        }
    }
}

struct SpaceLensDoneView: View {
    var model: SpaceLensFlowModel
    var outcome: SpaceLensFlowModel.Outcome
    @Environment(\.locale) private var locale

    var body: some View {
        ModuleStage {
            ModuleScene(module: .spaceLens, stage: !outcome.failed.isEmpty ? .idle : .done)
        } side: {
            VStack(alignment: .leading, spacing: 14) {
                PixelTitle(outcome.failed.isEmpty ? "lens.done.title" : "lens.done.partial", size: 38)
                Text(String(format: NSLocalizedString("lens.done.message", comment: ""), outcome.removed,
                            SizeFormatter.string(outcome.freed, locale: locale)))
                    .font(Theme.mono(13))
                    .foregroundStyle(Theme.secondaryText)
                if model.dryRun {
                    IconLabel("perf.done.dryRun", symbol: "info.circle").font(Theme.mono(12.5)).foregroundStyle(Theme.secondaryText)
                }
                if !outcome.failed.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(outcome.failed.sorted { $0.key < $1.key }, id: \.key) { name, reason in
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(name).font(Theme.mono(12, weight: .semibold)).lineLimit(1)
                                    Text(FailureText.describe(reason)).font(Theme.mono(11.5)).foregroundStyle(Theme.secondaryText)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 160)
                }
                DoneButtons {
                    Button("lens.done.backToResults") { model.backToResults() }
                    Button("apps.done.openTrash") {
                        NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
                    }
                    Button("apps.done.log") { NSWorkspace.shared.open(CleanupLog.standard.directory) }
                }
            }
        } action: {
            PrimaryButton(title: "results.restart", action: model.restart)
        }
    }
}

/// Ícone do Finder para o item (pasta, app, documento).
struct SpaceNodeIcon: View {
    var node: SpaceNode

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: node.path)).resizable().interpolation(.high)
    }
}
