import Darwin
import Foundation

/// Apaga em definitivo, sem seguir links e sem sair do volume. Pastas só de leitura (cache de módulos do Go) ganham permissão
/// de escrita do dono antes. Para no primeiro erro e diz se algo já tinha saído.
public enum PermanentDeleter {
    struct Failure: LocalizedError {
        let path: String
        let code: Int32
        let removedAny: Bool
        var errorDescription: String? { path + ": " + String(cString: strerror(code)) }
    }

    public static func delete(_ url: URL) throws {
        var removedAny = false
        func fail(_ path: String, _ code: Int32) -> Failure { Failure(path: path, code: code == 0 ? EIO : code, removedAny: removedAny) }
        guard let cPath = strdup(url.path) else { throw fail(url.path, ENOMEM) }
        defer { free(cPath) }
        var argv: [UnsafeMutablePointer<CChar>?] = [cPath, nil]
        guard let tree = fts_open(&argv, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { throw fail(url.path, errno) }
        defer { fts_close(tree) }
        while true {
            errno = 0
            guard let entry = fts_read(tree) else {
                if errno != 0 { throw fail(url.path, errno) }
                return
            }
            guard let raw = entry.pointee.fts_path else { continue }
            let path = String(cString: raw)
            switch Int32(entry.pointee.fts_info) {
            case FTS_D:
                // Antes de o `fts` listar a pasta: sem escrita ou leitura do dono, nada de dentro sairia.
                if let st = entry.pointee.fts_statp, st.pointee.st_mode & S_IRWXU != S_IRWXU { chmod(raw, st.pointee.st_mode & 0o7777 | S_IRWXU) }
            case FTS_DP:
                guard rmdir(raw) == 0 else { throw fail(path, errno) }
                removedAny = true
            case FTS_DNR, FTS_ERR, FTS_NS:
                throw fail(path, entry.pointee.fts_errno)
            default:
                guard unlink(raw) == 0 else { throw fail(path, errno) }
                removedAny = true
            }
        }
    }
}
