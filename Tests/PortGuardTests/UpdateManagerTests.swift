import XCTest
@testable import PortGuard

final class UpdateManagerTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "PortGuardTests.UpdateManager.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    private func releaseData(tag: String, name: String? = "Release", body: String? = "Notes") -> Data {
        let dict: [String: Any] = [
            "tag_name": tag,
            "html_url": "https://github.com/okutaybozkurt/PortGuard/releases/tag/\(tag)",
            "name": name ?? NSNull(),
            "body": body ?? NSNull()
        ]
        return try! JSONSerialization.data(withJSONObject: dict)
    }

    private func makeManager(
        currentVersion: String = "1.0.0",
        result: Result<Data, Error>,
        onFetch: (() -> Void)? = nil
    ) -> UpdateManager {
        UpdateManager(defaults: defaults, currentVersion: currentVersion) { completion in
            onFetch?()
            completion(result)
        }
    }

    func testNoRequestWithoutConsentOrWhenDenied() {
        var calls = 0
        let manager = makeManager(result: .success(releaseData(tag: "v1.2.0"))) {
            calls += 1
        }
        XCTAssertNil(manager.automaticChecks)
        manager.checkAutomaticallyIfNeeded(now: Date(timeIntervalSince1970: 1000))
        XCTAssertEqual(calls, 0)

        manager.setAutomaticChecks(false)
        XCTAssertEqual(manager.automaticChecks, false)
        manager.checkAutomaticallyIfNeeded(now: Date(timeIntervalSince1970: 2000))
        XCTAssertEqual(calls, 0)
    }

    func testDailyLimitAndBackwardClock() {
        var calls = 0
        let manager = makeManager(result: .success(releaseData(tag: "v1.2.0"))) {
            calls += 1
        }
        manager.setAutomaticChecks(true)

        let t0 = Date(timeIntervalSince1970: 100_000)
        manager.checkAutomaticallyIfNeeded(now: t0)
        XCTAssertEqual(calls, 1)

        // 24 saat dolmadan tekrar istek atılmaz
        manager.checkAutomaticallyIfNeeded(now: t0.addingTimeInterval(24 * 60 * 60 - 1))
        XCTAssertEqual(calls, 1)

        // 24 saat sonra istek atılır
        manager.checkAutomaticallyIfNeeded(now: t0.addingTimeInterval(24 * 60 * 60))
        XCTAssertEqual(calls, 2)

        // Sistem saati geriye alınmışsa yine kontrol edilir
        manager.checkAutomaticallyIfNeeded(now: t0.addingTimeInterval(-3600))
        XCTAssertEqual(calls, 3)
    }

    func testAutomaticErrorIsSilentAndDoesNotTouchManualState() {
        let manager = makeManager(result: .failure(URLError(.notConnectedToInternet)))
        manager.setAutomaticChecks(true)

        manager.checkAutomaticallyIfNeeded(now: Date(timeIntervalSince1970: 10_000))

        XCTAssertFalse(manager.isChecking)
        XCTAssertEqual(manager.updateMessage, "")
        XCTAssertFalse(manager.updateAvailable)
        XCTAssertNil(manager.pendingUpdate)
    }

    func testVersionComparisonNewSameOldAndNumeric() {
        let newer = makeManager(currentVersion: "1.1.0", result: .success(releaseData(tag: "v1.2.0")))
        newer.setAutomaticChecks(true)
        newer.checkAutomaticallyIfNeeded(now: Date(timeIntervalSince1970: 1))
        XCTAssertEqual(newer.pendingUpdate?.tag_name, "v1.2.0")

        let same = makeManager(currentVersion: "1.1", result: .success(releaseData(tag: "v1.1.0")))
        same.setAutomaticChecks(true)
        same.checkAutomaticallyIfNeeded(now: Date(timeIntervalSince1970: 100_000))
        XCTAssertNil(same.pendingUpdate)

        let older = makeManager(currentVersion: "1.1.0", result: .success(releaseData(tag: "v1.0.9")))
        older.setAutomaticChecks(true)
        older.checkAutomaticallyIfNeeded(now: Date(timeIntervalSince1970: 200_000))
        XCTAssertNil(older.pendingUpdate)

        XCTAssertTrue(UpdateManager.isNewer("v1.10.0", than: "1.9.0"))
        XCTAssertFalse(UpdateManager.isNewer("v1.9.0", than: "1.10.0"))
        XCTAssertEqual(UpdateManager.compareVersions("1.1", "v1.1.0"), .orderedSame)
    }

    func testSkipAndNewerRelease() {
        var nextData = releaseData(tag: "v1.2.0")
        let manager = UpdateManager(defaults: defaults, currentVersion: "1.0.0") { completion in
            completion(.success(nextData))
        }
        manager.setAutomaticChecks(true)
        let t0 = Date(timeIntervalSince1970: 1000)
        manager.checkAutomaticallyIfNeeded(now: t0)
        XCTAssertEqual(manager.pendingUpdate?.tag_name, "v1.2.0")

        manager.skipPendingUpdate()
        XCTAssertNil(manager.pendingUpdate)
        XCTAssertEqual(defaults.string(forKey: "skippedUpdateVersion"), "1.2.0")

        // Aynı sürüm tekrar gösterilmez
        manager.checkAutomaticallyIfNeeded(now: t0.addingTimeInterval(25 * 60 * 60))
        XCTAssertNil(manager.pendingUpdate)

        // Daha yeni sürüm gösterilir
        nextData = releaseData(tag: "v1.3.0")
        manager.checkAutomaticallyIfNeeded(now: t0.addingTimeInterval(50 * 60 * 60))
        XCTAssertEqual(manager.pendingUpdate?.tag_name, "v1.3.0")
    }

    func testPersistenceAcrossRelaunchAndClearAfterUpgrade() {
        let first = makeManager(currentVersion: "1.0.0", result: .success(releaseData(tag: "v1.2.0")))
        first.setAutomaticChecks(true)
        first.checkAutomaticallyIfNeeded(now: Date(timeIntervalSince1970: 1000))
        XCTAssertEqual(first.pendingUpdate?.tag_name, "v1.2.0")

        // Aynı sürümle yeniden açılışta rozet korunur
        let relaunched = makeManager(currentVersion: "1.0.0", result: .failure(URLError(.cancelled)))
        XCTAssertEqual(relaunched.pendingUpdate?.tag_name, "v1.2.0")

        // Yeni sürüme güncellenince rozet kaybolur
        let upgraded = makeManager(currentVersion: "1.2.0", result: .failure(URLError(.cancelled)))
        XCTAssertNil(upgraded.pendingUpdate)
    }

    func testNullBodyAndNameDecodeCleanly() {
        let json = """
        {"tag_name":"v1.5.0","html_url":"https://example.com/r","name":null,"body":null}
        """.data(using: .utf8)!
        let manager = makeManager(currentVersion: "1.0.0", result: .success(json))
        manager.setAutomaticChecks(true)
        manager.checkAutomaticallyIfNeeded(now: Date(timeIntervalSince1970: 1000))

        XCTAssertEqual(manager.pendingUpdate?.tag_name, "v1.5.0")
        XCTAssertNil(manager.pendingUpdate?.name)
        XCTAssertNil(manager.pendingUpdate?.body)
    }

    func testNotesLanguageSplitting() {
        let bilingual = """
        ## Changes
        - Added badge

        ---

        ## 🇹🇷 Türkçe
        - Rozet eklendi
        """
        XCTAssertEqual(UpdateManager.notes(from: bilingual, language: "tr"), "- Rozet eklendi")
        XCTAssertEqual(UpdateManager.notes(from: bilingual, language: "en"), "## Changes\n- Added badge")

        let plain = "## Only One\n- Single item"
        XCTAssertEqual(UpdateManager.notes(from: plain, language: "tr"), plain)
        XCTAssertEqual(UpdateManager.notes(from: plain, language: "en"), plain)
    }
}
