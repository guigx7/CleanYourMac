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
        let links = git.submodulePaths(in: url)
        f.hasSubmodules = links?.contains { exists(root + "/" + $0 + "/.git") } ?? false

        let operations = ["MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "BISECT_LOG", "rebase-merge", "rebase-apply"]
        if let registry {
            f.operationInProgress = operations.contains { exists(registry + "/" + $0) }
            f.isLocked = exists(registry + "/locked")
        }

        let head = git.head(in: url)
        let ignored = ignoredFiles(root: root, main: repo.path)
        f.hasNestedRepository = ignored?.nested ?? false
        let registryDate = registry.flatMap { modified($0 + "/HEAD") }
        f.lastActivity = ([entry.lastActivity, head?.date, registryDate] + (ignored?.files.map(\.modified) ?? [])).compactMap { $0 }.max()
        // Sem uma destas respostas não dá para garantir nada.
        if registry == nil || ignored == nil || links == nil || head == nil { f.headReachable = nil }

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
            guard !AgentsCatalog.isDisposable(rel), !isRebuildable(rel, path: path), let st = info(path) else { continue }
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
