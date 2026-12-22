import Foundation

public protocol ProcessFetchingProtocol {
    func fetchActivePorts(showOnlyDev: Bool, customDevKeywords: [String]) -> [PortProcess]
    /// Filtreden bağımsız, tüm kullanıcılara ait dinlenen portlar. Okunamadıysa `nil` ("boş" anlamına gelmez).
    func fetchOccupiedPorts() -> [Int: PortOccupant]?
    func isRunning(pid: Int) -> Bool
    /// PID hâlâ aynı adlı sürece ait ve aynı portu dinliyorsa true (PID yeniden kullanımına karşı).
    func isSameProcess(_ process: PortProcess) -> Bool
    /// Sürecin başlangıç zamanı; PID'nin yeniden kullanılıp kullanılmadığını kesin olarak ayırır.
    func startTime(pid: Int) -> UInt64?
}

public protocol ProcessKillingProtocol {
    /// Sinyal gerçekten iletildiyse true.
    func killProcess(pid: Int) -> Bool
}

public protocol ProcessForceKillingProtocol {
    /// SIGKILL gönderir. Yalnızca SIGTERM sonuç vermediğinde ve kullanıcı ayrıca onayladığında çağrılmalı.
    func forceKillProcess(pid: Int) -> Bool
}

public typealias ProcessServiceProtocol = ProcessFetchingProtocol & ProcessKillingProtocol & ProcessForceKillingProtocol
