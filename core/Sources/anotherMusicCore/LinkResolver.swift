import Foundation
#if canImport(FoundationNetworking)
// On Linux the networking types live in their own module.
import FoundationNetworking
#endif

/// Streaming services a track can be resolved to. `id` is the name Kurl uses for the platform.
public enum StreamingPlatform: String, CaseIterable, Identifiable, Codable, Sendable {
    case spotify
    case appleMusic
    case youtubeMusic
    case soundcloud
    case beatport
    case bandcamp
    case amazonMusic
    case tidal
    case deezer

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .spotify: return "Spotify"
        case .appleMusic: return "Apple Music"
        case .youtubeMusic: return "YouTube Music"
        case .soundcloud: return "SoundCloud"
        case .beatport: return "Beatport"
        case .bandcamp: return "Bandcamp"
        case .amazonMusic: return "Amazon Music"
        case .tidal: return "Tidal"
        case .deezer: return "Deezer"
        }
    }

    public var symbolName: String {
        switch self {
        case .spotify: return "music.note"
        case .appleMusic: return "music.note.list"
        case .youtubeMusic: return "play.rectangle"
        case .soundcloud: return "waveform"
        case .beatport: return "metronome"
        case .bandcamp: return "music.mic"
        case .amazonMusic: return "arrow.up.forward.app"
        case .tidal: return "diamond"
        case .deezer: return "speaker.wave.2"
        }
    }

    /// A search page for this platform, used when no resolver can find the track.
    public func searchURL(query: String) -> URL? {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let pathEncoded = query.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? query
        switch self {
        case .spotify:
            return URL(string: "https://open.spotify.com/search/\(pathEncoded)")
        case .appleMusic:
            return URL(string: "https://music.apple.com/us/search?term=\(encoded)")
        case .youtubeMusic:
            return URL(string: "https://music.youtube.com/search?q=\(encoded)")
        case .soundcloud:
            return URL(string: "https://soundcloud.com/search?q=\(encoded)")
        case .beatport:
            return URL(string: "https://www.beatport.com/search?q=\(encoded)")
        case .bandcamp:
            return URL(string: "https://bandcamp.com/search?q=\(encoded)")
        case .amazonMusic:
            return URL(string: "https://music.amazon.com/search/\(pathEncoded)")
        case .tidal:
            return URL(string: "https://tidal.com/search?q=\(encoded)")
        case .deezer:
            return URL(string: "https://www.deezer.com/search/\(pathEncoded)")
        }
    }
}

/// One destination link. `exact` is false when the resolver could only hand back a search page
/// on the platform, so the session keeps looking and only falls back to it as a last resort.
public struct ResolvedLink: Sendable, Equatable {
    public let platform: StreamingPlatform
    public let url: String
    public let title: String?
    public let artist: String?
    public let exact: Bool
    public let via: String?
    public let resolver: String

    public init(platform: StreamingPlatform, url: String, title: String?, artist: String?, exact: Bool, via: String?, resolver: String) {
        self.platform = platform
        self.url = url
        self.title = title
        self.artist = artist
        self.exact = exact
        self.via = via
        self.resolver = resolver
    }
}

public enum ResolveErrorKind: String, Sendable {
    case network
    case timeout
    case http
    case invalidResponse
    case notFound
}

public struct ResolveError: Error, Sendable {
    public let kind: ResolveErrorKind
    public let message: String

    public init(kind: ResolveErrorKind, message: String) {
        self.kind = kind
        self.message = message
    }
}

/// What one resolver did on one attempt, kept so a total failure can say why.
public struct ResolveAttempt: Sendable {
    public let resolver: String
    public let kind: ResolveErrorKind
    public let message: String

    public init(resolver: String, kind: ResolveErrorKind, message: String) {
        self.resolver = resolver
        self.kind = kind
        self.message = message
    }
}

public struct ResolveFailure: Error, Sendable {
    public let attempts: [ResolveAttempt]

    public init(attempts: [ResolveAttempt]) {
        self.attempts = attempts
    }

    public var message: String {
        if attempts.isEmpty { return "No link resolver is enabled" }
        return attempts.map { "\($0.resolver): \($0.message)" }.joined(separator: "; ")
    }

    /// Every attempt failed for a reason that has nothing to do with the track itself.
    public var isOffline: Bool {
        !attempts.isEmpty && attempts.allSatisfy { $0.kind == .network || $0.kind == .timeout }
    }
}

/// One entry in the resolver list; list order is priority. Every entry is a Kurl-compatible endpoint.
public struct ResolverConfig: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var endpoint: String
    public var enabled: Bool
    public var builtIn: Bool

    public init(id: String, name: String, endpoint: String, enabled: Bool = true, builtIn: Bool = false) {
        self.id = id
        self.name = name
        self.endpoint = endpoint
        self.enabled = enabled
        self.builtIn = builtIn
    }
}

public enum ResolverConfigs {
    public static let kurlID = "kurl"

    /// Blank or corrupt storage falls back to the defaults instead of leaving the feature unusable.
    public static func decode(_ stored: String) -> [ResolverConfig] {
        guard let data = stored.data(using: .utf8),
              let list = try? JSONDecoder().decode([ResolverConfig].self, from: data) else {
            return defaults()
        }
        let usable = list.filter { !$0.id.isEmpty && KurlResolver.normalizeEndpoint($0.endpoint) != nil }
        return usable.isEmpty ? defaults() : usable
    }

    public static func encode(_ list: [ResolverConfig]) -> String {
        guard let data = try? JSONEncoder().encode(list) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    public static func defaults() -> [ResolverConfig] {
        [ResolverConfig(id: kurlID, name: "Kurl", endpoint: KurlResolver.publicEndpoint, builtIn: true)]
    }

    /// A new custom resolver, or nil when the endpoint isn't a usable https address.
    public static func custom(endpoint: String) -> ResolverConfig? {
        guard let normalized = KurlResolver.normalizeEndpoint(endpoint) else { return nil }
        let name = URL(string: normalized)?.host ?? "Custom"
        return ResolverConfig(id: "custom-\(UUID().uuidString)", name: name, endpoint: normalized)
    }
}

public struct HttpRequest: Sendable {
    public let method: String
    public let url: String
    public let body: String?
    public let headers: [String: String]

    public init(method: String, url: String, body: String? = nil, headers: [String: String] = [:]) {
        self.method = method
        self.url = url
        self.body = body
        self.headers = headers
    }
}

public struct HttpResponse: Sendable {
    public let code: Int
    public let body: String

    public init(code: Int, body: String) {
        self.code = code
        self.body = body
    }
}

/// The one seam the resolvers talk through, so tests can swap the network out.
public protocol HttpTransport: Sendable {
    func execute(_ request: HttpRequest) async throws -> HttpResponse
}

public struct URLSessionTransport: HttpTransport, @unchecked Sendable {
    private let session: URLSession

    public init(timeout: TimeInterval = 8) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
#if canImport(Darwin)
        config.waitsForConnectivity = false
#endif
        self.session = URLSession(configuration: config)
    }

    public func execute(_ request: HttpRequest) async throws -> HttpResponse {
        guard let url = URL(string: request.url) else {
            throw ResolveError(kind: .invalidResponse, message: "Invalid URL")
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = request.method
        urlRequest.httpBody = request.body?.data(using: .utf8)
        for (key, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: key)
        }
        do {
            let (data, response) = try await session.data(for: urlRequest)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            return HttpResponse(code: code, body: String(decoding: data, as: UTF8.self))
        } catch let error as URLError where error.code == .timedOut {
            throw ResolveError(kind: .timeout, message: "timed out")
        } catch {
            throw ResolveError(kind: .network, message: error.localizedDescription)
        }
    }
}

/// A service that turns a track link into a link on another platform.
public protocol LinkResolver: Sendable {
    var name: String { get }
    func resolve(sourceUrl: String, target: StreamingPlatform) async throws -> ResolvedLink
}

/// Talks to a Kurl API (https://github.com/johnshields/kurl, MIT): `POST {base}/api/kurl` with
/// `{url, target_platform}`. Works with the public instance or a self-hosted Cloudflare Worker.
public struct KurlResolver: LinkResolver {
    public static let publicEndpoint = "https://kurl-api.fromlost.com"
    private static let path = "/api/kurl"

    public let name: String
    private let endpoint: String
    private let transport: HttpTransport

    public init(name: String, endpoint: String, transport: HttpTransport = URLSessionTransport()) {
        self.name = name
        self.endpoint = endpoint
        self.transport = transport
    }

    public func resolve(sourceUrl: String, target: StreamingPlatform) async throws -> ResolvedLink {
        let payload: [String: String] = ["url": sourceUrl, "target_platform": target.id]
        guard let bodyData = try? JSONSerialization.data(withJSONObject: payload) else {
            throw ResolveError(kind: .invalidResponse, message: "Could not build the request")
        }
        let response = try await transport.execute(HttpRequest(
            method: "POST",
            url: Self.kurlURL(endpoint),
            body: String(decoding: bodyData, as: UTF8.self),
            headers: ["Accept": "application/json"]
        ))

        let json = Self.parseObject(response.body)
        if response.code == 404 {
            throw ResolveError(kind: .notFound, message: json?["message"] as? String ?? "Track not found")
        }
        if !(200...299).contains(response.code) {
            throw ResolveError(kind: .http, message: "Kurl answered with HTTP \(response.code)")
        }
        guard let json else {
            throw ResolveError(kind: .invalidResponse, message: "Kurl returned invalid JSON")
        }
        guard (json["status"] as? String) == "success" else {
            throw ResolveError(kind: .notFound, message: json["message"] as? String ?? "No match found")
        }
        guard let data = json["data"] as? [String: Any] else {
            throw ResolveError(kind: .invalidResponse, message: "Kurl returned no track data")
        }
        guard let url = data["resolved_url"] as? String, Self.isSafeLink(url) else {
            throw ResolveError(kind: .invalidResponse, message: "Kurl returned an unusable link")
        }
        return ResolvedLink(
            platform: target,
            url: url,
            title: data["title"] as? String,
            artist: data["artist"] as? String,
            exact: (data["via"] as? String) != "search",
            via: data["via"] as? String,
            resolver: name
        )
    }

    /// Turns what a user pastes (a base URL or the full /api/kurl URL) into the base URL, or nil if unusable.
    public static func normalizeEndpoint(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard trimmed.lowercased().hasPrefix("https://"),
              let host = URL(string: trimmed)?.host,
              !host.isEmpty else { return nil }
        return trimmed.hasSuffix(path) ? String(trimmed.dropLast(path.count)) : trimmed
    }

    private static func kurlURL(_ endpoint: String) -> String {
        (normalizeEndpoint(endpoint) ?? publicEndpoint) + path
    }

    /// Only https links are accepted, so a custom endpoint can't hand back file: or javascript: URLs.
    private static func isSafeLink(_ url: String) -> Bool {
        guard url.lowercased().hasPrefix("https://"),
              let host = URL(string: url)?.host,
              !host.isEmpty else { return false }
        return true
    }

    private static func parseObject(_ text: String) -> [String: Any]? {
        guard let data = text.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}

/// Resolves one source track through the user's resolvers in order, and the first good answer wins.
/// A resolver that failed for a reason that isn't about one platform is skipped for the rest of the
/// session, so a dead server doesn't make every later tap wait for it again.
public actor ResolverSession {
    private let resolvers: [any LinkResolver]
    private let sourceUrl: String
    private let timeoutSeconds: Double
    private var found: [StreamingPlatform: ResolvedLink] = [:]
    private var down: Set<Int> = []
    private var missing: Set<String> = []

    public init(resolvers: [any LinkResolver], sourceUrl: String, timeoutSeconds: Double = 10) {
        self.resolvers = resolvers
        self.sourceUrl = sourceUrl
        self.timeoutSeconds = timeoutSeconds
    }

    public func resolve(_ target: StreamingPlatform) async throws -> ResolvedLink {
        if let cached = found[target], cached.exact { return cached }
        var failures: [ResolveAttempt] = []
        var approximate: ResolvedLink?
        for index in resolvers.indices {
            let resolver = resolvers[index]
            if down.contains(index) || missing.contains("\(index)|\(target.id)") { continue }
            let source = sourceUrl
            do {
                let link = try await withTimeout(timeoutSeconds) {
                    try await resolver.resolve(sourceUrl: source, target: target)
                }
                if link.exact {
                    found[target] = link
                    return link
                }
                if approximate == nil { approximate = link }
            } catch let error as ResolveError {
                if error.kind == .notFound {
                    missing.insert("\(index)|\(target.id)")
                } else {
                    down.insert(index)
                }
                failures.append(ResolveAttempt(resolver: resolver.name, kind: error.kind, message: error.message))
            } catch {
                down.insert(index)
                failures.append(ResolveAttempt(resolver: resolver.name, kind: .invalidResponse, message: error.localizedDescription))
            }
        }
        if let approximate {
            found[target] = approximate
            return approximate
        }
        throw ResolveFailure(attempts: failures)
    }
}

private func withTimeout<T: Sendable>(_ seconds: Double, _ operation: @escaping @Sendable () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await operation() }
        group.addTask {
            try await Task.sleep(for: .seconds(seconds))
            throw ResolveError(kind: .timeout, message: "timed out")
        }
        defer { group.cancelAll() }
        guard let result = try await group.next() else {
            throw ResolveError(kind: .timeout, message: "timed out")
        }
        return result
    }
}

/// Builds the resolver list and keeps the last few sessions, so reopening the sheet is free.
@MainActor
public final class LinkResolverService {
    public static let shared = LinkResolverService()

    private static let storageKey = "linkResolvers"
    private static let maxSessions = 6
    private static let sampleTrack = "https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC"

    private var sessions: [String: ResolverSession] = [:]
    private let transport = URLSessionTransport()

    private init() {}

    public var configs: [ResolverConfig] {
        ResolverConfigs.decode(UserDefaults.standard.string(forKey: Self.storageKey) ?? "")
    }

    public func save(_ configs: [ResolverConfig]) {
        UserDefaults.standard.set(ResolverConfigs.encode(configs), forKey: Self.storageKey)
    }

    /// The session for a source track under the current resolver settings; disabled resolvers are left out.
    public func session(sourceUrl: String) -> ResolverSession {
        let enabled = configs.filter { $0.enabled }
        let key = ResolverConfigs.encode(enabled) + "|" + sourceUrl
        if let existing = sessions[key] { return existing }
        let built = enabled.map { KurlResolver(name: $0.name, endpoint: $0.endpoint, transport: transport) }
        let session = ResolverSession(resolvers: built, sourceUrl: sourceUrl)
        if sessions.count >= Self.maxSessions, let oldest = sessions.keys.sorted().first {
            sessions.removeValue(forKey: oldest)
        }
        sessions[key] = session
        return session
    }

    /// Asks a resolver to resolve a known track once; true when it answers with a usable link.
    public func test(_ config: ResolverConfig) async -> Bool {
        let resolver = KurlResolver(name: config.name, endpoint: config.endpoint, transport: transport)
        do {
            _ = try await resolver.resolve(sourceUrl: Self.sampleTrack, target: .tidal)
            return true
        } catch {
            return false
        }
    }
}
