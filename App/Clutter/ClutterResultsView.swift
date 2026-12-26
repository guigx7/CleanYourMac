import SwiftUI
import CleanYourMacCore

extension ClutterTile {
    /// Categoria que o botão Revisar abre.
    var section: ClutterFlowModel.Section {
        switch kind {
        case .similarRecent, .similarPhotos, .similarGeneric: .similar
        case .duplicatesDesktop, .duplicatesDocuments, .duplicatesFresh, .duplicatesGeneric: .duplicates
        case .largeOld: .largeOld
        case .downloads: .downloads
        }
    }

    func title(locale: Locale) -> String {
        let size = SizeFormatter.string(self.size, locale: locale)
        switch kind {
        case .largeOld: return String(format: NSLocalizedString("clutter.tile.largeOld.title", comment: ""), size)
        case .downloads: return String(format: NSLocalizedString("clutter.tile.downloads.title", comment: ""), size, app?.title ?? "")
        default:
            let key = "clutter.tile.\(kind.rawValue).title" + (count == 1 ? ".one" : ".other")
            return String(format: NSLocalizedString(key, comment: ""), count)
        }
    }

    func detail(locale: Locale) -> String {
        String(format: NSLocalizedString("clutter.tile.\(kind.rawValue).detail", comment: ""), SizeFormatter.string(size, locale: locale))
    }
}

struct ClutterResultsView: View {
    var model: ClutterFlowModel
    @Environment(\.locale) private var locale

    private var headline: String {
        let total = model.report?.total ?? 0
        return String(format: NSLocalizedString(total == 1 ? "clutter.results.header.one" : "clutter.results.header.other", comment: ""), total)
    }

    var body: some View {
        ResultsPage(module: "module.clutter", headline: headline, subtitle: "clutter.results.subtitle",
                    onBack: model.back, onRestart: model.restart) {
            EmptyView()
        } actions: {
            Button("clutter.results.reviewAll") { model.openManager(.largeOld) }
            if model.report?.isPartial == true {
                Button("clutter.results.rescan") { model.restart() }.help(Text("clutter.results.partial"))
            }
        } cards: {
            ForEach(model.report?.tiles ?? [], id: \.kind) { tile in
                ResultCard(name: LocalizedStringKey.dynamic("clutter.section.\(tile.section.rawValue)"),
                           headline: tile.title(locale: locale), detail: tile.detail(locale: locale)) {
                    Button("results.action.review") { model.openManager(tile.section, autoselect: true) }
                        .buttonStyle(AsciiButtonStyle(prominent: true))
                }
            }
        }
    }
}
