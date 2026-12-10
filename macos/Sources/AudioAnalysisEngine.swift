import Accelerate
import AVFoundation
import CoreAudio
import Foundation
import MediaToolbox
import os

// MARK: - Stream Metadata

public struct StreamFormatInfo: Equatable, Sendable {
    public let url: String
    public let durationMs: Int64
    public let itag: Int?
    public let mimeType: String?
    public let codecName: String
    public let bitrateBps: Int?
    public let sampleRateHz: Int?
    public let channels: Int?
    public let contentLengthBytes: Int64?
    public let audioQualityLabel: String?
    public let loudnessDb: Double?
    public let clientName: String

    public init(
        url: String,
        durationMs: Int64,
        itag: Int? = nil,
        mimeType: String? = nil,
        codecName: String? = nil,
        bitrateBps: Int? = nil,
        sampleRateHz: Int? = nil,
        channels: Int? = nil,
        contentLengthBytes: Int64? = nil,
        audioQualityLabel: String? = nil,
        loudnessDb: Double? = nil,
        clientName: String = "VISIONOS"
    ) {
        self.url = url
        self.durationMs = durationMs
        self.itag = itag
        self.mimeType = mimeType
        self.codecName = codecName ?? Self.parseCodecName(from: mimeType)
        self.bitrateBps = bitrateBps
        self.sampleRateHz = sampleRateHz
        self.channels = channels
        self.contentLengthBytes = contentLengthBytes
        self.audioQualityLabel = audioQualityLabel
        self.loudnessDb = loudnessDb
        self.clientName = clientName
    }

    public var isLossless: Bool {
        let lower = (mimeType ?? codecName).lowercased()
        return lower.contains("flac") || lower.contains("alac") || lower.contains("pcm") || lower.contains("wav")
    }

    public static func parseCodecName(from mimeType: String?) -> String {
        guard let mimeType, !mimeType.isEmpty else { return "Audio Stream" }
        let lower = mimeType.lowercased()
        if lower.contains("mp4a.40.2") { return "AAC-LC" }
        if lower.contains("mp4a.40.5") { return "HE-AAC" }
        if lower.contains("mp4a.40.29") { return "HE-AAC v2" }
        if lower.contains("mp4a") { return "AAC" }
        if lower.contains("opus") { return "Opus" }
        if lower.contains("vorbis") { return "Vorbis" }
        if lower.contains("flac") { return "FLAC" }
        if lower.contains("alac") { return "ALAC" }
        if lower.contains("audio/mp4") { return "AAC (MP4)" }
        if lower.contains("audio/webm") { return "WebM Audio" }
        let base = mimeType.components(separatedBy: ";").first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? mimeType
        return base
    }
}

// MARK: - CoreAudio Hardware Output Inspector

public struct CoreAudioOutputSnapshot: Equatable, Sendable {
    public let deviceName: String
    public let transportName: String
    public let nominalSampleRateHz: Double
    public let bitDepth: Int?
    public let channels: Int?
    public let isValid: Bool

    public init(
        deviceName: String,
        transportName: String,
        nominalSampleRateHz: Double,
        bitDepth: Int? = nil,
        channels: Int? = nil,
        isValid: Bool = true
    ) {
        self.deviceName = deviceName
        self.transportName = transportName
        self.nominalSampleRateHz = nominalSampleRateHz
        self.bitDepth = bitDepth
        self.channels = channels
        self.isValid = isValid
    }
}

public enum CoreAudioOutputInspector {
    public static func currentOutput() -> CoreAudioOutputSnapshot {
        var deviceID = AudioObjectID(kAudioObjectUnknown)
        var propSize = UInt32(MemoryLayout<AudioObjectID>.size)
        var defaultAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultAddr,
            0,
            nil,
            &propSize,
            &deviceID
        )
        guard status == noErr, deviceID != AudioObjectID(kAudioObjectUnknown) else {
            return CoreAudioOutputSnapshot(
                deviceName: "System Default Output",
                transportName: "CoreAudio",
                nominalSampleRateHz: 48000,
                bitDepth: 24,
                channels: 2,
                isValid: false
            )
        }

        let deviceName = readDeviceName(deviceID: deviceID) ?? "Mac Audio Output"
        let sampleRate = readNominalSampleRate(deviceID: deviceID) ?? 48000
        let transport = readTransportName(deviceID: deviceID)
        let format = readStreamFormat(deviceID: deviceID)

        return CoreAudioOutputSnapshot(
            deviceName: deviceName,
            transportName: transport,
            nominalSampleRateHz: sampleRate,
            bitDepth: format.bitDepth,
            channels: format.channels,
            isValid: true
        )
    }

    private static func readDeviceName(deviceID: AudioObjectID) -> String? {
        var nameRef: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &nameRef)
        guard status == noErr, let retained = nameRef?.takeRetainedValue() else {
            return nil
        }
        return retained as String
    }

    private static func readNominalSampleRate(deviceID: AudioObjectID) -> Double? {
        var rate: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &rate)
        guard status == noErr, rate > 0 else { return nil }
        return rate
    }

    private static func readTransportName(deviceID: AudioObjectID) -> String {
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &transport)
        guard status == noErr else { return "CoreAudio" }

        switch transport {
        case kAudioDeviceTransportTypeBuiltIn: return "Built-In"
        case kAudioDeviceTransportTypeUSB: return "USB Audio"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return "Bluetooth"
        case kAudioDeviceTransportTypeAirPlay: return "AirPlay"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: return "HDMI / DisplayPort"
        case kAudioDeviceTransportTypeAggregate: return "Aggregate"
        case kAudioDeviceTransportTypeVirtual: return "Virtual"
        default: return "CoreAudio"
        }
    }

    private static func readStreamFormat(deviceID: AudioObjectID) -> (bitDepth: Int?, channels: Int?) {
        var asbd = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamFormat,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &asbd)
        guard status == noErr else { return (nil, nil) }
        let bits = asbd.mBitsPerChannel > 0 ? Int(asbd.mBitsPerChannel) : nil
        let chans = asbd.mChannelsPerFrame > 0 ? Int(asbd.mChannelsPerFrame) : nil
        return (bits, chans)
    }
}

// MARK: - Signal Path Snapshot & Builder

public enum SignalTone: String, Equatable, Sendable {
    case good
    case neutral
    case warn
}

public struct SignalBadge: Equatable, Sendable {
    public let text: String
    public let tone: SignalTone

    public init(text: String, tone: SignalTone) {
        self.text = text
        self.tone = tone
    }
}

public struct SignalRow: Identifiable, Equatable, Sendable {
    public var id: String { label }
    public let label: String
    public let value: String

    public init(label: String, value: String) {
        self.label = label
        self.value = value
    }
}

public struct SignalStage: Identifiable, Equatable, Sendable {
    public let id: String
    public let icon: String
    public let title: String
    public let badge: SignalBadge?
    public let rows: [SignalRow]

    public init(id: String, icon: String, title: String, badge: SignalBadge?, rows: [SignalRow]) {
        self.id = id
        self.icon = icon
        self.title = title
        self.badge = badge
        self.rows = rows
    }
}

public struct SignalCheck: Identifiable, Equatable, Sendable {
    public var id: String { label }
    public let label: String
    public let value: String
    public let tone: SignalTone

    public init(label: String, value: String, tone: SignalTone) {
        self.label = label
        self.value = value
        self.tone = tone
    }
}

public struct SignalPathSnapshot: Equatable, Sendable {
    public let stages: [SignalStage]
    public let checks: [SignalCheck]

    public init(stages: [SignalStage], checks: [SignalCheck]) {
        self.stages = stages
        self.checks = checks
    }
}

public enum SignalPathBuilder {
    public static func build(
        stream: StreamFormatInfo?,
        decodedRateHz: Double?,
        decodedChannels: Int?,
        output: CoreAudioOutputSnapshot,
        isEqEnabled: Bool,
        transitionMode: TransitionMode,
        playerVolume: Float,
        spectralReachHz: Double?
    ) -> SignalPathSnapshot {
        // 1. Source Stage
        var sourceRows: [SignalRow] = []
        if let stream {
            sourceRows.append(SignalRow(label: "Codec", value: stream.codecName))
            if let bps = stream.bitrateBps, bps > 0 {
                sourceRows.append(SignalRow(label: "Bitrate", value: "\(Int((Double(bps) / 1000.0).rounded())) kbps"))
            }
            if let sr = stream.sampleRateHz, sr > 0 {
                sourceRows.append(SignalRow(label: "Sample Rate", value: formatKHz(Double(sr))))
            }
            if let ch = stream.channels, ch > 0 {
                sourceRows.append(SignalRow(label: "Channels", value: channelLabel(ch)))
            }
            if let bytes = stream.contentLengthBytes, bytes > 0 {
                let mb = Double(bytes) / (1024.0 * 1024.0)
                sourceRows.append(SignalRow(label: "Stream Size", value: String(format: "%.1f MB", mb)))
            }
            sourceRows.append(SignalRow(label: "Client", value: stream.clientName))
        } else {
            sourceRows.append(SignalRow(label: "Stream", value: "Waiting for track playback"))
        }

        let sourceBadge: SignalBadge? = stream.map {
            $0.isLossless
                ? SignalBadge(text: "Lossless", tone: .good)
                : SignalBadge(text: "Lossy Stream", tone: .neutral)
        }
        let sourceStage = SignalStage(
            id: "source",
            icon: "music.note",
            title: "Source",
            badge: sourceBadge,
            rows: sourceRows
        )

        // 2. Decoder Stage
        let refRate = (decodedRateHz ?? 0) > 0
            ? decodedRateHz!
            : (stream?.sampleRateHz.map(Double.init) ?? 0)
        let refChannels = decodedChannels ?? stream?.channels ?? 2

        var decoderRows: [SignalRow] = [
            SignalRow(label: "Engine", value: "AVPlayer · CoreAudio"),
            SignalRow(label: "Precision", value: "32-bit Float PCM")
        ]
        if refRate > 0 {
            decoderRows.append(SignalRow(label: "Decoded Rate", value: formatKHz(refRate)))
        }
        decoderRows.append(SignalRow(label: "Layout", value: channelLabel(refChannels)))

        let decoderStage = SignalStage(
            id: "decoder",
            icon: "cpu",
            title: "Decoder",
            badge: SignalBadge(text: "32-bit Float", tone: .good),
            rows: decoderRows
        )

        // 3. Rate & DSP Stage
        let hasValidRates = refRate > 0 && output.nominalSampleRateHz > 0
        let ratesMatch = hasValidRates && abs(refRate - output.nominalSampleRateHz) < 1.0

        let resamplingText: String
        let rateBadge: SignalBadge
        if !hasValidRates {
            resamplingText = "Inspecting stream rate"
            rateBadge = SignalBadge(text: "Pending", tone: .neutral)
        } else if ratesMatch {
            resamplingText = "None (1:1 Sample Rate Match)"
            rateBadge = SignalBadge(text: "Rate Matched", tone: .good)
        } else {
            resamplingText = "\(formatKHz(refRate)) → \(formatKHz(output.nominalSampleRateHz))"
            rateBadge = SignalBadge(text: "CoreAudio Resampled", tone: .warn)
        }

        let volumePct = Int((min(max(playerVolume, 0), 1) * 100).rounded())
        let eqSummary = isEqEnabled ? "Enabled (User Preset)" : "Bypassed"
        let mixSummary = transitionMode == .off ? "Gapless" : transitionMode.rawValue

        let dspStage = SignalStage(
            id: "dsp",
            icon: "waveform.path.ecg",
            title: "Rate & DSP",
            badge: rateBadge,
            rows: [
                SignalRow(label: "Resampling", value: resamplingText),
                SignalRow(label: "Equalizer", value: eqSummary),
                SignalRow(label: "Transition", value: mixSummary),
                SignalRow(label: "Volume Gain", value: volumePct >= 99 ? "100% (Unity)" : "\(volumePct)% Digital")
            ]
        )

        // 4. Output Hardware Stage
        var outRows: [SignalRow] = [
            SignalRow(label: "Device", value: output.deviceName),
            SignalRow(label: "Transport", value: output.transportName),
            SignalRow(label: "DAC Rate", value: formatKHz(output.nominalSampleRateHz))
        ]
        if let bits = output.bitDepth, bits > 0 {
            outRows.append(SignalRow(label: "Output Depth", value: "\(bits)-bit"))
        }
        if let outCh = output.channels, outCh > 0 {
            outRows.append(SignalRow(label: "Channels", value: channelLabel(outCh)))
        }

        let outStage = SignalStage(
            id: "output",
            icon: "hifispeaker.fill",
            title: "Output Hardware",
            badge: SignalBadge(text: output.transportName, tone: .neutral),
            rows: outRows
        )

        // Integrity Check Pills
        var checks: [SignalCheck] = []
        checks.append(SignalCheck(
            label: "Sample Rate Match",
            value: rateBadge.text,
            tone: rateBadge.tone
        ))
        checks.append(SignalCheck(
            label: "Volume Headroom",
            value: volumePct >= 99 ? "Unity (100%)" : "\(volumePct)% Attenuated",
            tone: volumePct >= 99 ? .good : .neutral
        ))
        checks.append(SignalCheck(
            label: "DSP State",
            value: (isEqEnabled || transitionMode != .off) ? "\(eqSummary) · \(mixSummary)" : "Clean Bypass",
            tone: (!isEqEnabled && transitionMode == .off) ? .good : .neutral
        ))
        if let reach = spectralReachHz, reach > 0 {
            checks.append(SignalCheck(
                label: "Measured Bandwidth",
                value: formatHz(reach),
                tone: reach >= 16_000 ? .good : .neutral
            ))
        } else {
            checks.append(SignalCheck(
                label: "Measured Bandwidth",
                value: "Play audio to measure",
                tone: .neutral
            ))
        }

        return SignalPathSnapshot(
            stages: [sourceStage, decoderStage, dspStage, outStage],
            checks: checks
        )
    }

    public static func formatKHz(_ hz: Double) -> String {
        let khz = hz / 1000.0
        if abs(khz.rounded() - khz) < 0.05 {
            return String(format: "%.0f kHz", khz)
        }
        return String(format: "%.1f kHz", khz)
    }

    public static func formatHz(_ hz: Double) -> String {
        if hz >= 1000.0 {
            return String(format: "%.1f kHz", hz / 1000.0)
        }
        return "\(Int(hz.rounded())) Hz"
    }

    private static func channelLabel(_ ch: Int) -> String {
        switch ch {
        case 1: return "Mono (1 ch)"
        case 2: return "Stereo (2 ch)"
        default: return "\(ch) channels"
        }
    }
}

// MARK: - Live Audio Metrics & Verdict

public struct AudioVerdict: Equatable, Sendable {
    public let title: String
    public let badge: String
    public let detail: String
    public let tone: SignalTone
    public let reachHz: Double
    public let cutoffHz: Double?
    public let confidence: Double

    public init(
        title: String,
        badge: String,
        detail: String,
        tone: SignalTone,
        reachHz: Double,
        cutoffHz: Double?,
        confidence: Double
    ) {
        self.title = title
        self.badge = badge
        self.detail = detail
        self.tone = tone
        self.reachHz = reachHz
        self.cutoffHz = cutoffHz
        self.confidence = confidence
    }
}

public struct FrameAnalysisResult: Equatable, Sendable {
    public let spectrumBands: [Float]
    public let spectrogramRow: [Float]
    public let leftPeakDb: Float
    public let rightPeakDb: Float
    public let rmsDb: Float
    public let crestFactorDb: Float
    public let clippedSamples: Int
    public let dominantFrequencyHz: Double
    public let estimatedReachHz: Double
    public let cutoffHz: Double?

    public init(
        spectrumBands: [Float],
        spectrogramRow: [Float],
        leftPeakDb: Float,
        rightPeakDb: Float,
        rmsDb: Float,
        crestFactorDb: Float,
        clippedSamples: Int,
        dominantFrequencyHz: Double,
        estimatedReachHz: Double,
        cutoffHz: Double?
    ) {
        self.spectrumBands = spectrumBands
        self.spectrogramRow = spectrogramRow
        self.leftPeakDb = leftPeakDb
        self.rightPeakDb = rightPeakDb
        self.rmsDb = rmsDb
        self.crestFactorDb = crestFactorDb
        self.clippedSamples = clippedSamples
        self.dominantFrequencyHz = dominantFrequencyHz
        self.estimatedReachHz = estimatedReachHz
        self.cutoffHz = cutoffHz
    }
}

public struct LiveAudioMetrics: Equatable, Sendable {
    public var spectrumBands: [Float]
    public var peakBands: [Float]
    public var leftPeakDb: Float
    public var rightPeakDb: Float
    public var rmsDb: Float
    public var crestFactorDb: Float
    public var clippedSamples: Int
    public var estimatedReachHz: Double
    public var cutoffHz: Double?
    public var decodedSampleRateHz: Double
    public var decodedChannels: Int
    public var isReceivingAudio: Bool

    public static let bandCount = 60
    public static let spectrogramBinCount = 48

    public static let empty = LiveAudioMetrics(
        spectrumBands: Array(repeating: 0, count: bandCount),
        peakBands: Array(repeating: 0, count: bandCount),
        leftPeakDb: -90,
        rightPeakDb: -90,
        rmsDb: -90,
        crestFactorDb: 0,
        clippedSamples: 0,
        estimatedReachHz: 0,
        cutoffHz: nil,
        decodedSampleRateHz: 0,
        decodedChannels: 2,
        isReceivingAudio: false
    )
}

// MARK: - Live Audio Analyzer (MTAudioProcessingTap + Accelerate vDSP)

private final class CaptureGate: @unchecked Sendable {
    private var lock = os_unfair_lock()
    private var viewerCount: Int = 0
    private var lastSubmitNs: UInt64 = 0

    func incrementViewers() {
        os_unfair_lock_lock(&lock)
        viewerCount += 1
        os_unfair_lock_unlock(&lock)
    }

    func decrementViewers() {
        os_unfair_lock_lock(&lock)
        viewerCount = max(0, viewerCount - 1)
        os_unfair_lock_unlock(&lock)
    }

    func shouldCaptureAndThrottle(minIntervalNs: UInt64 = 40_000_000) -> Bool {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }
        guard viewerCount > 0 else { return false }
        let now = DispatchTime.now().uptimeNanoseconds
        if now &- lastSubmitNs < minIntervalNs {
            return false
        }
        lastSubmitNs = now
        return true
    }
}

private final class AudioTapContext: @unchecked Sendable {
    let gate: CaptureGate
    weak var analyzer: LiveAudioAnalyzer?
    var sampleRate: Double = 44100
    var channels: Int = 2
    var isFloat: Bool = true
    var isNonInterleaved: Bool = true

    init(gate: CaptureGate, analyzer: LiveAudioAnalyzer) {
        self.gate = gate
        self.analyzer = analyzer
    }
}

private enum AudioDSPConstants {
    static let fftSize = 2048
    static let log2N: vDSP_Length = 11
    nonisolated(unsafe) static let fftSetup: FFTSetup? = vDSP_create_fftsetup(11, FFTRadix(kFFTRadix2))
    static let hannWindow: [Float] = {
        var win = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&win, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
        return win
    }()
}

@MainActor
public final class LiveAudioAnalyzer: ObservableObject {
    public static let shared = LiveAudioAnalyzer()

    @Published public private(set) var metrics: LiveAudioMetrics = .empty
    @Published public private(set) var spectrogramHistory: [[Float]] = []
    @Published public private(set) var outputDevice: CoreAudioOutputSnapshot = CoreAudioOutputInspector.currentOutput()

    private let gate = CaptureGate()
    private let dspQueue = DispatchQueue(label: "com.jinkun1998.anothermusic.audiodsp", qos: .userInitiated)
    private var tapSetupTask: Task<Void, Never>?
    private var tapSetupItem: AVPlayerItem?

    private var smoothedBands: [Float] = Array(repeating: 0, count: LiveAudioMetrics.bandCount)
    private var peakHoldBands: [Float] = Array(repeating: 0, count: LiveAudioMetrics.bandCount)
    private var maxReachHzObserved: Double = 0
    private var totalClippedObserved: Int = 0

    private init() {}

    public func beginAnalysis() {
        gate.incrementViewers()
        outputDevice = CoreAudioOutputInspector.currentOutput()
    }

    public func endAnalysis() {
        gate.decrementViewers()
    }

    public func refreshOutputDevice() {
        outputDevice = CoreAudioOutputInspector.currentOutput()
    }

    public func resetTrackStats() {
        smoothedBands = Array(repeating: 0, count: LiveAudioMetrics.bandCount)
        peakHoldBands = Array(repeating: 0, count: LiveAudioMetrics.bandCount)
        maxReachHzObserved = 0
        totalClippedObserved = 0
        spectrogramHistory = []
        metrics = .empty
        outputDevice = CoreAudioOutputInspector.currentOutput()
    }

    /// Returns the install task so callers can wait for the tap to land before the
    /// item starts playing. Assigning `audioMix` on a playing item rebuilds the live
    /// audio pipeline and clicks, so the deck has to be tapped while it is still idle.
    @discardableResult
    public func attachTap(to item: AVPlayerItem) -> Task<Void, Never> {
        // Only cancel a pending install for the same item: two decks can be tapped at
        // once while a blend runs, and one must not cancel the other.
        if tapSetupItem === item {
            tapSetupTask?.cancel()
        }
        tapSetupItem = item
        let task = Task { [weak self, weak item] in
            guard let self, let item else { return }
            guard let tracks = try? await item.asset.loadTracks(withMediaType: .audio),
                  let audioTrack = tracks.first,
                  !Task.isCancelled else {
                return
            }

            let tapContext = AudioTapContext(gate: self.gate, analyzer: self)
            var callbacks = MTAudioProcessingTapCallbacks(
                version: kMTAudioProcessingTapCallbacksVersion_0,
                clientInfo: Unmanaged.passRetained(tapContext).toOpaque(),
                init: { _, clientInfo, tapStorageOut in
                    tapStorageOut.pointee = clientInfo
                },
                finalize: { tap in
                    let storage = MTAudioProcessingTapGetStorage(tap)
                    Unmanaged<AudioTapContext>.fromOpaque(storage).release()
                },
                prepare: { tap, _, processingFormat in
                    let storage = MTAudioProcessingTapGetStorage(tap)
                    let ctx = Unmanaged<AudioTapContext>.fromOpaque(storage).takeUnretainedValue()
                    let asbd = processingFormat.pointee
                    let sr = asbd.mSampleRate > 0 ? asbd.mSampleRate : 44100
                    let ch = max(Int(asbd.mChannelsPerFrame), 1)
                    ctx.sampleRate = sr
                    ctx.channels = ch
                    ctx.isFloat = (asbd.mFormatFlags & kAudioFormatFlagIsFloat) != 0
                    ctx.isNonInterleaved = (asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0
                    let analyzer = ctx.analyzer
                    Task { @MainActor [weak analyzer] in
                        analyzer?.recordDecodedFormat(sampleRateHz: sr, channels: ch)
                    }
                },
                unprepare: { _ in },
                process: { tap, numberFrames, _, bufferListInOut, numberFramesOut, flagsOut in
                    let status = MTAudioProcessingTapGetSourceAudio(tap, numberFrames, bufferListInOut, flagsOut, nil, numberFramesOut)
                    guard status == noErr else { return }

                    let storage = MTAudioProcessingTapGetStorage(tap)
                    let ctx = Unmanaged<AudioTapContext>.fromOpaque(storage).takeUnretainedValue()
                    guard ctx.isFloat, ctx.gate.shouldCaptureAndThrottle() else { return }

                    let frameCount = min(Int(numberFramesOut.pointee), AudioDSPConstants.fftSize)
                    guard frameCount > 0 else { return }

                    let bufList = UnsafeMutableAudioBufferListPointer(bufferListInOut)
                    guard let firstBuf = bufList.first, let data0 = firstBuf.mData else { return }

                    var leftSamples: [Float] = []
                    var rightSamples: [Float] = []

                    if ctx.isNonInterleaved {
                        let floatCount = min(frameCount, Int(firstBuf.mDataByteSize) / MemoryLayout<Float>.size)
                        guard floatCount > 0 else { return }
                        let ptr0 = data0.assumingMemoryBound(to: Float.self)
                        leftSamples = Array(UnsafeBufferPointer(start: ptr0, count: floatCount))

                        if bufList.count > 1, let data1 = bufList[1].mData {
                            let floatCount1 = min(floatCount, Int(bufList[1].mDataByteSize) / MemoryLayout<Float>.size)
                            let ptr1 = data1.assumingMemoryBound(to: Float.self)
                            rightSamples = Array(UnsafeBufferPointer(start: ptr1, count: floatCount1))
                        } else {
                            rightSamples = leftSamples
                        }
                    } else {
                        let channels = max(ctx.channels, 1)
                        let totalFloats = Int(firstBuf.mDataByteSize) / MemoryLayout<Float>.size
                        let availableFrames = min(frameCount, totalFloats / channels)
                        guard availableFrames > 0 else { return }
                        let ptr = data0.assumingMemoryBound(to: Float.self)
                        leftSamples.reserveCapacity(availableFrames)
                        rightSamples.reserveCapacity(availableFrames)
                        for f in 0..<availableFrames {
                            let base = f * channels
                            leftSamples.append(ptr[base])
                            rightSamples.append(channels > 1 ? ptr[base + 1] : ptr[base])
                        }
                    }

                    ctx.analyzer?.processCapturedSamples(
                        left: leftSamples,
                        right: rightSamples,
                        sampleRate: ctx.sampleRate,
                        channels: ctx.channels
                    )
                }
            )

            var tapOut: MTAudioProcessingTap?
            let tapStatus = MTAudioProcessingTapCreate(
                kCFAllocatorDefault,
                &callbacks,
                kMTAudioProcessingTapCreationFlag_PostEffects,
                &tapOut
            )
            guard tapStatus == noErr, let tap = tapOut, !Task.isCancelled else {
                return
            }

            let params = AVMutableAudioMixInputParameters(track: audioTrack)
            params.audioTapProcessor = tap
            let mix = AVMutableAudioMix()
            mix.inputParameters = [params]
            item.audioMix = mix
        }
        tapSetupTask = task
        return task
    }

    private func recordDecodedFormat(sampleRateHz: Double, channels: Int) {
        var next = metrics
        next.decodedSampleRateHz = sampleRateHz
        next.decodedChannels = channels
        metrics = next
    }

    nonisolated private func processCapturedSamples(
        left: [Float],
        right: [Float],
        sampleRate: Double,
        channels: Int
    ) {
        dspQueue.async { [weak self] in
            guard let self else { return }
            let frame = Self.analyzeFrame(left: left, right: right, sampleRate: sampleRate)
            Task { @MainActor [weak self] in
                self?.applyFrameResult(frame, sampleRate: sampleRate, channels: channels)
            }
        }
    }

    private func applyFrameResult(_ frame: FrameAnalysisResult, sampleRate: Double, channels: Int) {
        for i in 0..<LiveAudioMetrics.bandCount {
            let target = frame.spectrumBands[i]
            let prev = smoothedBands[i]
            let smooth = target >= prev ? (prev * 0.25 + target * 0.75) : (prev * 0.72 + target * 0.28)
            smoothedBands[i] = smooth
            peakHoldBands[i] = max(smooth, max(0, peakHoldBands[i] - 0.014))
        }

        if frame.rmsDb > -65, frame.estimatedReachHz > 0 {
            if maxReachHzObserved <= 0 {
                maxReachHzObserved = frame.estimatedReachHz
            } else if frame.estimatedReachHz > maxReachHzObserved {
                maxReachHzObserved = maxReachHzObserved * 0.65 + frame.estimatedReachHz * 0.35
            } else {
                maxReachHzObserved = maxReachHzObserved * 0.96 + frame.estimatedReachHz * 0.04
            }
        }
        totalClippedObserved += frame.clippedSamples

        var nextHistory = spectrogramHistory
        nextHistory.append(frame.spectrogramRow)
        if nextHistory.count > 72 {
            nextHistory.removeFirst(nextHistory.count - 72)
        }
        spectrogramHistory = nextHistory

        metrics = LiveAudioMetrics(
            spectrumBands: smoothedBands,
            peakBands: peakHoldBands,
            leftPeakDb: frame.leftPeakDb,
            rightPeakDb: frame.rightPeakDb,
            rmsDb: frame.rmsDb,
            crestFactorDb: frame.crestFactorDb,
            clippedSamples: totalClippedObserved,
            estimatedReachHz: maxReachHzObserved > 0 ? maxReachHzObserved : frame.estimatedReachHz,
            cutoffHz: frame.cutoffHz,
            decodedSampleRateHz: sampleRate,
            decodedChannels: channels,
            isReceivingAudio: true
        )
    }

    // MARK: - Pure Testable DSP Analysis & Verdict

    nonisolated public static func analyzeFrame(left: [Float], right: [Float], sampleRate: Double) -> FrameAnalysisResult {
        let n = AudioDSPConstants.fftSize
        let halfN = n / 2
        let sr = sampleRate > 0 ? sampleRate : 44100
        let count = min(left.count, right.count)

        var mono = [Float](repeating: 0, count: n)
        var leftPeak: Float = 0
        var rightPeak: Float = 0
        var sumSq: Double = 0
        var clipped = 0

        if count > 0 {
            let copyCount = min(count, n)
            for i in 0..<copyCount {
                let l = left[i]
                let r = right[i]
                let al = abs(l)
                let ar = abs(r)
                if al > leftPeak { leftPeak = al }
                if ar > rightPeak { rightPeak = ar }
                if al >= 0.999 || ar >= 0.999 { clipped += 1 }
                sumSq += Double(l * l + r * r) * 0.5
                mono[i] = (l + r) * 0.5
            }
        }

        let meanSq = count > 0 ? sumSq / Double(min(count, n)) : 0
        let rmsLinear = sqrt(max(meanSq, 1e-10))
        let leftPeakDb = linearToDb(leftPeak)
        let rightPeakDb = linearToDb(rightPeak)
        let rmsDb = linearToDb(Float(rmsLinear))
        let maxPeakDb = max(leftPeakDb, rightPeakDb)
        let crest = max(0, maxPeakDb - rmsDb)

        var windowed = [Float](repeating: 0, count: n)
        vDSP_vmul(mono, 1, AudioDSPConstants.hannWindow, 1, &windowed, 1, vDSP_Length(n))

        var magnitudes = [Float](repeating: 0, count: halfN)
        if let setup = AudioDSPConstants.fftSetup {
            var realp = [Float](repeating: 0, count: halfN)
            var imagp = [Float](repeating: 0, count: halfN)
            var magSq = [Float](repeating: 0, count: halfN)

            realp.withUnsafeMutableBufferPointer { rBuf in
                imagp.withUnsafeMutableBufferPointer { iBuf in
                    var split = DSPSplitComplex(realp: rBuf.baseAddress!, imagp: iBuf.baseAddress!)
                    windowed.withUnsafeBufferPointer { winBuf in
                        winBuf.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: halfN) { cPtr in
                            vDSP_ctoz(cPtr, 2, &split, 1, vDSP_Length(halfN))
                        }
                    }
                    vDSP_fft_zrip(setup, &split, 1, AudioDSPConstants.log2N, FFTDirection(FFT_FORWARD))
                    split.imagp[0] = 0.0
                    vDSP_zvmags(&split, 1, &magSq, 1, vDSP_Length(halfN))
                }
            }

            let scale = 1.0 / Float(n)
            for k in 0..<halfN {
                magnitudes[k] = sqrt(max(magSq[k], 0)) * scale
            }
        }

        // Peak bin & spectral reach calculation (ignoring DC bin 0)
        var peakMag: Float = 1e-7
        var peakBin = 1
        for k in 1..<halfN where magnitudes[k] > peakMag {
            peakMag = magnitudes[k]
            peakBin = k
        }
        let dominantHz = Double(peakBin) * sr / Double(n)

        let nyquist = sr * 0.5
        let maxPlotHz = min(22_050.0, nyquist)
        let minPlotHz = 20.0
        let spectrumBands = sampleLogBands(
            magnitudes: magnitudes,
            sampleRate: sr,
            fftSize: n,
            minHz: minPlotHz,
            maxHz: maxPlotHz,
            bandCount: LiveAudioMetrics.bandCount
        )
        let spectrogramRow = sampleLogBands(
            magnitudes: magnitudes,
            sampleRate: sr,
            fftSize: n,
            minHz: minPlotHz,
            maxHz: maxPlotHz,
            bandCount: LiveAudioMetrics.spectrogramBinCount
        )

        // Highest active frequency carrying real energy (-54 dB relative to peak and above -78 dBFS floor)
        let relThreshold = peakMag * pow(10.0, -54.0 / 20.0)
        let absThreshold: Float = pow(10.0, -78.0 / 20.0)
        let gateThreshold = max(relThreshold, absThreshold)

        var highestActiveBin = 0
        for k in stride(from: halfN - 1, through: 1, by: -1) {
            if magnitudes[k] >= gateThreshold {
                highestActiveBin = k
                break
            }
        }
        let reachHz = highestActiveBin > 0 ? min(Double(highestActiveBin) * sr / Double(n), nyquist) : 0.0
        let cutoffHz: Double? = (reachHz > 1000 && reachHz < nyquist * 0.90) ? reachHz : nil

        return FrameAnalysisResult(
            spectrumBands: spectrumBands,
            spectrogramRow: spectrogramRow,
            leftPeakDb: leftPeakDb,
            rightPeakDb: rightPeakDb,
            rmsDb: rmsDb,
            crestFactorDb: crest,
            clippedSamples: clipped,
            dominantFrequencyHz: dominantHz,
            estimatedReachHz: reachHz,
            cutoffHz: cutoffHz
        )
    }

    nonisolated public static func computeVerdict(
        stream: StreamFormatInfo?,
        reachHz: Double,
        cutoffHz: Double?
    ) -> AudioVerdict {
        guard let stream else {
            return AudioVerdict(
                title: "Awaiting Audio Signal",
                badge: "IDLE",
                detail: "Start playback to inspect container metadata and real-time spectral reach.",
                tone: .neutral,
                reachHz: reachHz,
                cutoffHz: cutoffHz,
                confidence: 0
            )
        }

        let codec = stream.codecName
        let kbps = stream.bitrateBps.map { "\(Int((Double($0) / 1000.0).rounded())) kbps " } ?? ""

        if reachHz <= 0 {
            return AudioVerdict(
                title: "\(kbps)\(codec) Stream Ready",
                badge: stream.isLossless ? "LOSSLESS CONTAINER" : "EXPECTED STREAM",
                detail: "Stream metadata resolved. Play audio to verify real-time frequency extension.",
                tone: .neutral,
                reachHz: 0,
                cutoffHz: cutoffHz,
                confidence: 0.5
            )
        }

        let reachText = SignalPathBuilder.formatHz(reachHz)
        if stream.isLossless {
            if reachHz >= 19_000 {
                return AudioVerdict(
                    title: "Verified Full-Bandwidth Audio",
                    badge: "HIGH CONFIDENCE",
                    detail: "Harmonic content extends to \(reachText), consistent with a genuine \(codec) master.",
                    tone: .good,
                    reachHz: reachHz,
                    cutoffHz: cutoffHz,
                    confidence: 0.92
                )
            } else {
                return AudioVerdict(
                    title: "Early High-Frequency Roll-Off",
                    badge: "CHECK MASTER",
                    detail: "Spectral energy tapers off around \(reachText), below typical full-range lossless extension.",
                    tone: .warn,
                    reachHz: reachHz,
                    cutoffHz: cutoffHz,
                    confidence: 0.74
                )
            }
        }

        if reachHz >= 15_500 {
            return AudioVerdict(
                title: "Expected High-Quality \(codec) Stream",
                badge: "CLEAN STREAM",
                detail: "Measured bandwidth reaches \(reachText), matching a clean \(kbps)\(codec) encode.",
                tone: .good,
                reachHz: reachHz,
                cutoffHz: cutoffHz,
                confidence: 0.88
            )
        } else {
            return AudioVerdict(
                title: "Band-Limited Lossy Stream",
                badge: "BANDWIDTH CAP",
                detail: "Energy rolls off around \(reachText), typical of lower-bitrate compression or warm mastering.",
                tone: .neutral,
                reachHz: reachHz,
                cutoffHz: cutoffHz,
                confidence: 0.78
            )
        }
    }

    nonisolated private static func sampleLogBands(
        magnitudes: [Float],
        sampleRate: Double,
        fftSize: Int,
        minHz: Double,
        maxHz: Double,
        bandCount: Int
    ) -> [Float] {
        guard bandCount > 0, !magnitudes.isEmpty, maxHz > minHz else {
            return Array(repeating: 0, count: max(bandCount, 0))
        }
        let halfN = magnitudes.count
        var out = [Float](repeating: 0, count: bandCount)
        let logRatio = log(maxHz / minHz)

        for b in 0..<bandCount {
            let fLow = minHz * exp(logRatio * Double(b) / Double(bandCount))
            let fHigh = minHz * exp(logRatio * Double(b + 1) / Double(bandCount))
            let mid = (fLow + fHigh) * 0.5

            let rawLow = Int(floor(fLow * Double(fftSize) / sampleRate))
            let rawHigh = Int(ceil(fHigh * Double(fftSize) / sampleRate))
            let centerBin = Int((mid * Double(fftSize) / sampleRate).rounded())

            let lo = min(max(min(rawLow, centerBin), 1), halfN - 1)
            let hi = min(max(max(rawHigh, centerBin), lo), halfN - 1)

            var maxMag: Float = 0
            for k in lo...hi where magnitudes[k] > maxMag {
                maxMag = magnitudes[k]
            }

            let db = linearToDb(maxMag)
            let normalized = min(max((db + 78.0) / 76.0, 0.0), 1.0)
            out[b] = normalized
        }
        return out
    }

    nonisolated private static func linearToDb(_ linear: Float) -> Float {
        let clamped = max(linear, 1e-4) // -80 dB floor
        return max(20.0 * log10(clamped), -90.0)
    }
}
