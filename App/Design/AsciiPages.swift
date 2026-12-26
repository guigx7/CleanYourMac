import SwiftUI
import CleanYourMacCore

/// Layout das telas de um passo (início, análise, conclusão): a cena à esquerda; texto e ação à direita.
struct ModuleStage<Art: View, Side: View, Action: View>: View {
    @ViewBuilder var art: Art
    @ViewBuilder var side: Side
    @ViewBuilder var action: Action

    var body: some View {
        HStack(spacing: 36) {
            art.frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 28) {
                side
                action
            }
            .frame(maxWidth: 400, alignment: .leading)
        }
        .frame(maxHeight: .infinity)
        .padding(.horizontal, 36)
        .padding(.vertical, 28)
    }
}

/// Ações secundárias da conclusão: lado a lado se couberem, senão empilhadas.
struct DoneButtons<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { content }
            VStack(alignment: .leading, spacing: 10) { content }
        }
        .buttonStyle(AsciiButtonStyle())
        .padding(.top, 6)
    }
}

/// Voltar, Recomeçar e o nome do módulo, na altura da barra de título.
struct ResultsTopBar: View {
    var title: LocalizedStringKey
    var onBack: () -> Void
    var onRestart: () -> Void

    var body: some View {
        HStack(spacing: 18) {
            Button(action: onBack) { IconLabel("review.back", symbol: "chevron.left") }
            Button(action: onRestart) { IconLabel("results.restart", symbol: "arrow.counterclockwise") }
            Spacer()
            Text(title)
        }
        .buttonStyle(.plain)
        .font(Theme.mono(12, weight: .medium))
        .foregroundStyle(Theme.secondaryText)
        .padding(.horizontal, 28)
        .padding(.top, 12)
        .frame(height: 40)
    }
}

/// Resultados de um módulo: o achado em pixel, as ações gerais e os cartões.
struct ResultsPage<Notes: View, Actions: View, Cards: View>: View {
    var module: LocalizedStringKey
    var headline: String
    var subtitle: LocalizedStringKey?
    var onBack: () -> Void
    var onRestart: () -> Void
    @ViewBuilder var notes: Notes
    @ViewBuilder var actions: Actions
    @ViewBuilder var cards: Cards

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ResultsTopBar(title: module, onBack: onBack, onRestart: onRestart)
            VStack(alignment: .leading, spacing: 14) {
                PixelTitle(verbatim: headline, size: 34)
                if let subtitle {
                    Text(subtitle).font(Theme.mono(13)).foregroundStyle(Theme.secondaryText).fixedSize(horizontal: false, vertical: true)
                }
                notes.font(Theme.mono(12)).foregroundStyle(Theme.warning)
                HStack(spacing: 10) { actions }.buttonStyle(AsciiButtonStyle(size: .large))
            }
            .padding(.horizontal, 28)
            .padding(.top, 20)
            .padding(.bottom, 14)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 24)], spacing: 28) { cards }
                    // Espaço para os títulos e os + das molduras, que passam da borda do cartão.
                    .padding(.horizontal, 28).padding(.top, 14).padding(.bottom, 28)
            }
            .scrollIndicators(.never)
        }
    }
}

/// Um cartão de resultado: nome na moldura, o número ou a frase em pixel, a parte do total e o que é.
struct ResultCard<Actions: View>: View {
    var name: LocalizedStringKey
    var headline: String
    /// Números ficam maiores que frases.
    var isNumber = false
    /// Parte do total encontrado (0 a 1).
    var share: Double?
    var title: String?
    var detail: String
    @ViewBuilder var actions: Actions

    var body: some View {
        AsciiBox(title: Text(name)) {
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: headline).font(Theme.display(isNumber ? 34 : 22)).lineLimit(3).minimumScaleFactor(0.8)
                if let share { AsciiBar(value: share) }
                if let title { Text(verbatim: title).font(Theme.mono(12.5, weight: .semibold)).lineLimit(2) }
                Text(verbatim: detail).font(Theme.mono(12)).foregroundStyle(Theme.secondaryText).lineLimit(4)
                Spacer(minLength: 8)
                HStack(spacing: 10) { actions }
            }
        }
        .frame(height: 264)
    }
}

/// Barra de cima de um Gerenciador: Voltar, título, busca e o que mais a tela tiver.
struct ManagerTopBar<Trailing: View>: View {
    var title: LocalizedStringKey
    var search: Binding<String>
    var onBack: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            Button(action: onBack) { IconLabel("review.back", symbol: "chevron.left") }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
            Text(title).font(Theme.display(20))
            Spacer()
            trailing
            HStack(spacing: 8) {
                PixelIcon(.lens).foregroundStyle(Theme.secondaryText)
                TextField("review.search", text: search).textFieldStyle(.plain)
            }
            .padding(.horizontal, 10)
            .frame(width: 270, height: 30)
            .overlay { Rectangle().strokeBorder(Theme.frame, lineWidth: 1) }
        }
        .font(Theme.mono(12, weight: .medium))
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

/// Rodapé de um Gerenciador: quantos itens, o tamanho e as ações.
struct ManagerFooter<Actions: View>: View {
    var count: Int
    var bytes: Int64?
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(spacing: 14) {
            Text(String(format: NSLocalizedString(count == 1 ? "review.selection.one" : "review.selection.other", comment: ""), count))
            if let bytes { AnimatedBytes(bytes: bytes).font(Theme.display(20)) }
            Spacer()
            actions
        }
        .font(Theme.mono(13))
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}
