import Foundation

public struct PortProcess: Identifiable, Hashable, Equatable {
    public let id: String
    public let pid: Int
    public let processName: String
    public let user: String
    public let port: Int
    public let memoryMB: Double
    public let cpuPercent: Double
    public let uptimeSeconds: Double
    public let isDevProcess: Bool
    public let isKillable: Bool

    // Özellik 7: Docker container awareness
    public internal(set) var dockerContainerName: String?
    /// Sürecin çalıştığı klasörden bulunan proje adı, ör. "my-shop/web".
    public internal(set) var projectName: String?

    public init(
        pid: Int,
        processName: String,
        user: String,
        port: Int,
        memoryMB: Double,
        cpuPercent: Double = 0.0,
        uptimeSeconds: Double = 0,
        isDevProcess: Bool = true,
        isKillable: Bool = true,
        dockerContainerName: String? = nil,
        projectName: String? = nil
    ) {
        self.id = "\(pid)-\(port)"
        self.pid = pid
        self.processName = processName
        self.user = user
        self.port = port
        self.memoryMB = memoryMB
        self.cpuPercent = cpuPercent
        self.uptimeSeconds = uptimeSeconds
        self.isDevProcess = isDevProcess
        self.isKillable = isKillable
        self.dockerContainerName = dockerContainerName
        self.projectName = projectName
    }

    /// "node · my-shop"; proje bilinmiyorsa yalnızca süreç adı.
    public var displayName: String {
        projectName.map { "\(processName) · \($0)" } ?? processName
    }

    public func matches(_ lowercasedQuery: String) -> Bool {
        displayName.lowercased().contains(lowercasedQuery) || "\(port)".contains(lowercasedQuery) || "\(pid)".contains(lowercasedQuery)
    }

    public var formattedMemory: String {
        if memoryMB >= 1024 {
            return String(format: "%.2f GB", memoryMB / 1024.0)
        } else {
            return String(format: "%.1f MB", memoryMB)
        }
    }

    public var formattedCPU: String {
        return String(format: "%.1f%%", cpuPercent)
    }

    public func formattedUptime(language: String) -> String {
        let totalMinutes = Int(uptimeSeconds / 60)
        let days = totalMinutes / 1_440
        let hours = (totalMinutes % 1_440) / 60
        let minutes = totalMinutes % 60
        let (d, h, m) = language == "tr" ? ("g", "s", "dk") : ("d", "h", "m")

        if days > 0 { return "\(days)\(d) \(hours)\(h)" }
        if hours > 0 { return "\(hours)\(h) \(minutes)\(m)" }
        return "\(minutes)\(m)"
    }

    /// Bu Mac'te başka bir kullanıcıya (ör. root) ait.
    public var isOwnedByAnotherUser: Bool { user != NSUserName() }

    /// 1 günden uzun süredir açık — muhtemelen unutulmuş bir arka plan süreci.
    /// Durdurulamayan servislerin (sistem MySQL'i, Docker) uzun süre açık kalması normaldir.
    public var isLongRunning: Bool {
        isKillable && uptimeSeconds >= 86_400
    }
}
