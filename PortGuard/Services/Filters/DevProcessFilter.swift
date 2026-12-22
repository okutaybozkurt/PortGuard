import Foundation

public protocol ProcessFilterStrategyProtocol {
    func isDevProcess(command: String) -> Bool
    func isSystemProcess(command: String) -> Bool
    func isProtectedSharedProcess(command: String) -> Bool
}

public final class DevProcessFilter: ProcessFilterStrategyProtocol {
    private let defaultDevKeywords: Set<String>
    private let systemBlacklist: Set<String>

    /// Processes that forward/proxy traffic for MULTIPLE unrelated services through a single PID.
    /// Killing one is never scoped to "the thing on this port" — it silently breaks every other
    /// port/container routed through the same process. com.docker.backend is a real incident:
    /// on macOS, Docker Desktop routes ALL container port forwarding through one shared PID, so
    /// "kill the postgres:5432 row" actually kills Docker's entire host-side networking bridge.
    private let protectedSharedProcessKeywords: Set<String>
    private let customKeywords: Set<String>
    private let defaultPattern: String

    public init(customKeywords: [String] = []) {
        self.defaultDevKeywords = [
            "node", "dart", "python", "python3", "java", "go", "ruby",
            "postgres", "mysqld", "docker", "docker-proxy", "bun", "deno",
            "php", "rust", "cargo", "redis-server", "caddy", "nginx",
            "uvicorn", "gunicorn", "vite", "webpack", "next-server", "flutter",
            "elixir", "beam.smp",
            "dartvm", "dartaotruntime", "dockerd", "mongod", "mariadbd", "memcached",
            "minio", "ollama", "dotnet", "puma", "rails", "esbuild", "workerd",
            // Yapay zekâ kodlama ajanları: oturum açık kaldıkça yerel port dinleyebilirler.
            "claude", "codex", "gemini"
        ]

        self.systemBlacklist = [
            // Internal macOS system services that clutter the list
            "controlcenter", "rapportd", "httpd", "launchd", "cupsd",
            "systemskype", "systemuiserver", "identityservicesd", "sharingd",
            "cloudd", "remotepairingd", "configd", "mdnsresponder", "locationd",
            "apsd", "nsurlsessiond", "syslogd", "opendirectoryd", "loginwindow"
        ]

        self.protectedSharedProcessKeywords = [
            "com.docker.backend", "com.docker.vmnetd", "com.docker.supervisor",
            "com.docke"  // tam ad `ps`ten okunamazsa lsof'un 9 karaktere kısalttığı hali
        ]

        self.customKeywords = Set(customKeywords
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty })

        // Kelime olarak eşleşir: "go", "Google Chrome" ile eşleşmez; "python", "python3.12" ile eşleşir.
        let words = defaultDevKeywords.map(NSRegularExpression.escapedPattern).joined(separator: "|")
        self.defaultPattern = "(?<![a-z0-9])(?:\(words))[0-9.]*(?![a-z0-9])"
    }

    public func isSystemProcess(command: String) -> Bool {
        let lower = command.lowercased()
        for blacklisted in systemBlacklist {
            if lower.contains(blacklisted) {
                return true
            }
        }
        return false
    }

    public func isProtectedSharedProcess(command: String) -> Bool {
        let lower = command.lowercased()
        for protectedKeyword in protectedSharedProcessKeywords {
            if lower.contains(protectedKeyword) {
                return true
            }
        }
        return false
    }

    public func isDevProcess(command: String) -> Bool {
        let lower = command.lowercased()

        if isSystemProcess(command: command) {
            return false
        }

        // Kullanıcının kendi eklediği kelimeler ismin herhangi bir yerinde aranır.
        if customKeywords.contains(where: { lower.contains($0) }) { return true }
        return lower.range(of: defaultPattern, options: .regularExpression) != nil
    }
}
