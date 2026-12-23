import Foundation
import Testing
@testable import CleanYourMacCore

/// Repositório de verdade em `FixtureTree`: `home/repo` (branch `main`), o remoto `origin.git` e worktrees em `home/<nome>`.
final class RealRepo {
    let fx = FixtureTree()
    let git: GitTool
    let past: Date
    var home: URL { fx.url("home") }
    var repo: URL { fx.url("home/repo") }

    /// `daysAgo`: data dos commits.
    init?(daysAgo: Double = 30, remote: Bool = true) {
        guard let git = GitTool.locate(runner: SystemCommandRunner(), fileExists: { FileManager.default.fileExists(atPath: $0) })
        else { return nil }
        self.git = git
        past = Date().addingTimeInterval(-daysAgo * 86_400)
        fx.dir("home/repo")
        run(["init", "-q", "-b", "main"])
        write("repo/a.txt", "a\nb\nc\n")
        write("repo/.gitignore", ".env*\nnode_modules/\ntmp/\n.DS_Store\n")
        commit("inicial")
        if remote {
            run(["init", "-q", "--bare", "-b", "main", fx.url("origin.git").path])
            run(["remote", "add", "origin", fx.url("origin.git").path])
            run(["push", "-q", "-u", "origin", "main"])
            run(["remote", "set-head", "origin", "main"])
        }
    }

    @discardableResult
    func run(_ args: [String], in dir: String = "repo", date: Date? = nil) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: git.executable)
        p.arguments = ["-C", fx.url("home/" + dir).path] + args
        let stamp = "\(Int((date ?? past).timeIntervalSince1970)) +0000"
        p.environment = ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1", "HOME": home.path, "PATH": "/usr/bin:/bin",
                         "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@t", "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@t",
                         "GIT_AUTHOR_DATE": stamp, "GIT_COMMITTER_DATE": stamp, "GIT_EDITOR": "true",
                         "GIT_ALLOW_PROTOCOL": "file"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        try! p.run()
        let d = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func write(_ rel: String, _ text: String) {
        fx.dir(("home/" + rel as NSString).deletingLastPathComponent)
        try! Data(text.utf8).write(to: fx.url("home/" + rel))
    }

    func commit(_ message: String, in dir: String = "repo") {
        run(["add", "-A"], in: dir)
        run(["commit", "-q", "-m", message], in: dir)
    }

    /// Worktree `home/<name>` na branch nova `name`, com um commit próprio quando há `file`.
    @discardableResult
    func worktree(_ name: String, file: String? = "novo.txt", push: Bool = true) -> URL {
        run(["worktree", "add", "-q", "-b", name, "../" + name])
        if let file {
            write(name + "/" + file, "trabalho\n")
            commit("trabalho em " + name, in: name)
        }
        if push { run(["push", "-q", "-u", "origin", name], in: name) }
        return fx.url("home/" + name)
    }

    func merge(_ name: String, squash: Bool = false) {
        run(squash ? ["merge", "-q", "--squash", name] : ["merge", "-q", "--no-ff", "-m", "merge", name])
        if squash { run(["commit", "-q", "-m", "squash"]) }
        run(["push", "-q", "origin", "main"])
    }

    /// Base que segue andando depois do merge.
    func advanceBase(_ file: String = "outro.txt") {
        write("repo/" + file, "mais\n")
        commit("avanço")
        run(["push", "-q", "origin", "main"])
    }

    /// Tudo o que existe em `.git`: caminho, tamanho e data (menos a dos objetos).
    func gitSnapshot() -> [String: String] {
        var out: [String: String] = [:]
        let root = repo.path + "/.git"
        for case let rel as String in FileManager.default.enumerator(atPath: root)! {
            var st = stat()
            lstat(root + "/" + rel, &st)
            // O git renova a data de um objeto que ele ia gravar e já existe (inofensivo): nos objetos vale só o tamanho.
            let isObject = rel.hasPrefix("objects/") && st.st_mode & S_IFMT == S_IFREG
            out[rel] = "\(st.st_size)" + (isObject ? "" : " \(st.st_mtimespec.tv_sec).\(st.st_mtimespec.tv_nsec)")
        }
        return out
    }
}

@Suite struct GitFactsTests {
    @Test func basesAreTheKnownRemoteBranches() throws {
        let r = try #require(RealRepo())
        let wt = r.worktree("feat")
        r.run(["push", "-q", "origin", "main:develop", "main:qualquer"])
        #expect(r.git.bases(in: wt) == ["origin/develop", "origin/main"])
        let local = try #require(RealRepo(remote: false))
        #expect(local.git.bases(in: local.worktree("feat", push: false)) == [])
        #expect(r.git.bases(in: r.fx.url("nao-existe")) == nil)
    }

    @Test func containment() throws {
        let r = try #require(RealRepo())
        let merged = r.worktree("merged", file: "m.txt")
        let squashed = r.worktree("squashed", file: "s.txt")
        let open = r.worktree("open", file: "o.txt")
        let conflict = r.worktree("conflict", file: "c.txt")
        r.merge("merged")
        r.merge("squashed", squash: true)
        r.advanceBase()
        r.write("repo/c.txt", "outra coisa\n")
        r.commit("conflito")
        r.run(["push", "-q", "origin", "main"])
        #expect(r.git.containment(in: "origin/main", worktree: merged) == .ancestor)
        #expect(r.git.containment(in: "origin/main", worktree: squashed) == .sameContent)
        #expect(r.git.containment(in: "origin/main", worktree: open) == .no)
        #expect(r.git.containment(in: "origin/main", worktree: conflict) == .unknown)
        #expect(r.git.containment(in: "origin/nao-existe", worktree: open) == .unknown)
    }

    @Test func localOnlyCommitsAndReachability() throws {
        let r = try #require(RealRepo())
        let wt = r.worktree("feat")
        #expect(r.git.localOnlyCommits(in: wt) == 0)
        r.write("feat/x.txt", "x")
        r.commit("local", in: "feat")
        #expect(r.git.localOnlyCommits(in: wt) == 1)
        #expect(r.git.headReachable(in: wt) == true)
        r.run(["checkout", "-q", "--detach"], in: "feat")
        #expect(r.git.headReachable(in: wt) == true)
        r.write("feat/y.txt", "y")
        r.commit("solto", in: "feat")
        #expect(r.git.headReachable(in: wt) == false)
    }

    @Test func hiddenChangesIgnoredFilesAndHead() throws {
        let r = try #require(RealRepo())
        let wt = r.worktree("feat")
        #expect(r.git.hasHiddenChanges(in: wt) == false)
        for flag in ["assume-unchanged", "skip-worktree"] {
            r.run(["update-index", "--" + flag, "a.txt"], in: "feat")
            #expect(r.git.hasHiddenChanges(in: wt) == true, "\(flag)")
            r.run(["update-index", "--no-" + flag, "a.txt"], in: "feat")
        }
        r.write("feat/.env", "S=1")
        r.write("feat/tmp/São Paulo.txt", "x")
        r.write("feat/pasta/.env.São Paulo", "x")
        #expect(r.git.ignoredEntries(in: wt).map(Set.init) == [".env", "tmp/", "pasta/.env.São Paulo"])
        let head = try #require(r.git.head(in: wt))
        #expect(head.sha == r.run(["rev-parse", "HEAD"], in: "feat"))
        #expect(abs(head.date.timeIntervalSince(r.past)) < 2)
        #expect(r.git.head(in: r.fx.url("nao-existe")) == nil)
    }

    /// Anti-objetivo da spec: a análise não escreve no repositório.
    @Test func factsWriteNothing() throws {
        let r = try #require(RealRepo())
        let wt = r.worktree("feat")
        r.merge("feat", squash: true)
        r.advanceBase()
        // Data nova sem mudar o conteúdo: um `git status` comum regravaria o índice.
        r.write("feat/a.txt", "a\nb\nc\n")
        let before = r.gitSnapshot()
        _ = r.git.bases(in: wt)
        #expect(r.git.containment(in: "origin/main", worktree: wt) == .sameContent)
        _ = (r.git.localOnlyCommits(in: wt), r.git.headReachable(in: wt), r.git.hasHiddenChanges(in: wt))
        _ = (r.git.ignoredEntries(in: wt), r.git.head(in: wt), r.git.changedPaths(in: wt))
        let after = r.gitSnapshot()
        #expect(Set(after.keys) == Set(before.keys))
        for (k, v) in before where after[k] != v { Issue.record("mudou: \(k)") }
    }
}

@Suite struct EnvironmentRunnerTests {
    let runner = SystemCommandRunner()

    @Test func environmentStderrAndTimeout() {
        let r = runner.run("/bin/sh", ["-c", "echo $CYM_X; echo erro >&2; exit 3"], environment: ["CYM_X": "olá"], timeout: .seconds(5))
        #expect(r?.status == 3 && r?.output == "olá\n")
        let started = Date()
        #expect(runner.run("/bin/sleep", ["10"], environment: [:], timeout: .milliseconds(300)) == nil)
        #expect(Date().timeIntervalSince(started) < 5)
    }
}
