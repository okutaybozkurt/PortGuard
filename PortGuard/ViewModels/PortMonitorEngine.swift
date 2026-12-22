import Foundation
import Combine
import SwiftUI
import AppKit

public enum SortOption: String, CaseIterable, Identifiable {
    case memoryDescending = "RAM (Yüksek > Düşük)"
    case memoryAscending  = "RAM (Düşük > Yüksek)"
    case cpuDescending    = "CPU (Yüksek > Düşük)"
    case portAscending    = "Port (Küçük > Büyük)"
    case processName      = "Süreç Adı"

    public var id: String { rawValue }
}

/// App ve AppDelegate'in aynı engine örneğini paylaşması için köprü.
public enum AppEngineHolder {
    public static let engine = PortMonitorEngine()
}

public final class PortMonitorEngine: ObservableObject {

    // MARK: - Mevcut Published Vars

    @Published public var activeProcesses: [PortProcess] = []
    @Published public var searchText: String = ""
    @Published public var sortOption: SortOption = .memoryDescending
    @Published public var filterDevOnly: Bool = UserDefaults.standard.object(forKey: "filterDevOnly") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(filterDevOnly, forKey: "filterDevOnly")
            refreshData()
        }
    }
    @Published public var refreshInterval: Double = UserDefaults.standard.object(forKey: "refreshInterval") as? Double ?? 5.0 {
        didSet {
            UserDefaults.standard.set(refreshInterval, forKey: "refreshInterval")
            restartTimer()
        }
    }
    @Published public var memoryAlertThresholdMB: Double = UserDefaults.standard.object(forKey: "memoryAlertThresholdMB") as? Double ?? 1024.0 {
        didSet {
            UserDefaults.standard.set(memoryAlertThresholdMB, forKey: "memoryAlertThresholdMB")
        }
    }
    @Published public var notificationsEnabled: Bool = UserDefaults.standard.object(forKey: "notificationsEnabled") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(notificationsEnabled, forKey: "notificationsEnabled")
        }
    }
    @Published public var showInDock: Bool = UserDefaults.standard.object(forKey: "showInDock") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(showInDock, forKey: "showInDock")
            updateActivationPolicy()
        }
    }
    @Published public var customDevKeywordsInput: String = UserDefaults.standard.string(forKey: "customDevKeywordsInput") ?? "" {
        didSet {
            UserDefaults.standard.set(customDevKeywordsInput, forKey: "customDevKeywordsInput")
            refreshData()
        }
    }
    @Published public var selectedTheme: AppTheme = AppTheme(rawValue: UserDefaults.standard.string(forKey: "selectedTheme") ?? "") ?? .system {
        didSet {
            UserDefaults.standard.set(selectedTheme.rawValue, forKey: "selectedTheme")
        }
    }
    @Published public var appLanguage: String = AppLanguage.current {
        didSet {
            UserDefaults.standard.set(appLanguage, forKey: AppLanguage.defaultsKey)
        }
    }
    @Published public var lastUpdated: Date = Date()
    /// Filtreden bağımsız, tüm dinlenen portlar. Henüz okunamadıysa nil.
    /// Durdurma sonucu beklenen süreçler; satırda ilerleme göstergesi çıkar.
    @Published public private(set) var stoppingPIDs: Set<Int> = []
    @Published public private(set) var occupiedPorts: [Int: PortOccupant]?

    // MARK: - Özellik 1: Network Activity (ESTABLISHED)

    @Published public var networkConnections: [NetworkConnection] = []

    // MARK: - Özellik 2: Pinned Ports

    @Published public var pinnedPorts: Set<Int> = {
        let saved = UserDefaults.standard.array(forKey: "pinnedPorts") as? [Int] ?? []
        return Set(saved)
    }() {
        didSet {
            UserDefaults.standard.set(Array(pinnedPorts), forKey: "pinnedPorts")
        }
    }

    /// Pinned ports that are NOT currently active (ghost rows)
    public var ghostPinnedPorts: [Int] {
        let activePorts = Set(activeProcesses.map(\.port))
        return pinnedPorts.subtracting(activePorts).sorted()
    }

    public func togglePin(port: Int) {
        if pinnedPorts.contains(port) {
            pinnedPorts.remove(port)
        } else {
            pinnedPorts.insert(port)
        }
    }

    // MARK: - Özellik 4: Conflict Predictor

    /// If searchText is a port number, returns the process occupying that port (if any).
    public var portConflictProcess: PortProcess? {
        guard let port = Int(searchText.trimmingCharacters(in: .whitespaces)),
              port > 0 && port <= 65535 else { return nil }
        return activeProcesses.first(where: { $0.port == port })
    }

    /// Aranan metin port numarasıysa portun gerçek durumu; bilinmiyorsa nil.
    public var searchedPortStatus: (port: Int, status: QuickSearchLogic.PortStatus)? {
        guard let port = QuickSearchLogic.port(from: searchText),
              let status = QuickSearchLogic.status(of: port, in: activeProcesses, occupied: occupiedPorts) else { return nil }
        return (port, status)
    }

    // MARK: - Özellik 5: Project Scanner

    @Published public var scannedProject: ProjectPortInfo? = nil

    /// Scan a project directory asynchronously.
    public func scanProject(at url: URL) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = ProjectScanner.shared.scan(projectURL: url)
            DispatchQueue.main.async {
                self?.scannedProject = result
            }
        }
    }

    public func clearScannedProject() {
        scannedProject = nil
    }

    /// Ports expected by the scanned project that are NOT currently active.
    public var missingProjectPorts: [Int] {
        unlistedProjectPorts.filter { occupiedPorts != nil && occupiedPorts?[$0] == nil }
    }

    /// Projenin beklediği, dolu olduğu halde filtre nedeniyle listede görünmeyen portlar.
    public var hiddenProjectPorts: [Int] {
        unlistedProjectPorts.filter { occupiedPorts?[$0] != nil }
    }

    /// Port listesi okunamadığı için durumu bilinmeyen portlar.
    public var unknownProjectPorts: [Int] {
        occupiedPorts == nil ? unlistedProjectPorts : []
    }

    private var unlistedProjectPorts: [Int] {
        guard let project = scannedProject else { return [] }
        let activePorts = Set(activeProcesses.map(\.port))
        return project.expectedPorts.filter { !activePorts.contains($0) }
    }

    /// Ports expected by the scanned project that ARE currently active.
    public var matchingProjectPorts: [PortProcess] {
        guard let project = scannedProject else { return [] }
        let expected = Set(project.expectedPorts)
        return activeProcesses.filter { expected.contains($0.port) }
    }

    // MARK: - Özellik 6: History

    private let historyStore: HistoryStore

    @Published public var recentHistory: [Date: [PortSnapshot]] = [:]
    @Published public var historyDaysToShow: Int = 7

    public func loadHistory() {
        let days = historyDaysToShow
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let history = self.historyStore.loadRecent(days: days)
            DispatchQueue.main.async { self.recentHistory = history }
        }
    }

    // MARK: - Özellik 8: Rule Engine

    @Published public var policyRules: [PolicyRule] = [] {
        didSet { RuleEngine.shared.saveRules(policyRules) }
    }
    @Published public var activeViolations: [RuleViolation] = []

    public func addRule(_ rule: PolicyRule) {
        policyRules.append(rule)
    }

    public func removeRule(at offsets: IndexSet) {
        policyRules.remove(atOffsets: offsets)
    }

    public func updateRule(_ rule: PolicyRule) {
        if let idx = policyRules.firstIndex(where: { $0.id == rule.id }) {
            policyRules[idx] = rule
        }
    }

    /// Bir kural aynı süreç için yalnızca bir kez işlem yapar; süreç kapanınca kaydı silinir.
    private struct HandledViolation: Hashable {
        let ruleID: UUID
        let action: PolicyRule.RuleAction
        let pid: Int
    }
    private var handledViolations: Set<HandledViolation> = []

    /// Ana thread'de çağrılmalı.
    func evaluateRules(processes: [PortProcess]) {
        let violations = RuleEngine.shared.evaluate(processes: processes, rules: policyRules)
        activeViolations = violations

        // Filtre nedeniyle listeden çıkan ama hâlâ çalışan süreçlerin kaydı korunur.
        let pids = Set(processes.map(\.pid))
        handledViolations = handledViolations.filter { pids.contains($0.pid) || processService.isRunning(pid: $0.pid) }

        for violation in violations {
            let key = HandledViolation(ruleID: violation.rule.id, action: violation.rule.action, pid: violation.process.pid)
            guard handledViolations.insert(key).inserted else { continue }

            // Korunan süreçler durdurulmaz; stopProcesses bunu başarısızlık olarak bildirir.
            if violation.rule.action != .alert {
                stopProcesses([violation.process]) { [weak self] result in
                    guard let self = self, !result.isSuccess, self.notificationsEnabled else { return }
                    self.notificationService.notify(
                        title: "Süreç durdurulamadı".localized(language: self.appLanguage),
                        body: violation.description(language: self.appLanguage)
                    )
                }
            }
            if notificationsEnabled, violation.rule.action != .kill {
                notificationService.notify(
                    title: "PortGuard — Kural İhlali".localized(language: appLanguage),
                    body: violation.description(language: appLanguage)
                )
            }
        }
    }

    // MARK: - Computed Properties

    public var customKeywordsList: [String] {
        customDevKeywordsInput
            .components(separatedBy: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    public var filteredProcesses: [PortProcess] {
        var result = activeProcesses

        if !searchText.trimmingCharacters(in: .whitespaces).isEmpty {
            let query = searchText.trimmingCharacters(in: .whitespaces).lowercased()
            result = result.filter { proc in
                proc.matches(query) || proc.user.lowercased().contains(query)
            }
        }

        // Özellik 2: Pinned ports come first, then apply sort
        result.sort { a, b in
            let aPinned = pinnedPorts.contains(a.port)
            let bPinned = pinnedPorts.contains(b.port)
            if aPinned != bPinned { return aPinned }

            switch sortOption {
            case .memoryDescending: return a.memoryMB > b.memoryMB
            case .memoryAscending:  return a.memoryMB < b.memoryMB
            case .cpuDescending:    return a.cpuPercent > b.cpuPercent
            case .portAscending:    return a.port < b.port
            case .processName:      return a.processName.lowercased() < b.processName.lowercased()
            }
        }

        return result
    }

    /// Birden çok port dinleyen süreç bir kez sayılır.
    private var uniqueProcesses: [PortProcess] {
        var seen = Set<Int>()
        return activeProcesses.filter { seen.insert($0.pid).inserted }
    }

    public var totalMemoryMB: Double {
        uniqueProcesses.reduce(0.0) { $0 + $1.memoryMB }
    }

    public var totalCPUPercent: Double {
        uniqueProcesses.reduce(0.0) { $0 + $1.cpuPercent }
    }

    public var formattedTotalMemory: String {
        let total = totalMemoryMB
        if total >= 1024 {
            return String(format: "%.2f GB", total / 1024.0)
        } else {
            return String(format: "%.1f MB", total)
        }
    }

    public var highestMemoryProcess: PortProcess? {
        activeProcesses.max(by: { $0.memoryMB < $1.memoryMB })
    }

    // MARK: - Private State

    private var timer: Timer?
    private var lastRefresh = Date.distantPast
    private var lastHistoryWrite = Date.distantPast
    private var lastHistoryPurge = Date.distantPast
    /// Geçmiş ekranının gösterebildiği en uzun aralık.
    private let historyRetentionDays = 14
    private var isRefreshing = false
    private var refreshRequested = false
    /// Arka plandayken (görünür pencere yok) en az bu kadar saniyede bir yenile.
    private let backgroundInterval: TimeInterval = 20
    private let processService: ProcessServiceProtocol
    private let notificationService: NotificationServiceProtocol
    private let detailProvider: ProcessDetailProviding
    private let restarter: ProcessRestarting

    // MARK: - Init

    public init(
        processService: ProcessServiceProtocol = ProcessManager.shared,
        notificationService: NotificationServiceProtocol = NotificationManager.shared,
        detailProvider: ProcessDetailProviding? = nil,
        restarter: ProcessRestarting? = nil,
        historyStore: HistoryStore = .shared
    ) {
        self.historyStore = historyStore
        self.processService = processService
        self.notificationService = notificationService
        let detailService = ProcessDetailService()
        let provider = detailProvider ?? detailService
        self.detailProvider = provider
        self.restarter = restarter ?? ProcessRestarter(
            detailProvider: provider,
            killer: processService,
            portChecker: detailService
        )

        self.policyRules = RuleEngine.shared.loadRules()
        self.notificationService.requestAuthorization()
        refreshData()
        startTimer()
    }

    deinit {
        stopTimer()
    }

    // MARK: - Refresh

    /// Pencere veya popover görünürken true. Aksi halde yenileme seyrekleşir, bağlantı taraması atlanır.
    private var isForeground: Bool {
        NSApplication.shared.isActive || NSApplication.shared.windows.contains { $0.isVisible && $0.canBecomeKey }
    }

    /// Ana thread'de çağrılmalı. Süren bir yenileme varsa yenisi üst üste binmez, bitince bir kez daha çalışır.
    public func refreshData() {
        guard !isRefreshing else { refreshRequested = true; return }
        isRefreshing = true

        let foreground = isForeground
        let devOnly = filterDevOnly
        let keywords = customKeywordsList
        let previousConnections = networkConnections
        let now = Date()
        lastRefresh = now
        let writeHistory = now.timeIntervalSince(lastHistoryWrite) >= 60
        if writeHistory { lastHistoryWrite = now }
        let purgeHistory = !Calendar.current.isDate(now, inSameDayAs: lastHistoryPurge)
        if purgeHistory { lastHistoryPurge = now }

        DispatchQueue.global(qos: foreground ? .userInitiated : .utility).async { [weak self] in
            guard let self = self else { return }
            let processes = self.processService.fetchActivePorts(showOnlyDev: devOnly, customDevKeywords: keywords)
            let occupied = self.processService.fetchOccupiedPorts()

            // Özellik 1: ESTABLISHED connections (only when using real ProcessManager)
            var connections = previousConnections
            if foreground {
                connections = (self.processService as? ProcessManager)?.fetchEstablishedConnections() ?? []
            }

            if writeHistory { self.historyStore.append(snapshot: PortSnapshot(processes: processes)) }
            if purgeHistory { self.historyStore.purge(keepingDays: self.historyRetentionDays) }

            DispatchQueue.main.async {
                self.activeProcesses = processes
                self.occupiedPorts = occupied
                self.networkConnections = connections
                self.lastUpdated = Date()

                if self.notificationsEnabled {
                    self.notificationService.checkAndNotifyHighMemory(
                        processes: processes,
                        thresholdMB: self.memoryAlertThresholdMB,
                        language: self.appLanguage
                    )
                }

                // Özellik 8: Evaluate rules after each refresh
                self.evaluateRules(processes: processes)

                self.isRefreshing = false
                if self.refreshRequested {
                    self.refreshRequested = false
                    self.refreshData()
                }
            }
        }
    }

    // MARK: - Kill

    public struct StopResult: Equatable {
        /// Sinyal iletilemedi (yetki yok veya süreç bulunamadı).
        public var failed: [PortProcess] = []
        /// Onaydan sonra PID başka bir sürece geçmiş veya port bırakılmış; sinyal gönderilmedi.
        public var changed: [PortProcess] = []
        /// Sinyal iletildi ama süreç bekleme süresinde kapanmadı.
        public var stillRunning: [PortProcess] = []
        /// `stillRunning` süreçlerinin SIGTERM öncesi başlangıç zamanları; zorla kapatmada kimlik doğrular.
        public var startTimes: [Int: UInt64] = [:]
        public var isSuccess: Bool { failed.isEmpty && changed.isEmpty && stillRunning.isEmpty }
    }

    /// SIGTERM gönderir ve süreçlerin gerçekten kapanmasını bekler. `completion` ana thread'de çağrılır.
    public func stopProcesses(_ processes: [PortProcess], maxWait: TimeInterval = 5,
                              completion: @escaping (StopResult) -> Void) {
        // Second guard beyond the UI hiding the kill button — a shared proxy process
        // (e.g. Docker Desktop's com.docker.backend) must never be killable from any code path.
        var seen = Set<Int>()
        // Zaten durdurulmakta olan sürece ikinci istek gönderilmez.
        let targets = processes.filter { $0.isKillable && !stoppingPIDs.contains($0.pid) && seen.insert($0.pid).inserted }
        let protected = processes.filter { !$0.isKillable }
        let targetPIDs = Set(targets.map(\.pid))
        stoppingPIDs.formUnion(targetPIDs)

        let service = processService
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var result = StopResult(failed: protected)
            var pending: [PortProcess] = []
            for target in targets {
                guard service.isSameProcess(target) else {
                    if service.isRunning(pid: target.pid) { result.changed.append(target) }
                    continue
                }
                let startTime = service.startTime(pid: target.pid)
                if service.killProcess(pid: target.pid) {
                    pending.append(target)
                    result.startTimes[target.pid] = startTime
                } else if service.isRunning(pid: target.pid) {
                    result.failed.append(target)
                }
            }
            result.stillRunning = Self.waitForExit(pending, service: service, maxWait: maxWait)

            DispatchQueue.main.async {
                self?.stoppingPIDs.subtract(targetPIDs)
                self?.refreshData()
                completion(result)
            }
        }
    }

    /// SIGTERM'e rağmen kapanmayan süreçleri SIGKILL ile kapatır. Yalnızca kullanıcı ayrıca onayladığında çağrılmalı.
    /// Kapanırken port bırakılmış olabileceğinden kimlik, portla değil başlangıç zamanıyla doğrulanır.
    public func forceStop(_ stopped: StopResult, maxWait: TimeInterval = 2,
                          completion: @escaping (StopResult) -> Void) {
        let targets = stopped.stillRunning.filter(\.isKillable)
        let service = processService
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var result = StopResult()
            var pending: [PortProcess] = []
            for target in targets where service.isRunning(pid: target.pid) {
                guard let expected = stopped.startTimes[target.pid], service.startTime(pid: target.pid) == expected else {
                    result.changed.append(target)
                    continue
                }
                if service.forceKillProcess(pid: target.pid) {
                    pending.append(target)
                } else if service.isRunning(pid: target.pid) {
                    result.failed.append(target)
                }
            }
            result.stillRunning = Self.waitForExit(pending, service: service, maxWait: maxWait)

            DispatchQueue.main.async {
                self?.refreshData()
                completion(result)
            }
        }
    }

    /// Süre dolana kadar bekler, hâlâ çalışanları döner. Ana thread'de çağrılmamalı.
    private static func waitForExit(_ processes: [PortProcess], service: ProcessServiceProtocol,
                                    maxWait: TimeInterval) -> [PortProcess] {
        let deadline = Date().addingTimeInterval(maxWait)
        var pending = processes.filter { service.isRunning(pid: $0.pid) }
        while !pending.isEmpty && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.1)
            pending.removeAll { !service.isRunning(pid: $0.pid) }
        }
        return pending
    }

    /// Durdurur; başarısız olursa kullanıcıya nedenini gösterir.
    public func killProcess(_ process: PortProcess) {
        stopAndReport([process], language: appLanguage)
    }

    private func stopAndReport(_ processes: [PortProcess], language: String) {
        stopProcesses(processes) { [weak self] result in
            guard !result.isSuccess else { return }
            let canForce = !result.stillRunning.isEmpty
            guard Self.showStopFailure(result, language: language, offerForce: canForce) else { return }
            self?.forceStop(result) { forced in
                if !forced.isSuccess { Self.showStopFailure(forced, language: language, offerForce: false) }
            }
        }
    }

    /// Kullanıcı "Zorla Kapat"ı seçtiyse true.
    @discardableResult
    private static func showStopFailure(_ result: StopResult, language: String, offerForce: Bool) -> Bool {
        func section(_ key: String, _ list: [PortProcess]) -> String? {
            guard !list.isEmpty else { return nil }
            return key.localized(language: language) + "\n"
                + list.map { "\($0.displayName) (PID \($0.pid), :\($0.port))" }.joined(separator: "\n")
        }
        var parts = [
            section("Durdurma isteği iletilemedi; bu süreç için yetkin olmayabilir:", result.failed),
            section("Süreç onaydan sonra değişti; hiçbir şey durdurulmadı.", result.changed),
            section("Durdurma isteği gönderildi ama süreç hâlâ çalışıyor:", result.stillRunning)
        ].compactMap { $0 }
        if offerForce {
            parts.append("Zorla kapatırsan süreç işini tamamlayamaz; kaydedilmemiş veri kaybolabilir.".localized(language: language))
        }

        let alert = NSAlert()
        alert.messageText = "Süreç durdurulamadı".localized(language: language)
        alert.informativeText = parts.joined(separator: "\n\n")
        alert.alertStyle = .warning
        // İlk düğme varsayılandır (Return): zorla kapatma asla varsayılan olmaz.
        alert.addButton(withTitle: (offerForce ? "Vazgeç" : "Tamam").localized(language: language))
        if offerForce {
            alert.addButton(withTitle: "Zorla Kapat".localized(language: language)).hasDestructiveAction = true
        }
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertSecondButtonReturn
    }

    // MARK: - Detail / Restart

    /// Süreç detayını arka planda alır; `completion` ana thread'de çağrılır.
    public func fetchDetail(for process: PortProcess, completion: @escaping (ProcessDetail?) -> Void) {
        let provider = detailProvider
        DispatchQueue.global(qos: .userInitiated).async {
            let detail = provider.fetchDetail(pid: process.pid)
            DispatchQueue.main.async { completion(detail) }
        }
    }

    /// Durdur ve yeniden başlat (onay alınmış varsayılır). Arka planda çalışır; sonuç ana thread'de döner.
    public func restartProcess(_ process: PortProcess, detail: ProcessDetail? = nil,
                               completion: ((Result<Void, ProcessRestartError>) -> Void)? = nil) {
        guard process.isKillable else { completion?(.failure(.notKillable)); return }
        let restarter = self.restarter
        let service = processService
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // Detay, satır listelendikten sonra okunur; PID o arada başka bir sürece geçmiş olabilir.
            let result = service.isSameProcess(process)
                ? restarter.restart(process, detail: detail)
                : .failure(.processChanged)
            DispatchQueue.main.async {
                self?.refreshData()
                completion?(result)
            }
        }
    }

    /// Detayı alır, komut + dizini NSAlert ile gösterip onay ister, onaylanırsa yeniden başlatır.
    public func requestRestart(_ process: PortProcess, language: String) {
        fetchDetail(for: process) { [weak self] detail in
            guard let self = self else { return }
            guard let detail = detail, detail.isRestartable else {
                Self.showAlert(title: "Yeniden başlatılamadı".localized(language: language),
                               message: "Komut veya çalışma dizini alınamadı.".localized(language: language),
                               language: language, confirm: false)
                return
            }
            let message = "\("Komut".localized(language: language)):\n\(detail.arguments.joined(separator: " "))\n\n\("Dizin".localized(language: language)):\n\(detail.cwd ?? "")"
            guard Self.showAlert(title: "Durdur ve Yeniden Başlat".localized(language: language),
                                 message: message, language: language, confirm: true) else { return }
            self.restartProcess(process, detail: detail) { result in
                guard case .failure(let error) = result else { return }
                var text: String
                switch error {
                case .processChanged:
                    text = "Süreç onaydan sonra değişti; hiçbir şey durdurulmadı.".localized(language: language)
                case .launchFailed(let path):
                    text = "Süreç durduruldu ancak yeni süreç portu dinlemeye başlamadı.".localized(language: language)
                    if let path = path { text += "\n\("Hata günlüğü".localized(language: language)): \(path)" }
                default:
                    text = "Süreç durdurulamadı, port boşalmadı veya komut başlatılamadı.".localized(language: language)
                }
                Self.showAlert(title: "Yeniden başlatılamadı".localized(language: language),
                               message: text, language: language, confirm: false)
            }
        }
    }

    /// Tek süreç için onay penceresi gösterir (NSAlert: SwiftUI `.alert` aynı view üzerinde
    /// birden fazla kullanıldığında ve MenuBarExtra içinde güvenilir çalışmıyor).
    public func requestKill(_ process: PortProcess, language: String, completion: (() -> Void)? = nil) {
        guard process.isKillable else { return }
        let message = "\(process.displayName) (PID: \(process.pid), Port: \(process.port)) \("Süreci Durdur".localized(language: language))?"
        guard Self.showAlert(title: "Süreci Durdur".localized(language: language), message: message,
                             language: language, confirm: true, confirmTitle: "Durdur") else { return }
        stopAndReport([process], language: language)
        completion?()
    }

    /// Seçili süreçler için toplu onay penceresi.
    public func requestKillSelected(_ ids: Set<String>, language: String, completion: (() -> Void)? = nil) {
        let selected = activeProcesses.filter { ids.contains($0.id) && $0.isKillable }
        let names = selected.map { $0.displayName }
        guard !names.isEmpty else { return }
        let message = "\("Seçili Süreçleri Durdur".localized(language: language)) (\(names.count))?\n\n\(Set(names).sorted().joined(separator: ", "))"
        guard Self.showAlert(title: "Seçili Süreçleri Durdur".localized(language: language), message: message,
                             language: language, confirm: true, confirmTitle: "Durdur") else { return }
        stopAndReport(selected, language: language)
        completion?()
    }

    @discardableResult
    private static func showAlert(title: String, message: String, language: String, confirm: Bool,
                                  confirmTitle: String = "Durdur ve Yeniden Başlat") -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = confirm ? .warning : .informational
        alert.addButton(withTitle: (confirm ? confirmTitle : "Tamam").localized(language: language))
        if confirm { alert.addButton(withTitle: "Vazgeç".localized(language: language)) }
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }

    // MARK: - Activation Policy

    public func updateActivationPolicy() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.showInDock {
                NSApp.setActivationPolicy(.regular)
            } else {
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }

    // MARK: - Timer

    private func startTimer() {
        stopTimer()
        let t = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if !self.isForeground && Date().timeIntervalSince(self.lastRefresh) < self.backgroundInterval { return }
            self.refreshData()
        }
        t.tolerance = refreshInterval * 0.2  // sistemin zamanlayıcıları birleştirmesine izin ver
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func restartTimer() {
        startTimer()
    }
}
