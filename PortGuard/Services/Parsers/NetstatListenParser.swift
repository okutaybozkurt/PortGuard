import Foundation

/// `netstat -anv -p tcp` çıktısından LISTEN portlarını okur. `lsof` root yetkisi olmadan yalnızca
/// kullanıcının kendi süreçlerini gösterir; `netstat` ise tüm kullanıcıların portlarını listeler.
public struct NetstatListenParser {
    public init() {}

    /// port → pid (sürüm farkı nedeniyle okunamazsa `nil`). Çıktı veya bir LISTEN satırı
    /// okunamazsa `nil` döner: eksik liste, dolu bir portun "boş" sanılmasına yol açar.
    public func parse(_ raw: String) -> [Int: Int?]? {
        let lines = raw.components(separatedBy: .newlines)
        guard let header = lines.first(where: { $0.contains("Local Address") }) else { return nil }

        // Eski macOS'ta "pid" ayrı bir sütun, yenilerde "process:pid" tek sütun.
        let headerTail = header.components(separatedBy: "(state)").last ?? ""
        let pidColumn = headerTail.split(separator: " ").firstIndex(of: "pid")

        var result: [Int: Int?] = [:]
        for line in lines {
            let halves = line.components(separatedBy: " LISTEN ")
            guard halves.count == 2 else {
                if line.hasPrefix("tcp"), line.hasSuffix(" LISTEN") { return nil }  // kesilmiş satır
                continue
            }
            let left = halves[0].split(separator: " ")
            guard left.count >= 5, left[0].hasPrefix("tcp"),
                  let port = left[3].split(separator: ".").last.flatMap({ Int($0) }) else { return nil }

            let pid = pidColumn.map { column -> Int? in
                let tail = halves[1].split(separator: " ")
                return tail.indices.contains(column) ? Int(tail[column]) : nil
            } ?? combinedPid(in: halves[1])
            if let pid = pid {
                result[port] = .some(pid)
            } else if result[port] == nil {
                result[port] = .some(nil)
            }
        }
        return result
    }

    /// "Google Chrome:123  00100 ..." → 123 (süreç adı boşluk ve ":" içerebilir).
    private func combinedPid(in tail: String) -> Int? {
        guard let match = tail.range(of: #":\d+\s+[0-9a-f]{5}\s"#, options: .regularExpression) else { return nil }
        return Int(tail[match].dropFirst().prefix(while: \.isNumber))
    }
}
