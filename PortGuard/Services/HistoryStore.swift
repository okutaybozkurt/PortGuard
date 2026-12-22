import Foundation

/// Özellik 6 — Persists periodic `PortSnapshot` objects to disk as daily JSON files.
/// Storage location: `~/.portguard/history/YYYY-MM-DD.json`
/// Each file contains an array of `PortSnapshot` objects recorded that day.
public final class HistoryStore {
    public static let shared = HistoryStore()

    private let fileManager = FileManager.default
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private let historyDirectory: URL
    private let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    public init(directory: URL? = nil) {
        historyDirectory = directory ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".portguard/history", isDirectory: true)
        try? FileManager.default.createDirectory(at: historyDirectory, withIntermediateDirectories: true)
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    // MARK: - Public API

    /// Append a new snapshot to today's history file.
    public func append(snapshot: PortSnapshot) {
        let url = fileURL(for: Date())
        var snapshots: [PortSnapshot] = []
        if fileManager.fileExists(atPath: url.path) {
            // Okunamayan dosyanın üzerine yazma; bozuksa kenara ayırıp yeni dosyayla devam et.
            guard let data = try? Data(contentsOf: url) else { return }
            if let existing = try? decoder.decode([PortSnapshot].self, from: data) {
                snapshots = existing
            } else {
                let backup = url.appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970))")
                guard (try? fileManager.moveItem(at: url, to: backup)) != nil else { return }
            }
        }
        snapshots.append(snapshot)

        // Cap to 2000 entries per day (~1 per 43 seconds with 5s interval) to avoid bloat
        if snapshots.count > 2000 {
            snapshots = Array(snapshots.suffix(2000))
        }

        save(snapshots, to: url)
    }

    /// Load all snapshots for a specific date.
    public func load(for date: Date) -> [PortSnapshot] {
        load(from: fileURL(for: date))
    }

    /// Load snapshots for the last N days (today inclusive).
    public func loadRecent(days: Int = 7) -> [Date: [PortSnapshot]] {
        var result: [Date: [PortSnapshot]] = [:]
        let calendar = Calendar.current

        for offset in 0..<days {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: Date()) else { continue }
            let dayStart = calendar.startOfDay(for: date)
            result[dayStart] = load(for: date)
        }
        return result
    }

    /// Son `days` günün (bugün dahil) dışındaki günlük dosyaları siler. Yalnızca `YYYY-MM-DD.json` adlı dosyalara dokunur.
    public func purge(keepingDays days: Int, now: Date = Date()) {
        let calendar = Calendar.current
        guard days > 0, let cutoff = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: now)) else { return }
        let files = (try? fileManager.contentsOfDirectory(at: historyDirectory, includingPropertiesForKeys: [.isRegularFileKey])) ?? []

        for file in files where file.pathExtension == "json" {
            guard (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
            let name = file.deletingPathExtension().lastPathComponent
            guard let day = dayFormatter.date(from: name), dayFormatter.string(from: day) == name, day < cutoff else { continue }
            try? fileManager.removeItem(at: file)
        }
    }

    // MARK: - Private helpers

    private func fileURL(for date: Date) -> URL {
        let filename = dayFormatter.string(from: date) + ".json"
        return historyDirectory.appendingPathComponent(filename)
    }

    private func load(from url: URL) -> [PortSnapshot] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? decoder.decode([PortSnapshot].self, from: data)) ?? []
    }

    private func save(_ snapshots: [PortSnapshot], to url: URL) {
        guard let data = try? encoder.encode(snapshots) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
