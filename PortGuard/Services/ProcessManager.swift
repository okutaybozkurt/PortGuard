import Foundation

public final class ProcessManager: ProcessServiceProtocol {
    public static let shared = ProcessManager()

    private let commandExecutor: CommandExecutorProtocol
    private let parser: LsofOutputParsingProtocol
    private let establishedParser: LsofEstablishedParser
    private let dockerService: DockerService
    private let netstatParser = NetstatListenParser()
    private let workingDirectory: (Int) -> String?

    public init(
        commandExecutor: CommandExecutorProtocol = ShellCommandExecutor(),
        parser: LsofOutputParsingProtocol = LsofOutputParser(),
        establishedParser: LsofEstablishedParser = LsofEstablishedParser(),
        dockerService: DockerService = DockerService.shared,
        workingDirectory: @escaping (Int) -> String? = SystemProcess.workingDirectory
    ) {
        self.workingDirectory = workingDirectory
        self.commandExecutor = commandExecutor
        self.parser = parser
        self.establishedParser = establishedParser
        self.dockerService = dockerService
    }

    public func fetchActivePorts(showOnlyDev: Bool = true, customDevKeywords: [String] = []) -> [PortProcess] {
        let lsofOutput = commandExecutor.runCommand(
            executable: "/usr/sbin/lsof",
            arguments: ["-iTCP", "-sTCP:LISTEN", "-P", "-n"]
        )
        let pidMetricsMap = fetchAllPidMetricsMap()
        let pidCommandMap = fetchAllPidCommandMap()
        let filter = DevProcessFilter(customKeywords: customDevKeywords)

        let own = parser.parse(
            lsofRawText: lsofOutput,
            pidMetricsMap: pidMetricsMap,
            pidCommandMap: pidCommandMap,
            filter: filter,
            showOnlyDev: showOnlyDev
        )
        let foreign = foreignProcesses(
            excluding: own, metrics: pidMetricsMap, commands: pidCommandMap,
            filter: filter, showOnlyDev: showOnlyDev
        )
        return enrichWithDocker((addProjectNames(own) + foreign).sorted { $0.port < $1.port })
    }

    /// Başka kullanıcıların (ör. `_mysql`, root) dinlediği portlar. Görünürler ama yetki olmadığından durdurulamazlar.
    private func foreignProcesses(
        excluding own: [PortProcess], metrics: [Int: ProcessMetrics], commands: [Int: String],
        filter: DevProcessFilter, showOnlyDev: Bool
    ) -> [PortProcess] {
        let ownPIDs = Set(own.map(\.pid))
        let candidates = (listeningPorts() ?? [:]).compactMap { port, pid -> (port: Int, pid: Int, name: String)? in
            guard let pid = pid, !ownPIDs.contains(pid), let name = commands[pid],
                  !filter.isSystemProcess(command: name),
                  !showOnlyDev || filter.isDevProcess(command: name) else { return nil }
            return (port, pid, name)
        }
        guard !candidates.isEmpty else { return [] }

        let users = fetchPidUserMap()
        return candidates.compactMap { candidate in
            guard let user = users[candidate.pid], user != NSUserName() else { return nil }
            let m = metrics[candidate.pid] ?? ProcessMetrics(memoryMB: 0, cpuPercent: 0)
            return PortProcess(
                pid: candidate.pid, processName: candidate.name, user: user, port: candidate.port,
                memoryMB: m.memoryMB, cpuPercent: m.cpuPercent, uptimeSeconds: m.uptimeSeconds,
                isDevProcess: filter.isDevProcess(command: candidate.name), isKillable: false
            )
        }
    }

    // MARK: - Port doluluğu

    public func fetchOccupiedPorts() -> [Int: PortOccupant]? {
        guard let ports = listeningPorts() else { return nil }
        let commands = fetchAllPidCommandMap()
        return ports.mapValues { pid in
            PortOccupant(pid: pid, processName: pid.flatMap { commands[$0] })
        }
    }

    private func listeningPorts() -> [Int: Int?]? {
        commandExecutor.runChecked(executable: "/usr/sbin/netstat", arguments: ["-anv", "-p", "tcp"])
            .flatMap(netstatParser.parse)
    }

    // MARK: - Özellik 1: ESTABLISHED Connections

    /// Returns active ESTABLISHED TCP connections (browser tabs, background syncs, etc.)
    public func fetchEstablishedConnections() -> [NetworkConnection] {
        let output = commandExecutor.runCommand(
            executable: "/usr/sbin/lsof",
            arguments: ["-iTCP", "-P", "-n"]
        )
        let pidCommandMap = fetchAllPidCommandMap()
        return establishedParser.parse(rawText: output, pidCommandMap: pidCommandMap)
    }

    // MARK: - Özellik 7: Docker enrichment

    /// Enriches PortProcess list with Docker container names when the port is served
    /// by a Docker container. Requires Docker to be running; silently returns original
    /// list otherwise.
    public func enrichWithDocker(_ processes: [PortProcess]) -> [PortProcess] {
        guard !processes.isEmpty else { return processes }
        let portMap = dockerService.buildPortToContainerMap()
        guard !portMap.isEmpty else { return processes }

        return processes.map { proc in
            guard let container = portMap[proc.port] else { return proc }
            var enriched = proc
            enriched.dockerContainerName = container.name
            return enriched
        }
    }

    private func addProjectNames(_ processes: [PortProcess]) -> [PortProcess] {
        let resolver = ProjectNameResolver()
        return processes.map { proc in
            var named = proc
            named.projectName = workingDirectory(proc.pid).flatMap(resolver.name)
            return named
        }
    }

    // MARK: - Kill

    public func killProcess(pid: Int) -> Bool {
        // 0, 1 ve negatif değerler tek bir süreci değil, süreç grubunu / launchd'yi / tüm süreçleri hedefler.
        guard pid > 1 else { return false }
        // SIGTERM, not SIGKILL: lets the process release its port and flush/close its own
        // state (DB connections, file handles) before exiting, instead of dying mid-operation.
        return commandExecutor.runStatus(executable: "/bin/kill", arguments: ["-15", "\(pid)"]) == 0
    }

    public func forceKillProcess(pid: Int) -> Bool {
        guard pid > 1 else { return false }
        return commandExecutor.runStatus(executable: "/bin/kill", arguments: ["-9", "\(pid)"]) == 0
    }

    public func startTime(pid: Int) -> UInt64? { SystemProcess.startTime(pid: pid) }

    public func isSameProcess(_ process: PortProcess) -> Bool {
        let command = commandExecutor.runCommand(
            executable: "/bin/ps", arguments: ["-p", "\(process.pid)", "-o", "comm="]
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.processName(fromCommand: command) == process.processName else { return false }

        let listeners = commandExecutor.runCommand(
            executable: "/usr/sbin/lsof",
            arguments: ["-a", "-p", "\(process.pid)", "-iTCP:\(process.port)", "-sTCP:LISTEN", "-P", "-n", "-t"]
        )
        return listeners.split(whereSeparator: \.isWhitespace).contains { Int($0) == process.pid }
    }

    public func isRunning(pid: Int) -> Bool {
        guard pid > 0, let pid = pid_t(exactly: pid) else { return false }
        return kill(pid, 0) == 0 || errno == EPERM
    }

    // MARK: - Private helpers

    private func fetchAllPidMetricsMap() -> [Int: ProcessMetrics] {
        let output = commandExecutor.runCommand(
            executable: "/bin/ps",
            arguments: ["-eo", "pid=,%cpu=,rss=,etime="]
        )
        var map: [Int: ProcessMetrics] = [:]

        let lines = output.components(separatedBy: .newlines)
        for line in lines {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count >= 3,
                  let pid = Int(parts[0]),
                  let cpu = Double(parts[1]),
                  let kb = Double(parts[2]) else { continue }
            let uptime = parts.count >= 4 ? EtimeParser.parseSeconds(String(parts[3])) : 0
            map[pid] = ProcessMetrics(memoryMB: kb / 1024.0, cpuPercent: cpu, uptimeSeconds: uptime)
        }
        return map
    }

    /// `lsof`'s COMMAND column is truncated to 9 characters (e.g. Docker Desktop's host-side
    /// forwarder "com.docker.backend" becomes "com.docke"), which silently breaks dev-keyword
    /// matching for container-published ports. `ps -eo comm=` returns the full executable path
    /// per PID, untruncated, so we use its last path component as the real process name.
    private func fetchAllPidCommandMap() -> [Int: String] {
        let output = commandExecutor.runCommand(
            executable: "/bin/ps",
            arguments: ["-eo", "pid=,comm="]
        )
        var map: [Int: String] = [:]

        let lines = output.components(separatedBy: .newlines)
        for line in lines {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true).map { String($0) }
            guard parts.count >= 2, let pid = Int(parts[0]) else { continue }
            let fullPath = parts[1...].joined(separator: " ")
            map[pid] = Self.processName(fromCommand: fullPath)
        }
        return map
    }

    /// "/opt/homebrew/bin/node" → "node". Kendi başlığını yazan süreçlerde yol değil başlık gelir:
    /// "nginx: master process nginx -p /srv/app" → "nginx".
    static func processName(fromCommand command: String) -> String {
        if !command.hasPrefix("/"), let title = command.range(of: ": ") {
            return String(command[..<title.lowerBound])
        }
        return command.split(separator: "/").last.map(String.init) ?? command
    }

    private func fetchPidUserMap() -> [Int: String] {
        let output = commandExecutor.runCommand(executable: "/bin/ps", arguments: ["-eo", "pid=,user="])
        var map: [Int: String] = [:]
        for line in output.components(separatedBy: .newlines) {
            let parts = line.split(separator: " ")
            guard parts.count == 2, let pid = Int(parts[0]) else { continue }
            map[pid] = String(parts[1])
        }
        return map
    }
}
