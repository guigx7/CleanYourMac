import Foundation
import Testing
@testable import CleanYourMacCore

@Suite struct WorktreeClassifierTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func facts(_ change: (inout WorktreeFacts) -> Void = { _ in }) -> WorktreeFacts {
        var f = WorktreeFacts()
        f.changes = 0
        f.localCommits = 0
        f.bases = ["origin/develop", "origin/main"]
        f.mergedInto = ("origin/develop", .ancestor)
        f.branch = "feat/x"
        f.headReachable = true
        f.hiddenChanges = false
        f.lastActivity = now.addingTimeInterval(-7 * 86_400)
        change(&f)
        return f
    }

    private func check(_ status: WorktreeStatus, _ reasons: [WorktreeReason], line: Int = #line, _ change: (inout WorktreeFacts) -> Void) {
        let r = WorktreeClassifier.classify(facts(change), now: now)
        #expect(r.status == status && r.reasons == reasons, "linha \(line): \(r)")
    }

    @Test func finished() {
        check(.finished, [.merged(base: "origin/develop")]) { _ in }
        check(.finished, [.sameContent(base: "origin/main")]) { $0.mergedInto = ("origin/main", .sameContent) }
        // Squash com a branch remota apagada: os commits são só locais, mas o conteúdo está na base.
        check(.finished, [.sameContent(base: "origin/main")]) { $0.mergedInto = ("origin/main", .sameContent); $0.localCommits = 3 }
        check(.finished, [.merged(base: "origin/develop")]) { $0.branch = nil }
    }

    @Test func order() {
        check(.inUse, [.openProcess, .recentActivity]) { $0.isRecent = true; $0.hasOpenProcess = true; $0.changes = 2 }
        check(.pending, [.changes(2), .operationInProgress]) { $0.changes = 2; $0.operationInProgress = true; $0.isLocked = true }
        check(.pending, [.localCommits(1)]) { $0.localCommits = 1; $0.mergedInto = nil }
        check(.pending, [.localCommits(1)]) { $0.localCommits = 1; $0.mergedInto = nil; $0.containmentUnknown = true }
    }

    @Test func idleReasons() {
        check(.idle, [.notMerged]) { $0.mergedInto = nil }
        check(.idle, [.unverified]) { $0.mergedInto = nil; $0.containmentUnknown = true }
        check(.idle, [.noBase]) { $0.bases = []; $0.mergedInto = nil }
        check(.idle, [.isBase("origin/develop")]) { $0.branch = "develop" }
        check(.idle, [.locked]) { $0.isLocked = true }
        check(.idle, [.submodules]) { $0.hasSubmodules = true }
        check(.idle, [.nestedRepository]) { $0.hasNestedRepository = true }
        check(.idle, [.hiddenChanges]) { $0.hiddenChanges = true }
        check(.idle, [.detachedOnly]) { $0.branch = nil; $0.headReachable = false }
        check(.idle, [.tooRecent]) { $0.lastActivity = now.addingTimeInterval(-7 * 86_400 + 1) }
        // "feat/develop" não é a base "develop".
        check(.finished, [.merged(base: "origin/develop")]) { $0.branch = "feat/develop" }
    }

    @Test func unknownNeverFinishes() {
        check(.idle, [.unverified]) { $0.changes = nil }
        check(.idle, [.unverified]) { $0.localCommits = nil }
        check(.idle, [.unverified]) { $0.bases = nil }
        check(.idle, [.unverified]) { $0.headReachable = nil }
        check(.idle, [.unverified]) { $0.hiddenChanges = nil }
        check(.idle, [.unverified]) { $0.lastActivity = nil }
    }
}
