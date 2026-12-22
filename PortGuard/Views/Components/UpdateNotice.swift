import SwiftUI
import AppKit

/// Yeni sürüm bulunduğunda gösterilen sessiz kapsül rozeti ve sürüm notu penceresi.
public struct UpdateBadge: View {
    @ObservedObject var updater: UpdateManager
    let language: String

    @State private var showPopover = false

    public init(updater: UpdateManager, language: String) {
        self.updater = updater
        self.language = language
    }

    public var body: some View {
        if let release = updater.pendingUpdate {
            let version = UpdateManager.cleanVersion(release.tag_name)
            Button {
                showPopover.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 11))
                    Text("v\(version) " + "hazır".localized(language: language))
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundColor(AppleTheme.accentBlue)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(AppleTheme.accentBlue.opacity(0.12))
                )
                .overlay(
                    Capsule()
                        .stroke(AppleTheme.accentBlue.opacity(0.3), lineWidth: 0.8)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Yeni güncelleme".localized(language: language) + ": v\(version)")
            .popover(isPresented: $showPopover, arrowEdge: .bottom) {
                popoverContent(for: release, version: version)
            }
        }
    }

    private func popoverContent(for release: GitHubRelease, version: String) -> some View {
        let rawName = release.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let title = rawName.isEmpty ? "PortGuard v\(version)" : rawName
        let notes = UpdateManager.notes(from: release.body ?? "", language: language)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 18))
                    .foregroundColor(AppleTheme.accentBlue)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(AppleTheme.label)
                    if !rawName.isEmpty {
                        Text("v\(version)")
                            .font(.system(size: 11))
                            .foregroundColor(AppleTheme.secondaryLabel)
                    }
                }
                Spacer()
            }

            Divider()
                .background(AppleTheme.separator)

            ScrollView {
                if notes.isEmpty {
                    Text("Sürüm notu eklenmemiş.".localized(language: language))
                        .font(.system(size: 11.5))
                        .foregroundColor(AppleTheme.secondaryLabel)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ReleaseNotesView(text: notes)
                }
            }
            .frame(maxHeight: 220)

            Divider()
                .background(AppleTheme.separator)

            HStack {
                Button("Bu sürümü atla".localized(language: language)) {
                    showPopover = false
                    updater.skipPendingUpdate()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel("Bu sürümü atla".localized(language: language))

                Spacer()

                Button {
                    showPopover = false
                    NSWorkspace.shared.open(UpdateManager.downloadURL)
                } label: {
                    Label("İndir".localized(language: language), systemImage: "arrow.down.to.line")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .accessibilityLabel("İndir".localized(language: language))
            }
        }
        .padding(14)
        .frame(width: 340)
    }
}

/// Otomatik güncelleme kontrolü için tek seferlik izin bandı.
public struct UpdateConsentBanner: View {
    @ObservedObject var updater: UpdateManager
    let language: String

    public init(updater: UpdateManager, language: String) {
        self.updater = updater
        self.language = language
    }

    public var body: some View {
        if updater.automaticChecks == nil {
            HStack(spacing: 12) {
                Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                    .font(.system(size: 20))
                    .foregroundColor(AppleTheme.accentBlue)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Yeni sürüm çıkınca haber verelim mi?".localized(language: language))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(AppleTheme.label)
                    Text("Günde en fazla bir kez GitHub'a bakılır. Kullanım verisi gönderilmez.".localized(language: language))
                        .font(.system(size: 11))
                        .foregroundColor(AppleTheme.secondaryLabel)
                }

                Spacer()

                Button("Hayır".localized(language: language)) {
                    updater.setAutomaticChecks(false)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel("Hayır".localized(language: language))

                Button("Evet".localized(language: language)) {
                    updater.setAutomaticChecks(true)
                    updater.checkAutomaticallyIfNeeded()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .accessibilityLabel("Evet".localized(language: language))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(AppleTheme.accentBlue.opacity(0.07))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(AppleTheme.accentBlue.opacity(0.25), lineWidth: 1)
                    )
            )
            .padding(.horizontal, 20)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Yeni sürüm çıkınca haber verelim mi?".localized(language: language))
            .transition(.asymmetric(
                insertion: .push(from: .top).combined(with: .opacity),
                removal: .push(from: .bottom).combined(with: .opacity)
            ))
        }
    }
}

/// Satır satır basit markdown sürüm notu görünümü.
private struct ReleaseNotesView: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(text.components(separatedBy: .newlines).enumerated()), id: \.offset) { _, rawLine in
                lineView(for: rawLine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func lineView(for rawLine: String) -> some View {
        // "> ..." alıntı satırlarının işaretini gösterme.
        let trimmed = rawLine.trimmingCharacters(in: CharacterSet(charactersIn: "> \t"))
        if trimmed.isEmpty {
            Spacer().frame(height: 4)
        } else if trimmed.hasPrefix("#") {
            let heading = trimmed.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
            inlineMarkdown(heading)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(AppleTheme.label)
                .padding(.top, 4)
        } else if trimmed.hasPrefix("- ") {
            HStack(alignment: .top, spacing: 5) {
                Text("•")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(AppleTheme.secondaryLabel)
                inlineMarkdown(String(trimmed.dropFirst(2)))
                    .font(.system(size: 11.5))
                    .foregroundColor(AppleTheme.label)
            }
        } else {
            inlineMarkdown(trimmed)
                .font(.system(size: 11.5))
                .foregroundColor(AppleTheme.secondaryLabel)
        }
    }

    private func inlineMarkdown(_ value: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: value,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }
        return Text(value)
    }
}
