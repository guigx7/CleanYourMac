import SwiftUI
import CleanYourMacCore

/// Lista de tarefas: checkbox, ícone, nome, "Até X GB", descrição e última execução.
struct MaintenanceView: View {
    var model: PerformanceFlowModel
    var search: String
    @Environment(\.locale) private var locale

    private var tasks: [MaintenanceTask] {
        let all = model.report?.tasks ?? []
        guard !search.isEmpty else { return all }
        return all.filter { $0.id.localizedTitle.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        VStack(spacing: 0) {
            PerformanceSectionHeader(section: .maintenance)
            AsciiList(items: tasks) { task in row(task) }
        }
    }

    private func row(_ task: MaintenanceTask) -> some View {
        let title = task.id.localizedTitle
        let on = Binding(get: { model.selectedTasks.contains(task.id) },
                         set: { if $0 { model.selectedTasks.insert(task.id) } else { model.selectedTasks.remove(task.id) } })
        return HStack(alignment: .top, spacing: 12) {
            Toggle(isOn: on) { EmptyView() }
                .toggleStyle(AsciiCheckboxStyle())
                .accessibilityLabel(Text(title))
            PixelIcon(symbol: task.id.symbol, size: 26)
                .foregroundStyle(Theme.accent(for: .performance))
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(title).font(Theme.mono(13, weight: .semibold))
                    if let detail = task.detail {
                        Text(String(format: NSLocalizedString("perf.task.upTo", comment: ""), SizeFormatter.string(detail, locale: locale)))
                            .font(Theme.mono(12.5))
                            .foregroundStyle(Theme.secondaryText)
                    }
                    if task.requiresAdmin {
                        PixelIcon(symbol: "lock.fill").font(Theme.mono(11)).foregroundStyle(Theme.secondaryText).help(Text("perf.task.admin"))
                    }
                }
                Text(LocalizedStringKey.dynamic("perf.task.\(task.id.rawValue).description"))
                    .font(Theme.mono(12))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if let date = model.lastRun(task.id) {
                    Text(String(format: NSLocalizedString("perf.task.lastRun", comment: ""),
                                date.formatted(.dateTime.day().month().year().locale(locale))))
                        .font(Theme.mono(11))
                        .foregroundStyle(Theme.secondaryText)
                }
                if task.id == .speedUpMail, !PermissionsService.hasFullDiskAccess() {
                    HStack(spacing: 8) {
                        IconLabel("perf.task.speedUpMail.fda", symbol: "lock.shield").font(Theme.mono(11))
                        Button("perf.task.speedUpMail.grant") { PermissionsService.openSettings(.fullDiskAccess) }
                            .buttonStyle(AsciiButtonStyle())
                    }
                    .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
    }
}
