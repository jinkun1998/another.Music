import Foundation

public enum LyricsDisplayMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case original = "Original"
    case romanized = "Romanize"
    case translated = "Translate"
    case both = "Both"

    public var id: String { rawValue }
}

public enum LyricsTranslationProvider: String, CaseIterable, Codable, Sendable, Identifiable {
    case google = "Google Translate"
    case openRouter = "OpenRouter"
    case openAI = "OpenAI"
    case gemini = "Google Gemini"
    case ollama = "Ollama (Local)"
    case custom = "Custom"

    public var id: String { rawValue }

    public var chatURLString: String {
        switch self {
        case .google: return ""
        case .openRouter: return "https://openrouter.ai/api/v1/chat/completions"
        case .openAI: return "https://api.openai.com/v1/chat/completions"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"
        case .ollama: return "http://localhost:11434/v1/chat/completions"
        case .custom: return ""
        }
    }

    public var defaultModel: String {
        switch self {
        case .google: return ""
        case .openRouter: return "openrouter/auto"
        case .openAI: return "gpt-4o-mini"
        case .gemini: return "gemini-2.5-flash"
        case .ollama: return "llama3.2"
        case .custom: return "gpt-4o-mini"
        }
    }

    public var needsKey: Bool {
        switch self {
        case .google, .ollama: return false
        case .openRouter, .openAI, .gemini, .custom: return true
        }
    }

    public var isAI: Bool {
        self != .google
    }
}

public struct LyricsLanguageOption: Identifiable, Hashable, Sendable {
    public let code: String
    public let name: String
    public var id: String { code }

    public var shortBadge: String {
        code.uppercased()
    }

    public init(code: String, name: String) {
        self.code = code
        self.name = name
    }

    public static let all: [LyricsLanguageOption] = [
        LyricsLanguageOption(code: "en", name: "English"),
        LyricsLanguageOption(code: "vi", name: "Vietnamese"),
        LyricsLanguageOption(code: "ja", name: "Japanese"),
        LyricsLanguageOption(code: "ko", name: "Korean"),
        LyricsLanguageOption(code: "zh-CN", name: "Chinese (Simplified)"),
        LyricsLanguageOption(code: "zh-TW", name: "Chinese (Traditional)"),
        LyricsLanguageOption(code: "es", name: "Spanish"),
        LyricsLanguageOption(code: "fr", name: "French"),
        LyricsLanguageOption(code: "de", name: "German"),
        LyricsLanguageOption(code: "th", name: "Thai"),
        LyricsLanguageOption(code: "id", name: "Indonesian"),
        LyricsLanguageOption(code: "ru", name: "Russian")
    ]

    public static var defaultCode: String {
        defaultTargetLanguageCode()
    }

    public static func label(for code: String) -> String {
        all.first(where: { $0.code.caseInsensitiveCompare(code) == .orderedSame })?.name ?? code.uppercased()
    }

    public static func defaultTargetLanguageCode(preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        guard let first = preferredLanguages.first?.trimmingCharacters(in: .whitespacesAndNewlines), !first.isEmpty else {
            return "en"
        }
        let lower = first.lowercased()
        if lower.hasPrefix("zh-hant") || lower.hasPrefix("zh-tw") || lower.hasPrefix("zh-hk") {
            return "zh-TW"
        }
        if lower.hasPrefix("zh") {
            return "zh-CN"
        }
        let base = lower.split(separator: "-").first.map(String.init) ?? "en"
        if let match = all.first(where: { $0.code.lowercased() == base }) {
            return match.code
        }
        return "en"
    }
}
