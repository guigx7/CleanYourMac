import SwiftUI
import AppKit

/// Sobre: o app, a versão, os links do projeto e o aviso de projeto independente.
struct AboutView: View {
    static let repo = URL(string: "https://github.com/guigx7/CleanYourMac")!

    static func versionLine(short: String, build: String) -> String {
        String(format: NSLocalizedString("about.version", comment: ""), short, build)
    }

    private var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return Self.versionLine(short: info["CFBundleShortVersionString"] as? String ?? "?", build: info["CFBundleVersion"] as? String ?? "?")
    }

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 128, height: 128)
            Text(verbatim: "CleanYourMac").font(Theme.display(40))
            Text(verbatim: version).font(Theme.mono(13, weight: .medium)).foregroundStyle(Theme.secondaryText)
                .textSelection(.enabled)
            Text("about.description")
                .font(Theme.mono(13))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 560)
            HStack(spacing: 12) {
                Button { NSWorkspace.shared.open(Self.repo) } label: { IconLabel("about.github", symbol: "chevron.left.forwardslash.chevron.right") }
                    .buttonStyle(AsciiButtonStyle(size: .large))
                Button { NSWorkspace.shared.open(Self.repo.appendingPathComponent("releases")) } label: {
                    IconLabel("about.releases", symbol: "arrow.down.circle")
                }
                .buttonStyle(AsciiButtonStyle(size: .large))
                Button { NSWorkspace.shared.open(Self.repo.appendingPathComponent("blob/main/LICENSE")) } label: {
                    IconLabel("about.license", symbol: "doc.text")
                }
                .buttonStyle(AsciiButtonStyle(size: .large))
            }
            .padding(.top, 6)
            Spacer()
            Text("about.disclaimer")
                .font(Theme.mono(11.5))
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 620)
                .padding(.bottom, 28)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 40)
    }
}
