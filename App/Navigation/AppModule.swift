import SwiftUI

enum AppModule: String, CaseIterable, Identifiable {
    case cleanup, performance, applications, clutter, agents, spaceLens

    var id: String { rawValue }

    /// Módulos já implementados.
    var isAvailable: Bool { true }

    var title: LocalizedStringKey {
        switch self {
        case .cleanup: "module.cleanup"
        case .performance: "module.performance"
        case .applications: "module.applications"
        case .clutter: "module.clutter"
        case .agents: "module.agents"
        case .spaceLens: "module.spaceLens"
        }
    }

    var icon: PixelArt {
        switch self {
        case .cleanup: .broom
        case .performance: .gauge
        case .applications: .apps
        case .clutter: .photos
        case .agents: .robot
        case .spaceLens: .lens
        }
    }
}
