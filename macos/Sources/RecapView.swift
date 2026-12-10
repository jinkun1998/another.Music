import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Share Card Models & Themes

public enum ShareCardTheme: String, CaseIterable, Identifiable, Sendable {
    case obsidian = "Obsidian"
    case vinylSunset = "Vinyl Sunset"
    case midnightAura = "Midnight Aura"

    public var id: String { rawValue }
}

public struct SongSharePayload: Identifiable, Equatable, Sendable {
    public let id: String
    public let song: SongItem
    public let lyricQuote: String?

    public init(song: SongItem, lyricQuote: String? = nil) {
        self.id = "\(song.id)|\(lyricQuote ?? "")"
        self.song = song
        self.lyricQuote = lyricQuote
    }
}

// MARK: - Synchronous Image Preloader for Snapshot Rendering

@MainActor
private final class ShareCardImageLoader: ObservableObject {
    @Published var images: [String: NSImage] = [:]

    func load(urls: [String?]) async {
        let uniqueURLs = Array(Set(urls.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }))
        guard !uniqueURLs.isEmpty else { return }

        var next = images
        for urlStr in uniqueURLs {
            if let cached = ImageCache.shared.image(for: urlStr) {
                next[urlStr] = cached
            }
        }
        images = next

        await withTaskGroup(of: (String, NSImage?).self) { group in
            for urlStr in uniqueURLs where images[urlStr] == nil {
                guard let url = URL(string: urlStr) else { continue }
                group.addTask {
                    if let diskCopy = await ImageCache.shared.cachedImage(for: urlStr) {
                        return (urlStr, diskCopy)
                    }
                    await ImageCache.shared.fetch(urlString: urlStr, url: url)
                    return (urlStr, await ImageCache.shared.image(for: urlStr))
                }
            }

            for await (urlStr, img) in group {
                if let img {
                    ImageCache.shared.insert(img, for: urlStr)
                    images[urlStr] = img
                }
            }
        }
    }
}

// MARK: - Pure Synchronous Share Card Canvas (Exports cleanly at 3x -> 1080x1350)

public struct RecapShareCardCanvas: View {
    public enum Mode {
        case rewrap(RecapSnapshot)
        case song(SongItem, lyricQuote: String?)
    }

    public let mode: Mode
    public let theme: ShareCardTheme
    public let images: [String: NSImage]

    public init(mode: Mode, theme: ShareCardTheme, images: [String: NSImage]) {
        self.mode = mode
        self.theme = theme
        self.images = images
    }

    public var body: some View {
        ZStack {
            cardBackground

            switch mode {
            case .rewrap(let snapshot):
                rewrapContent(snapshot)
            case .song(let song, let quote):
                songContent(song, lyricQuote: quote)
            }
        }
        .frame(width: 360, height: 450)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.28), Color.white.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.2
                )
        )
    }

    private var cardBackground: some View {
        ZStack {
            switch theme {
            case .obsidian:
                LinearGradient(
                    colors: [
                        Color(red: 13 / 255, green: 13 / 255, blue: 16 / 255),
                        Color(red: 24 / 255, green: 24 / 255, blue: 28 / 255)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.white.opacity(0.14), Color.clear],
                            center: .center,
                            startRadius: 10,
                            endRadius: 200
                        )
                    )
                    .frame(width: 340, height: 340)
                    .offset(x: -110, y: -150)

            case .vinylSunset:
                LinearGradient(
                    colors: [
                        Color(red: 18 / 255, green: 11 / 255, blue: 14 / 255),
                        Color(red: 28 / 255, green: 14 / 255, blue: 18 / 255)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(red: 0.94, green: 0.24, blue: 0.36).opacity(0.32), Color.clear],
                            center: .center,
                            startRadius: 10,
                            endRadius: 210
                        )
                    )
                    .frame(width: 360, height: 360)
                    .offset(x: 110, y: -140)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(red: 0.98, green: 0.56, blue: 0.20).opacity(0.20), Color.clear],
                            center: .center,
                            startRadius: 10,
                            endRadius: 180
                        )
                    )
                    .frame(width: 300, height: 300)
                    .offset(x: -100, y: 160)

            case .midnightAura:
                LinearGradient(
                    colors: [
                        Color(red: 10 / 255, green: 14 / 255, blue: 24 / 255),
                        Color(red: 14 / 255, green: 20 / 255, blue: 32 / 255)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(red: 0.22, green: 0.58, blue: 0.98).opacity(0.28), Color.clear],
                            center: .center,
                            startRadius: 10,
                            endRadius: 210
                        )
                    )
                    .frame(width: 360, height: 360)
                    .offset(x: -100, y: -140)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(red: 0.30, green: 0.86, blue: 0.78).opacity(0.18), Color.clear],
                            center: .center,
                            startRadius: 10,
                            endRadius: 180
                        )
                    )
                    .frame(width: 300, height: 300)
                    .offset(x: 110, y: 170)
            }
        }
    }

    private func rewrapContent(_ snap: RecapSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            // Top Brand Bar
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "record.circle.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                    Text("anotherMusic")
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                }

                Spacer()

                Text("REWRAP")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundColor(.white.opacity(0.85))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.75))
            }

            // Persona & Time Hero
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: snap.persona.icon)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.85))
                    Text(snap.persona.title.uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(.white.opacity(0.75))
                }

                Text(RecapEngine.formatDuration(snap.totalListeningTimeSec))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundColor(.white)

                Text("\(snap.totalPlays) plays · \(snap.uniqueArtistCount) artists · \(snap.favoritesCount) favorites")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.60))
            }

            // #1 Spotlight Cover + Top Track
            if let topSong = snap.topSongs.first {
                HStack(spacing: 12) {
                    artworkView(url: topSong.song.thumbnail, size: 54, radius: 11)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("#1 MOST REPLAYED")
                            .font(.system(size: 9.5, weight: .bold))
                            .tracking(0.7)
                            .foregroundColor(.white.opacity(0.55))
                        Text(topSong.song.title)
                            .font(.system(size: 13.5, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text("\(topSong.song.artist) · \(topSong.playCount)×")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.68))
                            .lineLimit(1)
                    }
                    Spacer()
                }
                .padding(10)
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 0.8))
            }

            // Dual Columns: Top Artists & Top Songs
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("TOP ARTISTS")
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(.white.opacity(0.48))

                    ForEach(Array(snap.topArtists.prefix(5).enumerated()), id: \.element.id) { idx, entry in
                        HStack(spacing: 5) {
                            Text("\(idx + 1)")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(.white.opacity(0.45))
                                .frame(width: 12, alignment: .leading)
                            Text(entry.artist)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white.opacity(0.92))
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 6) {
                    Text("TOP TRACKS")
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(.white.opacity(0.48))

                    ForEach(Array(snap.topSongs.prefix(5).enumerated()), id: \.element.id) { idx, entry in
                        HStack(spacing: 5) {
                            Text("\(idx + 1)")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(.white.opacity(0.45))
                                .frame(width: 12, alignment: .leading)
                            Text(entry.song.title)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white.opacity(0.92))
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .background(Color.black.opacity(0.28))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 0.75))

            Spacer(minLength: 0)

            HStack {
                Text("\(snap.username) · USR#\(snap.userTag)")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundColor(.white.opacity(0.55))
                Spacer()
                Text("anotherMusic")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.45))
            }
        }
        .padding(22)
    }

    private func songContent(_ song: SongItem, lyricQuote: String?) -> some View {
        let trimmedQuote = lyricQuote?.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "record.circle.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                    Text("anotherMusic")
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                }
                Spacer()
                Text("NOW PLAYING CARD")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .tracking(0.9)
                    .foregroundColor(.white.opacity(0.55))
            }

            Spacer(minLength: 0)

            HStack {
                Spacer()
                artworkView(url: song.thumbnail, size: trimmedQuote?.isEmpty == false ? 168 : 210, radius: 18)
                    .shadow(color: .black.opacity(0.55), radius: 20, y: 10)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(song.title)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(2)
                Text(song.artist)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.68))
                    .lineLimit(1)
            }

            if let quote = trimmedQuote, !quote.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color.white.opacity(0.75))
                        .frame(width: 3)

                    Text("“\(quote)”")
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.92))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            Spacer(minLength: 0)

            HStack {
                if let album = song.album, !album.isEmpty {
                    Text(album)
                        .font(.system(size: 10.5))
                        .foregroundColor(.white.opacity(0.45))
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "waveform")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.45))
            }
        }
        .padding(22)
    }

    @ViewBuilder
    private func artworkView(url: String?, size: CGFloat, radius: CGFloat) -> some View {
        if let url, let img = images[url] {
            Image(nsImage: img)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 1))
        } else {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Color.white.opacity(0.10))
                .frame(width: size, height: size)
                .overlay(
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.34, weight: .semibold))
                        .foregroundColor(.white.opacity(0.55))
                )
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
        }
    }
}

// MARK: - Snapshot Copy & PNG Export Helper

@MainActor
private enum ShareCardExportHelper {
    static func renderCGImage<V: View>(for view: V) -> CGImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3.0
        return renderer.cgImage
    }

    @discardableResult
    static func copyToClipboard<V: View>(view: V) -> Bool {
        guard let cgImage = renderCGImage(for: view) else { return false }
        let logicalSize = NSSize(width: CGFloat(cgImage.width) / 3.0, height: CGFloat(cgImage.height) / 3.0)
        let nsImage = NSImage(cgImage: cgImage, size: logicalSize)
        NSPasteboard.general.clearContents()
        return NSPasteboard.general.writeObjects([nsImage])
    }

    static func savePNG<V: View>(view: V, defaultFileName: String) {
        guard let cgImage = renderCGImage(for: view) else { return }
        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        guard let pngData = bitmap.representation(using: .png, properties: [:]) else { return }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = defaultFileName.hasSuffix(".png") ? defaultFileName : "\(defaultFileName).png"
        panel.title = "Save Share Card"

        if panel.runModal() == .OK, let dest = panel.url {
            try? pngData.write(to: dest, options: .atomic)
        }
    }
}

// MARK: - 5-Slide Rewrap Story Modal

public struct RecapStorySheet: View {
    public var onPlay: ((SongItem, [SongItem]) -> Void)?

    @ObservedObject private var library = LibraryStore.shared
    @StateObject private var imageLoader = ShareCardImageLoader()
    @Environment(\.dismiss) private var dismiss

    @State private var currentSlide: Int = 0
    @State private var isGoingBack: Bool = false
    @State private var selectedTheme: ShareCardTheme = .obsidian
    @State private var copiedFeedback: Bool = false

    private let totalSlides = 5

    public init(onPlay: ((SongItem, [SongItem]) -> Void)? = nil) {
        self.onPlay = onPlay
    }

    private var snapshot: RecapSnapshot {
        RecapEngine.build(
            username: library.username,
            userTag: library.userTag,
            totalPlayTimeSec: library.totalPlayTimeSec,
            playStats: library.playStats,
            history: library.history,
            likedSongs: library.likedSongs,
            youtubeHistory: library.youtubeHistory,
            blockedArtists: library.blockedArtists,
            blockedSongIds: library.blockedSongIds
        )
    }

    private var slideTransition: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .move(edge: isGoingBack ? .leading : .trailing)),
            removal: .opacity.combined(with: .move(edge: isGoingBack ? .trailing : .leading))
        )
    }

    public var body: some View {
        let snap = snapshot

        return ZStack {
            Color(red: 10 / 255, green: 10 / 255, blue: 12 / 255)
                .ignoresSafeArea()

            ambientBlobs
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                // Top Progress Bars & Close Button
                HStack(spacing: 14) {
                    HStack(spacing: 6) {
                        ForEach(0..<totalSlides, id: \.self) { idx in
                            Button(action: {
                                jumpToSlide(idx)
                            }) {
                                Capsule()
                                    .fill(idx <= currentSlide ? Color.white : Color.white.opacity(0.18))
                                    .frame(height: 4)
                                    .padding(.vertical, 6)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Button(action: {
                        AppHaptics.alignment()
                        dismiss()
                    }) {
                        Image(systemName: "xmark")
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
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 12)

                // Slide Content
                ZStack {
                    switch currentSlide {
                    case 0:
                        overviewSlide(snap).transition(slideTransition)
                    case 1:
                        topArtistsSlide(snap).transition(slideTransition)
                    case 2:
                        topSongsSlide(snap).transition(slideTransition)
                    case 3:
                        breakdownSlide(snap).transition(slideTransition)
                    default:
                        shareStudioSlide(snap).transition(slideTransition)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 28)

                // Bottom Controls
                HStack {
                    Button(action: prevSlide) {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 11, weight: .bold))
                            Text("Previous")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundColor(.white.opacity(currentSlide > 0 ? 0.9 : 0.3))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(currentSlide > 0 ? 0.10 : 0.04))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    }
                    .buttonStyle(AppleMusicPressButtonStyle(pressedScale: 0.94))
                    .disabled(currentSlide == 0)
                    .keyboardShortcut(.leftArrow, modifiers: [])

                    Spacer()

                    Text("Slide \(currentSlide + 1) of \(totalSlides)")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundColor(.white.opacity(0.45))

                    Spacer()

                    Button(action: {
                        if currentSlide < totalSlides - 1 {
                            nextSlide()
                        } else {
                            dismiss()
                        }
                    }) {
                        HStack(spacing: 6) {
                            Text(currentSlide < totalSlides - 1 ? "Next" : "Done")
                                .font(.system(size: 12, weight: .semibold))
                            Image(systemName: currentSlide < totalSlides - 1 ? "chevron.right" : "checkmark")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundColor(Color(red: 12 / 255, green: 12 / 255, blue: 14 / 255))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.white)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(AppleMusicPressButtonStyle(pressedScale: 0.94))
                    .keyboardShortcut(.rightArrow, modifiers: [])
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
                .padding(.top, 10)
            }
        }
        .frame(width: 760, height: 640)
        .preferredColorScheme(.dark)
        .task {
            let urls = snap.topSongs.map(\.song.thumbnail) + snap.topArtists.map(\.representativeThumbnail)
            await imageLoader.load(urls: urls)
        }
    }

    private func jumpToSlide(_ target: Int) {
        guard target != currentSlide else { return }
        AppHaptics.tick()
        isGoingBack = target < currentSlide
        withAnimation(.spring(response: 0.42, dampingFraction: 0.85)) {
            currentSlide = target
        }
    }

    private func prevSlide() {
        guard currentSlide > 0 else { return }
        jumpToSlide(currentSlide - 1)
    }

    private func nextSlide() {
        guard currentSlide < totalSlides - 1 else { return }
        jumpToSlide(currentSlide + 1)
    }

    // MARK: - Ambient Background

    private var ambientBlobs: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(red: 0.90, green: 0.25, blue: 0.40).opacity(0.18), .clear], center: .center, startRadius: 10, endRadius: 280))
                .frame(width: 520, height: 520)
                .offset(x: -210, y: -150)
                .blur(radius: 80)

            Circle()
                .fill(RadialGradient(colors: [Color(red: 0.24, green: 0.50, blue: 0.95).opacity(0.16), .clear], center: .center, startRadius: 10, endRadius: 280))
                .frame(width: 520, height: 520)
                .offset(x: 210, y: 150)
                .blur(radius: 80)
        }
    }

    // MARK: - Slide 1: Overview & Persona

    private func overviewSlide(_ snap: RecapSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 8) {
                Text("YOUR LISTENING REWRAP")
                    .font(.system(size: 11.5, weight: .bold))
                    .tracking(1.1)
                    .foregroundColor(.white.opacity(0.55))

                Text(RecapEngine.formatDuration(snap.totalListeningTimeSec))
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(colors: [.white, Color.white.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )

                Text("across \(snap.totalPlays) plays and \(snap.uniqueArtistCount) artists")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white.opacity(0.70))
            }

            HStack(spacing: 14) {
                reusableStatPill(title: "UNIQUE TRACKS", value: "\(snap.uniqueTrackCount)")
                reusableStatPill(title: "UNIQUE ARTISTS", value: "\(snap.uniqueArtistCount)")
                reusableStatPill(title: "FAVORITES", value: "\(snap.favoritesCount)")
            }

            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.12))
                        .frame(width: 52, height: 52)
                        .overlay(Circle().stroke(Color.white.opacity(0.20), lineWidth: 1))
                    Image(systemName: snap.persona.icon)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("LISTENING PERSONA")
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(.white.opacity(0.50))
                    Text(snap.persona.title)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text(snap.persona.subtitle)
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.68))
                }

                Spacer()
            }
            .padding(20)
            .liquidGlass(cornerRadius: 22)

            Spacer(minLength: 0)
        }
    }

    // MARK: - Slide 2: #1 Artist & Top 5 Artists

    private func topArtistsSlide(_ snap: RecapSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("YOUR TOP ARTISTS")
                .font(.system(size: 11.5, weight: .bold))
                .tracking(1.1)
                .foregroundColor(.white.opacity(0.55))

            if let heroArtist = snap.topArtists.first {
                HStack(spacing: 18) {
                    storyArtwork(url: heroArtist.representativeThumbnail, size: 104, isCircle: true)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("#1 MOST PLAYED ARTIST")
                            .font(.system(size: 10.5, weight: .bold))
                            .tracking(0.8)
                            .foregroundColor(.white.opacity(0.55))
                        Text(heroArtist.artist)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .lineLimit(2)
                        Text("\(heroArtist.playCount) plays · \(snap.topArtistSharePercent)% of total rotation")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.70))
                    }
                    Spacer()
                }
                .padding(18)
                .background(Color(red: 22 / 255, green: 22 / 255, blue: 25 / 255))
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
            } else {
                emptyStoryCard(message: "Play or sync a few songs to reveal your top artists.")
            }

            VStack(spacing: 8) {
                ForEach(Array(snap.topArtists.enumerated()), id: \.element.id) { idx, entry in
                    HStack(spacing: 12) {
                        Text("#\(idx + 1)")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundColor(.white.opacity(idx == 0 ? 1.0 : 0.48))
                            .frame(width: 28, alignment: .leading)

                        storyArtwork(url: entry.representativeThumbnail, size: 36, isCircle: true)

                        Text(entry.artist)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)

                        Spacer()

                        Text("\(entry.playCount) plays · \(entry.trackCount) tracks")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.white.opacity(0.55))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(idx == 0 ? 0.08 : 0.04))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - Slide 3: #1 Song & Top 5 Songs

    private func topSongsSlide(_ snap: RecapSnapshot) -> some View {
        let playlist = snap.topSongs.map(\.song)

        return VStack(alignment: .leading, spacing: 18) {
            Text("MOST REPLAYED SONGS")
                .font(.system(size: 11.5, weight: .bold))
                .tracking(1.1)
                .foregroundColor(.white.opacity(0.55))

            if let top = snap.topSongs.first {
                HStack(spacing: 18) {
                    storyArtwork(url: top.song.thumbnail, size: 108, isCircle: false)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("#1 TRACK · \(top.playCount) PLAYS")
                            .font(.system(size: 10.5, weight: .bold))
                            .tracking(0.8)
                            .foregroundColor(.white.opacity(0.55))

                        Text(top.song.title)
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .lineLimit(2)

                        Text(top.song.artist)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.68))
                            .lineLimit(1)

                        if let onPlay {
                            Button(action: {
                                AppHaptics.alignment()
                                onPlay(top.song, playlist)
                            }) {
                                HStack(spacing: 6) {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 10.5))
                                    Text("Play #1 Track")
                                        .font(.system(size: 12, weight: .semibold))
                                }
                                .foregroundColor(Color(red: 12 / 255, green: 12 / 255, blue: 14 / 255))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Color.white)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(AppleMusicPressButtonStyle(pressedScale: 0.94))
                            .padding(.top, 4)
                        }
                    }

                    Spacer()
                }
                .padding(18)
                .background(Color(red: 22 / 255, green: 22 / 255, blue: 25 / 255))
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
            } else {
                emptyStoryCard(message: "Play a few songs to unlock your top track ranking.")
            }

            VStack(spacing: 8) {
                ForEach(Array(snap.topSongs.enumerated()), id: \.element.id) { idx, entry in
                    HStack(spacing: 12) {
                        Text("#\(idx + 1)")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundColor(.white.opacity(idx == 0 ? 1.0 : 0.48))
                            .frame(width: 28, alignment: .leading)

                        storyArtwork(url: entry.song.thumbnail, size: 36, isCircle: false)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.song.title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text(entry.song.artist)
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.55))
                                .lineLimit(1)
                        }

                        Spacer()

                        Text("\(entry.playCount) plays")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.white.opacity(0.55))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(idx == 0 ? 0.08 : 0.04))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        onPlay?(entry.song, playlist)
                    }
                }
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - Slide 4: Taste & Sync Breakdown

    private func breakdownSlide(_ snap: RecapSnapshot) -> some View {
        let explorationPct = snap.totalPlays > 0
            ? Int((Double(snap.uniqueTrackCount) / Double(snap.totalPlays) * 100.0).rounded())
            : 0

        return VStack(alignment: .leading, spacing: 20) {
            Spacer(minLength: 0)

            Text("TASTE & LIBRARY BREAKDOWN")
                .font(.system(size: 11.5, weight: .bold))
                .tracking(1.1)
                .foregroundColor(.white.opacity(0.55))

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                breakdownCard(icon: "heart.fill", title: "Saved Favorites", value: "\(snap.favoritesCount)", subtitle: "Tracks hearted in your vault")
                breakdownCard(icon: "play.rectangle.fill", title: "YouTube History", value: "\(snap.youtubeHistoryCount)", subtitle: "Synced listening items")
                breakdownCard(icon: "sparkles", title: "Exploration Rate", value: "\(explorationPct)%", subtitle: "Unique tracks per total play")
                breakdownCard(icon: "crown.fill", title: "Top Artist Share", value: "\(snap.topArtistSharePercent)%", subtitle: snap.topArtists.first?.artist ?? "Top artist dominance")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Synced with iCloud & YouTube Music")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                Text("Your Rewrap updates live whenever new plays, likes, or YouTube Music history sync in—ready anytime to generate a crisp shareable card.")
                    .font(.system(size: 12.5))
                    .foregroundColor(.white.opacity(0.62))
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(red: 22 / 255, green: 22 / 255, blue: 25 / 255))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))

            Spacer(minLength: 0)
        }
    }

    // MARK: - Slide 5: Share Card Studio

    private func shareStudioSlide(_ snap: RecapSnapshot) -> some View {
        let cardView = RecapShareCardCanvas(
            mode: .rewrap(snap),
            theme: selectedTheme,
            images: imageLoader.images
        )

        return HStack(spacing: 28) {
            cardView
                .scaleEffect(0.84)
                .frame(width: 302, height: 378)
                .shadow(color: .black.opacity(0.5), radius: 22, y: 12)

            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("SHARE CARD STUDIO")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1.0)
                        .foregroundColor(.white.opacity(0.50))
                    Text("Share Your Rewrap")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text("Export a crisp 1080×1350 card ready for Instagram, Discord, or iMessage.")
                        .font(.system(size: 12.5))
                        .foregroundColor(.white.opacity(0.62))
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("CARD THEME")
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(.white.opacity(0.45))

                    ForEach(ShareCardTheme.allCases) { theme in
                        let isSelected = selectedTheme == theme
                        Button(action: {
                            AppHaptics.alignment()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                                selectedTheme = theme
                            }
                        }) {
                            HStack {
                                Text(theme.rawValue)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(.white)
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 14))
                                        .foregroundColor(.white)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(isSelected ? 0.16 : 0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(Color.white.opacity(isSelected ? 0.28 : 0.08), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(spacing: 10) {
                    Button(action: {
                        AppHaptics.alignment()
                        if ShareCardExportHelper.copyToClipboard(view: cardView) {
                            copiedFeedback = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                                copiedFeedback = false
                            }
                        }
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: copiedFeedback ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 12, weight: .bold))
                            Text(copiedFeedback ? "Copied to Clipboard" : "Copy Image")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundColor(Color(red: 12 / 255, green: 12 / 255, blue: 14 / 255))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color.white)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(AppleMusicPressButtonStyle(pressedScale: 0.96))

                    Button(action: {
                        AppHaptics.alignment()
                        ShareCardExportHelper.savePNG(view: cardView, defaultFileName: "anotherMusic-Rewrap")
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.down.to.line")
                                .font(.system(size: 12, weight: .semibold))
                            Text("Save PNG…")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
                    }
                    .buttonStyle(AppleMusicPressButtonStyle(pressedScale: 0.96))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Story UI Helpers

    private func reusableStatPill(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 10.5, weight: .bold))
                .tracking(0.8)
                .foregroundColor(.white.opacity(0.45))
            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundColor(.white)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 22 / 255, green: 22 / 255, blue: 25 / 255))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func breakdownCard(icon: String, title: String, value: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.65))
                Spacer()
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.55))
            }
            Text(value)
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundColor(.white)
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.48))
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 22 / 255, green: 22 / 255, blue: 25 / 255))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func emptyStoryCard(message: String) -> some View {
        Text(message)
            .font(.system(size: 14))
            .foregroundColor(.white.opacity(0.55))
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(red: 22 / 255, green: 22 / 255, blue: 25 / 255))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder
    private func storyArtwork(url: String?, size: CGFloat, isCircle: Bool) -> some View {
        let radius: CGFloat = isCircle ? size * 0.5 : min(14, size * 0.22)
        if let url, !url.isEmpty {
            CachedAsyncImage(urlString: url) { img in
                img.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                Color.white.opacity(0.08)
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 1))
        } else {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Color.white.opacity(0.08))
                .frame(width: size, height: size)
                .overlay(
                    Image(systemName: isCircle ? "person.fill" : "music.note")
                        .font(.system(size: size * 0.36))
                        .foregroundColor(.white.opacity(0.45))
                )
        }
    }
}

// MARK: - Standalone Song Share Card Modal

public struct SongShareCardSheet: View {
    public let payload: SongSharePayload

    @StateObject private var imageLoader = ShareCardImageLoader()
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTheme: ShareCardTheme = .obsidian
    @State private var lyricQuoteInput: String
    @State private var copiedFeedback: Bool = false

    public init(payload: SongSharePayload) {
        self.payload = payload
        self._lyricQuoteInput = State(initialValue: payload.lyricQuote ?? "")
    }

    public var body: some View {
        let cardView = RecapShareCardCanvas(
            mode: .song(payload.song, lyricQuote: lyricQuoteInput),
            theme: selectedTheme,
            images: imageLoader.images
        )

        return ZStack {
            Color(red: 10 / 255, green: 10 / 255, blue: 12 / 255)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Share Song Card")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                        Text("1080×1350 studio export")
                            .font(.system(size: 11.5))
                            .foregroundColor(.white.opacity(0.55))
                    }
                    Spacer()
                    Button(action: {
                        AppHaptics.alignment()
                        dismiss()
                    }) {
                        Image(systemName: "xmark")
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

                HStack(alignment: .top, spacing: 24) {
                    cardView
                        .scaleEffect(0.84)
                        .frame(width: 302, height: 378)
                        .shadow(color: .black.opacity(0.5), radius: 22, y: 12)

                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("CARD THEME")
                                .font(.system(size: 10.5, weight: .bold))
                                .tracking(0.8)
                                .foregroundColor(.white.opacity(0.45))

                            ForEach(ShareCardTheme.allCases) { theme in
                                let isSelected = selectedTheme == theme
                                Button(action: {
                                    AppHaptics.alignment()
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                        selectedTheme = theme
                                    }
                                }) {
                                    HStack {
                                        Text(theme.rawValue)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundColor(.white)
                                        Spacer()
                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 13))
                                                .foregroundColor(.white)
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(isSelected ? 0.16 : 0.06))
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("LYRIC QUOTE (OPTIONAL)")
                                .font(.system(size: 10.5, weight: .bold))
                                .tracking(0.8)
                                .foregroundColor(.white.opacity(0.45))

                            TextField("Add a highlighted lyric line…", text: $lyricQuoteInput, axis: .vertical)
                                .lineLimit(2...4)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5))
                                .foregroundColor(.white)
                                .padding(10)
                                .background(Color.white.opacity(0.06))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
                        }

                        Spacer()

                        VStack(spacing: 10) {
                            Button(action: {
                                AppHaptics.alignment()
                                if ShareCardExportHelper.copyToClipboard(view: cardView) {
                                    copiedFeedback = true
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                                        copiedFeedback = false
                                    }
                                }
                            }) {
                                HStack(spacing: 8) {
                                    Image(systemName: copiedFeedback ? "checkmark" : "doc.on.doc")
                                        .font(.system(size: 12, weight: .bold))
                                    Text(copiedFeedback ? "Copied to Clipboard" : "Copy Image")
                                        .font(.system(size: 13, weight: .semibold))
                                }
                                .foregroundColor(Color(red: 12 / 255, green: 12 / 255, blue: 14 / 255))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(Color.white)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(AppleMusicPressButtonStyle(pressedScale: 0.96))

                            Button(action: {
                                AppHaptics.alignment()
                                let safeTitle = payload.song.title.replacingOccurrences(of: "/", with: "-")
                                ShareCardExportHelper.savePNG(view: cardView, defaultFileName: "\(safeTitle)-ShareCard")
                            }) {
                                HStack(spacing: 8) {
                                    Image(systemName: "arrow.down.to.line")
                                        .font(.system(size: 12, weight: .semibold))
                                    Text("Save PNG…")
                                        .font(.system(size: 13, weight: .semibold))
                                }
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(Color.white.opacity(0.12))
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
                            }
                            .buttonStyle(AppleMusicPressButtonStyle(pressedScale: 0.96))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 22)
            }
        }
        .frame(width: 620, height: 500)
        .preferredColorScheme(.dark)
        .task {
            await imageLoader.load(urls: [payload.song.thumbnail])
        }
    }
}
