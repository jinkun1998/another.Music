import SwiftUI
import AppKit

public extension Notification.Name {
    static let openStreamingShare = Notification.Name("anotherMusicOpenStreamingShare")
}

/// Shares the current song with other streaming services: asks the user's link resolver for a
/// matching track, and falls back to the service's own search page when no resolver finds it.
public struct StreamingShareSheet: View {
    public let song: SongItem

    @Environment(\.dismiss) private var dismiss
    @State private var selected: StreamingPlatform?
    @State private var lookup: Lookup = .idle
    @State private var attempt: Int = 0
    @State private var copied: Bool = false

    private enum Lookup: Equatable {
        case idle
        case loading
        case found(ResolvedLink)
        case failed(String)
    }

    public init(song: SongItem) {
        self.song = song
    }

    private var sourceUrl: String {
        "https://music.youtube.com/watch?v=\(song.id)"
    }

    private var query: String {
        let artist = song.artist.isEmpty ? "" : " \(song.artist)"
        return "\(song.title)\(artist)"
    }

    public var body: some View {
        ZStack {
            Color(red: 10 / 255, green: 10 / 255, blue: 12 / 255)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                header
                Divider().overlay(Color.white.opacity(0.08))
                content
            }
        }
        .frame(width: 420, height: 560)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(selected == nil ? "Share to Streaming App" : (selected?.label ?? ""))
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                Text(song.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
                    .lineLimit(1)
                if !song.artist.isEmpty {
                    Text(song.artist)
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.4))
                        .lineLimit(1)
                }
            }
            Spacer()
            Button(action: {
                AppHaptics.alignment()
                if selected == nil {
                    dismiss()
                } else {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        selected = nil
                        lookup = .idle
                    }
                }
            }) {
                Image(systemName: selected == nil ? "xmark" : "chevron.left")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white.opacity(0.85))
                    .frame(width: 28, height: 28)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))
            }
            .buttonStyle(AppleMusicPressButtonStyle(pressedScale: 0.90))
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 16)
    }

    @ViewBuilder
    private var content: some View {
        ScrollView {
            VStack(spacing: 8) {
                if let selected {
                    resultView(for: selected)
                } else {
                    ForEach(StreamingPlatform.allCases) { platform in
                        platformRow(platform)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
    }

    private func platformRow(_ platform: StreamingPlatform) -> some View {
        Button(action: {
            AppHaptics.alignment()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                selected = platform
                lookup = .loading
            }
            resolve(platform)
        }) {
            HStack(spacing: 12) {
                Image(systemName: platform.symbolName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.8))
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(platform.label)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white.opacity(0.35))
            }
            .padding(.horizontal, 14)
            .frame(height: 50)
            .background(Color.white.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(AppleMusicPressButtonStyle(pressedScale: 0.985))
    }

    @ViewBuilder
    private func resultView(for platform: StreamingPlatform) -> some View {
        switch lookup {
        case .idle, .loading:
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                    .tint(.white)
                Text("Looking for this track on \(platform.label)…")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.7))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 26)

        case .found(let link):
            VStack(alignment: .leading, spacing: 6) {
                if let title = link.title, !title.isEmpty {
                    Text(title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                }
                if let artist = link.artist, !artist.isEmpty {
                    Text(artist)
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.65))
                }
                Text(link.exact ? "Found by \(link.resolver)" : "Closest match on \(platform.label)")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.45))
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)

            actionRow(title: "Open", symbol: "arrow.up.right.square") {
                openURL(URL(string: link.url))
            }
            actionRow(title: copied ? "Copied" : "Copy Link", symbol: copied ? "checkmark" : "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(link.url, forType: .string)
                copied = true
            }
            if let url = URL(string: link.url) {
                ShareLink(item: url) {
                    actionLabel(title: "Share", symbol: "square.and.arrow.up")
                }
                .buttonStyle(AppleMusicPressButtonStyle(pressedScale: 0.985))
            }
            actionRow(title: "Search \(platform.label) Instead", symbol: "magnifyingglass") {
                if let url = platform.searchURL(query: query) { openURL(url) }
            }

        case .failed(let message):
            Text(message)
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.75))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
                .padding(.bottom, 4)

            actionRow(title: "Try Again", symbol: "arrow.clockwise") {
                lookup = .loading
                attempt += 1
                resolve(platform)
            }
            actionRow(title: "Search \(platform.label)", symbol: "magnifyingglass") {
                if let url = platform.searchURL(query: query) { openURL(url) }
            }
        }
    }

    private func actionRow(title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: {
            AppHaptics.alignment()
            action()
        }) {
            actionLabel(title: title, symbol: symbol)
        }
        .buttonStyle(AppleMusicPressButtonStyle(pressedScale: 0.985))
    }

    private func actionLabel(title: String, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(0.8))
                .frame(width: 26, height: 26)
                .background(Color.white.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
            Spacer()
        }
        .padding(.horizontal, 14)
        .frame(height: 50)
        .background(Color.white.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func resolve(_ platform: StreamingPlatform) {
        let session = LinkResolverService.shared.session(sourceUrl: sourceUrl)
        Task {
            do {
                let link = try await session.resolve(platform)
                await MainActor.run {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        lookup = .found(link)
                    }
                }
            } catch let failure as ResolveFailure {
                await MainActor.run {
                    lookup = .failed(failure.isOffline ? "No resolver could be reached. Check your connection." : failure.message)
                }
            } catch {
                await MainActor.run {
                    lookup = .failed(error.localizedDescription)
                }
            }
        }
    }

    private func openURL(_ url: URL?) {
        guard let url else { return }
        NSWorkspace.shared.open(url)
    }
}
