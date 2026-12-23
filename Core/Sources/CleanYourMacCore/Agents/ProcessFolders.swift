import Darwin
import Foundation

/// Pastas de trabalho dos processos do usuário: terminal, servidor de desenvolvimento ou agente aberto numa worktree.
public enum ProcessFolders {
    public static func current() -> Set<String> {
        let uid = UInt32(getuid())
        // Folga para processos que nascem entre as duas chamadas.
        var pids = [pid_t](repeating: 0, count: Int(proc_listpids(UInt32(PROC_UID_ONLY), uid, nil, 0)) / MemoryLayout<pid_t>.size + 256)
        let bytes = proc_listpids(UInt32(PROC_UID_ONLY), uid, &pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        var out = Set<String>()
        for pid in pids.prefix(max(0, Int(bytes)) / MemoryLayout<pid_t>.size) where pid > 0 && pid != getpid() {
            var info = proc_vnodepathinfo()
            let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { continue }
            let path = withUnsafeBytes(of: &info.pvi_cdir.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            if path.hasPrefix("/") { out.insert(path) }
        }
        return out
    }

    static func anyInside(_ root: String, _ folders: Set<String>) -> Bool {
        folders.contains { $0 == root || $0.hasPrefix(root + "/") }
    }
}
