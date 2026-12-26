import SwiftUI
import CleanYourMacCore

struct IntroView: View {
    var onScan: () -> Void

    var body: some View {
        ModuleStage {
            ModuleScene(module: .cleanup, stage: .idle)
        } side: {
            VStack(alignment: .leading, spacing: 18) {
                PixelTitle("cleanup.intro.title", size: 46)
                Text("cleanup.intro.subtitle")
                    .font(Theme.mono(14))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                AsciiTree(items: CategoryID.cleanupCases.map { NSLocalizedString("category.\($0.rawValue)", comment: "") }).padding(.top, 10)
            }
        } action: {
            PrimaryButton(title: "cleanup.action.scan", action: onScan)
        }
    }
}
