import SwiftUI
import AppKit
import CleanYourMacCore

/// Gerenciador de Desempenho: seções | conteúdo da seção, com seleção e rodapé da seção visível.
struct PerformanceManagerView: View {
    var model: PerformanceFlowModel
    @State private var search = ""

    private var sections: [PerformanceFlowModel.Section] {
        PerformanceFlowModel.Section.allCases.filter { $0 != .snapshots || !(model.report?.snapshots.isEmpty ?? true) }
    }

    var body: some View {
        VStack(spacing: 0) {
            ManagerTopBar(title: "perf.manager.title", search: $search, onBack: model.closeManager) {
                EmptyView()
            }
            Divider()
            HStack(spacing: 0) {
                NavColumn {
                    ForEach(sections, id: \.self) { s in
                        NavRow(selected: model.section == s) { model.section = s } label: {
                            IconLabel(LocalizedStringKey.dynamic("perf.section.\(s.rawValue)"), symbol: s.symbol)
                        }
                    }
                }
                .frame(width: 270)
                Divider()
                switch model.section {
                case .maintenance: MaintenanceView(model: model, search: search)
                case .loginItems, .backgroundItems: StartupItemsView(model: model, search: search)
                case .snapshots: SnapshotsView(model: model)
                }
            }
            Divider()
            footer
        }
        .moduleSurface()
        .performancePrompts(model)
    }


    private var footer: some View {
        let count = model.footerCount
        return ManagerFooter(count: count) {
            switch model.section {
            case .maintenance:
                Button("perf.action.run") { model.runSelectedTasks() }
                    .buttonStyle(AsciiButtonStyle(prominent: true, size: .large))
                    .disabled(count == 0)
            case .loginItems, .backgroundItems:
                StartupFooterButtons(model: model)
            case .snapshots:
                Button("perf.action.deleteSnapshots", role: .destructive) { model.requestDeleteSnapshots() }
                    .buttonStyle(AsciiButtonStyle(danger: true, size: .large))
                    .disabled(count == 0)
            }
        }
    }
}

extension PerformanceFlowModel.Section {
    var symbol: String {
        switch self {
        case .maintenance: "wrench.and.screwdriver"
        case .loginItems: "power"
        case .backgroundItems: "gearshape.2"
        case .snapshots: "clock.arrow.circlepath"
        }
    }
}

/// Cabeçalho de uma seção: título e frase.
struct PerformanceSectionHeader: View {
    var section: PerformanceFlowModel.Section

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PixelTitle("perf.section.\(section.rawValue)", size: 22)
            Text(LocalizedStringKey.dynamic("perf.section.\(section.rawValue).description"))
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
