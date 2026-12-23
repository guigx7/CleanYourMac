import Foundation

/// Registro de uma remoção do módulo Agentes de IA. Das worktrees inteiras guarda a branch e o `HEAD`, para recriá-las.
public struct AgentsRemovalReport: Codable, Sendable {
    public struct RemovedWorktree: Codable, Sendable {
        public let path: String
        public let repository: String?
        public let branch: String?
        public let head: String?
    }

    public let date: Date
    public let mode: RemovalMode
    public let freedBytes: Int64
    public let removed: [String]
    /// id → motivo
    public let failed: [String: String]
    public let dryRun: Bool
    public let worktrees: [RemovedWorktree]
}
