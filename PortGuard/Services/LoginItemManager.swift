import AppKit
import ServiceManagement

/// "Girişte başlat" ayarı. Gerçek durum macOS'ta tutulur; burada yalnızca okunur ve değiştirilir.
public final class LoginItemManager: ObservableObject {
    public static let shared = LoginItemManager()

    @Published public private(set) var status: SMAppService.Status = SMAppService.mainApp.status
    @Published public private(set) var lastError: String?

    public var isEnabled: Bool { status == .enabled || status == .requiresApproval }

    public func setEnabled(_ enabled: Bool) {
        lastError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            lastError = error.localizedDescription
        }
        refresh()
    }

    public func refresh() { status = SMAppService.mainApp.status }

    /// `applicationDidFinishLaunching` içinde çağrılmalı: uygulamayı macOS girişte mi açtı?
    public static var launchedAtLogin: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == AEEventID(kAEOpenApplication) else { return false }
        return event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }
}
