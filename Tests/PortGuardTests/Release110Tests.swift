import XCTest
@testable import PortGuard

final class ProjectNameResolverTests: XCTestCase {
    private func name(_ path: String) -> String? { ProjectNameResolver(home: "/Users/me").name(for: path) }

    func testUsesFolderName() {
        XCTAssertEqual(name("/Users/me/my-shop"), "my-shop")
        XCTAssertEqual(name("/Users/me/Desktop/dükkan"), "dükkan")
        XCTAssertEqual(name("/Users/me/work/client-x/blog-api"), "blog-api")
        XCTAssertEqual(name("/Volumes/SSD/my-shop"), "my-shop")
    }

    func testGenericFoldersIncludeTheProject() {
        XCTAssertEqual(name("/Users/me/my-shop/apps/web"), "my-shop/web")
        XCTAssertEqual(name("/Users/me/Desktop/my-shop/server"), "my-shop/server")
        XCTAssertEqual(name("/Users/me/Desktop/web"), "web")
    }

    func testBuildFoldersAreSkipped() {
        XCTAssertEqual(name("/Users/me/my-shop/src"), "my-shop")
        XCTAssertEqual(name("/Users/me/my-shop/server/dist"), "my-shop/server")
    }

    func testNonProjectLocationsHaveNoName() {
        for path in ["/", "/Users/me", "/Users/me/Desktop", "/Users/me/Library/Application Support/X", "/Users/me/.vscode/ext",
                     "/Users/me/Apps/X.app/Contents", "/opt/homebrew/var/postgresql@16", "/Users/melek/shop", "/Volumes/SSD", "",
                     "/Volumes/Backup/System/Library/CoreServices", "/Volumes/Backup/Users/me/Library/Application Support/X",
                     "/Volumes/Backup/Users/alice", "/Volumes/Backup/opt/homebrew/var/postgresql@16", "/Users/me/X.APP/Contents"] {
            XCTAssertNil(name(path), path)
        }
    }
}

final class ProjectNameInListTests: XCTestCase {
    func testTwoNodeProjectsAreDistinguishableAndSearchable() {
        let executor = MockCommandExecutor(mockLsofOutput: """
        COMMAND PID USER FD TYPE DEVICE SIZE NODE NAME
        node 10 me 1u IPv4 0x1 0t0 TCP *:3000 (LISTEN)
        node 11 me 1u IPv4 0x1 0t0 TCP *:3001 (LISTEN)
        node 12 me 1u IPv4 0x1 0t0 TCP *:3002 (LISTEN)
        """)
        let folders = [10: NSHomeDirectory() + "/my-shop", 11: NSHomeDirectory() + "/blog/api"]
        let list = ProcessManager(commandExecutor: executor, dockerService: DockerService(executor: executor),
                                  workingDirectory: { folders[$0] }).fetchActivePorts()
        XCTAssertEqual(list.map(\.displayName), ["node · my-shop", "node · blog/api", "node"])
        XCTAssertEqual(QuickSearchLogic.filter(list, query: "SHOP").map(\.port), [3000])
    }
}

final class AgentVisibilityTests: XCTestCase {
    func testCodingAgentsAreShownByDefault() {
        let filter = DevProcessFilter()
        for name in ["claude", "codex", "gemini"] { XCTAssertTrue(filter.isDevProcess(command: name), name) }
    }

    func testProcessTitlesAreReadable() {
        XCTAssertEqual(ProcessManager.processName(fromCommand: "/opt/homebrew/bin/node"), "node")
        XCTAssertEqual(ProcessManager.processName(fromCommand: "claude"), "claude")
        XCTAssertEqual(ProcessManager.processName(fromCommand: "nginx: master process nginx -p /srv/stack"), "nginx")
        XCTAssertEqual(ProcessManager.processName(fromCommand: "php-fpm: master process (/etc/php/fpm.conf)"), "php-fpm")
        XCTAssertEqual(ProcessManager.processName(fromCommand: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"), "Google Chrome")
    }
}

/// Gerçek bir süreçle uçtan uca: SIGTERM gelince portu bırakıp kapanmayan süreç.
final class ForceStopEndToEndTests: XCTestCase {
    func testStubbornProcessIsStoppedOnlyByForce() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("dükkan-\(UUID().uuidString)")
        let history = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { for url in [folder, history] { try? FileManager.default.removeItem(at: url) } }

        let port = 48741
        let script = "use IO::Socket::INET; my $s=IO::Socket::INET->new(Listen=>1,LocalAddr=>'127.0.0.1',LocalPort=>\(port),ReuseAddr=>1) or die; $SIG{TERM}=sub{close $s}; sleep 1 while 1;"
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        task.arguments = ["-e", script]
        task.currentDirectoryURL = folder
        try task.run()
        defer { if task.isRunning { kill(task.processIdentifier, SIGKILL) } }
        let pid = Int(task.processIdentifier)

        XCTAssertTrue(try XCTUnwrap(SystemProcess.workingDirectory(pid: pid)).contains("dükkan-"))

        let manager = ProcessManager()
        var found: PortProcess?
        let deadline = Date().addingTimeInterval(5)
        while found == nil, Date() < deadline {
            found = manager.fetchActivePorts(showOnlyDev: false).first { $0.port == port && $0.pid == pid }
        }
        let target = try XCTUnwrap(found)
        let engine = PortMonitorEngine(processService: manager, notificationService: SilentNotifications(),
                                       historyStore: HistoryStore(directory: history))
        // Kayıtlı bir kural, testin başlatmadığı gerçek süreçlere dokunmasın (ilk yenileme henüz işlenmedi).
        let saved = UserDefaults.standard.object(forKey: "portguard.policyRules")
        defer { UserDefaults.standard.set(saved, forKey: "portguard.policyRules") }
        engine.policyRules = []

        let stopped = expectation(description: "term")
        var result = PortMonitorEngine.StopResult()
        engine.stopProcesses([target], maxWait: 1) { result = $0; stopped.fulfill() }
        wait(for: [stopped], timeout: 10)
        XCTAssertEqual(result.stillRunning.map(\.pid), [pid])

        let forced = expectation(description: "kill")
        engine.forceStop(result) { XCTAssertTrue($0.isSuccess); forced.fulfill() }
        wait(for: [forced], timeout: 10)
        XCTAssertFalse(manager.isRunning(pid: pid))
    }
}

private final class SilentNotifications: NotificationServiceProtocol {
    func requestAuthorization() {}
    func checkAndNotifyHighMemory(processes: [PortProcess], thresholdMB: Double, language: String) {}
    func notify(title: String, body: String) {}
}
