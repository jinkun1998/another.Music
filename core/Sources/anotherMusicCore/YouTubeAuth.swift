import Foundation

/// The signed-in YouTube Music session, when there is one.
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

/// Where the core gets the signed-in session from. The core cannot reach the Keychain itself,
/// so each platform hands it over.
public protocol YouTubeAuthProviding: AnyObject, Sendable {
    @MainActor func currentAuthSnapshot() -> YouTubeAuthSnapshot?
}

/// The signed request header YouTube Music expects for cookie authenticated calls.
public func makeSapisidHashHeader(
    sapisid: String,
    timestamp: Int = Int(Date().timeIntervalSince1970),
    origin: String = "https://music.youtube.com"
) -> String {
    let payload = "\(timestamp) \(sapisid) \(origin)"
    return "SAPISIDHASH \(timestamp)_\(sha1Hex(payload))"
}

/// The page id YouTube uses for sync, taken from the data sync id when there is one.
public func normalizePageId(from dataSyncId: String?) -> String? {
    guard let raw = dataSyncId?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
        return nil
    }
    guard let range = raw.range(of: "||") else {
        return nil
    }
    let suffix = String(raw[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
    return suffix.isEmpty ? nil : suffix
}
