import Foundation
import Testing
@testable import CleanYourMacCore

/// Remoção de worktrees inteiras, nos dois modos, em repositórios temporários.
@Suite struct WorktreeRemovalTests {
    private struct Boom: Error {}

    private func remover(_ r: RealRepo, dryRun: Bool = false, processes: Set<String> = [],
                         delete: @escaping @Sendable (URL) throws -> Void = { try PermanentDeleter.delete($0) }) -> AgentsRemover {
        AgentsRemover(trasher: FixtureTrasher(r.fx.dir("lixo")), home: r.home, dryRun: dryRun, log: CleanupLog(directory: r.fx.url("log")),
                      git: r.git, processFolders: { processes }, delete: delete)
    }

    private func targets(_ r: RealRepo, _ name: String) throws -> [AgentsTarget] {
        let e = try #require(try r.entry(name))
        let id = try #require(e.wholeID)
        return AgentsReport(home: r.home, worktrees: [e], sessions: [], buildFoldersSkipped: false).targets(for: [id])
    }

    private func reason(_ result: [String: Result<Void, CleanFailure>]) -> String? {
        if case .failure(let f) = result.values.first { return f.reason }
        return nil
    }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    @Test(arguments: RemovalMode.allCases) func removesFinishedAndKeepsBranch(_ mode: RemovalMode) async throws {
        let r = try #require(RealRepo())
        r.finished("feat")
        // Link para fora da worktree: o destino fica.
        let outside = r.fx.file("home/fora/importante.txt", bytes: 10)
        r.fx.symlink("home/feat/tmp/link", to: r.fx.url("home/fora"))
        r.age("feat")
        for p in ["home/feat/tmp", "home/feat/tmp/link"] {
            var times = [timeval(tv_sec: Int(r.past.timeIntervalSince1970), tv_usec: 0), timeval(tv_sec: Int(r.past.timeIntervalSince1970), tv_usec: 0)]
            lutimes(r.fx.url(p).path, &times)
        }
        let result = await remover(r).remove(try targets(r, "feat"), mode: mode)
        #expect(reason(result) == nil && result.count == 1)
        #expect(!exists(r.fx.url("home/feat")) && exists(outside))
        #expect(r.run(["branch", "--list", "feat"]).contains("feat"))
        #expect(exists(r.fx.url("home/repo/.git/worktrees/feat")))
        let inTrash = try FileManager.default.contentsOfDirectory(atPath: r.fx.url("lixo").path)
        #expect(inTrash.count == (mode == .trash ? 1 : 0))
        // Log com o modo e o que é preciso para recriar.
        let logs = try FileManager.default.contentsOfDirectory(at: r.fx.url("log"), includingPropertiesForKeys: nil)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let log = try decoder.decode(AgentsRemovalReport.self, from: Data(contentsOf: try #require(logs.first)))
        #expect(log.mode == mode && log.worktrees.first?.branch == "feat" && log.worktrees.first?.head == r.run(["rev-parse", "feat"]))
    }

    @Test func comesBackFromTheTrash() async throws {
        let r = try #require(RealRepo())
        r.finished("feat")
        _ = await remover(r).remove(try targets(r, "feat"), mode: .trash)
        let trashed = try #require(try FileManager.default.contentsOfDirectory(at: r.fx.url("lixo"), includingPropertiesForKeys: nil).first)
        try FileManager.default.moveItem(at: trashed, to: r.fx.url("home/feat"))
        #expect(r.run(["status", "--porcelain"], in: "feat").isEmpty)
        #expect(r.run(["rev-parse", "--abbrev-ref", "HEAD"], in: "feat") == "feat")
    }

    @Test(arguments: RemovalMode.allCases) func refusesWhatChangedAfterTheScan(_ mode: RemovalMode) async throws {
        let cases: [(String, String, (RealRepo) -> Void)] = [
            // Arquivo novo de agora: a atividade recente vem antes do trabalho pendente.
            ("arquivo novo", "worktree in use", { $0.write("feat/novo.ts", "x") }),
            ("commit", "worktree in use", { $0.run(["commit", "-q", "--allow-empty", "-m", "x"], in: "feat", date: Date()) }),
            ("outra branch", "item changed", { $0.run(["checkout", "-q", "-b", "outra"], in: "feat") }),
            (".env novo", "worktree not finished", { $0.write("feat/.env", "S=1") }),
            ("travada", "worktree not finished", { $0.run(["worktree", "lock", "../feat"]) }),
        ]
        for (name, expected, change) in cases {
            let r = try #require(RealRepo())
            r.finished("feat")
            let t = try targets(r, "feat")
            change(r)
            #expect(reason(await remover(r).remove(t, mode: mode)) == expected, "\(name)")
            #expect(exists(r.fx.url("home/feat")), "\(name)")
        }
    }

    /// `.env` com data antiga (copiado com `cp -p`): só a lista vista na confirmação pega.
    @Test func refusesOldDatedUniqueFileAndEdits() async throws {
        let r = try #require(RealRepo())
        r.finished("feat")
        r.write("feat/.env.a", "S=1")
        r.age("feat")
        let t = try targets(r, "feat")
        r.write("feat/.env.b", "S=2")
        r.age("feat")
        #expect(reason(await remover(r).remove(t, mode: .permanent)) == "item changed")
        try FileManager.default.removeItem(at: r.fx.url("home/feat/.env.b"))
        r.write("feat/.env.a", "S=123")
        r.age("feat")
        #expect(reason(await remover(r).remove(t, mode: .permanent)) == "item changed")
        #expect(exists(r.fx.url("home/feat/.env.a")))
    }

    @Test func refusesOpenProcessAndSymlinkedPath() async throws {
        let r = try #require(RealRepo())
        r.finished("feat")
        let t = try targets(r, "feat")
        #expect(reason(await remover(r, processes: [r.fx.url("home/feat").path]).remove(t, mode: .permanent)) == "worktree in use")
        try FileManager.default.moveItem(at: r.fx.url("home/feat"), to: r.fx.url("home/movida"))
        r.fx.symlink("home/feat", to: r.fx.url("home/movida"))
        #expect(reason(await remover(r).remove(t, mode: .permanent)) == "item changed")
        #expect(exists(r.fx.url("home/movida/a.txt")))
    }

    @Test func dryRunAndPartialFailure() async throws {
        let r = try #require(RealRepo())
        r.finished("feat")
        let t = try targets(r, "feat")
        #expect(reason(await remover(r, dryRun: true).remove(t, mode: .permanent)) == nil)
        #expect(exists(r.fx.url("home/feat")))
        let failed = reason(await remover(r, delete: { _ in throw Boom() }).remove(t, mode: .permanent))
        // Nada saiu: não é "parou no meio".
        #expect(failed != nil && failed?.hasPrefix("partial") == false)
        let half = reason(await remover(r, delete: { throw PermanentDeleter.Failure(path: $0.path, code: EPERM, removedAny: true) }).remove(t, mode: .permanent))
        #expect(half?.hasPrefix("partial: left " + r.fx.url("home/feat").path) == true)
        let logs = try FileManager.default.contentsOfDirectory(at: r.fx.url("log"), includingPropertiesForKeys: nil).map { try String(contentsOf: $0, encoding: .utf8) }
        #expect(logs.contains { $0.contains("partial") && $0.contains("\"branch\" : \"feat\"") })
        // Alvo adulterado: outra pasta no lugar da worktree.
        let bad = AgentsTarget(id: t[0].id, urls: [r.repo], modified: nil, root: t[0].root, size: 0, kind: t[0].kind)
        #expect(reason(await remover(r).remove([bad], mode: .permanent)) == "kept: protected")
        #expect(exists(r.repo))
    }
}

@Suite struct PermanentDeleterTests {
    @Test func deletesReadOnlyFoldersWithoutFollowingLinks() throws {
        let fx = FixtureTree()
        let kept = fx.file("fora/importante.txt", bytes: 5)
        fx.file("wt/cache/mod/a.go", bytes: 5)
        fx.symlink("wt/cache/mod/link", to: fx.url("fora"))
        fx.symlink("wt/arquivo", to: kept)
        fx.chmod("wt/cache/mod", 0o555)
        fx.chmod("wt/cache", 0o555)
        fx.chmod("fora", 0o555)
        try PermanentDeleter.delete(fx.url("wt"))
        #expect(!FileManager.default.fileExists(atPath: fx.url("wt").path) && FileManager.default.fileExists(atPath: kept.path))
        var st = stat()
        #expect(lstat(fx.url("fora").path, &st) == 0 && st.st_mode & 0o777 == 0o555)
        #expect(throws: PermanentDeleter.Failure.self) { try PermanentDeleter.delete(fx.url("nao-existe")) }
        // Link no lugar da pasta: sai o link, o destino fica.
        fx.symlink("atalho", to: fx.url("fora"))
        try PermanentDeleter.delete(fx.url("atalho"))
        #expect(FileManager.default.fileExists(atPath: kept.path))
    }
}
