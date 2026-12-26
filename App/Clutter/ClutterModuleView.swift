import SwiftUI
import AppKit
import CleanYourMacCore

/// Troca as telas do módulo Acúmulos conforme a fase do fluxo.
struct ClutterModuleView: View {
    @State var model: ClutterFlowModel

    var body: some View {
        ZStack {
            switch model.phase {
            case .intro:
                ClutterIntroView(model: model).transition(.stage)
            case .scanning:
                ClutterScanningView(model: model).transition(.stage)
            case .results:
                ClutterResultsView(model: model).transition(.stage)
            case .nothingFound:
                ClutterNothingFoundView(model: model).transition(.stage)
            case .removing:
                ClutterRemovingView().transition(.stage)
            case .done(let outcome):
                ClutterDoneView(model: model, outcome: outcome).transition(.stage)
            }
        }
        .animation(.smooth(duration: 0.45), value: model.phase)
        #if DEBUG
        .task { await ClutterDebugAutomation.run(model) }
        #endif
    }
}

/// As quatro partes do módulo, na Intro.
enum ClutterCategory: String, CaseIterable {
    case largeOld, duplicates, similar, downloads

    var symbol: String {
        switch self {
        case .largeOld: "archivebox.fill"
        case .duplicates: "doc.on.doc.fill"
        case .similar: "photo.on.rectangle.angled"
        case .downloads: "arrow.down.circle.fill"
        }
    }
}

struct ClutterIntroView: View {
    var model: ClutterFlowModel

    var body: some View {
        ModuleStage {
            ModuleScene(module: .clutter, stage: .idle)
        } side: {
            VStack(alignment: .leading, spacing: 18) {
                PixelTitle("clutter.intro.title", size: 46)
                Text("clutter.intro.subtitle")
                    .font(Theme.mono(14))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                AsciiTree(items: ClutterCategory.allCases.map { NSLocalizedString("clutter.category.\($0.rawValue)", comment: "") }).padding(.top, 10)
                targetPicker.padding(.top, 8)
            }
        } action: {
            PrimaryButton(title: "cleanup.action.scan", action: model.start)
        }
    }

    /// Pasta pessoal (com Downloads por app e a fototeca) ou uma pasta escolhida.
    private var targetPicker: some View {
        HStack(spacing: 10) {
            PixelIcon(symbol: "folder.fill").foregroundStyle(Theme.secondaryText)
            Menu {
                Button("clutter.target.home") { model.choose(folder: nil) }
                Button("clutter.target.choose") { chooseFolder() }
            } label: {
                Text(verbatim: targetName)
            }
            .asciiMenu()
        }
        .font(Theme.mono(12.5, weight: .medium))
    }

    private var targetName: String {
        switch model.target {
        case .home: NSLocalizedString("clutter.target.home", comment: "")
        case .folder(let url): FileManager.default.displayName(atPath: url.path)
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser
        if panel.runModal() == .OK, let url = panel.url { model.choose(folder: url) }
    }
}

struct ClutterScanningView: View {
    var model: ClutterFlowModel

    var body: some View {
        ModuleStage {
            ModuleScene(module: .clutter, stage: .scan)
        } side: {
            VStack(alignment: .leading, spacing: 16) {
                PixelTitle("clutter.scan.title", size: 34)
                Text(LocalizedStringKey.dynamic("clutter.scan.step.\(model.scanStep ?? "files")"))
                    .font(Theme.mono(13, weight: .semibold))
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.25), value: model.scanStep)
            }
        } action: {
            PrimaryButton(title: "cleanup.action.stop", secondary: true, action: model.stop)
        }
    }
}

struct ClutterNothingFoundView: View {
    var model: ClutterFlowModel

    var body: some View {
        ModuleStage {
            ModuleScene(module: .clutter, stage: .done)
        } side: {
            VStack(alignment: .leading, spacing: 14) {
                PixelTitle("clutter.nothing.title", size: 40)
                Text("clutter.nothing.message").font(Theme.mono(14)).foregroundStyle(Theme.secondaryText)
            }
        } action: {
            PrimaryButton(title: "results.restart", action: model.restart)
        }
    }
}

struct ClutterRemovingView: View {
    var body: some View {
        ModuleStage {
            ModuleScene(module: .clutter, stage: .scan)
        } side: {
            VStack(alignment: .leading, spacing: 16) {
                PixelTitle("clutter.removing.title", size: 34)
                AsciiSpinner()
            }
        } action: {
            EmptyView()
        }
    }
}

/// Fim da remoção: quanto saiu, o que falhou, Revisar Mais Itens.
struct ClutterDoneView: View {
    var model: ClutterFlowModel
    var outcome: ClutterFlowModel.Outcome
    @Environment(\.locale) private var locale

    private var failed: Bool { !outcome.failed.isEmpty }

    var body: some View {
        ModuleStage {
            ModuleScene(module: .clutter, stage: failed ? .idle : .done)
        } side: {
            VStack(alignment: .leading, spacing: 14) {
                PixelTitle(failed ? "clutter.done.partial.title" : "clutter.done.title", size: 38)
                Text(summary)
                    .font(Theme.mono(13))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if failed {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(outcome.failed.sorted { $0.key < $1.key }, id: \.key) { name, reason in
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(verbatim: name.hasPrefix("/") ? (name as NSString).abbreviatingWithTildeInPath
                                         : NSLocalizedString("clutter.similar.photo", comment: ""))
                                        .font(Theme.mono(11.5)).lineLimit(1).truncationMode(.head)
                                    Text(FailureText.describe(reason)).font(Theme.mono(11.5)).foregroundStyle(Theme.secondaryText)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 180)
                }
                DoneButtons {
                    if !(model.report?.isEmpty ?? true) {
                        Button("clutter.done.reviewMore") { model.reviewMore() }
                    }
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

    private var summary: String {
        let size = SizeFormatter.string(outcome.freed, locale: locale)
        let base = model.dryRun ? "clutter.done.dryRun" : "clutter.done.summary"
        let key = base + (outcome.removed == 1 ? ".one" : ".other")
        return String(format: NSLocalizedString(key, comment: ""), outcome.removed, size)
    }
}

#if DEBUG
/// `CYM_CLUTTER_AUTO=scan|results|largeOld|duplicates|similar|downloads|done` leva o fluxo até a tela pedida (capturas);
/// `CYM_CLUTTER_FOLDER=<pasta>` analisa essa pasta em vez da pessoal.
@MainActor
enum ClutterDebugAutomation {
    static func run(_ model: ClutterFlowModel) async {
        let env = ProcessInfo.processInfo.environment
        if let folder = env["CYM_CLUTTER_FOLDER"] { model.choose(folder: URL(fileURLWithPath: folder)) }
        guard let target = env["CYM_CLUTTER_AUTO"] else { return }
        model.start()
        guard target != "scan" else { return }
        while model.phase == .scanning { try? await Task.sleep(for: .milliseconds(50)) }
        if let section = ClutterFlowModel.Section(rawValue: target) {
            model.openManager(section, autoselect: env["CYM_CLUTTER_AUTOSELECT"] == "1")
        }
        if target == "done" || target == "confirm" {
            model.openManager(.duplicates, autoselect: true)
            model.requestRemoval()
            if target == "done" { model.confirmRemoval() }
        }
    }
}
#endif
