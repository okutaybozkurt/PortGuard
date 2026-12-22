import Foundation

public protocol CommandExecutorProtocol: Sendable {
    func runCommand(executable: String, arguments: [String]) -> String
    /// Yalnızca komut başarıyla (çıkış kodu 0) tamamlandıysa çıktısını döner; kısmi çıktı `nil` olur.
    func runChecked(executable: String, arguments: [String]) -> String?
    /// Komutun çıkış kodunu döner (0 = başarı); başlatılamazsa veya zaman aşımında -1.
    func runStatus(executable: String, arguments: [String]) -> Int32
}
