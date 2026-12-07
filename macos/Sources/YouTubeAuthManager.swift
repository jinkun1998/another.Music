import Foundation
import CryptoKit
import Security
import Combine

public extension Notification.Name {
    static let youtubeLibraryDidSync = Notification.Name("anotherMusicYouTubeLibraryDidSync")
}

public struct YouTubeAuthSnapshot: Codable, Sendable, Equatable {
    public let cookie: String
    public let sapisid: String
    public let visitorData: String?
    public let dataSyncId: String?

    public init(cookie: String, sapisid: String, visitorData: String? = nil, dataSyncId: String? = nil) {
        self.cookie = cookie
        self.sapisid = sapisid
        self.visitorData = visitorData
        self.dataSyncId = dataSyncId
    }
}

public struct YouTubeAccountSummary: Codable, Equatable, Sendable {
    public let name: String
    public let email: String?
    public let handle: String?
    public let avatarUrl: String?

    public init(name: String, email: String? = nil, handle: String? = nil, avatarUrl: String? = nil) {
        self.name = name
        self.email = email
        self.handle = handle
        self.avatarUrl = avatarUrl
    }
}

@MainActor
public final class YouTubeAuthManager: ObservableObject {
    public static let shared = YouTubeAuthManager()

    @Published public private(set) var isSignedIn: Bool = false
    @Published public private(set) var account: YouTubeAccountSummary? = nil
    @Published public private(set) var isSyncingYouTube: Bool = false
    @Published public private(set) var lastYouTubeSyncDate: Date? = nil
    @Published public private(set) var lastSyncError: String? = nil

    private struct StoredSession: Codable {
        var snapshot: YouTubeAuthSnapshot
        var account: YouTubeAccountSummary?
        var lastSyncDate: Date?
    }

    private var authSnapshot: YouTubeAuthSnapshot? = nil

    private static let keychainService = "com.jinkun1998.anothermusic.youtube"
    private static let keychainAccount = "session"

    private static var isRunningUnitTests: Bool {
        NSClassFromString("XCTestCase") != nil ||
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    private init() {
        loadFromKeychain()
    }

    // MARK: - Pure Static Helpers (Non-Isolated for Cross-Actor & Test Use)

    nonisolated public static func parseCookieMap(_ cookieString: String) -> [String: String] {
        var map: [String: String] = [:]
        for rawPart in cookieString.components(separatedBy: ";") {
            let part = rawPart.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !part.isEmpty, let eqIdx = part.firstIndex(of: "=") else { continue }
            let key = String(part[..<eqIdx]).trimmingCharacters(in: .whitespaces)
            let value = String(part[part.index(after: eqIdx)...]).trimmingCharacters(in: .whitespaces)
            if !key.isEmpty && !value.isEmpty {
                map[key] = value
            }
        }
        return map
    }

    nonisolated public static func extractSapisid(from cookieString: String) -> String? {
        let map = parseCookieMap(cookieString)
        for key in ["SAPISID", "__Secure-3PAPISID", "__Secure-1PAPISID"] {
            if let val = map[key], !val.isEmpty {
                return val
            }
        }
        return nil
    }

    nonisolated public static func makeSapisidHashHeader(
        sapisid: String,
        timestamp: Int = Int(Date().timeIntervalSince1970),
        origin: String = "https://music.youtube.com"
    ) -> String {
        let payload = "\(timestamp) \(sapisid) \(origin)"
        let digest = Insecure.SHA1.hash(data: Data(payload.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return "SAPISIDHASH \(timestamp)_\(hex)"
    }

    nonisolated public static func normalizePageId(from dataSyncId: String?) -> String? {
        guard let raw = dataSyncId?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        guard let range = raw.range(of: "||") else {
            return nil
        }
        let suffix = String(raw[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        return suffix.isEmpty ? nil : suffix
    }

    // MARK: - Session Lifecycle

    public func currentAuthSnapshot() -> YouTubeAuthSnapshot? {
        authSnapshot
    }

    @discardableResult
    public func saveSession(cookie: String, visitorData: String?, dataSyncId: String?) async -> Bool {
        guard let sapisid = Self.extractSapisid(from: cookie) else {
            lastSyncError = "Missing YouTube Music SAPISID session cookie."
            return false
        }

        let snapshot = YouTubeAuthSnapshot(
            cookie: cookie,
            sapisid: sapisid,
            visitorData: visitorData?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
            dataSyncId: dataSyncId?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        )
        self.authSnapshot = snapshot
        self.isSignedIn = true
        self.lastSyncError = nil
        persistToKeychain()

        if let info = await InnerTubeService.shared.fetchAccountInfo(auth: snapshot) {
            self.account = info
            LibraryStore.shared.updateYouTubeAccountSummary(info)
            persistToKeychain()
        }

        await syncYouTubeLibrary()
        return true
    }

    public func syncYouTubeLibrary() async {
        guard let snapshot = authSnapshot else { return }
        if isSyncingYouTube { return }

        isSyncingYouTube = true
        lastSyncError = nil
        defer { isSyncingYouTube = false }

        if account == nil, let info = await InnerTubeService.shared.fetchAccountInfo(auth: snapshot) {
            self.account = info
            LibraryStore.shared.updateYouTubeAccountSummary(info)
        }

        async let historyTask = InnerTubeService.shared.fetchYouTubeHistory(maxPages: 2)
        async let likedTask = InnerTubeService.shared.fetchYouTubeLikedSongs(maxPages: 2)

        let (ytHistory, ytLiked) = await (historyTask, likedTask)
        LibraryStore.shared.mergeYouTubeSync(history: ytHistory, liked: ytLiked)

        self.lastYouTubeSyncDate = Date()
        persistToKeychain()
        NotificationCenter.default.post(name: .youtubeLibraryDidSync, object: nil)
    }

    public func signOut() {
        authSnapshot = nil
        account = nil
        isSignedIn = false
        isSyncingYouTube = false
        lastYouTubeSyncDate = nil
        lastSyncError = nil
        deleteFromKeychain()
        LibraryStore.shared.updateYouTubeAccountSummary(nil)
        NotificationCenter.default.post(name: .youtubeLibraryDidSync, object: nil)
    }

    // MARK: - macOS Keychain Storage

    private func loadFromKeychain() {
        guard !Self.isRunningUnitTests else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.keychainService,
            kSecAttrAccount as String: Self.keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let stored = try? JSONDecoder().decode(StoredSession.self, from: data) else {
            return
        }

        self.authSnapshot = stored.snapshot
        self.account = stored.account
        self.lastYouTubeSyncDate = stored.lastSyncDate
        self.isSignedIn = true
    }

    private func persistToKeychain() {
        guard !Self.isRunningUnitTests, let authSnapshot else { return }
        let stored = StoredSession(snapshot: authSnapshot, account: account, lastSyncDate: lastYouTubeSyncDate)
        guard let data = try? JSONEncoder().encode(stored) else { return }

        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.keychainService,
            kSecAttrAccount as String: Self.keychainAccount
        ]
        SecItemDelete(baseQuery as CFDictionary)

        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(addQuery as CFDictionary, nil)
    }

    private func deleteFromKeychain() {
        guard !Self.isRunningUnitTests else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.keychainService,
            kSecAttrAccount as String: Self.keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
