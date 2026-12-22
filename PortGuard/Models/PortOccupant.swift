import Foundation

/// Bir portu dinleyen süreç; sahibi okunamıyorsa alanlar `nil`.
public struct PortOccupant: Equatable {
    public let pid: Int?
    public let processName: String?

    public init(pid: Int?, processName: String?) {
        self.pid = pid
        self.processName = processName
    }

    public func summary(language: String) -> String {
        guard let name = processName else { return "Sahibi okunamayan bir süreç kullanıyor".localized(language: language) }
        return pid.map { "\(name) (PID \($0))" } ?? name
    }
}
