import Foundation

/// Se o trabalho do `HEAD` já está numa base.
public enum GitContainment: Hashable, Sendable {
    /// O `HEAD` é ancestral da base.
    case ancestor
    /// Juntar o `HEAD` à base não mudaria nada nela: o conteúdo já entrou (squash, rebase, cherry-pick).
    case sameContent
    case no
    /// Conflito, erro, tempo esgotado ou git antigo: não deu para provar.
    case unknown
}

/// Perguntas da classificação das worktrees. Nenhuma escreve no repositório nem usa a rede; quando o git não responde, a
/// resposta é `nil` (ou `.unknown`), que nunca leva a "encerrada".
extension GitTool {
    static let factTimeout: Duration = .seconds(20)
    /// Branches remotas que valem como base, além do `HEAD` do remoto.
    static let baseNames = ["main", "master", "develop", "dev"]

    private func ask(_ arguments: [String], in worktree: URL, environment: [String: String] = [:]) -> (status: Int32, output: String)? {
        runner.run(executable, ["--no-optional-locks", "-C", worktree.path, "-c", "core.quotePath=false"] + arguments,
                   environment: ["GIT_NO_LAZY_FETCH": "1", "GIT_TERMINAL_PROMPT": "0", "LC_ALL": "C"].merging(environment) { $1 },
                   timeout: Self.factTimeout)
    }

    private func answer(_ arguments: [String], in worktree: URL) -> String? {
        guard let r = ask(arguments, in: worktree), r.status == 0 else { return nil }
        return r.output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Bases como `origin/main`, em ordem alfabética; vazio quando não há remoto ou base conhecida.
    public func bases(in worktree: URL) -> [String]? {
        let patterns = (["HEAD"] + Self.baseNames).map { "refs/remotes/*/" + $0 }
        guard let out = answer(["for-each-ref", "--format=%(refname) %(symref)"] + patterns, in: worktree) else { return nil }
        let prefix = "refs/remotes/"
        var found = Set<String>()
        for line in out.split(separator: "\n") {
            let parts = line.split(separator: " ").map(String.init)
            guard let ref = parts.count > 1 ? parts[1] : parts.first, ref.hasPrefix(prefix) else { continue }
            found.insert(String(ref.dropFirst(prefix.count)))
        }
        return found.sorted()
    }

    /// O `HEAD` já está no histórico da base (pergunta barata, antes de comparar conteúdo).
    public func isAncestor(of base: String, worktree: URL) -> Bool {
        ask(["merge-base", "--is-ancestor", "HEAD", "refs/remotes/" + base], in: worktree)?.status == 0
    }

    public func containment(in base: String, worktree: URL) -> GitContainment {
        let ref = "refs/remotes/" + base
        guard let r = ask(["merge-base", "--is-ancestor", "HEAD", ref], in: worktree) else { return .unknown }
        if r.status == 0 { return .ancestor }
        guard r.status == 1, let baseTree = answer(["rev-parse", "--verify", ref + "^{tree}"], in: worktree),
              let objects = answer(["rev-parse", "--path-format=absolute", "--git-path", "objects"], in: worktree) else { return .unknown }
        // O `merge-tree` grava as árvores que calcula: elas vão para uma pasta temporária, não para o repositório.
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("cym-git-\(UUID().uuidString)", isDirectory: true)
        guard (try? FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)) != nil else { return .unknown }
        defer { try? FileManager.default.removeItem(at: scratch) }
        // Caminho entre aspas: `:` separa os bancos alternativos.
        let quoted = "\"" + objects.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        guard let merged = ask(["merge-tree", "--write-tree", "--no-messages", ref, "HEAD"], in: worktree,
                               environment: ["GIT_OBJECT_DIRECTORY": scratch.path, "GIT_ALTERNATE_OBJECT_DIRECTORIES": quoted]),
              merged.status == 0 else { return .unknown }
        return merged.output.trimmingCharacters(in: .whitespacesAndNewlines) == baseTree ? .sameContent : .no
    }

    /// Commits do `HEAD` que nenhuma referência remota tem.
    public func localOnlyCommits(in worktree: URL) -> Int? {
        answer(["rev-list", "--count", "HEAD", "--not", "--remotes"], in: worktree).flatMap { Int($0) }
    }

    /// Alguma branch, tag ou referência remota chega ao `HEAD`: sem a worktree, os commits continuam guardados.
    public func headReachable(in worktree: URL) -> Bool? {
        answer(["for-each-ref", "--count=1", "--contains", "HEAD", "--format=%(refname)", "refs/heads", "refs/tags", "refs/remotes"],
               in: worktree).map { !$0.isEmpty }
    }

    /// Arquivos marcados como `assume-unchanged` ou `skip-worktree`: o `git status` não mostra as mudanças deles.
    public func hasHiddenChanges(in worktree: URL) -> Bool? {
        guard let out = answer(["ls-files", "-v"], in: worktree) else { return nil }
        return out.split(separator: "\n").contains { line in line.first.map { $0 == "S" || $0.isLowercase } ?? false }
    }

    /// Do índice: caminhos de submódulos (`160000`) e todas as pastas que guardam arquivos versionados (sem a raiz).
    public func trackedLayout(in worktree: URL) -> (submodules: [String], folders: Set<String>)? {
        guard let r = ask(["ls-files", "--stage", "-z"], in: worktree), r.status == 0 else { return nil }
        var submodules: [String] = [], folders = Set<String>()
        for record in r.output.split(separator: "\u{0}") {
            guard let tab = record.firstIndex(of: "\t") else { return nil }
            let path = String(record[record.index(after: tab)...])
            if record.hasPrefix("160000 ") { submodules.append(path) }
            var dir = (path as NSString).deletingLastPathComponent
            while !dir.isEmpty, folders.insert(dir).inserted { dir = (dir as NSString).deletingLastPathComponent }
        }
        return (submodules, folders)
    }

    /// Algum destes commits não é alcançado por nenhuma branch, tag ou referência remota. Os que o git já apagou não contam.
    public func anyUnreachable(_ commits: [String], in worktree: URL) -> Bool? {
        guard !commits.isEmpty else { return false }
        return answer(["rev-list", "--max-count=1", "--ignore-missing"] + commits + ["--not", "--branches", "--tags", "--remotes"], in: worktree)
            .map { !$0.isEmpty }
    }

    /// Ignorados pelo git, relativos à worktree; pasta ignorada inteira vem só ela, com `/` no fim.
    public func ignoredEntries(in worktree: URL) -> [String]? {
        guard let r = ask(["status", "--porcelain=v1", "-z", "--ignored=matching", "--untracked-files=normal"], in: worktree),
              r.status == 0 else { return nil }
        return r.output.split(separator: "\u{0}").filter { $0.hasPrefix("!! ") }.map { String($0.dropFirst(3)) }
    }

    public func head(in worktree: URL) -> (sha: String, date: Date)? {
        guard let parts = answer(["log", "-1", "--no-show-signature", "--format=%H %ct"], in: worktree)?.split(separator: " "), parts.count == 2,
              let seconds = TimeInterval(parts[1]) else { return nil }
        return (String(parts[0]), Date(timeIntervalSince1970: seconds))
    }
}
