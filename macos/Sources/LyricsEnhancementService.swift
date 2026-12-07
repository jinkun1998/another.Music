import CoreFoundation
import Foundation
import Security

// MARK: - Display & Provider Enums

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

// MARK: - Script Detection & Romanization

public enum LyricScript: Equatable, Sendable {
    case japanese
    case chinese
    case korean
    case otherNonLatin
    case latin
}

public enum LyricsRomanizer {
    public static func detectScript(in text: String) -> LyricScript {
        var hasKana = false
        var hasHangul = false
        var hasHan = false
        var hasOtherNonLatin = false

        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x309F).contains(v) || (0x30A0...0x30FF).contains(v) || (0xFF65...0xFF9F).contains(v) {
                hasKana = true
            } else if (0xAC00...0xD7AF).contains(v) || (0x1100...0x11FF).contains(v) || (0x3130...0x318F).contains(v) {
                hasHangul = true
            } else if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) || (0xF900...0xFAFF).contains(v) {
                hasHan = true
            } else if !scalar.isASCII && CharacterSet.letters.contains(scalar) {
                hasOtherNonLatin = true
            }
        }

        if hasKana { return .japanese }
        if hasHangul { return .korean }
        if hasHan { return .chinese }
        if hasOtherNonLatin { return .otherNonLatin }
        return .latin
    }

    public static func detectSongScript(lines: [LyricLine]) -> LyricScript {
        var counts: [LyricScript: Int] = [:]
        var anyKana = false
        for line in lines {
            let script = detectScript(in: line.text)
            if script == .japanese {
                anyKana = true
            }
            if script != .latin {
                counts[script, default: 0] += 1
            }
        }
        if anyKana {
            return .japanese
        }
        return counts.max(by: { $0.value < $1.value })?.key ?? .latin
    }

    public static func romanize(_ text: String, scriptHint: LyricScript? = nil) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let detected = detectScript(in: trimmed)
        guard detected != .latin else { return nil }

        let effectiveScript: LyricScript
        if detected == .chinese && scriptHint == .japanese {
            effectiveScript = .japanese
        } else {
            effectiveScript = detected
        }

        let rawResult: String?
        switch effectiveScript {
        case .japanese:
            rawResult = romanizeJapanese(trimmed)
        case .chinese:
            rawResult = trimmed.applyingTransform(.mandarinToLatin, reverse: false)
        case .korean:
            rawResult = trimmed
                .applyingTransform(.toLatin, reverse: false)?
                .applyingTransform(.stripCombiningMarks, reverse: false)
        case .otherNonLatin:
            rawResult = trimmed.applyingTransform(.toLatin, reverse: false)
        case .latin:
            return nil
        }

        guard let normalized = rawResult.map(normalizeSpacing),
              !normalized.isEmpty,
              normalized != trimmed else {
            return nil
        }
        return normalized
    }

    private static func romanizeJapanese(_ text: String) -> String {
        let nsText = text as NSString
        let cfStr = text as CFString
        let fullRange = CFRangeMake(0, CFStringGetLength(cfStr))
        let locale = Locale(identifier: "ja") as CFLocale
        guard let tokenizer = CFStringTokenizerCreate(kCFAllocatorDefault, cfStr, fullRange, kCFStringTokenizerUnitWord, locale) else {
            return text.applyingTransform(.toLatin, reverse: false) ?? text
        }

        var parts: [String] = []
        var cursor = 0
        var lastWasWord = false

        var tokenType = CFStringTokenizerAdvanceToNextToken(tokenizer)
        while tokenType != [] {
            let tokenRange = CFStringTokenizerGetCurrentTokenRange(tokenizer)
            if tokenRange.location > cursor {
                let gap = nsText.substring(with: NSRange(location: cursor, length: tokenRange.location - cursor))
                parts.append(gap)
                if gap.rangeOfCharacter(from: .whitespacesAndNewlines) != nil {
                    lastWasWord = false
                }
            }

            let rawToken = nsText.substring(with: NSRange(location: tokenRange.location, length: tokenRange.length))
            let attr = CFStringTokenizerCopyCurrentTokenAttribute(tokenizer, kCFStringTokenizerAttributeLatinTranscription)
            let latinAttr = (attr as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let tokenHasJapanese = containsJapaneseScalars(rawToken)

            let rendered: String
            if tokenHasJapanese, let latin = latinAttr, !latin.isEmpty {
                rendered = latin
            } else if tokenHasJapanese {
                rendered = rawToken.applyingTransform(.toLatin, reverse: false) ?? rawToken
            } else {
                rendered = rawToken
            }

            let isWord = tokenHasJapanese || rawToken.rangeOfCharacter(from: .alphanumerics) != nil
            if lastWasWord && isWord {
                parts.append(" ")
            }
            parts.append(rendered)
            lastWasWord = isWord

            cursor = tokenRange.location + tokenRange.length
            tokenType = CFStringTokenizerAdvanceToNextToken(tokenizer)
        }

        if cursor < nsText.length {
            parts.append(nsText.substring(from: cursor))
        }

        return parts.joined()
    }

    private static func containsJapaneseScalars(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x309F).contains(v)
                || (0x30A0...0x30FF).contains(v)
                || (0xFF65...0xFF9F).contains(v)
                || (0x4E00...0x9FFF).contains(v)
                || (0x3400...0x4DBF).contains(v) {
                return true
            }
        }
        return false
    }

    private static func normalizeSpacing(_ input: String) -> String {
        var cleaned = input
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        for punct in [" ,", " .", " !", " ?", " )", " ]"] {
            cleaned = cleaned.replacingOccurrences(of: punct, with: String(punct.dropFirst()))
        }
        for openPunct in ["( ", "[ "] {
            cleaned = cleaned.replacingOccurrences(of: openPunct, with: String(openPunct.dropLast()))
        }
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - API Key Keychain Store (AI Providers Only)

public enum LyricsKeychainStore {
    private static let service = "com.jinkun1998.anothermusic.lyrics"
    private static let account = "translationApiKey"

    private static var isRunningUnitTests: Bool {
        NSClassFromString("XCTestCase") != nil ||
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    public static func loadAPIKey() -> String? {
        guard !isRunningUnitTests else { return nil }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8),
              !value.isEmpty else {
            return nil
        }
        return value
    }

    public static func saveAPIKey(_ key: String) {
        guard !isRunningUnitTests else { return }
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            deleteAPIKey()
            return
        }
        guard let data = trimmed.data(using: .utf8) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var newItem = query
            newItem[kSecValueData as String] = data
            SecItemAdd(newItem as CFDictionary, nil)
        }
    }

    public static func deleteAPIKey() {
        guard !isRunningUnitTests else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - Translation Service

public actor LyricsTranslationService {
    public static let shared = LyricsTranslationService()

    private static let lineMarker = "\n@@@\n"
    private static let batchCharBudget = 1500
    private static let markerRegex = try? NSRegularExpression(pattern: #"\s*@@@\s*"#)

    private let session: URLSession
    private var cache: [String: [String]] = [:]

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 25
        self.session = URLSession(configuration: config)
    }

    // MARK: - Pure Testable Helpers

    public static func allowsEndpointURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        if scheme == "https" { return url.host?.isEmpty == false }
        guard scheme == "http", let host = url.host?.lowercased(), !host.isEmpty else {
            return false
        }
        if host == "localhost" || host == "127.0.0.1" || host == "::1" || host.hasSuffix(".local") {
            return true
        }
        let parts = host.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4, parts.allSatisfy({ (0...255).contains($0) }) else {
            return false
        }
        if parts[0] == 10 { return true }
        if parts[0] == 192 && parts[1] == 168 { return true }
        if parts[0] == 172 && (16...31).contains(parts[1]) { return true }
        return false
    }

    public static func parseGoogleGTXResponse(_ data: Data, expectedCount: Int) -> [String]? {
        guard expectedCount > 0,
              let root = try? JSONSerialization.jsonObject(with: data) as? [Any],
              let segments = root.first as? [Any] else {
            return nil
        }

        var joined = ""
        for seg in segments {
            guard let pair = seg as? [Any], let piece = pair.first as? String else { continue }
            joined += piece
        }
        guard !joined.isEmpty else { return nil }

        let parts = splitMarkerParts(joined)
        return parts.count == expectedCount ? parts : nil
    }

    private static func splitMarkerParts(_ text: String) -> [String] {
        guard let regex = markerRegex else {
            return text.components(separatedBy: "@@@").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        }
        let sentinel = "\u{0000}"
        let range = NSRange(location: 0, length: text.utf16.count)
        let replaced = regex.stringByReplacingMatches(in: text, range: range, withTemplate: sentinel)
        return replaced.components(separatedBy: sentinel).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    // MARK: - Translation Execution

    public func translate(
        trackId: String,
        lines: [LyricLine],
        targetLanguage: String,
        provider: LyricsTranslationProvider = .google,
        customEndpoint: String = "",
        customModel: String = ""
    ) async -> [String]? {
        guard !lines.isEmpty else { return [] }
        let target = targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { return nil }

        let cacheKey = "\(trackId)|\(provider.rawValue)|\(target)|\(lines.count)|\(customModel)"
        if let cached = cache[cacheKey], cached.count == lines.count {
            return cached
        }

        // Deduplicate unique non-empty lines to reduce network calls while preserving exact row alignment
        var uniqueIndexByText: [String: Int] = [:]
        var uniqueLines: [String] = []
        var lineToUniqueIdx: [Int?] = Array(repeating: nil, count: lines.count)

        for (i, line) in lines.enumerated() {
            let trimmed = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            if let existing = uniqueIndexByText[trimmed] {
                lineToUniqueIdx[i] = existing
            } else {
                let idx = uniqueLines.count
                uniqueIndexByText[trimmed] = idx
                uniqueLines.append(trimmed)
                lineToUniqueIdx[i] = idx
            }
        }

        guard !uniqueLines.isEmpty else {
            return Array(repeating: "", count: lines.count)
        }

        let translatedUnique: [String]?
        switch provider {
        case .google:
            translatedUnique = await translateWithGoogleGTX(lines: uniqueLines, targetLanguage: target)
        case .openRouter, .openAI, .gemini, .ollama, .custom:
            translatedUnique = await translateWithAIChat(
                lines: uniqueLines,
                targetLanguage: target,
                provider: provider,
                customEndpoint: customEndpoint,
                customModel: customModel
            )
        }

        guard let translatedUnique, translatedUnique.count == uniqueLines.count else {
            return nil
        }

        let mapped: [String] = lines.indices.map { idx in
            guard let uIdx = lineToUniqueIdx[idx] else { return "" }
            return translatedUnique[uIdx]
        }
        cache[cacheKey] = mapped
        return mapped
    }

    private func translateWithGoogleGTX(lines: [String], targetLanguage: String) async -> [String]? {
        var result: [String] = []
        result.reserveCapacity(lines.count)

        var batch: [String] = []
        var budget = 0

        func flushBatch() async -> Bool {
            guard !batch.isEmpty else { return true }
            if let batchOut = await translateGoogleBatch(lines: batch, targetLanguage: targetLanguage) {
                result.append(contentsOf: batchOut)
                batch.removeAll(keepingCapacity: true)
                budget = 0
                return true
            }
            if let lineOut = await translateGoogleLineByLine(lines: batch, targetLanguage: targetLanguage) {
                result.append(contentsOf: lineOut)
                batch.removeAll(keepingCapacity: true)
                budget = 0
                return true
            }
            return false
        }

        for line in lines {
            if budget + line.count > Self.batchCharBudget && !batch.isEmpty {
                let ok = await flushBatch()
                if !ok { return nil }
            }
            batch.append(line)
            budget += line.count + Self.lineMarker.count
        }

        let ok = await flushBatch()
        guard ok, result.count == lines.count else { return nil }
        return result
    }

    private func translateGoogleBatch(lines: [String], targetLanguage: String) async -> [String]? {
        guard !lines.isEmpty else { return [] }
        let payload = lines.joinToStringMarker(Self.lineMarker)

        var comp = URLComponents(string: "https://translate.googleapis.com/translate_a/single")
        comp?.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: "auto"),
            URLQueryItem(name: "tl", value: targetLanguage),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: payload)
        ]
        guard let url = comp?.url else { return nil }

        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")

        guard let (data, resp) = try? await session.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else {
            return nil
        }
        return Self.parseGoogleGTXResponse(data, expectedCount: lines.count)
    }

    private func translateGoogleLineByLine(lines: [String], targetLanguage: String) async -> [String]? {
        var resolved: [String?] = Array(repeating: nil, count: lines.count)
        let batchSize = 4

        var start = 0
        while start < lines.count {
            let end = min(start + batchSize, lines.count)
            await withTaskGroup(of: (Int, String?).self) { group in
                for idx in start..<end {
                    let line = lines[idx]
                    group.addTask {
                        let single = await self.translateGoogleBatch(lines: [line], targetLanguage: targetLanguage)
                        return (idx, single?.first)
                    }
                }
                for await (idx, val) in group {
                    resolved[idx] = val
                }
            }
            start = end
        }

        guard resolved.contains(where: { $0 != nil }) else { return nil }
        return resolved.enumerated().map { idx, val in val ?? lines[idx] }
    }

    private func translateWithAIChat(
        lines: [String],
        targetLanguage: String,
        provider: LyricsTranslationProvider,
        customEndpoint: String,
        customModel: String
    ) async -> [String]? {
        let rawEndpoint: String
        let typed = customEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        if provider == .custom || (provider == .ollama && !typed.isEmpty) {
            rawEndpoint = typed.hasSuffix("/chat/completions") ? typed : typed.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/chat/completions"
        } else {
            rawEndpoint = provider.chatURLString
        }

        guard let url = URL(string: rawEndpoint), Self.allowsEndpointURL(url) else {
            return nil
        }

        let apiKey = LyricsKeychainStore.loadAPIKey() ?? ""
        if provider.needsKey && apiKey.isEmpty {
            return nil
        }

        let modelName = customModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? provider.defaultModel
            : customModel.trimmingCharacters(in: .whitespacesAndNewlines)

        let langName = LyricsLanguageOption.label(for: targetLanguage)
        let linesJSON = (try? JSONSerialization.data(withJSONObject: lines))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "[]"

        let prompt = """
        Translate every lyric line in the JSON array below naturally into \(langName) (\(targetLanguage)).
        Return ONLY a valid JSON array of strings with exact length \(lines.count) preserving line order. Do not add markdown, commentary, or extra items.
        Input: \(linesJSON)
        """

        let payload: [String: Any] = [
            "model": modelName,
            "temperature": 0.2,
            "messages": [
                ["role": "system", "content": "You are a precise song lyric translator. Output strictly a JSON array of translated strings."],
                ["role": "user", "content": prompt]
            ]
        ]

        guard let httpBody = try? JSONSerialization.data(withJSONObject: payload) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = httpBody

        guard let (data, resp) = try? await session.data(for: req),
              (200...299).contains((resp as? HTTPURLResponse)?.statusCode ?? 0),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            return nil
        }

        return parseJSONStringArray(content, expectedCount: lines.count)
    }

    private func parseJSONStringArray(_ raw: String, expectedCount: Int) -> [String]? {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            let stripped = cleaned.components(separatedBy: .newlines)
                .dropFirst()
                .dropLast()
                .joined(separator: "\n")
            cleaned = stripped.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let start = cleaned.firstIndex(of: "["), let end = cleaned.lastIndex(of: "]") {
            cleaned = String(cleaned[start...end])
        }
        guard let data = cleaned.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [String],
              arr.count == expectedCount else {
            return nil
        }
        return arr.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }
}

private extension Array where Element == String {
    func joinToStringMarker(_ separator: String) -> String {
        joined(separator: separator)
    }
}
