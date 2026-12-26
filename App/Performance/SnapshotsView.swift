import SwiftUI
import CleanYourMacCore

/// Capturas locais do Time Machine: lista com data, seleção e Apagar (com confirmação).
struct SnapshotsView: View {
    var model: PerformanceFlowModel
    @Environment(\.locale) private var locale

    private static let parser: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        return f
    }()

    var body: some View {
        VStack(spacing: 0) {
            PerformanceSectionHeader(section: .snapshots)
            AsciiList(items: model.report?.snapshots ?? []) { snap in
                let on = Binding(get: { model.selectedSnapshots.contains(snap.id) },
                                 set: { if $0 { model.selectedSnapshots.insert(snap.id) } else { model.selectedSnapshots.remove(snap.id) } })
                let title = Self.parser.date(from: snap.id).map { $0.formatted(.dateTime.day().month().year().hour().minute().locale(locale)) } ?? snap.id
                HStack(spacing: 12) {
                    Toggle(isOn: on) { EmptyView() }
                        .toggleStyle(AsciiCheckboxStyle())
                        .accessibilityLabel(Text(title))
                    PixelIcon(.clock, size: 26).foregroundStyle(Theme.accent(for: .performance)).frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(Theme.mono(12.5))
                        Text(verbatim: snap.name).font(Theme.mono(11)).foregroundStyle(Theme.secondaryText)
                    }
                }
                .padding(.vertical, 3)
            }
        }
    }
}
