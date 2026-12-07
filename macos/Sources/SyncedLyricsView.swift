import SwiftUI

@MainActor public struct SyncedLyricsView: View {
    public let lyrics: [LyricLine]
    public var isLoading: Bool = false
    public let currentTimeMs: Int64
    public let durationMs: Int64
    public let onSeek: (Double) -> Void

    public var trackId: String = ""
    public var romanizedLines: [String?]? = nil
    public var translatedLines: [String?]? = nil
    public var displayMode: LyricsDisplayMode = .original
    public var targetLanguage: String = LyricsLanguageOption.defaultCode
    public var isTranslating: Bool = false
    public var onChangeDisplayMode: ((LyricsDisplayMode) -> Void)? = nil
    public var onChangeTargetLanguage: ((String) -> Void)? = nil
    public var onRetryFetch: (() -> Void)? = nil

    @AppStorage("lyricsFontSize") private var lyricsFontSize: String = "Regular"

    public init(
        lyrics: [LyricLine],
        isLoading: Bool = false,
        currentTimeMs: Int64,
        durationMs: Int64,
        onSeek: @escaping (Double) -> Void,
        trackId: String = "",
        romanizedLines: [String?]? = nil,
        translatedLines: [String?]? = nil,
        displayMode: LyricsDisplayMode = .original,
        targetLanguage: String = LyricsLanguageOption.defaultCode,
        isTranslating: Bool = false,
        onChangeDisplayMode: ((LyricsDisplayMode) -> Void)? = nil,
        onChangeTargetLanguage: ((String) -> Void)? = nil,
        onRetryFetch: (() -> Void)? = nil
    ) {
        self.lyrics = lyrics
        self.isLoading = isLoading
        self.currentTimeMs = currentTimeMs
        self.durationMs = durationMs
        self.onSeek = onSeek
        self.trackId = trackId
        self.romanizedLines = romanizedLines
        self.translatedLines = translatedLines
        self.displayMode = displayMode
        self.targetLanguage = targetLanguage
        self.isTranslating = isTranslating
        self.onChangeDisplayMode = onChangeDisplayMode
        self.onChangeTargetLanguage = onChangeTargetLanguage
        self.onRetryFetch = onRetryFetch
    }

    private var isLargeFont: Bool {
        lyricsFontSize == "Large"
    }

    private var showRomanized: Bool {
        displayMode == .romanized || displayMode == .both
    }

    private var showTranslated: Bool {
        displayMode == .translated || displayMode == .both
    }

    public var body: some View {
        if isLoading && lyrics.isEmpty {
            VStack(spacing: 10) {
                // ponytail: no ProgressView; its NSView backing crashed SwiftUI hit-testing on track swap
                Image(systemName: "waveform")
                    .font(.system(size: 26))
                    .foregroundColor(.white.opacity(0.45))
                    .symbolEffect(.pulse)
                Text("Loading lyrics...")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white.opacity(0.45))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if lyrics.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 32))
                    .foregroundColor(.white.opacity(0.3))
                Text("No lyrics available")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white.opacity(0.4))

                if let onRetryFetch {
                    Button(action: {
                        AppHaptics.alignment()
                        onRetryFetch()
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                            Text("Retry")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundColor(.white.opacity(0.85))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.10))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
                    }
                    .buttonStyle(AppleMusicPressButtonStyle(pressedScale: 0.94))
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let activeIndex = lyrics.lastIndex(where: { $0.timeMs <= currentTimeMs }) ?? 0

            VStack(spacing: 0) {
                if onChangeDisplayMode != nil {
                    lyricsToolbar
                }

                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: showRomanized || showTranslated ? 24 : 22) {
                            Color.clear.frame(height: onChangeDisplayMode != nil ? 96 : 140)

                            ForEach(Array(lyrics.enumerated()), id: \.element.id) { index, line in
                                let isActive = index == activeIndex
                                let romLine = showRomanized ? lineValue(romanizedLines, at: index) : nil
                                let transLine = showTranslated ? lineValue(translatedLines, at: index) : nil

                                VStack(alignment: .leading, spacing: 5) {
                                    Text(line.text)
                                        .font(.system(
                                            size: isActive ? (isLargeFont ? 30 : 26) : (isLargeFont ? 23 : 20),
                                            weight: isActive ? .bold : .medium
                                        ))
                                        .foregroundColor(isActive ? .white : .white.opacity(0.28))
                                        .lineSpacing(6)

                                    if let romLine, !romLine.isEmpty {
                                        Text(romLine)
                                            .font(.system(size: isLargeFont ? 15 : 13, weight: .medium, design: .rounded))
                                            .foregroundColor(Color.white.opacity(isActive ? 0.72 : 0.22))
                                            .lineSpacing(3)
                                    }

                                    if let transLine, !transLine.isEmpty {
                                        Text(transLine)
                                            .font(.system(size: isLargeFont ? 17 : 15, weight: .medium))
                                            .foregroundColor(Color(red: 0.78, green: 0.90, blue: 1.0).opacity(isActive ? 0.92 : 0.26))
                                            .lineSpacing(3)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if durationMs > 0 {
                                        onSeek(Double(line.timeMs) / Double(durationMs))
                                    }
                                }
                                .id(index)
                                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: isActive)
                            }

                            Color.clear.frame(height: 160)
                        }
                        .padding(.horizontal, 28)
                    }
                    .onChange(of: activeIndex) { _, newIndex in
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
                            proxy.scrollTo(newIndex, anchor: .center)
                        }
                    }
                    .onChange(of: trackId) { _, _ in
                        proxy.scrollTo(0, anchor: .center)
                    }
                }
            }
        }
    }

    private var lyricsToolbar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                ForEach(LyricsDisplayMode.allCases) { mode in
                    let isSelected = displayMode == mode
                    Button(action: {
                        AppHaptics.alignment()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            onChangeDisplayMode?(mode)
                        }
                    }) {
                        Text(mode.rawValue)
                            .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                            .foregroundColor(isSelected ? .white : .white.opacity(0.60))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(Color.white.opacity(0.20))
                                }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Color.white.opacity(0.08))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))

            Spacer()

            if showTranslated {
                if isTranslating {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(red: 0.78, green: 0.90, blue: 1.0))
                        .symbolEffect(.pulse)
                }

                if let onChangeTargetLanguage {
                    Menu {
                        ForEach(LyricsLanguageOption.all) { lang in
                            Button(action: {
                                AppHaptics.alignment()
                                onChangeTargetLanguage(lang.code)
                            }) {
                                HStack {
                                    Text("\(lang.name) (\(lang.shortBadge))")
                                    if lang.code.caseInsensitiveCompare(targetLanguage) == .orderedSame {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "globe")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(targetLanguage.uppercased())
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundColor(.white.opacity(0.55))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.10))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }

    private func lineValue(_ array: [String?]?, at index: Int) -> String? {
        guard let array, array.indices.contains(index) else { return nil }
        return array[index]
    }
}
