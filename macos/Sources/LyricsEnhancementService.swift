import CoreFoundation
import Foundation
import Security

// MARK: - Display & Provider Enums

// MARK: - Script Detection & Romanization

// MARK: - API Key Keychain Store (AI Providers Only)

/// Lets the shared translation service read the key the app keeps in the Keychain.
public struct LyricsKeychainProvider: LyricsAPIKeyProviding {
    public init() {}

    public func apiKey() -> String? {
        LyricsKeychainStore.loadAPIKey()
    }
}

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

private extension Array where Element == String {
    func joinToStringMarker(_ separator: String) -> String {
        joined(separator: separator)
    }
}

import CoreFoundation
import Foundation
import Security

// MARK: - Romanization (macOS only)

// The system's Latin transliteration is a macOS service, so the romanizer lives here. Every
// other app uses its own transliteration or skips it.
public extension LyricsRomanizer {
    static func romanize(_ text: String, scriptHint: LyricScript? = nil) -> String? {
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
