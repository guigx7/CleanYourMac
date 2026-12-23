import Foundation

/// Arquivo ou pasta ignorado pelo git: não volta pela branch.
public struct UniqueFile: Hashable, Sendable {
    /// Relativo à worktree; pasta termina com `/`.
    public let path: String
    public let size: Int64
    public let modified: Date?
    /// O checkout principal tem o mesmo arquivo, byte a byte.
    public let hasCopyInMain: Bool

    public init(path: String, size: Int64, modified: Date?, hasCopyInMain: Bool) {
        self.path = path
        self.size = size
        self.modified = modified
        self.hasCopyInMain = hasCopyInMain
    }
}

public struct WorktreeInspection: Hashable, Sendable {
    public let status: WorktreeStatus
    public let reasons: [WorktreeReason]
    public let head: String?
    public let uniqueFiles: [UniqueFile]
    public let lastActivity: Date?
    public let lastFetch: Date?

    public init(status: WorktreeStatus, reasons: [WorktreeReason], head: String?, uniqueFiles: [UniqueFile], lastActivity: Date?,
                lastFetch: Date?) {
        self.status = status
        self.reasons = reasons
        self.head = head
        self.uniqueFiles = uniqueFiles
        self.lastActivity = lastActivity
        self.lastFetch = lastFetch
    }

    /// Ignorados sem cópia no projeto principal.
    public var onlyHere: [UniqueFile] { uniqueFiles.filter { !$0.hasCopyInMain } }
}

/// Reúne os fatos de uma worktree ligada e classifica. Só lê.
public struct WorktreeInspector: Sendable {
    let git: GitTool
    let home: URL
    let now: Date
    let processFolders: Set<String>
    /// Teto de entradas olhadas nas pastas ignoradas; passou dele, a worktree não é verificada.
    static let entryLimit = 200_000
    /// Tamanho máximo de um arquivo comparado com o do projeto principal.
    static let compareLimit: Int64 = 10 * 1_048_576

    public init(git: GitTool, home: URL = FileManager.default.homeDirectoryForCurrentUser, now: Date = Date(),
                processFolders: Set<String> = ProcessFolders.current()) {
        self.git = git
        self.home = home
        self.now = now
        self.processFolders = processFolders
    }

    /// `entry` traz a atividade da v0.6. `nil` em órfã (não há git a quem perguntar).
    public func inspect(_ worktree: Worktree, entry: WorktreeEntry) -> WorktreeInspection? {
        guard !worktree.isOrphan, let repo = worktree.repo else { return nil }
        let url = worktree.url, root = url.path
        let registry = RebuildableFinder.registry(of: root)
        var f = WorktreeFacts()
        f.branch = worktree.branch
        f.isRecent = entry.isRecent
        f.hasOpenProcess = ProcessFolders.anyInside(root, processFolders)
        f.changes = git.changedPaths(in: url)?.count
        f.localCommits = git.localOnlyCommits(in: url)
        f.bases = git.bases(in: url)
        for base in f.bases ?? [] {
            let how = git.containment(in: base, worktree: url)
            if how == .ancestor || how == .sameContent {
                // Ancestral explica melhor; uma base com o mesmo conteúdo serve se nenhuma tiver os commits.
                if f.mergedInto == nil || how == .ancestor { f.mergedInto = (base, how) }
                if how == .ancestor { break }
            } else if how == .unknown {
                f.containmentUnknown = true
            }
        }
        f.headReachable = git.headReachable(in: url)
        f.hiddenChanges = git.hasHiddenChanges(in: url)
        // Submódulo não inicializado é uma pasta vazia. Com qualquer coisa dentro (ou ilegível), bloqueia: o `git status` não
        // mostra os arquivos postos ali.
        let layout = git.trackedLayout(in: url)
        f.hasSubmodules = layout?.submodules.contains { !isAbsentOrEmpty(root + "/" + $0) } ?? false

        let operations = ["MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "BISECT_LOG", "rebase-merge", "rebase-apply"]
        if let registry {
            f.operationInProgress = operations.contains { exists(registry + "/" + $0) }
            f.isLocked = exists(registry + "/locked")
        }

        let head = git.head(in: url)
        let ignored = ignoredFiles(root: root, main: repo.path)
        // Um repositório criado dentro de uma pasta versionada também não aparece no `git status`.
        f.hasNestedRepository = ignored?.nested ?? false || containsRegisteredWorktree(root, repo: repo.path)
            || layout?.folders.contains { exists(root + "/" + $0 + "/.git") } ?? false
        if let registry, f.headReachable == true {
            // Commits feitos com o HEAD solto: só o registro desta worktree ainda os conhece.
            let loose = detachedCommits(registry: registry, repo: repo.path)
            f.headReachable = git.anyUnreachable(loose, in: url).map { !$0 }
        }
        let registryDate = registry.flatMap { modified($0 + "/HEAD") }
        f.lastActivity = ([entry.lastActivity, head?.date, registryDate] + (ignored?.files.map(\.modified) ?? [])).compactMap { $0 }.max()
        // Sem uma destas respostas não dá para garantir nada.
        if registry == nil || ignored == nil || layout == nil || head == nil { f.headReachable = nil }

        let r = WorktreeClassifier.classify(f, now: now)
        return WorktreeInspection(status: r.status, reasons: r.reasons, head: head?.sha, uniqueFiles: ignored?.files ?? [],
                                  lastActivity: f.lastActivity, lastFetch: lastFetch(repo: repo.path))
    }

    // MARK: - Ignorados

    private func ignoredFiles(root: String, main: String) -> (files: [UniqueFile], nested: Bool)? {
        guard let entries = git.ignoredEntries(in: URL(fileURLWithPath: root, isDirectory: true)) else { return nil }
        var files: [UniqueFile] = []
        var nested = false
        var budget = Self.entryLimit
        for entry in entries.sorted() {
            let rel = entry.hasSuffix("/") ? String(entry.dropLast()) : entry
            let path = root + "/" + rel
            guard let st = info(path) else { continue }
            let isDirectory = st.st_mode & S_IFMT == S_IFDIR
            // Um `dist/` que é repositório ou worktree (gh-pages) não é recriável.
            if isDirectory, exists(path + "/.git") { nested = true }
            guard !AgentsCatalog.isDisposable(rel, isDirectory: isDirectory), !isRebuildable(rel, path: path) else { continue }
            switch st.st_mode & S_IFMT {
            case S_IFLNK:
                // O link não guarda conteúdo.
                continue
            case S_IFDIR:
                guard let w = walk(path, budget: &budget) else { return nil }
                nested = nested || w.nested
                files.append(UniqueFile(path: rel + "/", size: w.size, modified: max(w.latest, Self.date(st)), hasCopyInMain: false))
            default:
                files.append(UniqueFile(path: rel, size: Int64(st.st_size), modified: Self.date(st),
                                        hasCopyInMain: sameFile(path, main + "/" + rel, size: Int64(st.st_size))))
            }
        }
        return (files, nested)
    }

    private func isRebuildable(_ rel: String, path: String) -> Bool {
        AgentsCatalog.rebuildable.contains { (rel == $0 || rel.hasSuffix("/" + $0)) && RebuildableFinder.hasProducer(name: $0, path: path) }
    }

    /// Tamanho, data mais nova e se há um repositório dentro; `nil` quando o teto estourou ou algo não pôde ser lido.
    private func walk(_ dir: String, budget: inout Int) -> (size: Int64, latest: Date, nested: Bool)? {
        var stack = [dir]
        var size: Int64 = 0, latest = Date.distantPast, nested = false
        while let d = stack.popLast() {
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: d) else { return nil }
            for name in names {
                budget -= 1
                if budget < 0 { return nil }
                if name == ".git" { nested = true }
                guard let st = info(d + "/" + name) else { continue }
                latest = max(latest, Self.date(st))
                if st.st_mode & S_IFMT == S_IFDIR { stack.append(d + "/" + name) } else { size += Int64(st.st_blocks) * 512 }
            }
        }
        return (size, latest, nested)
    }

    private func sameFile(_ a: String, _ b: String, size: Int64) -> Bool {
        guard size <= Self.compareLimit, let st = info(b), st.st_mode & S_IFMT == S_IFREG, Int64(st.st_size) == size,
              let x = FileManager.default.contents(atPath: a), let y = FileManager.default.contents(atPath: b) else { return false }
        return x == y
    }

    // MARK: - Trabalho escondido do `git status`

    private func isAbsentOrEmpty(_ path: String) -> Bool {
        guard let st = info(path) else { return true }
        guard st.st_mode & S_IFMT == S_IFDIR else { return false }
        return (try? FileManager.default.contentsOfDirectory(atPath: path))?.isEmpty ?? false
    }

    /// Outra worktree do mesmo repositório mora dentro desta (em qualquer pasta, inclusive num `out/` ignorado).
    private func containsRegisteredWorktree(_ root: String, repo: String) -> Bool {
        let registry = repo + "/.git/worktrees"
        return ((try? FileManager.default.contentsOfDirectory(atPath: registry)) ?? []).contains { name in
            guard let data = FileManager.default.contents(atPath: registry + "/" + name + "/gitdir") else { return false }
            let raw = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            let path = PathPolicy.lexicalPath(raw.hasPrefix("/") ? raw : registry + "/" + name + "/" + raw)
            return path.hasPrefix(root + "/") && path != root + "/.git" && exists(path)
        }
    }

    /// Commits do reflog da worktree que não estão no reflog de nenhuma branch (o da branch fica no repositório).
    private func detachedCommits(registry: String, repo: String) -> [String] {
        let made = commits(in: registry + "/logs/HEAD") { $0.hasPrefix("commit") }
        guard !made.isEmpty else { return [] }
        var kept = Set<String>()
        let logs = repo + "/.git/logs/refs/heads"
        for name in (try? FileManager.default.subpathsOfDirectory(atPath: logs)) ?? [] { kept.formUnion(commits(in: logs + "/" + name) { _ in true }) }
        return made.subtracting(kept).sorted()
    }

    /// `<antigo> <novo> <autor> <data>\t<mensagem>`: os `<novo>` das linhas cuja mensagem casa.
    private func commits(in log: String, where matches: (Substring) -> Bool) -> Set<String> {
        guard let data = FileManager.default.contents(atPath: log) else { return [] }
        return Set(String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t", maxSplits: 1)
            let fields = line.split(separator: " ", maxSplits: 2)
            guard parts.count == 2, matches(parts[1]), fields.count == 3, fields[1].count >= 40, fields[1].allSatisfy(\.isHexDigit) else { return nil }
            return String(fields[1])
        })
    }

    // MARK: - Utilitários

    /// O `FETCH_HEAD` é de cada worktree: vale o mais novo.
    private func lastFetch(repo: String) -> Date? {
        let registry = repo + "/.git/worktrees"
        let all = ((try? FileManager.default.contentsOfDirectory(atPath: registry)) ?? []).map { registry + "/" + $0 } + [repo + "/.git"]
        return all.compactMap { modified($0 + "/FETCH_HEAD") }.max()
    }

    private func info(_ path: String) -> stat? {
        var st = stat()
        return lstat(path, &st) == 0 ? st : nil
    }

    private func exists(_ path: String) -> Bool { info(path) != nil }
    private func modified(_ path: String) -> Date? { info(path).map(Self.date) }

    private static func date(_ st: stat) -> Date {
        Date(timeIntervalSince1970: TimeInterval(st.st_mtimespec.tv_sec) + TimeInterval(st.st_mtimespec.tv_nsec) / 1e9)
    }
}
