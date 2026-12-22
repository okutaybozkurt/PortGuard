import Darwin
import Foundation

/// Süreç bilgisini doğrudan çekirdekten okur. Başka kullanıcıların süreçlerinde `nil` döner.
public enum SystemProcess {
    /// `lsof` ASCII dışı klasör adlarını ("dükkan") `\xc3\xbc` biçiminde bozduğu için kullanılmaz.
    public static func workingDirectory(pid: Int) -> String? {
        guard pid > 0, let pid = pid_t(exactly: pid) else { return nil }
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let path = withUnsafePointer(to: &info.pvi_cdir.vip_path) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) }
        }
        return path.isEmpty ? nil : path
    }

    /// Mikrosaniye cinsinden başlangıç zamanı; PID ile birlikte süreci kesin olarak tanımlar.
    public static func startTime(pid: Int) -> UInt64? {
        guard pid > 0, let pid = pid_t(exactly: pid) else { return nil }
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec
    }
}
