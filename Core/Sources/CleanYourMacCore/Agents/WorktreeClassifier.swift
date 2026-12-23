import Foundation

public enum WorktreeStatus: String, Sendable, CaseIterable {
    case inUse, pending, finished, idle
}

/// Por que a worktree está num estado; a tela mostra em linguagem simples.
public enum WorktreeReason: Hashable, Sendable {
    // Em uso
    case recentActivity, openProcess
    // Com trabalho pendente
    case changes(Int), operationInProgress, localCommits(Int)
    // Encerrada
    case merged(base: String), sameContent(base: String)
    // Parada
    case notMerged, noBase, isBase(String), locked, submodules, nestedRepository, hiddenChanges, detachedOnly, tooRecent, unverified

    /// Nome estável (JSON do `cym` e chaves de texto do app) e o valor que acompanha o motivo.
    public var code: String {
        switch self {
        case .recentActivity: "recentActivity"
        case .openProcess: "openProcess"
        case .changes: "changes"
        case .operationInProgress: "operationInProgress"
        case .localCommits: "localCommits"
        case .merged: "merged"
        case .sameContent: "sameContent"
        case .notMerged: "notMerged"
        case .noBase: "noBase"
        case .isBase: "isBase"
        case .locked: "locked"
        case .submodules: "submodules"
        case .nestedRepository: "nestedRepository"
        case .hiddenChanges: "hiddenChanges"
        case .detachedOnly: "detachedOnly"
        case .tooRecent: "tooRecent"
        case .unverified: "unverified"
        }
    }

    public var value: String? {
        switch self {
        case .changes(let n), .localCommits(let n): String(n)
        case .merged(let base), .sameContent(let base), .isBase(let base): base
        default: nil
        }
    }
}

/// O que a inspeção viu. `nil` = não deu para saber.
public struct WorktreeFacts: Sendable {
    public var isRecent = false
    public var hasOpenProcess = false
    public var changes: Int?
    public var operationInProgress = false
    public var localCommits: Int?
    public var bases: [String]?
    /// Primeira base que já tem o trabalho.
    public var mergedInto: (base: String, how: GitContainment)?
    /// Alguma base não respondeu (conflito, erro, tempo esgotado).
    public var containmentUnknown = false
    public var branch: String?
    public var headReachable: Bool?
    public var hiddenChanges: Bool?
    public var isLocked = false
    public var hasSubmodules = false
    public var hasNestedRepository = false
    public var lastActivity: Date?

    public init() {}
}

/// Decide o estado a partir dos fatos (spec da v0.7, "Classificação"). A primeira regra que casar vence; na dúvida, nunca
/// "encerrada".
public enum WorktreeClassifier {
    /// Tempo mínimo sem uso de uma encerrada.
    public static let finishedAfter: TimeInterval = 7 * 86_400

    public static func classify(_ f: WorktreeFacts, now: Date) -> (status: WorktreeStatus, reasons: [WorktreeReason]) {
        var use: [WorktreeReason] = []
        if f.hasOpenProcess { use.append(.openProcess) }
        if f.isRecent { use.append(.recentActivity) }
        if !use.isEmpty { return (.inUse, use) }

        var pending: [WorktreeReason] = []
        if let n = f.changes, n > 0 { pending.append(.changes(n)) }
        if f.operationInProgress { pending.append(.operationInProgress) }
        if let n = f.localCommits, n > 0, f.mergedInto == nil { pending.append(.localCommits(n)) }
        if !pending.isEmpty { return (.pending, pending) }

        var idle: [WorktreeReason] = []
        if f.isLocked { idle.append(.locked) }
        if f.hasSubmodules { idle.append(.submodules) }
        if f.hasNestedRepository { idle.append(.nestedRepository) }
        if f.hiddenChanges == true { idle.append(.hiddenChanges) }
        if f.headReachable == false { idle.append(.detachedOnly) }
        if let bases = f.bases {
            if bases.isEmpty {
                idle.append(.noBase)
            } else if let branch = f.branch, let base = bases.first(where: { $0.split(separator: "/", maxSplits: 1).last.map(String.init) == branch }) {
                idle.append(.isBase(base))
            } else if f.mergedInto == nil {
                idle.append(f.containmentUnknown ? .unverified : .notMerged)
            }
        }
        if let last = f.lastActivity, now.timeIntervalSince(last) < finishedAfter { idle.append(.tooRecent) }
        if f.changes == nil || f.localCommits == nil || f.bases == nil || f.headReachable == nil || f.hiddenChanges == nil || f.lastActivity == nil,
           !idle.contains(.unverified) { idle.append(.unverified) }
        guard idle.isEmpty, let merged = f.mergedInto else { return (.idle, idle) }
        return (.finished, [merged.how == .ancestor ? .merged(base: merged.base) : .sameContent(base: merged.base)])
    }
}
