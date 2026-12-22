import Foundation

/// Hızlı arama paletinin saf filtre mantığı (View'dan bağımsız, test edilebilir).
public enum QuickSearchLogic {
    public static func filter(_ processes: [PortProcess], query: String) -> [PortProcess] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return processes.sorted { $0.port < $1.port } }

        let matches = processes.filter {
            $0.processName.lowercased().contains(q) || "\($0.port)".contains(q) || "\($0.pid)".contains(q)
        }
        // Tam port eşleşmesi önce, sonra port sırası.
        return matches.sorted { a, b in
            let aExact = "\(a.port)" == q, bExact = "\(b.port)" == q
            if aExact != bExact { return aExact }
            return a.port < b.port
        }
    }

    public enum PortStatus: Equatable {
        case free
        case occupied(PortOccupant)
    }

    public static func port(from query: String) -> Int? {
        guard let port = Int(query.trimmingCharacters(in: .whitespaces)), (1...65535).contains(port) else { return nil }
        return port
    }

    /// Portun gerçek durumu. `occupied` henüz okunmadıysa (nil) ve süreç listesinde yoksa `nil`: bilinmeyen port "boş" sayılmaz.
    public static func status(of port: Int, in processes: [PortProcess], occupied: [Int: PortOccupant]?) -> PortStatus? {
        if let p = processes.first(where: { $0.port == port }) {
            return .occupied(PortOccupant(pid: p.pid, processName: p.processName))
        }
        guard let occupied = occupied else { return nil }
        return occupied[port].map(PortStatus.occupied) ?? .free
    }

    /// Seçili id sonuçlarda varsa onun indeksi, yoksa ilk satır (0).
    public static func selectionIndex(id: String?, in results: [PortProcess]) -> Int {
        guard let id = id, let i = results.firstIndex(where: { $0.id == id }) else { return 0 }
        return i
    }

    /// Kill öncesi doğrulama: hedef aynı pid+port ile hâlâ aktif mi?
    public static func isStillActive(_ target: PortProcess, in active: [PortProcess]) -> Bool {
        active.contains { $0.pid == target.pid && $0.port == target.port }
    }

    public static func clampedSelection(_ index: Int, count: Int) -> Int {
        count <= 0 ? 0 : min(max(index, 0), count - 1)
    }
}
