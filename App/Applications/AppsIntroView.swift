import SwiftUI
import CleanYourMacCore

struct AppsIntroView: View {
    var onScan: () -> Void

    var body: some View {
        ModuleStage {
            ModuleScene(module: .applications, stage: .idle)
        } side: {
            VStack(alignment: .leading, spacing: 18) {
                PixelTitle("apps.intro.title", size: 46)
                Text("apps.intro.subtitle")
                    .font(Theme.mono(14))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                AsciiTree(items: ["uninstaller", "updater", "leftovers"].map { NSLocalizedString("apps.category.\($0)", comment: "") }).padding(.top, 10)
            }
        } action: {
            PrimaryButton(title: "cleanup.action.scan", action: onScan)
        }
    }
}

struct AppsScanningView: View {
    var model: AppsFlowModel

    var body: some View {
        ModuleStage {
            ModuleScene(module: .applications, stage: .scan)
        } side: {
            VStack(alignment: .leading, spacing: 16) {
                PixelTitle("apps.scan.title", size: 34)
                if let phase = model.scanPhase {
                    Text(LocalizedStringKey.dynamic("apps.scan.phase.\(phase.rawValue)"))
                        .font(Theme.mono(13, weight: .semibold))
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.25), value: phase)
                }
                Text(model.currentPath.isEmpty ? " " : model.currentPath)
                    .font(Theme.mono(11.5))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        } action: {
            PrimaryButton(title: "cleanup.action.stop", secondary: true, action: model.stop)
        }
    }
}

struct AppsNothingFoundView: View {
    var model: AppsFlowModel

    var body: some View {
        ModuleStage {
            ModuleScene(module: .applications, stage: .done)
        } side: {
            VStack(alignment: .leading, spacing: 14) {
                PixelTitle("apps.nothing.title", size: 40)
                Text("apps.nothing.message").font(Theme.mono(14)).foregroundStyle(Theme.secondaryText)
            }
        } action: {
            PrimaryButton(title: "results.restart", action: model.restart)
        }
    }
}
