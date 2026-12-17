import Foundation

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
    public let userAgent: String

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
        clientName: String = "VISIONOS",
        userAgent: String = playbackUserAgent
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
        self.userAgent = userAgent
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
