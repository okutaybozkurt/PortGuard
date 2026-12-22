import Foundation

/// Çalışma klasörünün yolundan proje adını çıkarır. Dosya sistemine dokunmaz; bu yüzden
/// Masaüstü/Belgeler için macOS izin penceresi açılmaz.
public struct ProjectNameResolver {
    private let home: String

    public init(home: String = NSHomeDirectory()) {
        self.home = home
    }

    /// Ev klasöründe doğrudan duran ve proje olmayan klasörler.
    private static let containers: Set<String> = ["desktop", "documents", "downloads", "library", "applications", "movies", "music", "pictures", "public"]
    /// Projeyi tanımlamayan derleme/kaynak klasörleri; ad üst klasörden alınır.
    private static let noise: Set<String> = ["src", "dist", "build", "out", "bin", "public", "target", "debug", "release", "node_modules"]
    /// Tek başına anlamsız alt proje adları; üst projeyle birlikte gösterilir ("my-shop/web").
    private static let generic: Set<String> = ["web", "api", "app", "server", "client", "frontend", "backend", "admin", "site", "website", "www", "ui", "service", "worker", "docs"]
    /// Monorepo grup klasörleri; atlanır.
    private static let groups: Set<String> = ["apps", "packages", "services", "projects"]

    private static let systemRoots: Set<String> = ["system", "library", "users", "applications", "private", "opt", "usr", "var", "etc", "bin", "sbin", "tmp", "cores"]

    public func name(for workingDirectory: String) -> String? {
        guard var parts = projectComponents(workingDirectory) else { return nil }
        while let last = parts.last, Self.noise.contains(last.lowercased()) { parts.removeLast() }
        guard let leaf = parts.popLast() else { return nil }
        guard Self.generic.contains(leaf.lowercased()) else { return leaf }

        let skipped = Self.noise.union(Self.groups).union(Self.generic)
        guard let parent = parts.last(where: { !skipped.contains($0.lowercased()) }) else { return leaf }
        return "\(parent)/\(leaf)"
    }

    /// Ev klasörünün (veya harici diskin) altındaki bileşenler. Sistem, gizli ve uygulama verisi klasörleri proje sayılmaz.
    private func projectComponents(_ path: String) -> [String]? {
        var parts: [String]
        if path.hasPrefix(home + "/") {
            parts = path.dropFirst(home.count).split(separator: "/").map(String.init)
            if parts.first?.lowercased() == "library" { return nil }
            if let first = parts.first, Self.containers.contains(first.lowercased()) { parts.removeFirst() }
        } else if path.hasPrefix("/Volumes/") {
            parts = path.split(separator: "/").dropFirst(2).map(String.init)
            // Yedek/başlangıç disklerindeki ev, sistem ve uygulama verisi klasörleri proje sayılmaz.
            if let root = parts.first, Self.systemRoots.contains(root.lowercased()) { return nil }
        } else {
            return nil
        }
        guard !parts.isEmpty, !parts.contains(where: { $0.hasPrefix(".") || $0.lowercased().hasSuffix(".app") }) else { return nil }
        return parts
    }
}
