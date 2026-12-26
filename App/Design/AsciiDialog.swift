import SwiftUI

private struct DialogDangerKey: EnvironmentKey { static let defaultValue = false }
private struct CloseDialogKey: EnvironmentKey { nonisolated(unsafe) static let defaultValue: () -> Void = {} }

/// Um botão que apaga avisa o diálogo, para o Return passar a ser do Cancelar.
private struct HasDanger: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

extension EnvironmentValues {
    fileprivate var dialogDanger: Bool {
        get { self[DialogDangerKey.self] }
        set { self[DialogDangerKey.self] = newValue }
    }

    fileprivate var closeDialog: () -> Void {
        get { self[CloseDialogKey.self] }
        set { self[CloseDialogKey.self] = newValue }
    }
}

extension View {
    /// Confirmação do app, no lugar do `.alert` do sistema: as ações são `DialogButton`, e qualquer uma fecha.
    func asciiAlert<Actions: View, Message: View>(_ title: LocalizedStringKey, isPresented: Binding<Bool>,
                                                  @ViewBuilder actions: @escaping () -> Actions,
                                                  @ViewBuilder message: @escaping () -> Message) -> some View {
        asciiAlert(Text(title), isPresented: isPresented, actions: actions, message: message)
    }

    func asciiAlert<Actions: View, Message: View>(_ title: Text, isPresented: Binding<Bool>,
                                                  @ViewBuilder actions: @escaping () -> Actions,
                                                  @ViewBuilder message: @escaping () -> Message) -> some View {
        sheet(isPresented: isPresented) {
            DialogBody(title: title, message: message()) {
                actions().environment(\.closeDialog) { if isPresented.wrappedValue { isPresented.wrappedValue = false } }
            }
        }
    }
}

/// Título em pixel, texto (com rolagem se for longo) e os botões, dentro da moldura.
private struct DialogBody<Message: View, Actions: View>: View {
    var title: Text
    var message: Message
    @ViewBuilder var actions: Actions
    @State private var danger = false

    var body: some View {
        DialogFrame(width: 480) {
            title.font(Theme.display(22)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .vertical) {
                text
                ScrollView { text }
            }
            .frame(maxHeight: 300)
            HStack(spacing: 10) {
                Spacer(minLength: 0)
                actions
            }
            .environment(\.dialogDanger, danger)
            .onPreferenceChange(HasDanger.self) { [$danger] in $danger.wrappedValue = $0 }
        }
    }

    private var text: some View {
        message.font(Theme.mono(12.5)).foregroundStyle(Theme.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
    }
}

/// Moldura comum das folhas do app.
struct DialogFrame<Content: View>: View {
    var width: CGFloat
    @ViewBuilder var content: Content
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 18) { content }
            .padding(24)
            .frame(width: width - 28, alignment: .leading)
            .asciiFrame(palette: palette)
            .padding(14)
            .moduleSurface()
    }
}

/// Botão de um diálogo. Cancelar (Esc) contornado; apagar em vermelho, e aí o Return cancela; a ação comum cheia, com
/// Return, ou só contornada se for `secondary`. Primeiro roda a ação e depois fecha, porque fechar limpa o que está
/// pendente no modelo. É uma view, e não um estilo de `Button`, porque dentro de um estilo os atalhos não funcionam.
struct DialogButton: View {
    var title: LocalizedStringKey
    var role: ButtonRole?
    var secondary: Bool
    var action: () -> Void
    @Environment(\.dialogDanger) private var dialogDanger
    @Environment(\.closeDialog) private var close

    init(_ title: LocalizedStringKey, role: ButtonRole? = nil, secondary: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.role = role
        self.secondary = secondary
        self.action = action
    }

    var body: some View {
        let cancel = role == .cancel, danger = role == .destructive
        let shortcut: KeyboardShortcut? = cancel ? (dialogDanger ? .defaultAction : .cancelAction)
            : danger || secondary || dialogDanger ? nil : .defaultAction
        Button(role: role, action: run) {
            HStack(spacing: 10) {
                Text(title)
                if shortcut == .defaultAction { Text(verbatim: "↵").opacity(0.6).accessibilityHidden(true) }
            }
        }
        .buttonStyle(AsciiButtonStyle(prominent: !cancel && !secondary, danger: danger, size: .large))
        .keyboardShortcut(shortcut)
        .background {
            // Com o Return no Cancelar, o Esc continua valendo.
            if cancel && dialogDanger { Button("", action: run).keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true) }
        }
        .preference(key: HasDanger.self, value: danger)
    }

    private func run() {
        action()
        close()
    }
}
