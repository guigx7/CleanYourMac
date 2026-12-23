#if DEBUG
import Foundation
import CleanYourMacCore

/// `CYM_AGENTS_DEMO=1`: relatório fictício para as capturas, sem ler o disco. A remoção com ele é sempre simulada.
struct AgentsDemoScan: AgentsScanning {
    func run() -> AsyncThrowingStream<AgentsScanEvent, Error> {
        AsyncThrowingStream { c in
            c.yield(.finished(Self.report))
            c.finish()
        }
    }

    private static let now = Date()
    private static func ago(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }

    private static func entry(_ name: String, _ status: WorktreeStatus, _ reasons: [WorktreeReason], days: Double, gb: Double,
                              files: [UniqueFile] = []) -> WorktreeEntry {
        let repo = URL(fileURLWithPath: "/Users/demo/Projetos/loja"), wt = URL(fileURLWithPath: "/Users/demo/Projetos/loja/.claude/worktrees/" + name)
        let size = Int64(gb * 1e9)
        let items = [RebuildableItem(url: wt.appendingPathComponent("node_modules"), worktree: wt, name: "node_modules", size: size * 6 / 10, modified: ago(days)),
                     RebuildableItem(url: wt.appendingPathComponent("apps/web/.next"), worktree: wt, name: ".next", size: size * 3 / 10, modified: ago(days))]
        return WorktreeEntry(worktree: Worktree(url: wt, repo: repo, branch: "feat/" + name, isOrphan: false), items: items, lastActivity: ago(days),
                             isRecent: status == .inUse,
                             inspection: WorktreeInspection(status: status, reasons: reasons, head: "0", uniqueFiles: files, lastActivity: ago(days),
                                                            lastFetch: ago(0.2)),
                             totalSize: status == .finished ? size : nil)
    }

    static var report: AgentsReport {
        let env = [UniqueFile(path: ".env.local", size: 812, modified: ago(20), hasCopyInMain: false),
                   UniqueFile(path: ".env", size: 640, modified: ago(20), hasCopyInMain: true)]
        return AgentsReport(home: URL(fileURLWithPath: "/Users/demo"), worktrees: [
            entry("carrinho-novo", .finished, [.merged(base: "origin/main")], days: 18, gb: 6.3),
            entry("pagamento-pix", .finished, [.sameContent(base: "origin/main")], days: 22, gb: 4.1, files: env),
            entry("busca-rapida", .idle, [.notMerged], days: 14, gb: 3.2),
            entry("tema-escuro", .pending, [.changes(3), .localCommits(1)], days: 9, gb: 2.8),
            entry("checkout-v2", .inUse, [.openProcess], days: 0.1, gb: 2.4),
        ], sessions: [AgentSession(id: "claude-code:demo", agent: "claude-code", project: nil,
                                   urls: [URL(fileURLWithPath: "/Users/demo/.claude/projects/demo.jsonl")], size: 420_000_000, lastModified: ago(30),
                                   isOrphanRemains: false)], buildFoldersSkipped: false)
    }
}
#endif
