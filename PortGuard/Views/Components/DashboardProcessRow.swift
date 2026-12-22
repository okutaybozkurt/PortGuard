import SwiftUI

public struct DashboardProcessRow: View {
    public let process: PortProcess
    public let isStopping: Bool
    public let onKill: () -> Void
    public let detailLoader: ((@escaping (ProcessDetail?) -> Void) -> Void)?
    @Binding var isSelected: Bool
    @AppStorage(AppLanguage.defaultsKey) private var appLanguage: String = AppLanguage.systemDefault()

    @State private var isHovered = false
    @State private var showInfoPopover = false
    @State private var showDetailPopover = false

    public init(process: PortProcess, isSelected: Binding<Bool> = .constant(false), isStopping: Bool = false, onKill: @escaping () -> Void,
                detailLoader: ((@escaping (ProcessDetail?) -> Void) -> Void)? = nil) {
        self.detailLoader = detailLoader
        self.process = process
        self._isSelected = isSelected
        self.isStopping = isStopping
        self.onKill = onKill
    }

    public var body: some View {
        HStack(spacing: 16) {
            // Checkbox for selection
            Button(action: {
                isSelected.toggle()
            }) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundColor(isSelected ? .blue : AppleTheme.secondaryLabel.opacity(0.5))
            }
            .buttonStyle(.plain)
            .padding(.leading, 4)
            .accessibilityLabel(process.processName + " :\(process.port)")
            .accessibilityValue(isSelected ? "✓" : "")

            // Port Number
            Text(verbatim: "\(process.port)")
                .font(.system(size: 16, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .tracking(-0.4)
                .foregroundColor(.blue)
                .frame(width: 52, alignment: .leading)

            // Process Information
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if process.isDevProcess {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 6, height: 6)
                            .help("Geliştirici servisi".localized(language: appLanguage))
                    }
                    Text(process.processName)
                        .font(.system(size: 14, weight: .semibold))
                        .tracking(-0.1)
                        .foregroundColor(AppleTheme.label)
                        .lineLimit(1)

                    if let project = process.projectName {
                        Text(verbatim: "· \(project)")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.accentColor)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(project)
                    }

                    if let info = ProcessInfoHelper.getInfo(for: process.processName, languageCode: appLanguage) {
                        Button(action: {
                            showInfoPopover.toggle()
                        }) {
                            Image(systemName: "info.circle.fill")
                                .font(.system(size: 14))
                                .foregroundColor(.blue.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                        .popover(isPresented: $showInfoPopover, arrowEdge: .top) {
                            Text(info)
                                .font(.system(size: 12))
                                .padding(12)
                                .frame(width: 240)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                HStack(spacing: 6) {
                    if let detailLoader = detailLoader {
                        Button(action: { showDetailPopover.toggle() }) {
                            Image(systemName: "doc.text.magnifyingglass")
                                .font(.system(size: 12))
                                .foregroundColor(AppleTheme.secondaryLabel)
                        }
                        .buttonStyle(.plain)
                        .help("Detay".localized(language: appLanguage))
                        .accessibilityLabel("Detay".localized(language: appLanguage))
                        .popover(isPresented: $showDetailPopover, arrowEdge: .bottom) {
                            ProcessDetailView(process: process, language: appLanguage, load: detailLoader)
                        }
                    }
                    Text(verbatim: "PID \(process.pid) · \(process.user)")
                        .font(.system(size: 11))
                        .foregroundColor(AppleTheme.secondaryLabel)

                    Text(process.formattedUptime(language: appLanguage))
                        .appleBadgeStyle(color: process.isLongRunning ? .red : AppleTheme.secondaryLabel)
                        .help(process.isLongRunning ? "Uzun süredir açık — unutulmuş olabilir".localized(language: appLanguage) : "Ne zamandır dinliyor".localized(language: appLanguage))

                    // Özellik 7: Docker container badge
                    if let containerName = process.dockerContainerName {
                        HStack(spacing: 4) {
                            Image(systemName: "shippingbox.fill")
                                .font(.system(size: 9))
                            Text(containerName)
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .appleBadgeStyle(color: .cyan)
                        .help("Docker container: \(containerName)")
                    }
                }
            }

            Spacer()

            // Resource Metrics (CPU, RAM)
            HStack(spacing: 12) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(process.formattedCPU)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(process.cpuPercent > 10.0 ? .purple : AppleTheme.label)
                    Text("CPU")
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.4)
                        .foregroundColor(AppleTheme.secondaryLabel)
                }
                .frame(width: 58, alignment: .trailing)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(process.formattedMemory)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(process.memoryMB >= 1024 ? .red : AppleTheme.label)
                    Text("RAM")
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.4)
                        .foregroundColor(AppleTheme.secondaryLabel)
                }
                .frame(width: 74, alignment: .trailing)
            }
            .padding(.trailing, 4)

            // Kill Button
            if process.isKillable {
                if isStopping {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 20, height: 20)
                        .accessibilityLabel("Durduruluyor…".localized(language: appLanguage))
                } else {
                    Button(action: onKill) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(isHovered ? .red.opacity(0.85) : AppleTheme.tertiaryLabel)
                    }
                    .buttonStyle(.pressable)
                    .help("\(process.displayName) (\(process.port)) " + "Süreci Durdur".localized(language: appLanguage))
                    .accessibilityLabel("\(process.displayName) (\(process.port)) " + "Süreci Durdur".localized(language: appLanguage))
                }
            } else {
                Image(systemName: "lock.circle.fill")
                    .font(.system(size: 20))
                    .foregroundColor(AppleTheme.secondaryLabel)
                    .help((process.isOwnedByAnotherUser ? "Başka bir kullanıcıya ait süreç — durdurmak için yönetici yetkisi gerekir." : "Bu, birden fazla port/container'a hizmet eden paylaşılan bir sistem süreci — sonlandırılamaz.").localized(language: appLanguage))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .appleCardStyle(hovered: isHovered)
        .background(isSelected ? Color(nsColor: .selectedContentBackgroundColor).opacity(0.15) : Color.clear)
        .cornerRadius(12)
        .onHover { hovering in
            withAnimation(.appleSpring) {
                isHovered = hovering
            }
        }
        .onTapGesture {
            isSelected.toggle()
        }
    }
}
