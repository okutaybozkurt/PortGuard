import XCTest
@testable import PortGuard

private let netstatNew = """
Active Internet connections (including servers)
Proto Recv-Q Send-Q  Local Address   Foreign Address  (state)  rxbytes  txbytes  rhiwat  shiwat  process:pid  state  options
tcp4       0      0  127.0.0.1.3000  *.*    LISTEN   0  0  131072  131072     my node:11302  00100 00000006 0000000000a3a4cd
tcp4       0      0  127.0.0.1.3000  127.0.0.1.50000  ESTABLISHED   0  0  131072  131072   node:11302  00100 00000006 0000000000a3a4cd
tcp46      0      0  *.3306          *.*    LISTEN   0  0  131072  131072        mysqld:550  00100 00000006 0000000000000f07
tcp6       0      0  *.5000          *.*    LISTEN   0  0  131072  131072 ControlCenter:685  00100 00000006 00000000000012dc
"""

final class NetstatListenParserTests: XCTestCase {
    private let parser = NetstatListenParser()

    func testCombinedProcessPidColumn() {
        XCTAssertEqual(parser.parse(netstatNew), [3000: 11302, 3306: 550, 5000: 685])
    }

    func testSeparatePidColumnOnOlderMacOS() {
        let old = """
        Proto Recv-Q Send-Q  Local Address  Foreign Address  (state)  rhiwat shiwat    pid   epid state options
        tcp4       0      0  *.3306         *.*              LISTEN   131072 131072    550      0 0x0100 0x00000006
        """
        XCTAssertEqual(parser.parse(old), [3306: 550])
    }

    func testUnknownOwnerStillCountsAsOccupied() {
        let raw = "Proto Local Address (state)\ntcp4 0 0 *.8080 *.* LISTEN 0 0 garbage"
        XCTAssertEqual(parser.parse(raw), [8080: nil])
    }

    func testUnreadableOutputIsNotAnEmptyPortList() {
        XCTAssertNil(parser.parse(""))
        XCTAssertNil(parser.parse("SUCCESS"))
        XCTAssertNil(parser.parse(netstatNew + "\ntcp4 0 0 *.9000 *.* LISTEN"))
        XCTAssertNil(parser.parse(netstatNew + "\ntcp4 0 0 broken LISTEN 0"), "Eksik liste güvenilir sayılmamalı")
    }
}

final class ForeignPortTests: XCTestCase {
    private func manager() -> ProcessManager {
        let executor = MockCommandExecutor(
            mockLsofOutput: "COMMAND PID USER FD TYPE DEVICE SIZE NODE NAME\nnode 11302 me 23u IPv4 0x1 0t0 TCP *:3000 (LISTEN)",
            mockPsOutput: "11302 1.0 1024 00:10\n550 0.5 2048 01:00\n685 0 1024 01:00",
            mockPsCommandOutput: "11302 /bin/node\n550 /usr/local/mysql/bin/mysqld\n685 /System/ControlCenter"
        )
        executor.mockNetstatOutput = netstatNew
        executor.mockPsUserOutput = "11302 me\n550 _mysql\n685 \(NSUserName())"
        return ProcessManager(commandExecutor: executor, dockerService: DockerService(executor: executor))
    }

    func testOtherUsersDevProcessIsListedButNotKillable() {
        let list = manager().fetchActivePorts(showOnlyDev: true)
        XCTAssertEqual(list.map(\.port), [3000, 3306])
        XCTAssertEqual(list[1].processName, "mysqld")
        XCTAssertEqual(list[1].memoryMB, 2)
        XCTAssertFalse(list[1].isKillable)
        XCTAssertTrue(list[1].isOwnedByAnotherUser)
    }

    func testHiddenSystemProcessStillOccupiesItsPort() {
        let m = manager()
        XCTAssertFalse(m.fetchActivePorts(showOnlyDev: false).contains { $0.port == 5000 })
        XCTAssertEqual(m.fetchOccupiedPorts()?[5000], PortOccupant(pid: 685, processName: "ControlCenter"))
    }
}

final class ProcessIdentityTests: XCTestCase {
    private let target = PortProcess(pid: 42, processName: "node", user: "me", port: 3000, memoryMB: 1)

    private func isSame(command: String, listeners: String) -> Bool {
        let executor = MockCommandExecutor(mockLsofOutput: listeners, mockPsCommandOutput: command)
        return ProcessManager(commandExecutor: executor).isSameProcess(target)
    }

    func testRequiresSameNameAndPort() {
        XCTAssertTrue(isSame(command: "/opt/homebrew/bin/node\n", listeners: "42\n"))
        XCTAssertFalse(isSame(command: "/Applications/Docker.app/com.docker.backend\n", listeners: "42\n"))
        XCTAssertFalse(isSame(command: "/opt/homebrew/bin/node\n", listeners: ""))
        XCTAssertFalse(isSame(command: "", listeners: "42\n"))
    }

    func testFailedNetstatMeansUnknownNotFree() {
        let executor = MockCommandExecutor()
        executor.mockNetstatOutput = netstatNew
        executor.mockStatus = 1
        XCTAssertNil(ProcessManager(commandExecutor: executor).fetchOccupiedPorts())
    }

    /// Gerçek ps/lsof/kill ile uçtan uca: port dinleyen bir süreç tanınır ve durdurulur.
    func testRealListenerIsRecognizedAndStopped() throws {
        let nc = Process()
        nc.executableURL = URL(fileURLWithPath: "/usr/bin/nc")
        nc.arguments = ["-l", "127.0.0.1", "48731"]
        try nc.run()
        defer { if nc.isRunning { nc.terminate() } }

        let manager = ProcessManager()
        let pid = Int(nc.processIdentifier)
        let process = PortProcess(pid: pid, processName: "nc", user: NSUserName(), port: 48731, memoryMB: 1)
        let deadline = Date().addingTimeInterval(5)
        while !manager.isSameProcess(process), Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }

        XCTAssertTrue(manager.isSameProcess(process))
        XCTAssertFalse(manager.isSameProcess(PortProcess(pid: pid, processName: "nc", user: "", port: 48732, memoryMB: 1)))
        XCTAssertTrue(manager.killProcess(pid: pid))
        nc.waitUntilExit()
        XCTAssertFalse(manager.isRunning(pid: pid))
    }
}

final class ShellCommandExecutorTests: XCTestCase {
    func testHungCommandTimesOut() {
        let start = Date()
        XCTAssertEqual(ShellCommandExecutor(timeout: 0.3).runCommand(executable: "/bin/sleep", arguments: ["20"]), "")
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
    }

    func testStatusAndLargeOutput() {
        let executor = ShellCommandExecutor()
        XCTAssertEqual(executor.runStatus(executable: "/usr/bin/true", arguments: []), 0)
        XCTAssertEqual(executor.runStatus(executable: "/usr/bin/false", arguments: []), 1)
        XCTAssertEqual(executor.runStatus(executable: "/nonexistent", arguments: []), -1)
        // Pipe tamponundan (64 KB) büyük çıktı kilitlenmemeli.
        XCTAssertGreaterThan(executor.runCommand(executable: "/usr/bin/seq", arguments: ["1", "50000"]).count, 200_000)
    }
}

final class DevFilterWordTests: XCTestCase {
    func testMatchesWholeWords() {
        let filter = DevProcessFilter()
        for name in ["go", "node", "Python", "python3.12", "com.docker.backend", "docker-proxy", "next-server (v14.1)",
                     "redis-server", "mysqld", "beam.smp", "ollama", "dotnet", "puma", "mongod"] {
            XCTAssertTrue(filter.isDevProcess(command: name), name)
        }
        for name in ["Google Chrome Helper", "Google Drive", "trustd", "MongoDB Compass", "Spotify"] {
            XCTAssertFalse(filter.isDevProcess(command: name), name)
        }
    }
}

final class ProjectScannerMergeTests: XCTestCase {
    func testCombinesPackageJSONAndCompose() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try #"{"name":"shop","scripts":{"dev":"next dev --port 3100"}}"#
            .write(to: dir.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)
        try "services:\n  db:\n    ports:\n      - \"5432:5432\"\n"
            .write(to: dir.appendingPathComponent("docker-compose.yml"), atomically: true, encoding: .utf8)

        try "PORT=4001".write(to: dir.appendingPathComponent(".env"), atomically: true, encoding: .utf8)
        try "API_PORT=4002".write(to: dir.appendingPathComponent(".env.local"), atomically: true, encoding: .utf8)

        let info = ProjectScanner().scan(projectURL: dir)
        XCTAssertEqual(info?.expectedPorts, [3100, 4001, 4002, 5432])
        XCTAssertEqual(info?.projectName, "shop")
        XCTAssertEqual(info?.sourceFile, "package.json, .env, .env.local, docker-compose.yml")
    }
}

final class HistoryPurgeTests: XCTestCase {
    func testCorruptDayIsSetAsideNotOverwritten() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = HistoryStore(directory: dir)
        store.append(snapshot: PortSnapshot(processes: []))
        store.append(snapshot: PortSnapshot(processes: []))
        XCTAssertEqual(store.load(for: Date()).count, 2)

        let name = try XCTUnwrap(FileManager.default.contentsOfDirectory(atPath: dir.path).first)
        try Data("[{broken".utf8).write(to: dir.appendingPathComponent(name))
        store.append(snapshot: PortSnapshot(processes: []))

        XCTAssertEqual(store.load(for: Date()).count, 1)
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        let backup = try XCTUnwrap(files.first { $0.contains("corrupt") })
        XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent(backup), encoding: .utf8), "[{broken")
    }

    func testKeepsRecentDaysAndUnrelatedFiles() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = HistoryStore(directory: dir)
        for name in ["2026-12-22.json", "2026-12-09.json", "2026-12-08.json", "2026-01-01.json", "notes.json", "2026-01-01.txt"] {
            try Data("[]".utf8).write(to: dir.appendingPathComponent(name))
        }
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("2025-01-01.json"), withIntermediateDirectories: true)
        let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 12))!
        store.purge(keepingDays: 14, now: now)

        let left = try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted()
        XCTAssertEqual(left, ["2025-01-01.json", "2026-01-01.txt", "2026-12-09.json", "2026-12-22.json", "notes.json"])
    }
}

final class AppLanguageTests: XCTestCase {
    func testFollowsSystemLanguage() {
        XCTAssertEqual(AppLanguage.systemDefault(preferred: ["tr-TR", "en-US"]), "tr")
        XCTAssertEqual(AppLanguage.systemDefault(preferred: ["tr"]), "tr")
        XCTAssertEqual(AppLanguage.systemDefault(preferred: ["trv-TW"]), "en")
        XCTAssertEqual(AppLanguage.systemDefault(preferred: ["de-DE"]), "en")
        XCTAssertEqual(AppLanguage.systemDefault(preferred: []), "en")
    }
}

// MARK: - Engine

private final class FakeService: ProcessFetchingProtocol, ProcessKillingProtocol, ProcessForceKillingProtocol {
    private let lock = NSLock()
    private var _killed: [Int] = []
    private var _fetches = 0
    var killed: [Int] { lock.withLock { _killed } }
    var fetches: Int { lock.withLock { _fetches } }

    var fetchDelay: TimeInterval = 0
    var deniedPIDs: Set<Int> = []
    var stubbornPIDs: Set<Int> = []
    var reusedPIDs: Set<Int> = []
    var occupied: [Int: PortOccupant]? = [:]
    var onKill: (() -> Void)?
    var startTimes: [Int: UInt64] = [:]
    private var _forced: [Int] = []
    var forced: [Int] { lock.withLock { _forced } }

    func startTime(pid: Int) -> UInt64? { startTimes[pid] }
    func forceKillProcess(pid: Int) -> Bool {
        lock.withLock { _forced.append(pid) }
        stubbornPIDs.remove(pid)
        return true
    }

    func fetchActivePorts(showOnlyDev: Bool, customDevKeywords: [String]) -> [PortProcess] {
        lock.withLock { _fetches += 1 }
        Thread.sleep(forTimeInterval: fetchDelay)
        return []
    }
    func fetchOccupiedPorts() -> [Int: PortOccupant]? { occupied }
    func isSameProcess(_ process: PortProcess) -> Bool { !reusedPIDs.contains(process.pid) }
    func isRunning(pid: Int) -> Bool { reusedPIDs.contains(pid) || deniedPIDs.contains(pid) || stubbornPIDs.contains(pid) }
    func killProcess(pid: Int) -> Bool {
        lock.withLock { _killed.append(pid) }
        onKill?()
        return !deniedPIDs.contains(pid)
    }
}

private final class FakeNotifications: NotificationServiceProtocol {
    var bodies: [String] = []
    func requestAuthorization() {}
    func checkAndNotifyHighMemory(processes: [PortProcess], thresholdMB: Double, language: String) {}
    func notify(title: String, body: String) { bodies.append(body) }
}

final class EngineTests: XCTestCase {
    private var directory: URL!
    private var service: FakeService!
    private var notifications: FakeNotifications!

    override func setUp() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        service = FakeService()
        notifications = FakeNotifications()
    }

    override func tearDown() { try? FileManager.default.removeItem(at: directory) }

    /// Gerçek kullanıcı geçmişine ve ayarlarına yazmaz.
    private func makeEngine() -> PortMonitorEngine {
        PortMonitorEngine(processService: service, notificationService: notifications,
                          historyStore: HistoryStore(directory: directory))
    }

    private func proc(_ pid: Int, port: Int, killable: Bool = true) -> PortProcess {
        PortProcess(pid: pid, processName: "node", user: "u", port: port, memoryMB: 500, cpuPercent: 10, isKillable: killable)
    }

    private func stop(_ engine: PortMonitorEngine, _ list: [PortProcess]) -> PortMonitorEngine.StopResult? {
        let done = expectation(description: "stop")
        var result: PortMonitorEngine.StopResult?
        engine.stopProcesses(list, maxWait: 0.3) { result = $0; done.fulfill() }
        XCTAssertEqual(engine.stoppingPIDs, Set(list.filter(\.isKillable).map(\.pid)))
        wait(for: [done], timeout: 5)
        XCTAssertTrue(engine.stoppingPIDs.isEmpty)
        return result
    }

    func testProcessOnSeveralPortsIsCountedOnce() {
        let engine = makeEngine()
        engine.activeProcesses = [proc(1, port: 3000), proc(1, port: 3001), proc(2, port: 4000)]
        XCTAssertEqual(engine.totalMemoryMB, 1000)
        XCTAssertEqual(engine.totalCPUPercent, 20)
    }

    func testStopReportsRealOutcome() {
        service.deniedPIDs = [2]
        service.stubbornPIDs = [3]
        let result = stop(makeEngine(), [proc(1, port: 1000), proc(2, port: 2000), proc(3, port: 3000), proc(4, port: 4000, killable: false)])
        XCTAssertEqual(result?.failed.map(\.pid), [4, 2])
        XCTAssertEqual(result?.stillRunning.map(\.pid), [3])
        XCTAssertEqual(service.killed, [1, 2, 3])
    }

    private func force(_ engine: PortMonitorEngine, _ stopped: PortMonitorEngine.StopResult) -> PortMonitorEngine.StopResult? {
        let done = expectation(description: "force")
        var result: PortMonitorEngine.StopResult?
        engine.forceStop(stopped, maxWait: 0.3) { result = $0; done.fulfill() }
        wait(for: [done], timeout: 5)
        return result
    }

    func testSecondStopRequestForSameProcessIsIgnored() {
        service.stubbornPIDs = [3]
        let engine = makeEngine()
        let done = expectation(description: "both")
        done.expectedFulfillmentCount = 2
        engine.stopProcesses([proc(3, port: 3000)], maxWait: 0.3) { XCTAssertEqual($0.stillRunning.count, 1); done.fulfill() }
        engine.stopProcesses([proc(3, port: 3000)], maxWait: 0.3) { XCTAssertTrue($0.isSuccess); done.fulfill() }
        wait(for: [done], timeout: 5)
        XCTAssertEqual(service.killed, [3])
        XCTAssertTrue(engine.stoppingPIDs.isEmpty)
    }

    func testForceStopOnlyTargetsProcessesThatIgnoredTheRequest() throws {
        service.stubbornPIDs = [3]
        service.startTimes = [1: 100, 3: 300]
        let engine = makeEngine()
        let stopped = try XCTUnwrap(stop(engine, [proc(1, port: 1000), proc(3, port: 3000)]))
        XCTAssertEqual(service.forced, [], "Zorla kapatma kendiliğinden yapılmamalı")
        XCTAssertEqual(force(engine, stopped)?.isSuccess, true)
        XCTAssertEqual(service.forced, [3])
    }

    func testForceStopRefusesReusedOrUnverifiablePID() throws {
        let engine = makeEngine()
        for later: UInt64? in [999, nil] {
            service.stubbornPIDs = [3]
            service.startTimes = [3: 300]
            let stopped = try XCTUnwrap(stop(engine, [proc(3, port: 3000)]))
            service.startTimes[3] = later
            XCTAssertEqual(force(engine, stopped)?.changed.map(\.pid), [3])
        }
        XCTAssertEqual(service.forced, [])
    }

    func testKillRuleNeverForces() {
        service.stubbornPIDs = [3]
        service.startTimes = [3: 300]
        let engine = makeEngine()
        let saved = UserDefaults.standard.object(forKey: "portguard.policyRules")
        defer { UserDefaults.standard.set(saved, forKey: "portguard.policyRules") }
        engine.policyRules = [PolicyRule(threshold: 400, action: .kill)]
        engine.evaluateRules(processes: [proc(3, port: 3000)])
        let settled = expectation(description: "settled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.5) { settled.fulfill() }
        wait(for: [settled], timeout: 8)
        XCTAssertEqual(service.killed, [3])
        XCTAssertEqual(service.forced, [])
    }

    func testReusedPIDIsNeverSignalled() {
        service.reusedPIDs = [1]
        let result = stop(makeEngine(), [proc(1, port: 3000)])
        XCTAssertEqual(result?.changed.map(\.pid), [1])
        XCTAssertEqual(service.killed, [])
    }

    func testRestartRefusesReusedPID() {
        service.reusedPIDs = [7]
        let done = expectation(description: "restart")
        makeEngine().restartProcess(proc(7, port: 3000)) { result in
            if case .failure(let error) = result { XCTAssertEqual(error, .processChanged) } else { XCTFail("başlatılmamalıydı") }
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        XCTAssertEqual(service.killed, [])
    }

    func testKillRuleOnProtectedProcessReportsFailureOnce() {
        let engine = makeEngine()
        let saved = UserDefaults.standard.object(forKey: "portguard.policyRules")
        defer { UserDefaults.standard.set(saved, forKey: "portguard.policyRules") }
        engine.policyRules = [PolicyRule(threshold: 400, action: .kill)]
        engine.notificationsEnabled = true
        let list = [proc(7, port: 3000, killable: false)]
        service.stubbornPIDs = [7]
        for _ in 0..<3 { engine.evaluateRules(processes: list) }
        let settled = expectation(description: "settled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { settled.fulfill() }
        wait(for: [settled], timeout: 2)
        XCTAssertEqual(notifications.bodies.count, 1)
        XCTAssertEqual(service.killed, [])
    }

    func testProjectPortsAreClassifiedByRealStatus() {
        func classify(_ occupied: [Int: PortOccupant]?) -> [[Int]] {
            service.occupied = occupied
            let engine = makeEngine()
            engine.scannedProject = ProjectPortInfo(projectURL: directory, projectName: "p", projectType: .node,
                                                    expectedPorts: [3000, 5000], sourceFile: "package.json")
            let loaded = expectation(description: "refresh")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { loaded.fulfill() }
            wait(for: [loaded], timeout: 2)
            return [engine.missingProjectPorts, engine.hiddenProjectPorts, engine.unknownProjectPorts]
        }
        XCTAssertEqual(classify([5000: PortOccupant(pid: 9, processName: "x")]), [[3000], [5000], []])
        XCTAssertEqual(classify(nil), [[], [], [3000, 5000]])
    }

    func testStopSignalsMultiPortProcessOnce() {
        let result = stop(makeEngine(), [proc(1, port: 3000), proc(1, port: 3001)])
        XCTAssertEqual(result?.isSuccess, true)
        XCTAssertEqual(service.killed, [1])
    }

    func testRuleActsOncePerProcess() {
        let engine = makeEngine()
        let killed = expectation(description: "kill")
        service.onKill = { killed.fulfill() }   // ikinci çağrı testi düşürür
        let saved = UserDefaults.standard.object(forKey: "portguard.policyRules")
        defer { UserDefaults.standard.set(saved, forKey: "portguard.policyRules") }
        engine.policyRules = [PolicyRule(threshold: 400, action: .alertKill)]
        engine.notificationsEnabled = true

        let list = [proc(1, port: 3000), proc(1, port: 3001)]
        for _ in 0..<3 { engine.evaluateRules(processes: list) }
        XCTAssertEqual(notifications.bodies.count, 1)
        XCTAssertEqual(engine.activeViolations.count, 1)
        wait(for: [killed], timeout: 2)

        // Süreç kapanıp aynı PID ile yeni bir süreç gelirse yeniden bildirilir.
        engine.policyRules = [PolicyRule(threshold: 400, action: .alert)]
        engine.evaluateRules(processes: list)
        engine.evaluateRules(processes: [])
        engine.evaluateRules(processes: list)
        XCTAssertEqual(notifications.bodies.count, 3)
    }

    func testRuleDoesNotRepeatWhenLiveProcessIsTemporarilyFilteredOut() {
        service.stubbornPIDs = [1]
        let engine = makeEngine()
        let saved = UserDefaults.standard.object(forKey: "portguard.policyRules")
        defer { UserDefaults.standard.set(saved, forKey: "portguard.policyRules") }
        engine.policyRules = [PolicyRule(threshold: 400, action: .alert)]
        engine.notificationsEnabled = true
        for list in [[proc(1, port: 3000)], [], [proc(1, port: 3000)]] { engine.evaluateRules(processes: list) }
        XCTAssertEqual(notifications.bodies.count, 1)
    }

    func testTruncatedDockerBackendStaysProtectedWhenPsFails() {
        let mock = MockCommandExecutor(mockLsofOutput: "H\ncom.docke 8156 me 1u IPv6 0x1 0t0 TCP *:5173 (LISTEN)")
        XCTAssertEqual(ProcessManager(commandExecutor: mock).fetchActivePorts(showOnlyDev: false).first?.isKillable, false)
    }

    func testOverlappingRefreshesAreCoalesced() {
        service.fetchDelay = 0.2
        let engine = makeEngine()              // init ilk yenilemeyi başlatır
        for _ in 0..<10 { engine.refreshData() }
        let settled = expectation(description: "settled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { settled.fulfill() }
        wait(for: [settled], timeout: 3)
        XCTAssertEqual(service.fetches, 2)
    }
}
