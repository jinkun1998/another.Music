import SwiftUI

public struct StreamInfoSheet: View {
    @ObservedObject var player: AudioPlayerService
    @ObservedObject private var analyzer = LiveAudioAnalyzer.shared
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: String = "signal"

    public init(player: AudioPlayerService) {
        self.player = player
    }

    private var activeTrack: SongItem? {
        player.currentTrack
    }

    private var streamInfo: StreamFormatInfo? {
        player.currentStreamInfo
    }

    private var signalSnapshot: SignalPathSnapshot {
        SignalPathBuilder.build(
            stream: streamInfo,
            decodedRateHz: analyzer.metrics.decodedSampleRateHz > 0 ? analyzer.metrics.decodedSampleRateHz : nil,
            decodedChannels: analyzer.metrics.isReceivingAudio ? analyzer.metrics.decodedChannels : nil,
            output: analyzer.outputDevice,
            isEqEnabled: player.isEqEnabled,
            transitionMode: player.transitionMode,
            playerVolume: player.volume,
            spectralReachHz: analyzer.metrics.estimatedReachHz > 0 ? analyzer.metrics.estimatedReachHz : nil
        )
    }

    private var verdict: AudioVerdict {
        LiveAudioAnalyzer.computeVerdict(
            stream: streamInfo,
            reachHz: analyzer.metrics.estimatedReachHz,
            cutoffHz: analyzer.metrics.cutoffHz
        )
    }

    public var body: some View {
        ZStack {
            Color(red: 10 / 255, green: 10 / 255, blue: 12 / 255)
                .ignoresSafeArea()

            topAmbientGlow
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                headerBar

                LiquidGlassSegmentedPicker(
                    options: [
                        (id: "signal", title: "Signal Path", icon: "waveform.path.ecg"),
                        (id: "analysis", title: "Audio Analysis", icon: "chart.bar.xaxis")
                    ],
                    selection: $selectedTab
                )
                .frame(height: 36)
                .padding(.horizontal, 20)
                .padding(.bottom, 14)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 16) {
                        if selectedTab == "signal" {
                            signalPathTab
                        } else {
                            audioAnalysisTab
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 22)
                }
            }
        }
        .frame(width: 720, height: 640)
        .preferredColorScheme(.dark)
        .onAppear {
            analyzer.beginAnalysis()
        }
        .onDisappear {
            analyzer.endAnalysis()
        }
        .onChange(of: player.currentTrack?.id) { _, _ in
            analyzer.refreshOutputDevice()
        }
    }

    // MARK: - Ambient Header Glow

    private var topAmbientGlow: some View {
        ZStack(alignment: .top) {
            Circle()
                .fill(
                    RadialGradient(
                        stops: [
                            .init(color: Color(red: 0.20, green: 0.55, blue: 0.95).opacity(0.14), location: 0),
                            .init(color: .clear, location: 0.72)
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: 240
                    )
                )
                .frame(width: 480, height: 300)
                .offset(x: -170, y: -140)
                .blur(radius: 75)

            Circle()
                .fill(
                    RadialGradient(
                        stops: [
                            .init(color: Color(red: 0.92, green: 0.25, blue: 0.38).opacity(0.11), location: 0),
                            .init(color: .clear, location: 0.72)
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: 220
                    )
                )
                .frame(width: 440, height: 280)
                .offset(x: 180, y: -135)
                .blur(radius: 70)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: 14) {
            Group {
                if let thumb = activeTrack?.thumbnail, !thumb.isEmpty {
                    CachedAsyncImage(urlString: thumb) { img in
                        img.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Color.white.opacity(0.08)
                    }
                } else {
                    ZStack {
                        Color.white.opacity(0.08)
                        Image(systemName: "waveform")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white.opacity(0.65))
                    }
                }
            }
            .frame(width: 46, height: 46)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))

            VStack(alignment: .leading, spacing: 3) {
                Text(activeTrack?.title ?? "No Track Playing")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    Text(activeTrack?.artist ?? "Play a track to inspect signal path")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.60))
                        .lineLimit(1)

                    if let badgeSummary = streamSummaryPill {
                        Text(badgeSummary)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.85))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(Color.white.opacity(0.10))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.75))
                            .fixedSize()
                    }
                }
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
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 14)
    }

    private var streamSummaryPill: String? {
        guard let stream = streamInfo else { return nil }
        var parts: [String] = [stream.codecName]
        if let bps = stream.bitrateBps, bps > 0 {
            parts.append("\(Int((Double(bps) / 1000.0).rounded())) kbps")
        }
        if let sr = stream.sampleRateHz, sr > 0 {
            parts.append(SignalPathBuilder.formatKHz(Double(sr)))
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - Tab 1: Signal Path

    private var signalPathTab: some View {
        let snap = signalSnapshot

        return VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 0) {
                ForEach(Array(snap.stages.enumerated()), id: \.element.id) { index, stage in
                    HStack(alignment: .top, spacing: 14) {
                        VStack(spacing: 0) {
                            ZStack {
                                Circle()
                                    .fill(Color.white.opacity(0.10))
                                    .frame(width: 34, height: 34)
                                    .overlay(Circle().stroke(toneColor(stage.badge?.tone ?? .neutral).opacity(0.45), lineWidth: 1))

                                Image(systemName: stage.icon)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.white)
                            }

                            if index < snap.stages.count - 1 {
                                Rectangle()
                                    .fill(
                                        LinearGradient(
                                            colors: [Color.white.opacity(0.22), Color.white.opacity(0.08)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .frame(width: 1.5)
                                    .frame(maxHeight: .infinity)
                                    .padding(.vertical, 4)
                            }
                        }
                        .frame(width: 34)

                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 8) {
                                Text(stage.title)
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)

                                if let badge = stage.badge {
                                    toneBadge(text: badge.text, tone: badge.tone)
                                }

                                Spacer()
                            }

                            VStack(spacing: 6) {
                                ForEach(stage.rows) { row in
                                    HStack {
                                        Text(row.label)
                                            .font(.system(size: 12))
                                            .foregroundColor(.white.opacity(0.55))
                                        Spacer()
                                        Text(row.value)
                                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                                            .foregroundColor(.white.opacity(0.92))
                                            .lineLimit(1)
                                    }
                                }
                            }
                            .padding(12)
                            .background(Color(red: 22 / 255, green: 22 / 255, blue: 25 / 255))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.06), lineWidth: 1))
                        }
                        .padding(.bottom, index < snap.stages.count - 1 ? 14 : 0)
                    }
                }
            }
            .padding(18)
            .background(Color(red: 16 / 255, green: 16 / 255, blue: 19 / 255))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))

            // Signal Integrity Checks
            VStack(alignment: .leading, spacing: 10) {
                Text("SIGNAL INTEGRITY")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(0.8)
                    .foregroundColor(.white.opacity(0.45))

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(snap.checks) { check in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(toneColor(check.tone))
                                .frame(width: 7, height: 7)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(check.label)
                                    .font(.system(size: 11))
                                    .foregroundColor(.white.opacity(0.50))
                                Text(check.value)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Color(red: 22 / 255, green: 22 / 255, blue: 25 / 255))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(0.06), lineWidth: 1))
                    }
                }
            }
            .padding(18)
            .background(Color(red: 16 / 255, green: 16 / 255, blue: 19 / 255))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        }
    }

    // MARK: - Tab 2: Audio Analysis

    private var audioAnalysisTab: some View {
        let m = analyzer.metrics
        let currentVerdict = verdict

        return VStack(spacing: 14) {
            // Verdict Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("SPECTRAL VERDICT")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(.white.opacity(0.45))
                    Spacer()
                    toneBadge(text: currentVerdict.badge, tone: currentVerdict.tone)
                }

                Text(currentVerdict.title)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(.white)

                Text(currentVerdict.detail)
                    .font(.system(size: 12.5))
                    .foregroundColor(.white.opacity(0.68))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
            .background(Color(red: 22 / 255, green: 22 / 255, blue: 25 / 255))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))

            // Live Frequency Spectrum
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("LIVE FREQUENCY SPECTRUM")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(.white.opacity(0.45))

                    Spacer()

                    Text(m.isReceivingAudio && m.estimatedReachHz > 0 ? "Reach: \(SignalPathBuilder.formatHz(m.estimatedReachHz))" : (player.isPlaying ? "Sampling PCM…" : "Paused"))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.70))
                }

                Canvas { context, size in
                    let count = m.spectrumBands.count
                    guard count > 0, size.width > 0, size.height > 0 else { return }
                    let gap: CGFloat = 2.5
                    let totalGap = gap * CGFloat(count - 1)
                    let barW = max(1.5, (size.width - totalGap) / CGFloat(count))
                    let h = size.height

                    // Subtle grid lines
                    for frac in [0.25, 0.5, 0.75] {
                        let y = h * CGFloat(frac)
                        var line = Path()
                        line.move(to: CGPoint(x: 0, y: y))
                        line.addLine(to: CGPoint(x: size.width, y: y))
                        context.stroke(line, with: .color(Color.white.opacity(0.06)), lineWidth: 0.5)
                    }

                    for i in 0..<count {
                        let val = CGFloat(min(max(m.spectrumBands[i], 0), 1))
                        let peak = CGFloat(min(max(m.peakBands[i], 0), 1))
                        let x = CGFloat(i) * (barW + gap)
                        let barH = max(2, val * h)
                        let rect = CGRect(x: x, y: h - barH, width: barW, height: barH)
                        let barPath = Path(roundedRect: rect, cornerRadius: barW * 0.45)

                        let tintFrac = CGFloat(i) / CGFloat(max(count - 1, 1))
                        let barColor = Color(
                            red: 0.96,
                            green: 0.96 - 0.52 * tintFrac,
                            blue: 0.98 - 0.48 * tintFrac
                        ).opacity(0.35 + 0.65 * val)
                        context.fill(barPath, with: .color(barColor))

                        if peak > 0.04 {
                            let peakY = max(1, h - peak * h)
                            let capRect = CGRect(x: x, y: peakY, width: barW, height: 2)
                            context.fill(Path(capRect), with: .color(Color.white.opacity(0.85)))
                        }
                    }
                }
                .frame(height: 130)

                HStack {
                    ForEach(["20 Hz", "100 Hz", "500 Hz", "2 kHz", "8 kHz", "20 kHz"], id: \.self) { label in
                        Text(label)
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .foregroundColor(.white.opacity(0.38))
                        if label != "20 kHz" {
                            Spacer()
                        }
                    }
                }
            }
            .padding(18)
            .background(Color(red: 22 / 255, green: 22 / 255, blue: 25 / 255))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))

            // Live Spectrogram
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("SPECTROGRAM")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(.white.opacity(0.45))
                    Spacer()
                    Text("Time →")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundColor(.white.opacity(0.38))
                }

                Canvas { context, size in
                    let history = analyzer.spectrogramHistory
                    let maxCols = 72
                    guard !history.isEmpty, size.width > 0, size.height > 0 else { return }

                    let colW = size.width / CGFloat(maxCols)
                    let bins = history.last?.count ?? LiveAudioMetrics.spectrogramBinCount
                    let rowH = size.height / CGFloat(max(bins, 1))
                    let startCol = maxCols - history.count

                    for (colOffset, column) in history.enumerated() {
                        let x = CGFloat(startCol + colOffset) * colW
                        for rowIdx in 0..<column.count {
                            let val = min(max(Double(column[rowIdx]), 0.0), 1.0)
                            if val < 0.04 { continue }
                            let y = size.height - CGFloat(rowIdx + 1) * rowH
                            let rect = CGRect(x: x, y: y, width: colW + 0.5, height: rowH + 0.5)
                            context.fill(Path(rect), with: .color(thermalColor(for: val)))
                        }
                    }
                }
                .frame(height: 110)
                .background(Color(red: 12 / 255, green: 12 / 255, blue: 15 / 255))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.06), lineWidth: 1))
            }
            .padding(18)
            .background(Color(red: 22 / 255, green: 22 / 255, blue: 25 / 255))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))

            // Stereo VU Meters & Dynamics
            VStack(alignment: .leading, spacing: 12) {
                Text("LOUDNESS & DYNAMICS")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(0.8)
                    .foregroundColor(.white.opacity(0.45))

                VStack(spacing: 8) {
                    vuMeterRow(channel: "L", db: m.leftPeakDb)
                    vuMeterRow(channel: "R", db: m.rightPeakDb)
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    metricTile(label: "RMS Level", value: m.isReceivingAudio ? String(format: "%.1f dB", m.rmsDb) : "—")
                    metricTile(label: "Peak Max", value: m.isReceivingAudio ? String(format: "%.1f dB", max(m.leftPeakDb, m.rightPeakDb)) : "—")
                    metricTile(label: "Crest Factor", value: m.isReceivingAudio ? String(format: "%.1f dB", m.crestFactorDb) : "—")
                    metricTile(label: "Clips", value: m.isReceivingAudio ? "\(m.clippedSamples)" : "0")
                }
            }
            .padding(18)
            .background(Color(red: 22 / 255, green: 22 / 255, blue: 25 / 255))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        }
    }

    // MARK: - Helpers

    private func vuMeterRow(channel: String, db: Float) -> some View {
        let frac = CGFloat(min(max((db + 60.0) / 60.0, 0.0), 1.0))

        return HStack(spacing: 10) {
            Text(channel)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundColor(.white.opacity(0.55))
                .frame(width: 14, alignment: .leading)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.08))

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 48 / 255, green: 209 / 255, blue: 88 / 255),
                                    Color.yellow,
                                    Color(red: 1.0, green: 0.30, blue: 0.35)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(4, geo.size.width * frac))
                        .animation(.easeOut(duration: 0.08), value: frac)
                }
            }
            .frame(height: 8)

            Text(db <= -80 ? "-∞ dB" : String(format: "%.1f dB", db))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundColor(.white.opacity(0.65))
                .frame(width: 58, alignment: .trailing)
        }
    }

    private func metricTile(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundColor(.white.opacity(0.50))
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(0.06), lineWidth: 1))
    }

    private func toneBadge(text: String, tone: SignalTone) -> some View {
        let color = toneColor(tone)
        return Text(text)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(color.opacity(0.28), lineWidth: 0.75))
            .fixedSize()
    }

    private func toneColor(_ tone: SignalTone) -> Color {
        switch tone {
        case .good: return Color(red: 48 / 255, green: 209 / 255, blue: 88 / 255)
        case .warn: return Color(red: 1.0, green: 0.70, blue: 0.25)
        case .neutral: return Color.white.opacity(0.85)
        }
    }

    private func thermalColor(for value: Double) -> Color {
        if value < 0.25 {
            let t = value / 0.25
            return Color(red: 0.14 * t, green: 0.16 * t, blue: 0.45 * t).opacity(0.45 + 0.45 * t)
        } else if value < 0.55 {
            let t = (value - 0.25) / 0.30
            return Color(red: 0.14 + 0.58 * t, green: 0.16 - 0.04 * t, blue: 0.45 + 0.10 * t)
        } else if value < 0.80 {
            let t = (value - 0.55) / 0.25
            return Color(red: 0.72 + 0.26 * t, green: 0.12 + 0.42 * t, blue: 0.55 - 0.40 * t)
        } else {
            let t = (value - 0.80) / 0.20
            return Color(red: 0.98, green: 0.54 + 0.44 * t, blue: 0.15 + 0.75 * t)
        }
    }
}
