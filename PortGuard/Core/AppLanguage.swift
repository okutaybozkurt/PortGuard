import Foundation

public enum AppLanguage {
    public static let defaultsKey = "appLanguage"

    /// Kullanıcı dil seçmediyse macOS dili: Türkçe ise "tr", aksi halde "en".
    public static func systemDefault(preferred: [String] = Locale.preferredLanguages) -> String {
        preferred.first?.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first == "tr" ? "tr" : "en"
    }

    public static var current: String {
        UserDefaults.standard.string(forKey: defaultsKey) ?? systemDefault()
    }
}
