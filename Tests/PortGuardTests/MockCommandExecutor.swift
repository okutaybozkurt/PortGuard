import Foundation
import PortGuard

public final class MockCommandExecutor: CommandExecutorProtocol, @unchecked Sendable {
    public var mockLsofOutput: String = ""
    public var mockPsOutput: String = ""
    public var mockPsCommandOutput: String = ""
    public var mockNetstatOutput: String = ""
    public var mockPsUserOutput: String = ""
    public var mockStatus: Int32 = 0

    /// Records every invocation so tests can assert exactly what would have hit the real shell.
    public private(set) var invocations: [(executable: String, arguments: [String])] = []

    public init(mockLsofOutput: String = "", mockPsOutput: String = "", mockPsCommandOutput: String = "") {
        self.mockLsofOutput = mockLsofOutput
        self.mockPsOutput = mockPsOutput
        self.mockPsCommandOutput = mockPsCommandOutput
    }

    public func runCommand(executable: String, arguments: [String]) -> String {
        invocations.append((executable, arguments))

        if executable.contains("netstat") {
            return mockNetstatOutput
        } else if arguments.contains("pid=,user=") {
            return mockPsUserOutput
        } else if executable.contains("lsof") {
            return mockLsofOutput
        } else if executable.contains("ps") {
            // ProcessManager makes two distinct `ps` calls: one for %cpu/rss/etime metrics,
            // one for the untruncated command name (`comm=`). Route by the requested fields
            // so each test's mocked output lands on the call it's meant for.
            if arguments.contains(where: { $0.contains("comm=") }) {
                return mockPsCommandOutput
            }
            return mockPsOutput
        } else {
            return "SUCCESS"
        }
    }

    public func runChecked(executable: String, arguments: [String]) -> String? {
        let output = runCommand(executable: executable, arguments: arguments)
        return mockStatus == 0 ? output : nil
    }

    public func runStatus(executable: String, arguments: [String]) -> Int32 {
        invocations.append((executable, arguments))
        return mockStatus
    }
}
