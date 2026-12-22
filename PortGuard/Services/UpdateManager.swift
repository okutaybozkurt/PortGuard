import Foundation

public struct GitHubRelease: Codable, Equatable {
    public let tag_name: String
    public let html_url: String
    public let name: String?
    public let body: String?

    public init(tag_name: String, html_url: String = "", name: String? = nil, body: String? = nil) {
        self.tag_name = tag_name
        self.html_url = html_url
        self.name = name
        self.body = body
    }
}

public final class UpdateManager: ObservableObject {
    public static let shared = UpdateManager()
    public static let downloadURL = URL(string: "https://github.com/okutaybozkurt/PortGuard/releases/latest")!

    private static let apiURL = URL(string: "https://api.github.com/repos/okutaybozkurt/PortGuard/releases/latest")!
    private static let autoChecksKey = "automaticUpdateChecks"
    private static let lastCheckKey = "lastUpdateCheckDate"
    private static let lastReleaseKey = "lastKnownUpdateRelease"
    private static let skippedVersionKey = "skippedUpdateVersion"
    private static let checkInterval: TimeInterval = 24 * 60 * 60
    private static let turkishSectionMarker = "## 🇹🇷 Türkçe"

    public typealias FetchHandler = (@escaping (Result<Data, Error>) -> Void) -> Void

    @Published public var isChecking: Bool = false
    @Published public var updateMessage: String = ""
    @Published public var updateAvailable: Bool = false
    @Published public private(set) var automaticChecks: Bool?
    @Published public private(set) var pendingUpdate: GitHubRelease?

    private let defaults: UserDefaults
    private let versionOverride: String?
    private let fetch: FetchHandler

    public var currentVersion: String {
        versionOverride ?? (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0")
    }

    public init(
        defaults: UserDefaults = .standard,
        currentVersion: String? = nil,
        fetch: FetchHandler? = nil
    ) {
        self.defaults = defaults
        self.versionOverride = currentVersion
        self.fetch = fetch ?? Self.defaultFetch

        if defaults.object(forKey: Self.autoChecksKey) != nil {
            self.automaticChecks = defaults.bool(forKey: Self.autoChecksKey)
        } else {
            self.automaticChecks = nil
        }

        // Son bilinen sürümü kurulu sürüm ve atlama kaydıyla yeniden değerlendir
        if let data = defaults.data(forKey: Self.lastReleaseKey),
           let saved = try? JSONDecoder().decode(GitHubRelease.self, from: data) {
            self.pendingUpdate = eligibleUpdate(from: saved)
        }
    }

    /// Otomatik güncelleme iznini kaydeder.
    public func setAutomaticChecks(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.autoChecksKey)
        automaticChecks = enabled
    }

    /// İzin verilmişse ve son denemeden 24 saat geçtiyse sessizce kontrol eder.
    public func checkAutomaticallyIfNeeded(now: Date = Date()) {
        guard automaticChecks == true else { return }

        if let lastCheck = defaults.object(forKey: Self.lastCheckKey) as? Date {
            let elapsed = now.timeIntervalSince(lastCheck)
            // Sistem saati geriye alınmışsa (elapsed < 0) yine kontrol et
            if elapsed >= 0 && elapsed < Self.checkInterval {
                return
            }
        }

        // Hata durumunda tekrar tekrar istek atmamak için zamanı önce kaydet
        defaults.set(now, forKey: Self.lastCheckKey)

        fetch { [weak self] result in
            guard let self = self,
                  case .success(let data) = result,
                  let release = try? JSONDecoder().decode(GitHubRelease.self, from: data) else {
                return
            }
            self.onMain {
                self.recordRelease(release)
            }
        }
    }

    /// Bekleyen güncellemeyi atlanan olarak işaretler; daha yenisi çıkana kadar gizlenir.
    public func skipPendingUpdate() {
        guard let release = pendingUpdate else { return }
        defaults.set(Self.cleanVersion(release.tag_name), forKey: Self.skippedVersionKey)
        pendingUpdate = nil
    }

    /// Ayarlar ekranından elle güncelleme kontrolü.
    public func checkForUpdates(lang: String = "tr") {
        let checking  = lang == "tr" ? "Güncellemeler kontrol ediliyor..." : "Checking for updates..."
        let errorMsg  = lang == "tr" ? "Bağlantı hatası." : "Connection error."
        let noData    = lang == "tr" ? "Veri alınamadı." : "No data received."
        let upToDate  = lang == "tr" ? "En güncel sürümü kullanıyorsunuz." : "You're up to date."
        let parseFail = lang == "tr" ? "Güncelleme bilgisi okunamadı." : "Could not parse update info."

        onMain {
            self.isChecking = true
            self.updateMessage = checking
            self.updateAvailable = false
        }

        fetch { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                self.isChecking = false

                switch result {
                case .failure(let error):
                    if (error as? URLError)?.code == .zeroByteResource {
                        self.updateMessage = noData
                    } else {
                        self.updateMessage = errorMsg
                    }
                case .success(let data):
                    do {
                        let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
                        let latestVersion = Self.cleanVersion(release.tag_name)
                        self.recordRelease(release)

                        if Self.isNewer(latestVersion, than: self.currentVersion) {
                            self.updateMessage = lang == "tr"
                                ? "Yeni sürüm v\(latestVersion) mevcut — indirmek için tıklayın."
                                : "v\(latestVersion) available — click to download."
                            self.updateAvailable = true
                        } else {
                            self.updateMessage = upToDate
                            self.updateAvailable = false
                        }
                    } catch {
                        self.updateMessage = parseFail
                    }
                }
            }
        }
    }

    /// Sürüm notundan istenen dile ait bölümü ayıklar.
    public static func notes(from body: String, language: String) -> String {
        guard let range = body.range(of: turkishSectionMarker) else {
            return body.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if language == "tr" {
            return body[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var english = String(body[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        if english.hasSuffix("---") {
            english = String(english.dropLast(3)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return english
    }

    /// Baştaki "v" ön ekini temizler.
    public static func cleanVersion(_ tag: String) -> String {
        let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            return String(trimmed.dropFirst())
        }
        return trimmed
    }

    /// Sondaki ".0" bileşenlerini eşitleyip sayısal sürüm karşılaştırması yapar.
    public static func compareVersions(_ lhs: String, _ rhs: String) -> ComparisonResult {
        stripTrailingZeros(cleanVersion(lhs)).compare(stripTrailingZeros(cleanVersion(rhs)), options: .numeric)
    }

    public static func isNewer(_ candidate: String, than current: String) -> Bool {
        compareVersions(candidate, current) == .orderedDescending
    }

    private static func stripTrailingZeros(_ version: String) -> String {
        var parts = version.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        while parts.count > 1, parts.last == "0" {
            parts.removeLast()
        }
        return parts.joined(separator: ".")
    }

    private func recordRelease(_ release: GitHubRelease) {
        if let encoded = try? JSONEncoder().encode(release) {
            defaults.set(encoded, forKey: Self.lastReleaseKey)
        }
        pendingUpdate = eligibleUpdate(from: release)
    }

    private func eligibleUpdate(from release: GitHubRelease) -> GitHubRelease? {
        guard Self.isNewer(release.tag_name, than: currentVersion) else { return nil }
        if let skipped = defaults.string(forKey: Self.skippedVersionKey),
           Self.compareVersions(release.tag_name, skipped) != .orderedDescending {
            return nil
        }
        return release
    }

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    private static func defaultFetch(_ completion: @escaping (Result<Data, Error>) -> Void) {
        var request = URLRequest(url: apiURL)
        request.setValue("PortGuard-MacApp", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10

        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                completion(.failure(URLError(.badServerResponse)))
                return
            }
            guard let data = data else {
                completion(.failure(URLError(.zeroByteResource)))
                return
            }
            completion(.success(data))
        }.resume()
    }
}
