import SwiftUI
import CleanYourMacCore

/// As três partes do módulo, na Intro.
enum PerformanceCategory: String, CaseIterable {
    case maintenance, loginItems, backgroundItems
}

struct PerformanceIntroView: View {
    var onScan: () -> Void

    var body: some View {
        ModuleStage {
            ModuleScene(module: .performance, stage: .idle)
        } side: {
            VStack(alignment: .leading, spacing: 18) {
                PixelTitle("perf.intro.title", size: 46)
                Text("perf.intro.subtitle")
                    .font(Theme.mono(14))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                AsciiTree(items: PerformanceCategory.allCases.map { NSLocalizedString("perf.category.\($0.rawValue)", comment: "") }).padding(.top, 10)
            }
        } action: {
            PrimaryButton(title: "cleanup.action.scan", action: onScan)
        }
    }
}

struct PerformanceScanningView: View {
    var model: PerformanceFlowModel

    var body: some View {
        ModuleStage {
            ModuleScene(module: .performance, stage: .scan)
        } side: {
            VStack(alignment: .leading, spacing: 16) {
                PixelTitle("perf.scan.title", size: 34)
                if let phase = model.scanPhase {
                    Text(LocalizedStringKey.dynamic("perf.scan.phase.\(phase.rawValue)"))
                        .font(Theme.mono(13, weight: .semibold))
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.25), value: phase)
                }
            }
        } action: {
            PrimaryButton(title: "cleanup.action.stop", secondary: true, action: model.stop)
        }
    }
}

struct PerformanceNothingFoundView: View {
    var model: PerformanceFlowModel

    var body: some View {
        ModuleStage {
            ModuleScene(module: .performance, stage: .done)
        } side: {
            VStack(alignment: .leading, spacing: 14) {
                PixelTitle("perf.nothing.title", size: 40)
                Text("perf.nothing.message").font(Theme.mono(14)).foregroundStyle(Theme.secondaryText)
            }
        } action: {
            PrimaryButton(title: "results.restart", action: model.restart)
        }
    }
}
