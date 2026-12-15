import SwiftUI
import AppKit

/// One app in the "another.*" family (same list as another.Notch).
struct AnotherAppFamilyItem: Identifiable {
    let id: String
    let name: String
    let subtitle: String
    let symbolName: String
    let accentColor: Color
    let bundleIdentifiers: [String]
    let applicationPaths: [String]
    let downloadURL: URL

    var isCurrentApp: Bool {
        guard let current = Bundle.main.bundleIdentifier?.lowercased() else { return false }
        return bundleIdentifiers.contains { $0.lowercased() == current }
    }

    var installedAppURL: URL? {
        for bundleID in bundleIdentifiers {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) { return url }
        }
        for path in applicationPaths where FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }

    var isInstalled: Bool { installedAppURL != nil }

    var installedIcon: NSImage? {
        installedAppURL.map { NSWorkspace.shared.icon(forFile: $0.path) }
    }

    func openOrDownload() {
        if let appURL = installedAppURL {
            NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
        } else {
            NSWorkspace.shared.open(downloadURL)
        }
    }
}

enum AnotherAppsFamily {
    static let lastSeenVersionKey = "AnotherAppsFamilyLastVersion"
    static let suppressKey = "suppressAnotherAppsFamilyInvite"

    static let allApps: [AnotherAppFamilyItem] = [
        AnotherAppFamilyItem(
            id: "another.notch",
            name: "another.Notch",
            subtitle: "Dynamic Island & productivity hub for macOS",
            symbolName: "macbook.gen2",
            accentColor: .blue,
            bundleIdentifiers: ["com.jinkun1998.anothernotch", "com.jinkun1998.anothernotch.debug"],
            applicationPaths: ["/Applications/anotherNotch.app"],
            downloadURL: URL(string: "https://github.com/jinkun1998/another.notch/releases/latest")!
        ),
        AnotherAppFamilyItem(
            id: "another.music",
            name: "another.Music",
            subtitle: "Sleek music player with notch controls, synced lyrics & AutoMix",
            symbolName: "music.note.house.fill",
            accentColor: .pink,
            bundleIdentifiers: ["com.jinkun1998.anothermusic", "com.jinkun1998.anothermusic.debug"],
            applicationPaths: ["/Applications/anotherMusic.app"],
            downloadURL: URL(string: "https://github.com/jinkun1998/another.Music/releases/latest")!
        ),
        AnotherAppFamilyItem(
            id: "another.messenger",
            name: "another.Messenger",
            subtitle: "Native desktop Messenger client for macOS",
            symbolName: "message.fill",
            accentColor: .indigo,
            bundleIdentifiers: ["com.another.messenger"],
            applicationPaths: ["/Applications/anotherMessenger.app"],
            downloadURL: URL(string: "https://github.com/jinkun1998/another.Messenger/releases/latest")!
        ),
        AnotherAppFamilyItem(
            id: "another.mqtt",
            name: "another.MQTT",
            subtitle: "Modern, lightweight MQTT desktop client",
            symbolName: "antenna.radiowaves.left.and.right",
            accentColor: .teal,
            bundleIdentifiers: ["com.anothermqtt.desktop"],
            applicationPaths: ["/Applications/anotherMQTT.app"],
            downloadURL: URL(string: "https://github.com/jinkun1998/another.MQTT/releases/latest")!
        )
    ]

    static var siblingApps: [AnotherAppFamilyItem] { allApps.filter { !$0.isCurrentApp } }
    static var uninstalledSiblingApps: [AnotherAppFamilyItem] { siblingApps.filter { !$0.isInstalled } }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    /// True once per new version, only after an update (not on first install),
    /// and only if the user hasn't opted out and some family app is missing.
    static func shouldShowPostUpdateInvite() -> Bool {
        let version = currentVersion
        guard !version.isEmpty else { return false }
        let defaults = UserDefaults.standard
        let saved = defaults.string(forKey: lastSeenVersionKey) ?? ""
        guard version != saved else { return false }
        defaults.set(version, forKey: lastSeenVersionKey)
        guard !saved.isEmpty else { return false }
        guard !defaults.bool(forKey: suppressKey) else { return false }
        return !uninstalledSiblingApps.isEmpty
    }
}

struct AnotherAppIconView: View {
    let app: AnotherAppFamilyItem
    let size: CGFloat

    var body: some View {
        let radius = size * 0.24
        if let icon = app.installedIcon {
            Image(nsImage: icon)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LinearGradient(
                        colors: [app.accentColor.opacity(0.85), app.accentColor.opacity(0.5)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: app.symbolName)
                    .font(.system(size: size * 0.44, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
        }
    }
}

/// Row used in both the About card and the post-update popup.
struct AnotherAppFamilyRow: View {
    let app: AnotherAppFamilyItem
    var iconSize: CGFloat = 38

    var body: some View {
        let installed = app.isInstalled
        HStack(spacing: 12) {
            AnotherAppIconView(app: app, size: iconSize)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(app.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                    if installed {
                        Text("Installed")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.green)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.green.opacity(0.14), in: Capsule())
                    }
                }
                Text(app.subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.55))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if installed {
                Button("Open") { app.openOrDownload() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            } else {
                Button("Download") { app.openOrDownload() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
        }
    }
}

/// Settings → About card listing the other apps in the family.
struct AnotherAppsFamilyCard: View {
    @State private var refreshID = UUID()

    var body: some View {
        VStack(spacing: 12) {
            ForEach(Array(AnotherAppsFamily.siblingApps.enumerated()), id: \.element.id) { idx, app in
                if idx > 0 { Divider().overlay(Color.white.opacity(0.08)) }
                AnotherAppFamilyRow(app: app, iconSize: 34)
            }
        }
        .id(refreshID)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshID = UUID()
        }
    }
}

/// Popup shown once after an update, inviting the user to the other apps.
struct AnotherAppsFamilyPopupView: View {
    let onDismiss: () -> Void

    @AppStorage(AnotherAppsFamily.suppressKey) private var suppressFutureInvites = false
    @State private var refreshID = UUID()

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Updated to \(AnotherAppsFamily.currentVersion)")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundColor(Color(red: 0.98, green: 0.28, blue: 0.42))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color(red: 0.98, green: 0.28, blue: 0.42).opacity(0.14), in: Capsule())

                Text("Meet the another.* Family")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.white)

                Text("Thanks for updating anotherMusic! Explore other macOS apps built to work together.")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
            }
            .padding(.top, 24)

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(AnotherAppsFamily.siblingApps) { app in
                        AnotherAppFamilyRow(app: app)
                            .padding(12)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
                    }
                }
                .id(refreshID)
                .padding(.horizontal, 20)
            }

            VStack(spacing: 12) {
                Toggle("Don't show after updates", isOn: $suppressFutureInvites)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.6))

                Button(action: onDismiss) {
                    Text("Continue").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 22)
        }
        .frame(width: 440, height: 560)
        .background(Color(red: 14 / 255, green: 14 / 255, blue: 16 / 255))
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshID = UUID()
        }
    }
}
