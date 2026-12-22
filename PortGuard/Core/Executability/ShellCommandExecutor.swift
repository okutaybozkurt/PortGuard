import Foundation

public final class ShellCommandExecutor: CommandExecutorProtocol {
    private let timeout: TimeInterval

    public init(timeout: TimeInterval = 10) {
        self.timeout = timeout
    }

    public func runCommand(executable: String, arguments: [String]) -> String {
        run(executable, arguments)?.output ?? ""
    }

    public func runChecked(executable: String, arguments: [String]) -> String? {
        guard let result = run(executable, arguments), result.status == 0 else { return nil }
        return result.output
    }

    public func runStatus(executable: String, arguments: [String]) -> Int32 {
        run(executable, arguments)?.status ?? -1
    }

    private final class Result: @unchecked Sendable {
        var data = Data()
    }

    /// Takılan bir komut (ör. yanıt vermeyen Docker) yenilemeyi kilitlemesin diye süre dolunca sonlandırılır.
    private func run(_ executable: String, _ arguments: [String]) -> (output: String, status: Int32)? {
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: executable)
        task.arguments = arguments
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice

        let exited = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in exited.signal() }
        do { try task.run() } catch { return nil }

        let result = Result()
        let finishedReading = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            result.data = pipe.fileHandleForReading.readDataToEndOfFile()
            finishedReading.signal()
        }

        let deadline = DispatchTime.now() + timeout
        guard finishedReading.wait(timeout: deadline) == .success,
              exited.wait(timeout: deadline) == .success else {
            if task.isRunning { kill(task.processIdentifier, SIGKILL) }
            return nil
        }
        return (String(decoding: result.data, as: UTF8.self), task.terminationStatus)
    }
}
