import SwiftUI

public struct PopoverProcessRow: View {
    public let process: PortProcess
    public let isStopping: Bool
    public let onKill: () -> Void
    @AppStorage(AppLanguage.defaultsKey) private var appLanguage: String = AppLanguage.systemDefault()

    @State private var isHovered = false

    public init(process: PortProcess, isStopping: Bool = false, onKill: @escaping () -> Void) {
        self.process = process
        self.isStopping = isStopping
        self.onKill = onKill
    }

    private var memoryFraction: CGFloat {
        CGFloat(min(max(process.memoryMB / 1024.0, 0.03), 1.0))
    }

    private var memoryBarColor: Color {
        // hue 0.33 (green) -> 0.0 (red), passing through orange
        Color(hue: 0.33 * (1.0 - Double(memoryFraction)), saturation: 0.85, brightness: 0.95)
    }

    public var body: some View {
        HStack(spacing: 10) {
            // Port Badge
            Text(verbatim: ":\(process.port)")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .tracking(-0.2)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Color.blue.opacity(0.12))
                .foregroundColor(.blue)
                .cornerRadius(6)

            // Process Info
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if process.isDevProcess {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 5, height: 5)
                    }
                    // Proje adı varsa başlık odur; süreç adı alt satıra iner.
                    Text(process.projectName ?? process.processName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AppleTheme.label)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                (Text(process.projectName == nil ? "" : "\(process.processName) · ")
                    + Text(process.formattedUptime(language: appLanguage))
                        .foregroundColor(process.isLongRunning ? .red : AppleTheme.secondaryLabel)
                    + Text(process.cpuPercent > 0.1 ? " · \(process.formattedCPU) CPU" : ""))
                    .font(.system(size: 10))
                    .monospacedDigit()
                    .foregroundColor(AppleTheme.secondaryLabel)
                    .lineLimit(1)
                    .help("\(process.displayName) · PID \(process.pid)")

                // RAM bar (green -> orange -> red, full at 1 GB)
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: 3)
                    .frame(maxWidth: 130)
                    .overlay(alignment: .leading) {
                        GeometryReader { geo in
                            Capsule()
                                .fill(memoryBarColor)
                                .frame(width: geo.size.width * memoryFraction)
                        }
                    }
            }

            Spacer()

            // RAM Badge
            Text(process.formattedMemory)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(process.memoryMB >= 1024 ? Color.red.opacity(0.15) : Color.orange.opacity(0.12))
                .foregroundColor(process.memoryMB >= 1024 ? .red : .orange)
                .cornerRadius(5)

            // Kill Button
            if process.isKillable {
                if isStopping {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 14, height: 14)
                        .accessibilityLabel("Durduruluyor…".localized(language: appLanguage))
                } else {
                    Button(action: onKill) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundColor(isHovered ? .red.opacity(0.85) : AppleTheme.tertiaryLabel)
                    }
                    .buttonStyle(.pressable)
                    .help("\(process.displayName) (\(process.port)) " + "Süreci Durdur".localized(language: appLanguage))
                    .accessibilityLabel("\(process.displayName) (\(process.port)) " + "Süreci Durdur".localized(language: appLanguage))
                }
            } else {
                Image(systemName: "lock.circle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(AppleTheme.secondaryLabel)
                    .help((process.isOwnedByAnotherUser ? "Başka bir kullanıcıya ait süreç — durdurmak için yönetici yetkisi gerekir." : "Paylaşılan sistem süreci — sonlandırılamaz.").localized(language: appLanguage))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(isHovered ? Color(NSColor.quaternaryLabelColor) : Color.clear)
        .cornerRadius(8)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}
