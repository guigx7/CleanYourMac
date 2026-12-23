import Foundation

/// Tamanho alocado de uma pasta grande (um `node_modules` tem centenas de milhares de arquivos): a mesma conta do
/// `FileSizer` (não segue links, cada inode uma vez), lida com o `getattrlistbulk` da Lupa de Espaço.
enum FolderSizer {
    /// Threads por pasta; a análise já mede várias worktrees ao mesmo tempo.
    static let workers = 2

    static func allocatedSize(of url: URL, excluding: Set<String> = []) -> Int64 {
        guard let root = try? SpaceScanner(options: .init(workers: workers, isExcluded: { path, _ in excluding.contains(path) }))
            .scan(url, isCancelled: { false }) else { return 0 }
        guard root.isDirectory else { return root.size }
        var seen = Set<UInt64>()
        var total: Int64 = 0
        var stack = [root]
        while let node = stack.popLast() {
            for child in node.children {
                if child.isDirectory { stack.append(child) } else if seen.insert(child.fileID).inserted { total += child.size }
            }
        }
        return total
    }
}

/// Aplica `transform` com no máximo `limit` itens ao mesmo tempo, na ordem de entrada. Cancelado, os que faltam ficam `nil`.
enum BoundedMap {
    private final class State<T: Sendable>: @unchecked Sendable {
        let lock = NSLock()
        var next = 0
        var out: [T?]
        init(_ n: Int) { out = Array(repeating: nil, count: n) }
    }

    static func run<S: Sendable, T: Sendable>(_ items: [S], limit: Int, isCancelled: @Sendable () -> Bool,
                                              _ transform: @Sendable (S) -> T) -> [T?] {
        let state = State<T>(items.count)
        DispatchQueue.concurrentPerform(iterations: max(1, min(limit, items.count))) { _ in
            while !isCancelled() {
                state.lock.lock()
                let i = state.next
                state.next += 1
                state.lock.unlock()
                guard i < items.count else { return }
                let value = autoreleasepool { transform(items[i]) }
                state.lock.lock()
                state.out[i] = value
                state.lock.unlock()
            }
        }
        return state.out
    }
}
