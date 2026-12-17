import SwiftUI
import anotherMusicCore

@MainActor public struct FloatingWideBar: View {
    @Binding var selectedTab: String
    let currentTrack: SongItem?
    var incomingTrack: SongItem? = nil
    var transitionProgress: Double = 0.0
    let isPlaying: Bool
    let onTogglePlay: () -> Void
    let onNext: () -> Void
    let onPrevious: () -> Void
    let onExpandPlayer: () -> Void

    private let tabIcons = ["house.fill", "magnifyingglass", "books.vertical.fill", "person.crop.circle"]
    private var tabs: [(String, String)] {
        AppIdentity.navigationSections.enumerated().map { entry in
            let (index, title) = entry
            return (title, tabIcons[index])
        }
    }

    @State private var isBarHovered: Bool = false

    public var body: some View {
        HStack(spacing: 0) {
            // Left: Integrated Mini Player (animated expand/collapse)
            if let track = currentTrack {
                HStack(spacing: 12) {
                    MiniPlayerTrackInfo(track: track, incomingTrack: incomingTrack)
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onExpandPlayer)
                        .songContextMenu(for: track)

                    // Transport controls
                    HStack(spacing: 4) {
                        AppleMusicSkipButton(
                            direction: .previous,
                            iconSize: 13,
                            plateSize: 32,
                            onAction: onPrevious
                        )

                        AppleMusicPlayPauseButton(
                            isPlaying: isPlaying,
                            size: 36,
                            iconSize: 14,
                            onToggle: onTogglePlay
                        )

                        AppleMusicSkipButton(
                            direction: .next,
                            iconSize: 13,
                            plateSize: 32,
                            onAction: onNext
                        )
                    }

                    // 1px divider
                    Rectangle()
                        .fill(Color.white.opacity(0.15))
                        .frame(width: 1, height: 26)
                        .padding(.horizontal, 6)
                }
                .transition(
                    .asymmetric(
                        insertion: .move(edge: .leading).combined(with: .opacity).combined(with: .scale(scale: 0.9, anchor: .leading)),
                        removal: .move(edge: .leading).combined(with: .opacity).combined(with: .scale(scale: 0.9, anchor: .leading))
                    )
                )
            }

            // Right: 4 Navigation Tabs
            HStack(spacing: 4) {
                ForEach(tabs, id: \.0) { tab in
                    let isSelected = selectedTab == tab.0
                    ZStack {
                        if isSelected {
                            Capsule()
                                .fill(Color.white.opacity(0.20))
                                .matchedGeometryEffect(id: "nav_pill", in: navNamespace)
                        }

                        Image(systemName: tab.1)
                            .font(.system(size: 16, weight: isSelected ? .semibold : .regular))
                            .foregroundColor(isSelected ? .white : .white.opacity(0.55))
                            .frame(width: 52, height: 42)
                    }
                    .frame(width: 52, height: 42)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        AppHaptics.tick()
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                            selectedTab = tab.0
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .fixedSize()
        .contentShape(Capsule())
        .liquidGlass(cornerRadius: 32)
        .animation(.spring(response: 0.45, dampingFraction: 0.82), value: currentTrack != nil)
        .animation(.spring(response: 0.35, dampingFraction: 0.82), value: currentTrack?.id)
        .overlay(alignment: .bottom) {
            if currentTrack != nil {
                MiniPlayerProgressBar(isBarHovered: isBarHovered)
                    .frame(height: isBarHovered ? 3.5 : 2)
                    .clipShape(Capsule())
                    .padding(.horizontal, 18)
                    .padding(.bottom, 2)
                    .transition(.opacity)
                    .animation(.spring(response: 0.24, dampingFraction: 0.8), value: isBarHovered)
            }
        }
        .onHover { isBarHovered = $0 }
    }

    @Namespace private var navNamespace
}

/// Isolated track info component so automix crossfades only redraw this subview,
/// without re-rendering FloatingWideBar or the main app view hierarchy.
private struct MiniPlayerTrackInfo: View {
    let track: SongItem
    let incomingTrack: SongItem?
    @ObservedObject private var progressTracker = PlaybackProgressTracker.shared

    var body: some View {
        let tp = progressTracker.uiTransitionProgress
        HStack(spacing: 10) {
            ZStack {
                if let thumb = track.thumbnail {
                    CachedAsyncImage(urlString: thumb) { img in
                        img.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Color.gray.opacity(0.3)
                    }
                    .opacity(tp > 0 ? (1.0 - tp) : 1.0)
                }

                if tp > 0, let incThumb = incomingTrack?.thumbnail {
                    CachedAsyncImage(urlString: incThumb) { img in
                        img.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Color.clear
                    }
                    .opacity(tp)
                }
            }
            .frame(width: 44, height: 44)
            .clipShape(Circle())
            .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 1))

            ZStack(alignment: .leading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(track.artist)
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.65))
                        .lineLimit(1)
                }
                .opacity(tp > 0 ? (1.0 - tp) : 1.0)

                if let incoming = incomingTrack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(incoming.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(incoming.artist)
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                    .opacity(tp)
                }
            }
            .frame(minWidth: 110, maxWidth: 180, alignment: .leading)
        }
    }
}

/// Isolated progress bar component so progress ticks only redraw this tiny capsule,
/// without re-rendering FloatingWideBar or the main app view hierarchy.
private struct MiniPlayerProgressBar: View {
    @ObservedObject private var player = AudioPlayerService.shared
    @ObservedObject private var progressTracker = PlaybackProgressTracker.shared
    let isBarHovered: Bool

    var body: some View {
        GeometryReader { geo in
            let fillRatio = player.isTransitioning
                ? ((1.0 - progressTracker.uiTransitionProgress) * progressTracker.progress)
                : progressTracker.progress
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(isBarHovered ? 0.95 : 0.75),
                            Color.white.opacity(isBarHovered ? 0.65 : 0.45)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: max(geo.size.width * CGFloat(fillRatio), 0), height: isBarHovered ? 3.5 : 2)
                .shadow(color: Color.white.opacity(isBarHovered ? 0.4 : 0.0), radius: 3)
        }
    }
}
