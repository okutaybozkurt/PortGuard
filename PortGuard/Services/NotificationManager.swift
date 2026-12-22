import Foundation
import UserNotifications

public final class NotificationManager: NotificationServiceProtocol {
    public static let shared = NotificationManager()
    private var notifiedPIDs: Set<Int> = []

    public init() {}

    public func requestAuthorization() {
        guard Bundle.main.bundleIdentifier != nil else {
            print("Notice: Running without registered app bundle identifier. UserNotifications disabled.")
            return
        }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if let error = error {
                print("Notification permission error: \(error)")
            }
        }
    }

    public func checkAndNotifyHighMemory(processes: [PortProcess], thresholdMB: Double, language: String) {
        guard Bundle.main.bundleIdentifier != nil else { return }

        for process in processes where process.memoryMB >= thresholdMB {
            if !notifiedPIDs.contains(process.pid) {
                sendHighMemoryNotification(process: process, language: language)
                notifiedPIDs.insert(process.pid)
            }
        }

        // Clean up PIDs that are no longer running
        let currentPIDs = Set(processes.map { $0.pid })
        notifiedPIDs = notifiedPIDs.intersection(currentPIDs)
    }

    private func sendHighMemoryNotification(process: PortProcess, language: String) {
        guard Bundle.main.bundleIdentifier != nil else { return }

        let content = UNMutableNotificationContent()
        content.title = "⚠️ Yüksek RAM Tüketimi Uyarısı".localized(language: language)
        content.subtitle = "\(process.processName) (Port: \(process.port))"
        content.body = String(format: "%@ süreci %@ RAM kullanıyor. Durdurmak için PortGuard'ı açabilirsin.".localized(language: language),
                              process.processName, process.formattedMemory)
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "PortGuard-HighMem-\(process.pid)",
            content: content,
            trigger: nil
        )

        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("Error delivering notification: \(error)")
            }
        }
    }

    /// Generic notification for Rule Engine violations and other one-off alerts.
    public func notify(title: String, body: String) {
        guard Bundle.main.bundleIdentifier != nil else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body  = body
        content.sound = .default

        let identifier = "PortGuard-Rule-\(UUID().uuidString)"
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("Error delivering rule notification: \(error)")
            }
        }
    }
}

