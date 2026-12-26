import SwiftUI
import CleanYourMacCore

struct ScanningView: View {
    var model: CleanupFlowModel
    @State private var confirmStop = false

    var body: some View {
        ModuleStage {
            ModuleScene(module: .cleanup, stage: .scan)
        } side: {
            VStack(alignment: .leading, spacing: 16) {
                PixelTitle("cleanup.scan.title", size: 34)
                if let group = model.currentGroup {
                    Label { Text(group.title) } icon: { PixelIcon(symbol: group.symbol) }
                        .font(Theme.mono(13, weight: .semibold))
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.25), value: group)
                }
                Text(model.currentPath.isEmpty ? " " : model.currentPath)
                    .font(Theme.mono(11.5))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
                VStack(alignment: .leading, spacing: 2) {
                    AnimatedBytes(bytes: model.bytesFound)
                        .font(Theme.display(40))
                    Text("cleanup.scan.found")
                        .font(Theme.mono(12))
                        .foregroundStyle(Theme.secondaryText)
                }
                .padding(.top, 8)
            }
        } action: {
            PrimaryButton(title: "cleanup.action.stop", secondary: true) { confirmStop = true }
        }
        .asciiAlert("scan.stop.confirm.title", isPresented: $confirmStop) {
            DialogButton("scan.stop.continue", role: .cancel) {}
            DialogButton("cleanup.action.stop", role: .destructive) { model.stopScan() }
        } message: {
            Text("scan.stop.confirm.message")
        }
    }
}
