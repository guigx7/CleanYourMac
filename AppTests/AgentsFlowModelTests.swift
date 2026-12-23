import Testing
import Foundation
@testable import CleanYourMacCore
@testable import CleanYourMac

struct FakeAgentsScan: AgentsScanning {
    var report: AgentsReport
    func run() -> AsyncThrowingStream<AgentsScanEvent, Error> {
        let report = report
        return AsyncThrowingStream { cont in
            cont.yield(.progress("worktrees"))
            cont.yield(.finished(report))
            cont.finish()
        }
    }
}

final class RecordingAgentsRemover: AgentsRemoving, @unchecked Sendable {
    private(set) var removed: [[String]] = []
    var failing: Set<String> = []
    private(set) var modes: [RemovalMode] = []
    func remove(_ targets: [AgentsTarget], mode: RemovalMode) async -> [String: Result<Void, CleanFailure>] {
        removed.append(targets.map(\.id))
        modes.append(mode)
        return Dictionary(uniqueKeysWithValues: targets.map {
            ($0.id, failing.contains($0.id) ? .failure(CleanFailure(reason: "denied")) : .success(()))
        })
    }
}

@MainActor
struct AgentsSetup {
    let remover = RecordingAgentsRemover()
    let model: AgentsFlowModel
    static let home = URL(fileURLWithPath: "/u")
    static let now = Date(timeIntervalSince1970: 1_792_000_000)

    static func entry(_ name: String, recent: Bool, sizes: [Int64]) -> WorktreeEntry {
        let wt = home.appendingPathComponent(".codex/worktrees/\(name)")
        let items = sizes.enumerated().map { i, size in
            RebuildableItem(url: wt.appendingPathComponent("p\(i)/node_modules"), worktree: wt, name: "node_modules", size: size, modified: now)
        }
        return WorktreeEntry(worktree: Worktree(url: wt, repo: nil, branch: nil, isOrphan: false), items: items, lastActivity: now,
                             isRecent: recent)
    }

    static func session(_ id: String, _ size: Int64) -> AgentSession {
        AgentSession(id: id, agent: "claude-code", project: nil, urls: [home.appendingPathComponent(".claude/projects/\(id)")], size: size,
                     lastModified: now, isOrphanRemains: false)
    }

    /// Worktree parada (2 pastas, 300), worktree recente (1 pasta, 50) e 2 sessões (10 e 20).
    static var report: AgentsReport {
        AgentsReport(home: home, worktrees: [entry("idle", recent: false, sizes: [100, 200]), entry("busy", recent: true, sizes: [50])],
                     sessions: [session("s1", 10), session("s2", 20)], buildFoldersSkipped: false)
    }

    static let idle = "/u/.codex/worktrees/idle/p0/node_modules"
    static let busy = "/u/.codex/worktrees/busy/p0/node_modules"

    init(report: AgentsReport = AgentsSetup.report, dryRun: Bool = false) {
        model = AgentsFlowModel(scan: FakeAgentsScan(report: report), remover: remover, dryRun: dryRun)
    }

    func scanned() async -> AgentsFlowModel {
        model.start()
        while model.phase == .scanning { await Task.yield() }
        return model
    }
}

@MainActor
@Suite struct AgentsFlowModelTests {
    @Test func scanToResults() async {
        let m = await AgentsSetup().scanned()
        #expect(m.phase == .results)
        #expect(m.selection.isEmpty && m.report?.total == 5)
    }

    @Test func emptyIsNothingFound() async {
        let empty = AgentsReport(home: AgentsSetup.home, worktrees: [], sessions: [], buildFoldersSkipped: false)
        let m = await AgentsSetup(report: empty).scanned()
        #expect(m.phase == .nothingFound)
    }

    @Test func tileCleanSelectsOnlySafeAndConfirms() async throws {
        let m = await AgentsSetup().scanned()
        let tile = try #require(m.report?.tiles.first { $0.kind == .worktrees })
        m.cleanTile(tile)
        #expect(m.selection == tile.ids && !m.selection.contains(AgentsSetup.busy))
        #expect(m.selectedCount == 2 && m.selectedSize == 300)
        #expect(m.confirmingRemoval && m.phase == .results)
    }

    @Test func recentWorktreeSelectableByHand() async {
        let m = await AgentsSetup().scanned()
        m.toggle(AgentsSetup.busy)
        #expect(m.selection == [AgentsSetup.busy] && m.selectedSize == 50)
        m.toggle(AgentsSetup.busy)
        #expect(m.selection.isEmpty)
        m.setAll(["s1", "s2"], selected: true)
        #expect(m.selectedCount == 2 && m.selectedSize == 30)
        m.setAll(["s1"], selected: false)
        #expect(m.selection == ["s2"])
    }

    @Test func openManagerAutoselectsTheTileOfTheSection() async {
        let m = await AgentsSetup().scanned()
        m.openManager(.worktrees)
        #expect(m.managerOpen && m.selection.isEmpty)
        m.openManager(.sessions, autoselect: true)
        #expect(m.selection == ["s1", "s2"] && m.section == .sessions)
    }

    @Test func stopIgnoresQueuedResult() async {
        let s = AgentsSetup()
        s.model.start()
        s.model.stop()
        for _ in 0..<20 { await Task.yield() }
        #expect(s.model.phase == .intro && s.model.report == nil)
    }

    @Test func removalUpdatesReportAndOutcome() async {
        let s = AgentsSetup()
        s.remover.failing = ["s2"]
        let m = await s.scanned()
        m.setAll([AgentsSetup.idle, "s1", "s2"], selected: true)
        m.requestRemoval()
        #expect(m.confirmingRemoval)
        m.confirmRemoval()
        while m.phase == .removing { await Task.yield() }
        #expect(s.remover.removed == [[AgentsSetup.idle, "s1", "s2"]])
        guard case .done(let o) = m.phase else { Issue.record("deveria concluir"); return }
        #expect(o.removed == 2 && o.freed == 110 && o.failed == ["s2": "denied"])
        #expect(m.report?.sessions.map(\.id) == ["s2"])
        #expect(m.report?.worktrees.first?.items.count == 1)
        #expect(m.selection == ["s2"])
        m.reviewMore()
        #expect(m.managerOpen && m.phase == .results)
    }

    @Test func backClearsSelection() async {
        let m = await AgentsSetup().scanned()
        m.toggle("s1")
        m.back()
        #expect(m.phase == .intro && m.selection.isEmpty)
    }
    // MARK: - I2

    /// "Limpar" do cartão respeita o que o usuário desmarcou à mão; marcar de novo devolve o item ao cartão.
    @Test func tileCleanKeepsManualDeselections() async throws {
        let m = await AgentsSetup().scanned()
        let tile = try #require(m.report?.tiles.first { $0.kind == .worktrees })
        let p1 = "/u/.codex/worktrees/idle/p1/node_modules"
        m.openManager(.worktrees, autoselect: true)
        #expect(m.selection == [AgentsSetup.idle, p1])
        m.toggle(AgentsSetup.idle)
        m.closeManager()
        m.cleanTile(tile)
        #expect(m.selection == [p1] && m.confirmingRemoval)
        m.confirmingRemoval = false

        m.toggle(AgentsSetup.idle)
        m.cleanTile(tile)
        #expect(m.selection == [AgentsSetup.idle, p1])
        m.confirmingRemoval = false

        // Desmarcar em grupo também conta; com tudo desmarcado, o cartão não pede confirmação.
        m.setAll([AgentsSetup.idle, p1], selected: false)
        m.cleanTile(tile)
        #expect(m.selection.isEmpty && !m.confirmingRemoval)

        // Uma análise nova esquece as desmarcações.
        m.restart()
        while m.phase == .scanning { await Task.yield() }
        let fresh = try #require(m.report?.tiles.first { $0.kind == .worktrees })
        m.cleanTile(fresh)
        #expect(m.selection == [AgentsSetup.idle, p1])
    }

    /// A confirmação nomeia as pastas que não são `node_modules` (até 8, depois "e mais N").
    @Test func confirmationListsBuildFolders() async {
        let wt = AgentsSetup.home.appendingPathComponent(".codex/worktrees/mvp")
        var items = [RebuildableItem(url: wt.appendingPathComponent("node_modules"), worktree: wt, name: "node_modules", size: 5,
                                     modified: AgentsSetup.now)]
        for i in 0..<10 {
            items.append(RebuildableItem(url: wt.appendingPathComponent("apps/a\(i)/dist"), worktree: wt, name: "dist", size: 1,
                                         modified: AgentsSetup.now))
        }
        let entry = WorktreeEntry(worktree: Worktree(url: wt, repo: nil, branch: nil, isOrphan: false), items: items,
                                  lastActivity: AgentsSetup.now, isRecent: false)
        let report = AgentsReport(home: AgentsSetup.home, worktrees: [entry], sessions: [], buildFoldersSkipped: false)
        let m = await AgentsSetup(report: report).scanned()
        #expect(m.selectedBuildFolders.names.isEmpty && m.selectedBuildFolders.more == 0)
        m.toggle(items[0].url.path)
        #expect(m.selectedBuildFolders.names.isEmpty)
        m.setAll(items.map(\.url.path), selected: true)
        let list = m.selectedBuildFolders
        #expect(list.names == (0..<8).map { "mvp/apps/a\($0)/dist" })
        #expect(list.more == 2)
        m.toggle(items[1].url.path)
        #expect(m.selectedBuildFolders.names.count == 8 && m.selectedBuildFolders.more == 1)
    }

    // MARK: - Encerradas

    static func finished(_ name: String, only: [String] = []) -> WorktreeEntry {
        let wt = AgentsSetup.home.appendingPathComponent("wt/\(name)")
        let item = RebuildableItem(url: wt.appendingPathComponent("node_modules"), worktree: wt, name: "node_modules", size: 100, modified: AgentsSetup.now)
        let inspection = WorktreeInspection(status: .finished, reasons: [.merged(base: "origin/main")], head: "abc",
                                            uniqueFiles: only.map { UniqueFile(path: $0, size: 1, modified: nil, hasCopyInMain: false) },
                                            lastActivity: AgentsSetup.now, lastFetch: nil)
        return WorktreeEntry(worktree: Worktree(url: wt, repo: URL(fileURLWithPath: "/u/repo"), branch: name, isOrphan: false), items: [item],
                             lastActivity: nil, isRecent: false, inspection: inspection, totalSize: 250)
    }

    private var finishedReport: AgentsReport {
        AgentsReport(home: AgentsSetup.home, worktrees: [Self.finished("a"), Self.finished("b", only: [".env"])],
                     sessions: [AgentsSetup.session("s1", 10)], buildFoldersSkipped: false)
    }

    @Test func finishedTileOpensFilteredWithoutSelecting() async {
        let m = await AgentsSetup(report: finishedReport).scanned()
        m.openFinished()
        #expect(m.managerOpen && m.section == .worktrees && m.statusFilter == .finished && m.selection.isEmpty)
        // Marcado antes (Limpar e Cancelar noutro cartão) não fica escondido pelo filtro.
        m.setAll(["s1", "/u/wt/b/node_modules"], selected: true)
        #expect(m.selectedNodeModules.folders == 1)
        m.openFinished()
        #expect(m.selection.isEmpty)
        // "Marcar Encerradas" pula a que tem arquivo que só existe nela.
        m.selectFinished()
        #expect(m.selection == ["worktree:/u/wt/a"] && m.selectedSize == 250)
        // Revisar o cartão de node_modules não filtra nem marca pasta inteira.
        m.clearSelection()
        m.openManager(.worktrees, autoselect: true)
        #expect(m.statusFilter == nil && m.selection == ["/u/wt/a/node_modules", "/u/wt/b/node_modules"])
    }

    @Test func wholeWorktreeCountsOnce() async {
        let m = await AgentsSetup(report: finishedReport).scanned()
        m.setAll(["worktree:/u/wt/a", "/u/wt/a/node_modules", "s1"], selected: true)
        #expect(m.selectedCount == 2 && m.selectedSize == 260 && m.selectedWorktrees.count == 1)
    }

    @Test func modeGoesBackToTrashAndReachesTheRemover() async {
        let s = AgentsSetup(report: finishedReport)
        let m = await s.scanned()
        m.setAll(["worktree:/u/wt/a", "/u/wt/a/node_modules"], selected: true)
        m.requestRemoval()
        #expect(m.removalMode == .trash)
        m.removalMode = .permanent
        m.confirmingRemoval = false
        m.requestRemoval()
        #expect(m.removalMode == .trash)
        m.removalMode = .permanent
        m.confirmRemoval()
        while m.phase == .removing { await Task.yield() }
        #expect(s.remover.modes == [.permanent] && s.remover.removed == [["worktree:/u/wt/a"]])
        guard case .done(let o) = m.phase else { Issue.record("deveria concluir"); return }
        #expect(o.mode == .permanent && o.repositories == ["/u/repo"] && o.freed == 250)
        #expect(m.selection.isEmpty && m.report?.worktrees.map(\.worktree.branch) == ["b"])
        #expect(AgentsPruneHint.command(["/u/repo a"]) == "git -C '/u/repo a' worktree prune")
        #expect(AgentsPruneHint.command(["/u/o'b"]).contains("'/u/o'\\''b'"))
    }

    /// Todo estado e motivo tem texto nas duas línguas.
    @Test func everyStatusAndReasonHasText() throws {
        let tsv = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("App/Resources/Strings.tsv"), encoding: .utf8)
        let keys = Set(tsv.split(separator: "\n").compactMap { $0.split(separator: "\t").first.map(String.init) })
        for s in WorktreeStatus.allCases { #expect(keys.contains("agents.status.\(s.rawValue)") && keys.contains("agents.status.\(s.rawValue).help")) }
        let plain: [WorktreeReason] = [.recentActivity, .openProcess, .operationInProgress, .merged(base: ""), .sameContent(base: ""), .notMerged, .noBase,
                                       .isBase(""), .locked, .submodules, .nestedRepository, .hiddenChanges, .detachedOnly, .tooRecent, .unverified]
        for r in plain { #expect(keys.contains("agents.reason.\(r.code)"), "\(r.code)") }
        for r in [WorktreeReason.changes(1), .localCommits(1)] {
            #expect(keys.contains("agents.reason.\(r.code).one") && keys.contains("agents.reason.\(r.code).other"))
        }
    }
}
