import Foundation
import Testing
@testable import CleanYourMacCore

extension RealRepo {
    func found(_ name: String) throws -> Worktree {
        try #require(try WorktreeFinder(home: home).worktrees(isCancelled: { false }).first { $0.url.lastPathComponent == name })
    }

    /// Envelhece o registro e os ignorados da worktree: os testes criam tudo agora.
    func age(_ name: String) {
        let paths = [repo.path + "/.git/worktrees/\(name)/HEAD"] + (git.ignoredEntries(in: fx.url("home/" + name)) ?? []).flatMap { rel -> [String] in
            let p = fx.url("home/\(name)/" + rel).path
            return [p] + ((try? FileManager.default.subpathsOfDirectory(atPath: p)) ?? []).map { p + "/" + $0 }
        }
        for p in paths { try? FileManager.default.setAttributes([.modificationDate: past], ofItemAtPath: p) }
    }

    /// Análise da worktree como o app faz.
    func entry(_ name: String, processes: Set<String> = []) throws -> WorktreeEntry? {
        let inspector = WorktreeInspector(git: git, home: home, processFolders: processes)
        return RebuildableFinder(git: git, now: Date(), home: home).entry(for: try found(name), inspector: inspector)
    }

    /// Sem o filtro das que não têm recriáveis.
    func inspect(_ name: String, processes: Set<String> = []) throws -> WorktreeInspection {
        let e = WorktreeEntry(worktree: try found(name), items: [], lastActivity: nil, isRecent: false)
        return try #require(WorktreeInspector(git: git, home: home, processFolders: processes).inspect(e.worktree, entry: e))
    }

    /// Worktree com merge feito e sem uso há 30 dias.
    func finished(_ name: String, squash: Bool = false) {
        worktree(name, file: name + ".txt")
        merge(name, squash: squash)
        age(name)
    }
}

@Suite struct WorktreeInspectorTests {
    @Test func finishedByMergeAndSquash() throws {
        let r = try #require(RealRepo())
        r.finished("merged")
        r.finished("squashed", squash: true)
        r.advanceBase()
        let merged = try r.inspect("merged"), squashed = try r.inspect("squashed")
        #expect(merged.status == .finished && merged.reasons == [.merged(base: "origin/main")])
        #expect(squashed.status == .finished && squashed.reasons == [.sameContent(base: "origin/main")])
        // Branch remota apagada depois do squash.
        r.run(["push", "-q", "origin", "--delete", "squashed"])
        r.run(["fetch", "-q", "--prune"])
        #expect(r.git.localOnlyCommits(in: r.fx.url("home/squashed")) == 1)
        let pruned = try r.inspect("squashed")
        #expect(pruned.status == .finished && pruned.lastFetch != nil)
        // Reflog vazio (o `git gc` expira): a data do commit continua valendo.
        r.write("repo/.git/worktrees/merged/logs/HEAD", "")
        let noLog = try r.inspect("merged")
        #expect(noLog.status == .finished && noLog.lastActivity != nil)
    }

    @Test func pendingWork() throws {
        let r = try #require(RealRepo())
        r.finished("dirty")
        r.write("dirty/São Paulo.txt", "novo")
        #expect(try r.inspect("dirty").reasons == [.changes(1)])
        r.worktree("local", push: false)
        #expect(try r.inspect("local").reasons == [.localCommits(1)])
        // Rebase parado num conflito.
        r.worktree("rebase", file: "a.txt")
        r.write("repo/a.txt", "outra\n")
        r.commit("conflito")
        r.run(["rebase", "main"], in: "rebase")
        let rebase = try r.inspect("rebase")
        #expect(rebase.status == .pending && rebase.reasons.contains(.operationInProgress))
    }

    @Test func idleCases() throws {
        let r = try #require(RealRepo())
        r.finished("locked")
        r.run(["worktree", "lock", "../locked"])
        #expect(try r.inspect("locked").reasons == [.locked])
        r.worktree("open", file: "open.txt")
        r.age("open")
        #expect(try r.inspect("open").reasons == [.notMerged])
        // Recém-criada, sem commit próprio.
        r.worktree("fresh", file: nil)
        #expect(try r.inspect("fresh").reasons == [.tooRecent])
        r.run(["worktree", "add", "-q", "-b", "develop", "../develop"])
        r.run(["push", "-q", "origin", "develop"])
        r.age("develop")
        #expect(try r.inspect("develop").reasons == [.isBase("origin/develop")])
        let local = try #require(RealRepo(remote: false))
        local.worktree("feat", file: nil, push: false)
        local.age("feat")
        let status = try local.inspect("feat").status
        #expect(status == .idle || status == .pending)
    }

    @Test func nestedRepositoryAndSubmodule() throws {
        let r = try #require(RealRepo())
        r.finished("nested")
        r.fx.dir("home/nested/tmp/outro")
        r.run(["init", "-q"], in: "nested/tmp/outro")
        r.age("nested")
        #expect(try r.inspect("nested").reasons == [.nestedRepository])

        let s = try #require(RealRepo())
        s.worktree("sub", file: nil)
        s.run(["-c", "protocol.file.allow=always", "submodule", "add", "-q", s.fx.url("origin.git").path, "lib"], in: "sub")
        s.commit("submódulo", in: "sub")
        s.run(["push", "-q", "origin", "sub"], in: "sub")
        s.merge("sub")
        s.age("sub")
        #expect(try s.inspect("sub").reasons == [.submodules])
    }

    @Test func openProcess() throws {
        let r = try #require(RealRepo())
        r.finished("feat")
        r.finished("feat2")
        let folder = r.fx.dir("home/feat/src").path
        #expect(try r.inspect("feat", processes: [folder]).reasons == [.openProcess])
        // Prefixo parecido não é a mesma pasta.
        #expect(try r.inspect("feat", processes: [r.fx.url("home/feat2").path]).status == .finished)
        // Processo de verdade.
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sleep")
        p.arguments = ["20"]
        p.currentDirectoryURL = URL(fileURLWithPath: folder)
        try p.run()
        defer { p.terminate() }
        #expect(ProcessFolders.current().contains(folder))
    }

    @Test func uniqueFiles() throws {
        let r = try #require(RealRepo())
        r.finished("feat")
        r.write("repo/.env", "IGUAL=1")
        r.write("feat/.env", "IGUAL=1")
        r.write("repo/.env.local", "A=1")
        r.write("feat/.env.local", "A=2")
        r.write("feat/.env.só-aqui", "B=1")
        r.write("feat/tmp/notas.md", "x")
        r.write("feat/.DS_Store", "x")
        r.write("feat/node_modules/x/index.js", "x")
        r.fx.symlink("home/feat/.env.link", to: r.fx.url("home/repo/.env"))
        r.age("feat")
        let i = try r.inspect("feat")
        #expect(i.status == .finished)
        #expect(i.uniqueFiles.filter(\.hasCopyInMain).map(\.path) == [".env"])
        #expect(Set(i.onlyHere.map(\.path)) == [".env.local", ".env.só-aqui", "tmp/"])
        // Ignorado mexido ontem conta como atividade.
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-86_400)], ofItemAtPath: r.fx.url("home/feat/.env").path)
        #expect(try r.inspect("feat").reasons == [.tooRecent])
    }

    @Test func entryKeepsFinishedWithoutRebuildables() throws {
        let r = try #require(RealRepo())
        r.finished("vazia")
        r.worktree("open", file: "open.txt")
        r.finished("cheia")
        r.fx.file("home/cheia/node_modules/x/index.js", bytes: 60_000)
        let empty = try #require(try r.entry("vazia"))
        #expect(empty.items.isEmpty && empty.wholeID == "worktree:" + r.fx.url("home/vazia").path && empty.totalSize > 0)
        #expect(try r.entry("open") == nil)
        let full = try #require(try r.entry("cheia"))
        #expect(full.totalSize == FileSizer(mode: .allocated).allocatedSize(of: full.worktree.url))
        let report = AgentsReport(home: r.home, worktrees: [empty, full], sessions: [], buildFoldersSkipped: false)
        #expect(report.tiles.map(\.kind) == [.finishedWorktrees, .worktrees] && report.tiles[0].count == 2)
        #expect(report.totalSize == empty.totalSize + full.totalSize && report.total == 3)
        // Pasta inteira e `node_modules` dela marcados: um alvo, tamanho contado uma vez.
        let whole = try #require(full.wholeID), nm = full.items[0].url.path
        #expect(report.targets(for: [whole, nm]).map(\.id) == [whole])
        #expect(report.size(ofSelection: [whole, nm]) == full.totalSize)
        #expect(report.removing([whole]).worktrees == [empty])
        let left = report.removing([nm]).worktrees[1]
        #expect(left.items.isEmpty && left.totalSize == full.totalSize - full.items[0].size)
    }

    // MARK: - Achados da revisão: dados que o `git status` não mostra

    @Test func filesInsideUninitializedSubmoduleBlock() throws {
        let r = try #require(RealRepo())
        r.run(["-c", "protocol.file.allow=always", "submodule", "add", "-q", r.fx.url("origin.git").path, "lib"])
        r.commit("submódulo")
        r.run(["push", "-q", "origin", "main"])
        r.finished("feat")
        // Pasta vazia do submódulo não inicializado: não bloqueia.
        #expect(try r.inspect("feat").status == .finished)
        r.write("feat/lib/trabalho.txt", "só aqui")
        #expect(r.git.changedPaths(in: r.fx.url("home/feat")) == [])
        #expect(try r.inspect("feat").reasons == [.submodules])
    }

    @Test func repositoryInsideTrackedFolderBlocks() throws {
        let r = try #require(RealRepo())
        r.write("repo/pkg/sub/x.txt", "x")
        r.commit("pkg")
        r.run(["push", "-q", "origin", "main"])
        r.finished("feat")
        r.run(["init", "-q"], in: "feat/pkg")
        r.commit("dentro", in: "feat/pkg")
        r.age("feat")
        #expect(try r.inspect("feat").status != .finished)
    }

    @Test func buildFolderThatIsARepositoryBlocks() throws {
        let r = try #require(RealRepo())
        r.write("repo/package.json", "{}")
        r.write("repo/.gitignore", "dist/\nout/\n")
        r.commit("app")
        r.run(["push", "-q", "origin", "main"])
        r.finished("clone")
        r.fx.dir("home/clone/dist")
        r.run(["init", "-q"], in: "clone/dist")
        #expect(try r.inspect("clone").reasons.contains(.nestedRepository))
        // Worktree registrada no meio de uma pasta de build.
        r.finished("feat")
        r.run(["worktree", "add", "-q", "-b", "gh-pages", "../feat/out/site"])
        #expect(try r.inspect("feat").reasons.contains(.nestedRepository))
    }

    @Test func looseDetachedCommitBlocksButAmendDoesNot() throws {
        let r = try #require(RealRepo())
        r.worktree("amend", file: "amend.txt", push: false)
        r.run(["commit", "-q", "--amend", "-m", "outra mensagem"], in: "amend")
        r.run(["push", "-q", "-u", "origin", "amend"], in: "amend")
        r.merge("amend")
        r.age("amend")
        #expect(try r.inspect("amend").status == .finished)
        r.finished("feat")
        r.run(["checkout", "-q", "--detach"], in: "feat")
        r.write("feat/solto.txt", "x")
        r.commit("solto", in: "feat")
        r.run(["checkout", "-q", "feat"], in: "feat")
        r.age("feat")
        #expect(try r.inspect("feat").reasons == [.detachedOnly])
    }

    @Test func ignoredFolderNamedLikeALogIsShown() throws {
        let r = try #require(RealRepo())
        r.write("repo/.gitignore", "*.log\n")
        r.commit("ignora logs")
        r.run(["push", "-q", "origin", "main"])
        r.finished("feat")
        r.write("feat/exp.log/dados.csv", "1")
        r.write("feat/erro.log", "x")
        r.age("feat")
        #expect(try r.inspect("feat").onlyHere.map(\.path) == ["exp.log/"])
    }
}
