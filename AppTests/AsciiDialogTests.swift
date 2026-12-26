import AppKit
import SwiftUI
import Testing
@testable import CleanYourMac

/// Enter e Esc nos diálogos do app, com teclas de verdade numa janela fora da tela.
@MainActor
@Suite(.serialized) struct AsciiDialogTests {
    @Observable final class Probe {
        var shown = true
        var second = false
        var log: [String] = []
    }

    private struct Host: View {
        @Bindable var probe: Probe
        var role: ButtonRole?
        var chains = false

        var body: some View {
            Color.clear.frame(width: 300, height: 200)
                .asciiAlert("common.ok", isPresented: $probe.shown) {
                    DialogButton("common.cancel", role: .cancel) { probe.log.append("cancel") }
                    DialogButton("common.ok", role: role) {
                        // A ação vê o diálogo ainda aberto: fechar limpa o que está pendente nos modelos.
                        probe.log.append(probe.shown ? "act" : "late")
                        if chains { probe.second = true }
                    }
                } message: { Text(verbatim: "?") }
                .asciiAlert("common.ok", isPresented: $probe.second) {
                    DialogButton("common.ok") { probe.log.append("second") }
                } message: { Text(verbatim: "?") }
        }
    }

    private func wait(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<100 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(30))
        }
        return condition()
    }

    private func press(_ key: String, code: UInt16, in window: NSWindow) {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                           context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code) else { return }
        _ = window.performKeyEquivalent(with: event)
    }

    private func run(_ probe: Probe, role: ButtonRole?, chains: Bool = false, keys: [(String, UInt16)]) async throws {
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Host(probe: probe, role: role, chains: chains))
        window.orderBack(nil)
        defer { window.close() }
        for (key, code) in keys {
            #expect(await wait { window.attachedSheet != nil })
            let sheet = try #require(window.attachedSheet), before = probe.log.count
            // O botão registra a tecla logo depois de aparecer.
            #expect(await wait {
                if probe.log.count == before { press(key, code: code, in: sheet) }
                return probe.log.count > before
            })
            #expect(await wait { window.attachedSheet !== sheet })
        }
    }

    private let enter = ("\r", UInt16(36)), escape = ("\u{1B}", UInt16(53))

    @Test func enterRunsTheActionAndCloses() async throws {
        let probe = Probe()
        try await run(probe, role: nil, keys: [enter])
        #expect(probe.log == ["act"] && !probe.shown)
    }

    @Test func escapeCancels() async throws {
        let probe = Probe()
        try await run(probe, role: nil, keys: [escape])
        #expect(probe.log == ["cancel"] && !probe.shown)
    }

    @Test func enterNeverDeletes() async throws {
        for key in [enter, escape] {
            let probe = Probe()
            try await run(probe, role: .destructive, keys: [key])
            #expect(probe.log == ["cancel"] && !probe.shown)
        }
    }

    @Test func anActionCanOpenTheNextDialog() async throws {
        let probe = Probe()
        try await run(probe, role: nil, chains: true, keys: [enter, enter])
        #expect(probe.log == ["act", "second"] && !probe.shown && !probe.second)
    }
}
