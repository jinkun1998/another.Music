import Foundation
#if canImport(FoundationNetworking)
// On Linux the networking types live in their own module.
import FoundationNetworking
#endif

private actor VisitorStore {
    private var token: String?
    func get() -> String? { token }
    func set(_ val: String) { token = val }
}

public final class InnerTubeService: Sendable {
    public static let shared = InnerTubeService()

    /// Where the signed-in session comes from. The core cannot reach the Keychain, so each
    /// platform hands it over once at startup.
    nonisolated(unsafe) public static var authProvider: YouTubeAuthProviding?

    private let session: URLSession
    private let visitorStore = VisitorStore()

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: config)
    }

    // ponytail: fetches sw.js_data visitor token once per session matching Android YouTube.visitorData()
    public func ensureVisitorData() async -> String? {
        if let existing = await visitorStore.get() { return existing }
        guard let url = URL(string: "https://music.youtube.com/sw.js_data") else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await session.data(for: req),
              let str = String(data: data, encoding: .utf8),
              let regex = try? NSRegularExpression(pattern: "\"(Cg[ts][a-zA-Z0-9_%-]+)\""),
              let match = regex.firstMatch(in: str, range: NSRange(str.startIndex..., in: str)),
              let range = Range(match.range(at: 1), in: str) else {
            return nil
        }
        let token = String(str[range])
        await visitorStore.set(token)
        return token
    }

    private func makeWebRemixRequest(
        endpoint: String,
        body: [String: Any],
        visitorData: String? = nil,
        auth: YouTubeAuthSnapshot? = nil
    ) -> URLRequest? {
        guard let url = URL(string: "https://music.youtube.com/youtubei/v1/\(endpoint)") else { return nil }
        var fullBody = body
        let effectiveVisitor = auth?.visitorData ?? visitorData
        var clientDict: [String: Any] = [
            "clientName": "WEB_REMIX",
            "clientVersion": "1.20260707.12.00",
            "hl": "en",
            "gl": "US"
        ]
        if let effectiveVisitor { clientDict["visitorData"] = effectiveVisitor }
        fullBody["context"] = ["client": clientDict]
        guard let httpBody = try? JSONSerialization.data(withJSONObject: fullBody) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0", forHTTPHeaderField: "User-Agent")
        request.setValue("67", forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue("1.20260707.12.00", forHTTPHeaderField: "X-YouTube-Client-Version")
        if let effectiveVisitor {
            request.setValue(effectiveVisitor, forHTTPHeaderField: "X-Goog-Visitor-Id")
        }
        if let auth {
            request.setValue(auth.cookie, forHTTPHeaderField: "Cookie")
            request.setValue(makeSapisidHashHeader(sapisid: auth.sapisid), forHTTPHeaderField: "Authorization")
            request.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
            request.setValue("https://music.youtube.com/", forHTTPHeaderField: "Referer")
            request.setValue("https://music.youtube.com", forHTTPHeaderField: "X-Origin")
            request.setValue("0", forHTTPHeaderField: "X-Goog-AuthUser")
            if let pageId = normalizePageId(from: auth.dataSyncId) {
                request.setValue(pageId, forHTTPHeaderField: "X-Goog-PageId")
            }
        }
        request.httpBody = httpBody
        return request
    }

    // MARK: - Authenticated YouTube Music Endpoints

    public func fetchAccountInfo(auth: YouTubeAuthSnapshot? = nil) async -> YouTubeAccountSummary? {
        let resolvedAuth: YouTubeAuthSnapshot?
        if let auth {
            resolvedAuth = auth
        } else {
            resolvedAuth = await InnerTubeService.authProvider?.currentAuthSnapshot()
        }
        guard let resolvedAuth,
              let request = makeWebRemixRequest(endpoint: "account/account_menu", body: [:], auth: resolvedAuth),
              let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let header = Self.findDictionary(withKey: "activeAccountHeaderRenderer", in: json) else {
            return nil
        }

        let name = runsText((header["accountName"] as? [String: Any])?["runs"] as? [[String: Any]]) ?? "YouTube User"
        let email = runsText((header["email"] as? [String: Any])?["runs"] as? [[String: Any]])
        let handle = runsText((header["channelHandle"] as? [String: Any])?["runs"] as? [[String: Any]])
        let photoThumbs = (header["accountPhoto"] as? [String: Any])?["thumbnails"] as? [[String: Any]]
        let avatarUrl = photoThumbs?.last?["url"] as? String
        return YouTubeAccountSummary(name: name, email: email, handle: handle, avatarUrl: avatarUrl)
    }

    public func fetchYouTubeHistory(maxPages: Int = 2) async -> [SongItem] {
        await fetchAuthenticatedBrowseSongs(browseId: "FEmusic_history", maxPages: maxPages)
    }

    public func fetchYouTubeLikedSongs(maxPages: Int = 2) async -> [SongItem] {
        await fetchAuthenticatedBrowseSongs(browseId: "FEmusic_liked_videos", maxPages: maxPages)
    }

    public func setYouTubeLike(videoId: String, liked: Bool) async -> Bool {
        guard !videoId.isEmpty else { return false }
        let auth = await InnerTubeService.authProvider?.currentAuthSnapshot()
        guard let auth else { return false }
        let endpoint = liked ? "like/like" : "like/removelike"
        let body: [String: Any] = ["target": ["videoId": videoId]]
        guard let request = makeWebRemixRequest(endpoint: endpoint, body: body, auth: auth),
              let (_, response) = try? await session.data(for: request) else {
            return false
        }
        return (response as? HTTPURLResponse)?.statusCode == 200
    }

    private func fetchAuthenticatedBrowseSongs(browseId: String, maxPages: Int) async -> [SongItem] {
        let auth = await InnerTubeService.authProvider?.currentAuthSnapshot()
        guard let auth,
              let request = makeWebRemixRequest(endpoint: "browse", body: ["browseId": browseId], auth: auth),
              let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }

        var songs: [SongItem] = []
        var seenIds = Set<String>()
        var contToken = extractShelfSongsAndContinuation(from: json, into: &songs, seenIds: &seenIds)

        for _ in 0..<max(0, maxPages - 1) {
            guard let token = contToken,
                  let cReq = makeWebRemixRequest(endpoint: "browse", body: ["continuation": token], auth: auth),
                  let (cData, cResp) = try? await session.data(for: cReq),
                  (cResp as? HTTPURLResponse)?.statusCode == 200,
                  let cJson = try? JSONSerialization.jsonObject(with: cData) as? [String: Any] else {
                break
            }
            contToken = extractShelfSongsAndContinuation(from: cJson, into: &songs, seenIds: &seenIds)
        }

        return songs
    }

    private func extractShelfSongsAndContinuation(
        from json: [String: Any],
        into songs: inout [SongItem],
        seenIds: inout Set<String>
    ) -> String? {
        var shelves: [[String: Any]] = []
        Self.collectDictionaries(withKeys: ["musicShelfRenderer", "musicPlaylistShelfRenderer"], in: json, into: &shelves)
        for shelf in shelves {
            let contents = shelf["contents"] as? [[String: Any]] ?? []
            for entry in contents {
                if let item = entry["musicResponsiveListItemRenderer"] as? [String: Any],
                   let parsed = parseResponsiveItem(item),
                   parsed.kind == .song,
                   seenIds.insert(parsed.id).inserted {
                    songs.append(parsed)
                }
            }
        }

        for shelf in shelves {
            if let token = ((shelf["continuations"] as? [[String: Any]])?.first?["nextContinuationData"] as? [String: Any])?["continuation"] as? String {
                return token
            }
        }
        if let slCont = (json["continuationContents"] as? [String: Any])?["musicPlaylistShelfContinuation"] as? [String: Any] {
            for entry in slCont["contents"] as? [[String: Any]] ?? [] {
                if let item = entry["musicResponsiveListItemRenderer"] as? [String: Any],
                   let parsed = parseResponsiveItem(item),
                   parsed.kind == .song,
                   seenIds.insert(parsed.id).inserted {
                    songs.append(parsed)
                }
            }
            if let token = ((slCont["continuations"] as? [[String: Any]])?.first?["nextContinuationData"] as? [String: Any])?["continuation"] as? String {
                return token
            }
        }
        return nil
    }

    private static func findDictionary(withKey key: String, in node: Any) -> [String: Any]? {
        if let dict = node as? [String: Any] {
            if let match = dict[key] as? [String: Any] {
                return match
            }
            for val in dict.values {
                if let found = findDictionary(withKey: key, in: val) {
                    return found
                }
            }
        } else if let arr = node as? [Any] {
            for item in arr {
                if let found = findDictionary(withKey: key, in: item) {
                    return found
                }
            }
        }
        return nil
    }

    private static func collectDictionaries(withKeys keys: Set<String>, in node: Any, into result: inout [[String: Any]]) {
        if let dict = node as? [String: Any] {
            for k in keys {
                if let match = dict[k] as? [String: Any] {
                    result.append(match)
                }
            }
            for val in dict.values {
                collectDictionaries(withKeys: keys, in: val, into: &result)
            }
        } else if let arr = node as? [Any] {
            for item in arr {
                collectDictionaries(withKeys: keys, in: item, into: &result)
            }
        }
    }

    private func parseCarouselShelves(_ sectionContents: [[String: Any]]) -> [HomeSection] {
        var result: [HomeSection] = []
        for sec in sectionContents {
            guard let shelf = sec["musicCarouselShelfRenderer"] as? [String: Any] else { continue }
            let header = shelf["header"] as? [String: Any]
            let basicHeader = header?["musicCarouselShelfBasicHeaderRenderer"] as? [String: Any]
            let titleRuns = (basicHeader?["title"] as? [String: Any])?["runs"] as? [[String: Any]]
            let sectionTitle = titleRuns?.first?["text"] as? String ?? "Featured"
            if sectionTitle.lowercased().contains("shorts") { continue }
            let straplineRuns = (basicHeader?["strapline"] as? [String: Any])?["runs"] as? [[String: Any]]
            let sectionLabel = straplineRuns?.first?["text"] as? String

            var items: [SongItem] = []
            var responsiveCount = 0
            let shelfItems = shelf["contents"] as? [[String: Any]] ?? []

            for c in shelfItems {
                if let item = c["musicResponsiveListItemRenderer"] as? [String: Any],
                   let song = parseResponsiveItem(item) {
                    items.append(song)
                    responsiveCount += 1
                } else if let twoRow = c["musicTwoRowItemRenderer"] as? [String: Any],
                          let song = parseTwoRowItem(twoRow) {
                    items.append(song)
                }
            }

            if !items.isEmpty {
                let isGrid = responsiveCount > items.count / 2 && items.count >= 4
                result.append(HomeSection(title: sectionTitle, label: sectionLabel, items: items, isTrackGrid: isGrid))
            }
        }
        return result
    }

    private static let personalShelfKeywords: [String] = [
        "listen again",
        "quick picks",
        "forgotten favorites",
        "mixed for you",
        "your favorites",
        "from your library",
        "replay mix",
        "favorites mix",
        "supermix"
    ]

    public func fetchHome(
        history: [SongItem] = [],
        liked: [SongItem] = [],
        playStats: [String: PlayStat] = [:],
        youtubeHistory: [SongItem] = [],
        avoidSongIds: Set<String> = [],
        avoidArtists: Set<String> = []
    ) async -> [HomeSection] {
        let visitor = await ensureVisitorData()
        let auth = await InnerTubeService.authProvider?.currentAuthSnapshot()

        async let ytHomeTask: [HomeSection] = {
            guard let request = self.makeWebRemixRequest(endpoint: "browse", body: ["browseId": "FEmusic_home"], visitorData: visitor, auth: auth),
                  let (data, response) = try? await self.session.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let contents = json["contents"] as? [String: Any],
                  let single = contents["singleColumnBrowseResultsRenderer"] as? [String: Any],
                  let tabs = single["tabs"] as? [[String: Any]],
                  let firstTab = tabs.first?["tabRenderer"] as? [String: Any],
                  let tabContent = firstTab["content"] as? [String: Any],
                  let sectionList = tabContent["sectionListRenderer"] as? [String: Any],
                  let sectionContents = sectionList["contents"] as? [[String: Any]] else {
                return []
            }

            var sections = self.parseCarouselShelves(sectionContents)
            var contToken = ((sectionList["continuations"] as? [[String: Any]])?.first?["nextContinuationData"] as? [String: Any])?["continuation"] as? String

            for _ in 0..<2 {
                guard let token = contToken,
                      let cReq = self.makeWebRemixRequest(endpoint: "browse", body: ["continuation": token], visitorData: visitor, auth: auth),
                      let (cData, cResp) = try? await self.session.data(for: cReq),
                      (cResp as? HTTPURLResponse)?.statusCode == 200,
                      let cJson = try? JSONSerialization.jsonObject(with: cData) as? [String: Any],
                      let slCont = (cJson["continuationContents"] as? [String: Any])?["sectionListContinuation"] as? [String: Any],
                      let cContents = slCont["contents"] as? [[String: Any]] else {
                    break
                }
                sections.append(contentsOf: self.parseCarouselShelves(cContents))
                contToken = ((slCont["continuations"] as? [[String: Any]])?.first?["nextContinuationData"] as? [String: Any])?["continuation"] as? String
            }
            return sections
        }()

        async let personalTask: (usual: [HomeSection], related: [HomeSection]) = buildPersonalizedShelves(
            history: history,
            liked: liked,
            playStats: playStats,
            youtubeHistory: youtubeHistory,
            avoidSongIds: avoidSongIds,
            avoidArtists: avoidArtists,
            auth: auth
        )

        let (ytSections, personal) = await (ytHomeTask, personalTask)

        var ytPersonalShelves: [HomeSection] = []
        var discoveryShelves: [HomeSection] = []

        for sec in ytSections {
            let lower = sec.title.lowercased()
            let isPersonal = auth != nil && Self.personalShelfKeywords.contains(where: { lower.contains($0) })
            if isPersonal {
                ytPersonalShelves.append(sec)
            } else {
                discoveryShelves.append(sec)
            }
        }

        return Self.assembleTieredHomeSections(
            usualShelves: personal.usual,
            ytPersonalShelves: ytPersonalShelves,
            relatedShelves: personal.related,
            discoveryShelves: discoveryShelves,
            avoidSongIds: avoidSongIds,
            avoidArtists: avoidArtists
        )
    }

    nonisolated public static func assembleTieredHomeSections(
        usualShelves: [HomeSection],
        ytPersonalShelves: [HomeSection],
        relatedShelves: [HomeSection],
        discoveryShelves: [HomeSection],
        avoidSongIds: Set<String> = [],
        avoidArtists: Set<String> = []
    ) -> [HomeSection] {
        var result: [HomeSection] = []
        var seenTitles = Set<String>()

        let appendCleaned: ([HomeSection]) -> Void = { sections in
            for sec in sections {
                let titleKey = sec.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard seenTitles.insert(titleKey).inserted else { continue }
                let filtered = sec.items.filter { item in
                    guard !avoidSongIds.contains(item.id) else { return false }
                    let artistToCheck = item.kind == .artist ? item.title : item.artist
                    return !isArtistBlocked(artistToCheck, avoidArtists: avoidArtists)
                }
                guard !filtered.isEmpty else { continue }
                result.append(HomeSection(id: sec.id, title: sec.title, label: sec.label, items: filtered, isTrackGrid: sec.isTrackGrid))
            }
        }

        // Tier 1: Usually listened (local + YouTube personal shelves)
        appendCleaned(usualShelves)
        appendCleaned(ytPersonalShelves)
        // Tier 2: Related style / artists
        appendCleaned(relatedShelves)
        // Tier 3: Fresh discovery & charts
        appendCleaned(discoveryShelves)

        return result
    }

    private func buildPersonalizedShelves(
        history: [SongItem],
        liked: [SongItem],
        playStats: [String: PlayStat],
        youtubeHistory: [SongItem],
        avoidSongIds: Set<String> = [],
        avoidArtists: Set<String> = [],
        auth: YouTubeAuthSnapshot? = nil
    ) async -> (usual: [HomeSection], related: [HomeSection]) {
        var scores: [String: Double] = [:]
        var songMap: [String: SongItem] = [:]

        for (id, stat) in playStats where stat.song.kind == .song {
            guard !avoidSongIds.contains(id), !isArtistBlocked(stat.song.artist, avoidArtists: avoidArtists) else { continue }
            let days = max(0.0, Date().timeIntervalSince(stat.lastPlayedAt) / 86400.0)
            scores[id, default: 0] += Double(max(stat.playCount, 1)) * exp(-days / 21.0) * 2.5
            songMap[id] = stat.song
        }
        for (idx, song) in history.prefix(80).enumerated() where song.kind == .song {
            guard !avoidSongIds.contains(song.id), !isArtistBlocked(song.artist, avoidArtists: avoidArtists) else { continue }
            scores[song.id, default: 0] += exp(-Double(idx) / 14.0)
            if songMap[song.id] == nil { songMap[song.id] = song }
        }
        for (idx, song) in youtubeHistory.prefix(80).enumerated() where song.kind == .song {
            guard !avoidSongIds.contains(song.id), !isArtistBlocked(song.artist, avoidArtists: avoidArtists) else { continue }
            scores[song.id, default: 0] += 1.4 * exp(-Double(idx) / 20.0)
            if songMap[song.id] == nil { songMap[song.id] = song }
        }
        for song in liked.suffix(80) where song.kind == .song {
            guard !avoidSongIds.contains(song.id), !isArtistBlocked(song.artist, avoidArtists: avoidArtists) else { continue }
            scores[song.id, default: 0] += 2.0
            if songMap[song.id] == nil { songMap[song.id] = song }
        }

        let usualRanked = rankUsualListens(
            playStats: playStats,
            history: history,
            youtubeHistory: youtubeHistory,
            liked: liked,
            avoidSongIds: avoidSongIds,
            avoidArtists: avoidArtists,
            limit: 16
        )
        guard !usualRanked.isEmpty else { return ([], []) }

        var usualShelves: [HomeSection] = []
        if usualRanked.count >= 2 {
            usualShelves.append(HomeSection(
                title: "Listen again",
                label: "Usually listened",
                items: usualRanked,
                isTrackGrid: usualRanked.count >= 8
            ))
        }

        // Collect highest affinity song per distinct primary artist token
        var artistBestSong: [String: (song: SongItem, weight: Double)] = [:]
        for (songId, score) in scores {
            guard let song = songMap[songId] else { continue }
            let primaryArtist = extractArtistTokens(from: song.artist).first ?? song.artist
            let key = primaryArtist.lowercased()
            guard !key.isEmpty, !avoidArtists.contains(key) else { continue }
            if let existing = artistBestSong[key] {
                if score > existing.weight {
                    artistBestSong[key] = (song, score)
                }
            } else {
                artistBestSong[key] = (song, score)
            }
        }

        // Sample up to 3 distinct artist seeds via Efraimidis-Spirakis weighted sampling
        let topArtistCandidates = artistBestSong.values.sorted { $0.weight > $1.weight }.prefix(12)
        let seeds: [SongItem] = Self.weightedSample(
            candidates: topArtistCandidates.map { ($0.song, $0.weight) },
            count: 3
        )

        let profileHeardIds = Set((history + youtubeHistory + liked).map(\.id))
        var relatedShelves: [HomeSection] = []
        await withTaskGroup(of: (Int, HomeSection?).self) { group in
            for (idx, seed) in seeds.enumerated() {
                group.addTask {
                    let radio = await self.fetchRadio(videoId: seed.id, auth: auth)
                    let usable = radio.filter { item in
                        item.id != seed.id &&
                        !avoidSongIds.contains(item.id) &&
                        !isArtistBlocked(item.artist, avoidArtists: avoidArtists)
                    }

                    var heard: [SongItem] = []
                    var unheard: [SongItem] = []
                    for s in usable {
                        if profileHeardIds.contains(s.id) {
                            heard.append(s)
                        } else {
                            unheard.append(s)
                        }
                    }

                    // 75% discovery (unheard) / 25% familiar blend
                    let targetLimit = 12
                    let familiarCount = min(3, heard.count)
                    let freshCount = targetLimit - familiarCount

                    var mixed: [SongItem] = []
                    mixed.append(contentsOf: unheard.shuffled().prefix(freshCount))
                    mixed.append(contentsOf: heard.shuffled().prefix(familiarCount))

                    if mixed.count < targetLimit {
                        let curIds = Set(mixed.map(\.id))
                        for rem in (unheard + heard).shuffled() where !curIds.contains(rem.id) {
                            mixed.append(rem)
                            if mixed.count >= targetLimit { break }
                        }
                    }

                    // Enforce per-artist diversity cap (max 2 songs per artist)
                    var artistCounts: [String: Int] = [:]
                    var finalItems: [SongItem] = []
                    for song in mixed.shuffled() {
                        let aKey = (extractArtistTokens(from: song.artist).first ?? song.artist).lowercased()
                        let c = artistCounts[aKey, default: 0]
                        if c < 2 {
                            finalItems.append(song)
                            artistCounts[aKey] = c + 1
                        }
                        if finalItems.count >= targetLimit { break }
                    }

                    guard finalItems.count >= 4 else { return (idx, nil) }
                    let seedArtist = extractArtistTokens(from: seed.artist).first ?? seed.artist
                    let isArtistShelf = idx == 1 && seedArtist != "YouTube Music"
                    let title = isArtistShelf ? "More like \(seedArtist)" : "Because you listen to \(seed.title)"
                    return (idx, HomeSection(title: title, label: "Related music", items: finalItems, isTrackGrid: false))
                }
            }
            var shelves: [(Int, HomeSection)] = []
            for await (idx, sec) in group {
                if let sec { shelves.append((idx, sec)) }
            }
            shelves.sort { $0.0 < $1.0 }
            relatedShelves.append(contentsOf: shelves.map(\.1))
        }

        return (usualShelves, relatedShelves)
    }

    /// Efraimidis-Spirakis weighted sampling without replacement (key = ln(U) / weight)
    nonisolated public static func weightedSample<T>(candidates: [(item: T, weight: Double)], count: Int) -> [T] {
        guard !candidates.isEmpty, count > 0 else { return [] }
        let scored = candidates.map { entry -> (item: T, key: Double) in
            let u = max(Double.random(in: 1e-9...1.0), 1e-9)
            let key = log(u) / max(entry.weight, 1e-6)
            return (entry.item, key)
        }
        return scored.sorted { $0.key > $1.key }.prefix(count).map(\.item)
    }

    public func getSearchSuggestions(query: String) async -> [String] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty,
              let request = makeWebRemixRequest(endpoint: "music/get_search_suggestions", body: ["input": query]),
              let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let contents = json["contents"] as? [[String: Any]] else {
            return []
        }

        var results: [String] = []
        for c in contents {
            guard let section = c["searchSuggestionsSectionRenderer"] as? [String: Any],
                  let items = section["contents"] as? [[String: Any]] else { continue }
            for it in items {
                guard let renderer = it["searchSuggestionRenderer"] as? [String: Any],
                      let suggestion = renderer["suggestion"] as? [String: Any],
                      let runs = suggestion["runs"] as? [[String: Any]] else { continue }
                let text = runs.compactMap { $0["text"] as? String }.joined().trimmingCharacters(in: .whitespaces)
                if !text.isEmpty && !results.contains(text) {
                    results.append(text)
                }
            }
        }
        return results
    }

    public func search(query: String, params: String? = nil) async -> [SongItem] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        var body: [String: Any] = ["query": query]
        if let params, !params.isEmpty {
            body["params"] = params
        }
        guard let request = makeWebRemixRequest(endpoint: "search", body: body),
              let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let contents = json["contents"] as? [String: Any],
              let tabbed = contents["tabbedSearchResultsRenderer"] as? [String: Any],
              let tabs = tabbed["tabs"] as? [[String: Any]],
              let firstTab = tabs.first?["tabRenderer"] as? [String: Any],
              let tabContent = firstTab["content"] as? [String: Any],
              let sectionList = tabContent["sectionListRenderer"] as? [String: Any],
              let sections = sectionList["contents"] as? [[String: Any]] else {
            return []
        }

        var results: [SongItem] = []

        for sec in sections {
            if let card = sec["musicCardShelfRenderer"] as? [String: Any] {
                if let top = parseCardShelfTopResult(card) {
                    results.append(top)
                }
                for c in card["contents"] as? [[String: Any]] ?? [] {
                    if let item = c["musicResponsiveListItemRenderer"] as? [String: Any],
                       let parsed = parseResponsiveItem(item) {
                        results.append(parsed)
                    }
                }
            } else if let shelf = (sec["musicShelfRenderer"] as? [String: Any]) ?? (sec["itemSectionRenderer"] as? [String: Any]) {
                for c in shelf["contents"] as? [[String: Any]] ?? [] {
                    if let item = c["musicResponsiveListItemRenderer"] as? [String: Any],
                       let parsed = parseResponsiveItem(item) {
                        results.append(parsed)
                    }
                }
            }
        }

        return results
    }

    public func fetchBrowseAlbumOrPlaylist(browseId: String) async -> (title: String, artist: String, thumbnail: String?, tracks: [SongItem])? {
        guard !browseId.isEmpty,
              let request = makeWebRemixRequest(endpoint: "browse", body: ["browseId": browseId]),
              let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let contents = json["contents"] as? [String: Any] else {
            return nil
        }

        var headerDict: [String: Any]?
        var shelfContainers: [[String: Any]] = []
        var isArtistHeader = false

        if let twoCol = contents["twoColumnBrowseResultsRenderer"] as? [String: Any] {
            let tabs = twoCol["tabs"] as? [[String: Any]]
            let tabSections = (((tabs?.first?["tabRenderer"] as? [String: Any])?["content"] as? [String: Any])?["sectionListRenderer"] as? [String: Any])?["contents"] as? [[String: Any]]
            if let firstHeaderSec = tabSections?.first {
                headerDict = (firstHeaderSec["musicResponsiveHeaderRenderer"] as? [String: Any])
                    ?? (firstHeaderSec["musicDetailHeaderRenderer"] as? [String: Any])
            }
            shelfContainers = ((twoCol["secondaryContents"] as? [String: Any])?["sectionListRenderer"] as? [String: Any])?["contents"] as? [[String: Any]] ?? []
        } else if let single = contents["singleColumnBrowseResultsRenderer"] as? [String: Any] {
            let tabs = single["tabs"] as? [[String: Any]]
            shelfContainers = (((tabs?.first?["tabRenderer"] as? [String: Any])?["content"] as? [String: Any])?["sectionListRenderer"] as? [String: Any])?["contents"] as? [[String: Any]] ?? []
            let header = json["header"] as? [String: Any]
            let immersiveHeader = header?["musicImmersiveHeaderRenderer"] as? [String: Any]
            let visualHeader = header?["musicVisualHeaderRenderer"] as? [String: Any]
            isArtistHeader = immersiveHeader != nil || visualHeader != nil
            headerDict = (header?["musicDetailHeaderRenderer"] as? [String: Any])
                ?? immersiveHeader
                ?? visualHeader
        }

        let title = runsText((headerDict?["title"] as? [String: Any])?["runs"] as? [[String: Any]]) ?? "Collection"
        let strapline = runsText((headerDict?["straplineTextOne"] as? [String: Any])?["runs"] as? [[String: Any]])
        let subtitle = runsText((headerDict?["subtitle"] as? [String: Any])?["runs"] as? [[String: Any]])
        let subBtn = (headerDict?["subscriptionButton"] as? [String: Any])?["subscribeButtonRenderer"] as? [String: Any]
        let subscriberText = runsText((subBtn?["longSubscriberCountText"] as? [String: Any])?["runs"] as? [[String: Any]])
            ?? runsText((subBtn?["subscriberCountText"] as? [String: Any])?["runs"] as? [[String: Any]])
        let artist = strapline ?? subtitle ?? subscriberText ?? (isArtistHeader ? "Artist" : "YouTube Music")
        let thumbnail = extractThumbnail(from: headerDict?["foregroundThumbnail"] as? [String: Any])
            ?? extractThumbnail(from: headerDict?["thumbnail"] as? [String: Any])

        let trackFallbackArtist = isArtistHeader ? title : artist
        var tracks: [SongItem] = []
        var moreSongsBrowse: (browseId: String, params: String?)?
        for sec in shelfContainers {
            let musicShelf = sec["musicShelfRenderer"] as? [String: Any]
            let shelf = musicShelf
                ?? (sec["musicPlaylistShelfRenderer"] as? [String: Any])
            guard let shelf else { continue }
            if isArtistHeader, moreSongsBrowse == nil, let musicShelf {
                let bottomEp = (musicShelf["bottomEndpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any]
                let titleEp = (((musicShelf["title"] as? [String: Any])?["runs"] as? [[String: Any]])?.first?["navigationEndpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any]
                if let ep = bottomEp ?? titleEp, let bid = ep["browseId"] as? String, !bid.isEmpty {
                    moreSongsBrowse = (browseId: bid, params: ep["params"] as? String)
                }
            }
            for c in shelf["contents"] as? [[String: Any]] ?? [] {
                if let item = c["musicResponsiveListItemRenderer"] as? [String: Any],
                   let parsed = parseResponsiveItem(item, fallbackArtist: trackFallbackArtist, fallbackThumbnail: thumbnail, allowAnyVideo: true),
                   parsed.kind == .song {
                    tracks.append(parsed)
                }
            }
        }

        if isArtistHeader {
            if let moreSongsBrowse {
                let expanded = await fetchBrowseTracks(
                    browseId: moreSongsBrowse.browseId,
                    params: moreSongsBrowse.params,
                    fallbackArtist: trackFallbackArtist,
                    fallbackThumbnail: thumbnail
                )
                if expanded.count > tracks.count {
                    tracks = expanded
                }
            }
            if tracks.count <= 5 && !title.isEmpty && title != "Collection" {
                let extra = await search(query: title, params: SearchFilterType.songs.params).filter { $0.kind == .song }
                var seen = Set(tracks.map(\.id))
                for song in extra where seen.insert(song.id).inserted {
                    tracks.append(song)
                }
            }
        }

        return (title: title, artist: artist, thumbnail: thumbnail, tracks: tracks)
    }

    private func fetchBrowseTracks(
        browseId: String,
        params: String?,
        fallbackArtist: String,
        fallbackThumbnail: String?
    ) async -> [SongItem] {
        var body: [String: Any] = ["browseId": browseId]
        if let params, !params.isEmpty {
            body["params"] = params
        }
        guard let request = makeWebRemixRequest(endpoint: "browse", body: body),
              let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let contents = json["contents"] as? [String: Any] else {
            return []
        }

        let shelfContainers: [[String: Any]]
        if let twoCol = contents["twoColumnBrowseResultsRenderer"] as? [String: Any] {
            shelfContainers = ((twoCol["secondaryContents"] as? [String: Any])?["sectionListRenderer"] as? [String: Any])?["contents"] as? [[String: Any]] ?? []
        } else if let single = contents["singleColumnBrowseResultsRenderer"] as? [String: Any] {
            let tabs = single["tabs"] as? [[String: Any]]
            shelfContainers = (((tabs?.first?["tabRenderer"] as? [String: Any])?["content"] as? [String: Any])?["sectionListRenderer"] as? [String: Any])?["contents"] as? [[String: Any]] ?? []
        } else {
            shelfContainers = []
        }

        var tracks: [SongItem] = []
        var seen = Set<String>()
        for sec in shelfContainers {
            let shelf = (sec["musicShelfRenderer"] as? [String: Any])
                ?? (sec["musicPlaylistShelfRenderer"] as? [String: Any])
            guard let shelf else { continue }
            for c in shelf["contents"] as? [[String: Any]] ?? [] {
                if let item = c["musicResponsiveListItemRenderer"] as? [String: Any],
                   let parsed = parseResponsiveItem(item, fallbackArtist: fallbackArtist, fallbackThumbnail: fallbackThumbnail, allowAnyVideo: true),
                   parsed.kind == .song,
                   seen.insert(parsed.id).inserted {
                    tracks.append(parsed)
                }
            }
        }
        return tracks
    }

    public func fetchRadio(videoId: String, auth: YouTubeAuthSnapshot? = nil) async -> [SongItem] {
        guard !videoId.isEmpty,
              let request = makeWebRemixRequest(
                  endpoint: "next",
                  body: [
                      "videoId": videoId,
                      "playlistId": "RDAMVM\(videoId)"
                  ],
                  auth: auth
              ),
              let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let contents = json["contents"] as? [String: Any],
              let singleCol = contents["singleColumnMusicWatchNextResultsRenderer"] as? [String: Any],
              let tabbed = singleCol["tabbedRenderer"] as? [String: Any],
              let watchNext = tabbed["watchNextTabbedResultsRenderer"] as? [String: Any],
              let tabs = watchNext["tabs"] as? [[String: Any]],
              let firstTab = tabs.first?["tabRenderer"] as? [String: Any],
              let tabContent = firstTab["content"] as? [String: Any],
              let queueRenderer = tabContent["musicQueueRenderer"] as? [String: Any],
              let panelContent = queueRenderer["content"] as? [String: Any],
              let panelRenderer = panelContent["playlistPanelRenderer"] as? [String: Any],
              let rawItems = panelRenderer["contents"] as? [[String: Any]] else {
            return []
        }

        var results: [SongItem] = []
        for c in rawItems {
            guard let p = c["playlistPanelVideoRenderer"] as? [String: Any],
                  let vid = p["videoId"] as? String else { continue }
            let titleRuns = (p["title"] as? [String: Any])?["runs"] as? [[String: Any]]
            let title = titleRuns?.first?["text"] as? String ?? "Unknown"
            let bylineRuns = (p["longBylineText"] as? [String: Any])?["runs"] as? [[String: Any]]
            let artist = bylineRuns?.first?["text"] as? String ?? "YouTube Music"
            let durRuns = ((p["lengthText"] as? [String: Any])?["runs"] as? [[String: Any]])?.first?["text"] as? String
            let duration = parseDuration(durRuns)
            let thumbDict = p["thumbnail"] as? [String: Any]
            let thumbs = thumbDict?["thumbnails"] as? [[String: Any]] ?? []
            let thumb = thumbs.last?["url"] as? String
            results.append(SongItem(id: vid, title: title, artist: artist, duration: duration, thumbnail: thumb, kind: .song))
        }
        return results
    }

    // MARK: - Smart Queue Recommendations (Tiered & Non-Repetitive)
    public func fetchSmartQueueRecommendations(
        current: SongItem,
        history: [SongItem],
        liked: [SongItem],
        playStats: [String: PlayStat] = [:],
        youtubeHistory: [SongItem] = [],
        existingQueueIds: Set<String>,
        avoidSongIds: Set<String> = [],
        avoidArtists: Set<String> = [],
        recentlySuggestedIds: Set<String> = [],
        previousNextIdsForSeed: Set<String> = []
    ) async -> [SongItem] {
        var artistWeights: [String: Double] = [:]
        for stat in playStats.values where stat.song.kind == .song {
            let days = max(0.0, Date().timeIntervalSince(stat.lastPlayedAt) / 86400.0)
            let w = Double(max(stat.playCount, 1)) * exp(-days / 21.0) * 1.4
            for token in extractArtistTokens(from: stat.song.artist) {
                let key = token.lowercased()
                guard !avoidArtists.contains(key) else { continue }
                artistWeights[key, default: 0.0] += w
            }
        }
        for (idx, song) in history.prefix(50).enumerated() {
            let decay = exp(-Double(idx) / 12.0)
            for token in extractArtistTokens(from: song.artist) {
                let key = token.lowercased()
                guard !avoidArtists.contains(key) else { continue }
                artistWeights[key, default: 0.0] += decay
            }
        }
        for (idx, song) in youtubeHistory.prefix(50).enumerated() {
            let decay = 1.2 * exp(-Double(idx) / 16.0)
            for token in extractArtistTokens(from: song.artist) {
                let key = token.lowercased()
                guard !avoidArtists.contains(key) else { continue }
                artistWeights[key, default: 0.0] += decay
            }
        }
        for song in liked.suffix(50) {
            for token in extractArtistTokens(from: song.artist) {
                let key = token.lowercased()
                guard !avoidArtists.contains(key) else { continue }
                artistWeights[key, default: 0.0] += 1.6
            }
        }

        let usualListens = rankUsualListens(
            playStats: playStats,
            history: history,
            youtubeHistory: youtubeHistory,
            liked: liked,
            avoidSongIds: avoidSongIds,
            avoidArtists: avoidArtists,
            limit: 30
        )

        let curArtistTokens = Set(extractArtistTokens(from: current.artist).map { $0.lowercased() })
        var secondaryPool: [(SongItem, Double)] = []
        var seenSec = Set<String>()
        for (idx, song) in (usualListens + history + liked).enumerated() {
            guard song.kind == .song,
                  song.id != current.id,
                  !avoidSongIds.contains(song.id),
                  !isArtistBlocked(song.artist, avoidArtists: avoidArtists),
                  seenSec.insert(song.id).inserted else { continue }
            let tokens = Set(extractArtistTokens(from: song.artist).map { $0.lowercased() })
            if !curArtistTokens.isEmpty && !tokens.isEmpty && !curArtistTokens.isDisjoint(with: tokens) {
                continue
            }
            let artistBoost = tokens.compactMap { artistWeights[$0] }.max() ?? 1.0
            let weight = max(1.0, artistBoost) * exp(-Double(idx) / 18.0)
            secondaryPool.append((song, weight))
            if secondaryPool.count >= 16 { break }
        }
        let secondarySeed = Self.weightedSample(candidates: secondaryPool, count: 1).first

        let auth = await InnerTubeService.authProvider?.currentAuthSnapshot()
        async let primaryCandidates = fetchRadio(videoId: current.id, auth: auth)
        async let secondaryCandidates: [SongItem] = {
            if let sec = secondarySeed {
                return await self.fetchRadio(videoId: sec.id, auth: auth)
            }
            return []
        }()

        let (primary, secondary) = await (primaryCandidates, secondaryCandidates)

        return Self.rankDynamicNextTracks(
            current: current,
            primary: primary,
            secondary: secondary,
            usualListens: usualListens,
            likedIds: Set(liked.map(\.id)),
            artistWeights: artistWeights,
            existingQueueIds: existingQueueIds,
            recentHistoryIds: Set(history.prefix(20).map(\.id)),
            avoidSongIds: avoidSongIds,
            avoidArtists: avoidArtists,
            recentlySuggestedIds: recentlySuggestedIds,
            previousNextIdsForSeed: previousNextIdsForSeed
        )
    }

    nonisolated public static func rankDynamicNextTracks(
        current: SongItem,
        primary: [SongItem],
        secondary: [SongItem],
        usualListens: [SongItem],
        likedIds: Set<String> = [],
        artistWeights: [String: Double] = [:],
        existingQueueIds: Set<String> = [],
        recentHistoryIds: Set<String> = [],
        avoidSongIds: Set<String> = [],
        avoidArtists: Set<String> = [],
        recentlySuggestedIds: Set<String> = [],
        previousNextIdsForSeed: Set<String> = []
    ) -> [SongItem] {
        struct Entry {
            var song: SongItem
            var primaryIdx: Int?
            var secondaryIdx: Int?
            var usualIdx: Int?
            var score: Double = 0
            var tier1Score: Double = 0
        }

        var map: [String: Entry] = [:]
        var orderedIds: [String] = []

        let isValidCandidate: (SongItem) -> Bool = { song in
            song.kind == .song &&
            song.id != current.id &&
            !existingQueueIds.contains(song.id) &&
            !avoidSongIds.contains(song.id) &&
            !isArtistBlocked(song.artist, avoidArtists: avoidArtists)
        }

        for (idx, song) in primary.enumerated() where isValidCandidate(song) {
            if var e = map[song.id] {
                if e.primaryIdx == nil { e.primaryIdx = idx }
                map[song.id] = e
            } else {
                map[song.id] = Entry(song: song, primaryIdx: idx, secondaryIdx: nil, usualIdx: nil)
                orderedIds.append(song.id)
            }
        }
        for (idx, song) in secondary.enumerated() where isValidCandidate(song) {
            if var e = map[song.id] {
                if e.secondaryIdx == nil { e.secondaryIdx = idx }
                map[song.id] = e
            } else {
                map[song.id] = Entry(song: song, primaryIdx: nil, secondaryIdx: idx, usualIdx: nil)
                orderedIds.append(song.id)
            }
        }
        for (idx, song) in usualListens.enumerated() where isValidCandidate(song) {
            if var e = map[song.id] {
                if e.usualIdx == nil { e.usualIdx = idx }
                map[song.id] = e
            } else {
                map[song.id] = Entry(song: song, primaryIdx: nil, secondaryIdx: nil, usualIdx: idx)
                orderedIds.append(song.id)
            }
        }

        guard !orderedIds.isEmpty else { return [] }

        var radioArtistTokens = Set(extractArtistTokens(from: current.artist).map { $0.lowercased() })
        for song in (primary.prefix(12) + secondary.prefix(8)) {
            for t in extractArtistTokens(from: song.artist) {
                radioArtistTokens.insert(t.lowercased())
            }
        }

        for id in orderedIds {
            guard var e = map[id] else { continue }
            var s = 0.0
            if let p = e.primaryIdx {
                s += max(40.0, 100.0 - Double(p) * 1.4)
            }
            if let sec = e.secondaryIdx {
                let secBase = max(25.0, 74.0 - Double(sec) * 1.4)
                s = max(s, secBase) + (e.primaryIdx != nil ? 12.0 : 0.0)
            }

            let tokens = extractArtistTokens(from: e.song.artist).map { $0.lowercased() }
            let artistWeight = tokens.compactMap { artistWeights[$0] }.max() ?? 0.0
            let sharesRadioArtist = tokens.contains { radioArtistTokens.contains($0) }

            var t1Bonus = 0.0
            if let u = e.usualIdx {
                let isAlsoInRadio = (e.primaryIdx != nil || e.secondaryIdx != nil)
                if isAlsoInRadio {
                    t1Bonus += 38.0
                } else if sharesRadioArtist {
                    s += max(45.0, 82.0 - Double(u) * 1.2)
                    t1Bonus += 26.0
                } else {
                    s += max(20.0, 68.0 - Double(u) * 1.2)
                    t1Bonus += 14.0
                }
            }

            if artistWeight > 0 {
                let aw = min(artistWeight * 7.0, 32.0)
                s += aw
                t1Bonus += aw * 0.5
            }
            if likedIds.contains(id) {
                s += 18.0
                t1Bonus += 14.0
            }

            var penalty = 0.0
            if previousNextIdsForSeed.contains(id) { penalty += 75.0 }
            if recentlySuggestedIds.contains(id) { penalty += 30.0 }
            if recentHistoryIds.contains(id) { penalty += 20.0 }

            let jitter = Double.random(in: 0.0...22.0)
            e.score = s - penalty + jitter
            e.tier1Score = s + t1Bonus - penalty + jitter
            map[id] = e
        }

        let entries = orderedIds.compactMap { map[$0] }
        var results: [SongItem] = []
        var usedIds = Set<String>()
        var artistCounts: [String: Int] = [:]

        let primaryArtistKey: (SongItem) -> String = { song in
            (extractArtistTokens(from: song.artist).first ?? song.artist).lowercased()
        }

        // 1. Slot 0: strictly avoid repeating any song in previousNextIdsForSeed if any clean candidate exists
        let nonRepeated = entries.filter { !previousNextIdsForSeed.contains($0.song.id) }
        let freshPool = nonRepeated.filter { !recentlySuggestedIds.contains($0.song.id) }
        let slot0Pool = !freshPool.isEmpty ? freshPool : (!nonRepeated.isEmpty ? nonRepeated : entries)

        if let bestSlot0 = slot0Pool.max(by: { $0.tier1Score < $1.tier1Score }) {
            results.append(bestSlot0.song)
            usedIds.insert(bestSlot0.song.id)
            artistCounts[primaryArtistKey(bestSlot0.song), default: 0] += 1
        }

        // 2. Remaining Tier 1 (Slots 1..2): Usual listens & strong familiar/style overlap via weighted sampling
        let tier1Pool = entries.filter { !usedIds.contains($0.song.id) && ($0.usualIdx != nil || likedIds.contains($0.song.id) || ($0.primaryIdx ?? 99) < 8) }
        let tier1Weighted = weightedSample(
            candidates: tier1Pool.map { ($0.song, exp(max($0.tier1Score, 1.0) / 35.0)) },
            count: tier1Pool.count
        )
        for song in tier1Weighted {
            if results.count >= 3 { break }
            let aKey = primaryArtistKey(song)
            if artistCounts[aKey, default: 0] < 2 {
                results.append(song)
                usedIds.insert(song.id)
                artistCounts[aKey, default: 0] += 1
            }
        }

        // 3. Tier 2 (Slots 3..10): Related song styles & artists via stochastic weighted sampling
        let tier2Pool = entries.filter { !usedIds.contains($0.song.id) && ($0.primaryIdx != nil || $0.secondaryIdx != nil) }
        let tier2Weighted = weightedSample(
            candidates: tier2Pool.map { ($0.song, exp(max($0.score, 1.0) / 30.0)) },
            count: tier2Pool.count
        )
        for song in tier2Weighted {
            if results.count >= 11 { break }
            let aKey = primaryArtistKey(song)
            if artistCounts[aKey, default: 0] < 2 {
                results.append(song)
                usedIds.insert(song.id)
                artistCounts[aKey, default: 0] += 1
            }
        }

        // 4. Tier 3 (Slots 11..24): Remaining candidates for broader discovery
        let remaining = entries
            .filter { !usedIds.contains($0.song.id) }
            .sorted { $0.score > $1.score }
        for entry in remaining {
            if results.count >= 25 { break }
            let aKey = primaryArtistKey(entry.song)
            if artistCounts[aKey, default: 0] < 2 {
                results.append(entry.song)
                usedIds.insert(entry.song.id)
                artistCounts[aKey, default: 0] += 1
            }
        }

        // Relaxed backfill if diversity cap left queue very short
        if results.count < 6 {
            for entry in remaining where !usedIds.contains(entry.song.id) {
                results.append(entry.song)
                usedIds.insert(entry.song.id)
                if results.count >= 20 { break }
            }
        }

        return results
    }

    public func resolveStream(videoId: String) async -> (url: String, durationMs: Int64)? {
        guard let info = await resolveStreamDetailed(videoId: videoId) else { return nil }
        return (url: info.url, durationMs: info.durationMs)
    }

    public func resolveStreamDetailed(videoId: String) async -> StreamFormatInfo? {
        if let anonymous = await resolveStreamDetailed(videoId: videoId, auth: nil) {
            return anonymous
        }
        let auth = await InnerTubeService.authProvider?.currentAuthSnapshot()
        return await resolveStreamDetailed(videoId: videoId, auth: auth)
    }

    private func resolveStreamDetailed(videoId: String, auth: YouTubeAuthSnapshot?) async -> StreamFormatInfo? {
        guard let url = URL(string: "https://music.youtube.com/youtubei/v1/player") else { return nil }
        let visitor: String?
        if let authVisitor = auth?.visitorData {
            visitor = authVisitor
        } else {
            visitor = await ensureVisitorData()
        }

        let clients: [[String: String]] = [
            [
                "clientName": "VISIONOS",
                "clientVersion": "0.1",
                "clientId": "101",
                "osName": "visionOS",
                "osVersion": "1.3.21O771",
                "deviceMake": "Apple",
                "deviceModel": "RealityDevice14,1",
                "userAgent": playbackUserAgent
            ],
            [
                "clientName": "IOS",
                "clientVersion": "20.10.4",
                "clientId": "5",
                "osName": "iOS",
                "osVersion": "18.3.2",
                "deviceMake": "Apple",
                "deviceModel": "iPhone16,2",
                "userAgent": "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)"
            ],
            [
                "clientName": "ANDROID_VR",
                "clientVersion": "1.61.48",
                "clientId": "28",
                "osName": "Android",
                "osVersion": "12",
                "deviceMake": "Oculus",
                "deviceModel": "Quest 3",
                "userAgent": "com.google.android.apps.youtube.vr.oculus/1.61.48 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1; Cronet/132.0.6808.3)"
            ],
            [
                "clientName": "ANDROID",
                "clientVersion": "20.10.38",
                "clientId": "3",
                "osName": "Android",
                "osVersion": "14",
                "deviceMake": "Google",
                "deviceModel": "sdk_gphone64",
                "userAgent": "com.google.android.youtube/20.10.38 (Linux; U; Android 14; en_US)"
            ]
        ]

        for client in clients {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(client["userAgent"]!, forHTTPHeaderField: "User-Agent")
            request.setValue(client["clientId"]!, forHTTPHeaderField: "X-YouTube-Client-Name")
            request.setValue(client["clientVersion"]!, forHTTPHeaderField: "X-YouTube-Client-Version")
            if let auth {
                request.setValue(auth.cookie, forHTTPHeaderField: "Cookie")
                request.setValue(makeSapisidHashHeader(sapisid: auth.sapisid), forHTTPHeaderField: "Authorization")
                request.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
                request.setValue("https://music.youtube.com/", forHTTPHeaderField: "Referer")
                request.setValue("https://music.youtube.com", forHTTPHeaderField: "X-Origin")
                request.setValue("0", forHTTPHeaderField: "X-Goog-AuthUser")
            }
            if let visitor {
                request.setValue(visitor, forHTTPHeaderField: "X-Goog-Visitor-Id")
            }

            var clientCtx: [String: Any] = [
                "clientName": client["clientName"]!,
                "clientVersion": client["clientVersion"]!,
                "osName": client["osName"]!,
                "osVersion": client["osVersion"]!,
                "deviceMake": client["deviceMake"]!,
                "deviceModel": client["deviceModel"]!,
                "hl": "en",
                "gl": "US"
            ]
            if let visitor {
                clientCtx["visitorData"] = visitor
            }

            let body: [String: Any] = [
                "context": ["client": clientCtx],
                "videoId": videoId
            ]

            guard let httpBody = try? JSONSerialization.data(withJSONObject: body),
                  let (data, response) = try? await session.data(for: request.withBody(httpBody)),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }

            let streaming = json["streamingData"] as? [String: Any]
            let formats = streaming?["adaptiveFormats"] as? [[String: Any]] ?? []

            let mp4Audio = formats.filter { f in
                let mime = f["mimeType"] as? String ?? ""
                let streamUrl = f["url"] as? String
                let isDrc = f["isDrc"] as? Bool ?? false
                return mime.hasPrefix("audio/mp4") && streamUrl != nil && !streamUrl!.isEmpty && !isDrc
            }
            if mp4Audio.isEmpty {
                continue
            }

            if let best = mp4Audio.max(by: { ($0["bitrate"] as? Int ?? 0) < ($1["bitrate"] as? Int ?? 0) }),
               let streamUrl = best["url"] as? String {
                let durMs = (best["approxDurationMs"] as? String).flatMap(Int64.init)
                    ?? (best["approxDurationMs"] as? NSNumber)?.int64Value
                    ?? (json["videoDetails"] as? [String: Any])?["lengthSeconds"].flatMap { s in (s as? String).flatMap(Int64.init).map { $0 * 1000 } }
                    ?? 0

                let mimeType = best["mimeType"] as? String
                let itag = (best["itag"] as? Int) ?? (best["itag"] as? NSNumber)?.intValue
                let bitrate = (best["averageBitrate"] as? Int)
                    ?? (best["bitrate"] as? Int)
                    ?? (best["bitrate"] as? NSNumber)?.intValue
                let sampleRate = (best["audioSampleRate"] as? Int)
                    ?? (best["audioSampleRate"] as? String).flatMap(Int.init)
                    ?? (best["audioSampleRate"] as? NSNumber)?.intValue
                let channels = (best["audioChannels"] as? Int)
                    ?? (best["audioChannels"] as? NSNumber)?.intValue
                let contentLength = (best["contentLength"] as? Int64)
                    ?? (best["contentLength"] as? String).flatMap(Int64.init)
                    ?? (best["contentLength"] as? NSNumber)?.int64Value
                let qualityLabel = best["audioQuality"] as? String
                let audioConfig = (json["playerConfig"] as? [String: Any])?["audioConfig"] as? [String: Any]
                let loudnessDb = (audioConfig?["loudnessDb"] as? Double)
                    ?? (audioConfig?["loudnessDb"] as? NSNumber)?.doubleValue

                let ua = client["userAgent"] ?? playbackUserAgent
                if (contentLength ?? 0) > 1_048_576,
                   let probeURL = URL(string: streamUrl),
                   !(await canReadPastFirstMegabyte(
                       url: probeURL,
                       userAgent: ua,
                       contentLength: contentLength ?? 0
                   )) {
                    continue
                }

                return StreamFormatInfo(
                    url: streamUrl,
                    durationMs: durMs,
                    itag: itag,
                    mimeType: mimeType,
                    bitrateBps: bitrate,
                    sampleRateHz: sampleRate,
                    channels: channels,
                    contentLengthBytes: contentLength,
                    audioQualityLabel: qualityLabel,
                    loudnessDb: loudnessDb,
                    clientName: client["clientName"] ?? "VISIONOS",
                    userAgent: ua
                )
            }
        }

        return nil
    }

    /// Rejects streams that only serve the first 1 MB and return 403 afterwards (e.g. ANDROID/IOS without poToken).
    private func canReadPastFirstMegabyte(
        url: URL,
        userAgent: String,
        contentLength: Int64
    ) async -> Bool {
        // Test the actual 2nd-chunk range (not a 1-byte range): YouTube allows 1-byte probes
        // at offset 1048576 while rejecting full 2nd-chunk reads past the 1 MB limit with 403.
        let end = min(contentLength - 1, 2_097_151)
        guard end > 1_048_576 else { return true }
        var req = URLRequest(url: url)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("bytes=1048576-\(end)", forHTTPHeaderField: "Range")
        guard let (_, resp) = try? await session.data(for: req),
              let http = resp as? HTTPURLResponse else {
            return true
        }
        return (200...299).contains(http.statusCode)
    }

    private func parseCardShelfTopResult(_ card: [String: Any]) -> SongItem? {
        let titleRuns = (card["title"] as? [String: Any])?["runs"] as? [[String: Any]]
        guard let title = titleRuns?.first?["text"] as? String else { return nil }
        let nav = (titleRuns?.first?["navigationEndpoint"] as? [String: Any]) ?? (card["onTap"] as? [String: Any])
        let thumb = extractThumbnail(from: card["thumbnail"] as? [String: Any])
        let subRuns = (card["subtitle"] as? [String: Any])?["runs"] as? [[String: Any]]
        let artist = extractArtist(from: subRuns) ?? "YouTube Music"
        var duration: Int? = nil
        for r in (subRuns ?? []).reversed() {
            if let t = r["text"] as? String, let d = parseDuration(t) {
                duration = d
                break
            }
        }

        if let vid = (nav?["watchEndpoint"] as? [String: Any])?["videoId"] as? String {
            return SongItem(id: vid, title: title, artist: artist, duration: duration, thumbnail: thumb, kind: .song)
        }
        if let browse = extractBrowse(from: nav) {
            return SongItem(id: browse.browseId, title: title, artist: artist, duration: duration, thumbnail: thumb, kind: browse.kind, browseId: browse.browseId)
        }
        return nil
    }

    func parseResponsiveItem(
        _ item: [String: Any],
        fallbackArtist: String? = nil,
        fallbackThumbnail: String? = nil,
        allowAnyVideo: Bool = false
    ) -> SongItem? {
        let flex = item["flexColumns"] as? [[String: Any]] ?? []
        guard !flex.isEmpty else { return nil }

        let firstCol = (flex[0]["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"] as? [String: Any]
        let firstRuns = firstCol?["runs"] as? [[String: Any]]
        guard let title = firstRuns?.first?["text"] as? String else { return nil }

        let firstNav = firstRuns?.first?["navigationEndpoint"] as? [String: Any]
        var vid = (firstNav?["watchEndpoint"] as? [String: Any])?["videoId"] as? String
        var playbackNav = firstNav

        if vid == nil {
            let overlay = item["overlay"] as? [String: Any]
            let thumbOverlay = overlay?["musicItemThumbnailOverlayRenderer"] as? [String: Any]
            let btn = (thumbOverlay?["content"] as? [String: Any])?["musicPlayButtonRenderer"] as? [String: Any]
            let playNav = btn?["playNavigationEndpoint"] as? [String: Any]
            playbackNav = playNav
            let watch = playNav?["watchEndpoint"] as? [String: Any]
            vid = watch?["videoId"] as? String
        }

        let secondRuns = flex.count >= 2
            ? ((flex[1]["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"] as? [String: Any])?["runs"] as? [[String: Any]]
            : nil
        let artist = extractArtist(from: secondRuns) ?? fallbackArtist ?? "YouTube Music"
        let thumb = extractThumbnail(from: item["thumbnail"] as? [String: Any]) ?? fallbackThumbnail

        let fixedCols = item["fixedColumns"] as? [[String: Any]] ?? []
        let durRuns = ((fixedCols.first?["musicResponsiveListItemFixedColumnRenderer"] as? [String: Any])?["text"] as? [String: Any])?["runs"] as? [[String: Any]]
        var duration = parseDuration(durRuns?.first?["text"] as? String)
        if duration == nil {
            for col in flex {
                let runs = ((col["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"] as? [String: Any])?["runs"] as? [[String: Any]] ?? []
                for r in runs.reversed() {
                    if let t = r["text"] as? String, let d = parseDuration(t) {
                        duration = d
                        break
                    }
                }
                if duration != nil { break }
            }
        }

        if let vid {
            let kind: MediaItemKind
            if allowAnyVideo {
                kind = .song
            } else {
                guard let parsedKind = Self.responsiveItemKind(item, navigationEndpoint: playbackNav) else { return nil }
                kind = parsedKind
            }
            return SongItem(id: vid, title: title, artist: artist, duration: duration, thumbnail: thumb, kind: kind)
        }

        let browse = extractBrowse(from: item["navigationEndpoint"] as? [String: Any]) ?? extractBrowse(from: firstNav)
        if let browse {
            return SongItem(id: browse.browseId, title: title, artist: artist, duration: duration, thumbnail: thumb, kind: browse.kind, browseId: browse.browseId)
        }

        return nil
    }

    nonisolated static func responsiveItemKind(_ item: [String: Any], navigationEndpoint: [String: Any]?) -> MediaItemKind? {
        if let videoType = musicVideoType(from: navigationEndpoint) {
            switch videoType {
            case "MUSIC_VIDEO_TYPE_ATV": return .song
            case "MUSIC_VIDEO_TYPE_OMV", "MUSIC_VIDEO_TYPE_UGC": return .video
            default: return nil
            }
        }

        let flex = item["flexColumns"] as? [[String: Any]] ?? []
        guard flex.count >= 2 else { return nil }
        let runs = (flex[1]["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"] as? [String: Any]
        let label = (runs?["runs"] as? [[String: Any]])?.first?["text"] as? String
        switch label {
        case "Song": return .song
        case "Video": return .video
        default: return nil
        }
    }

    nonisolated private static func musicVideoType(from endpoint: [String: Any]?) -> String? {
        let watch = endpoint?["watchEndpoint"] as? [String: Any]
        let configs = watch?["watchEndpointMusicSupportedConfigs"] as? [String: Any]
        let musicConfig = configs?["watchEndpointMusicConfig"] as? [String: Any]
        return musicConfig?["musicVideoType"] as? String
    }

    private func parseTwoRowItem(_ twoRow: [String: Any]) -> SongItem? {
        let titleRuns = (twoRow["title"] as? [String: Any])?["runs"] as? [[String: Any]]
        guard let title = titleRuns?.first?["text"] as? String else { return nil }

        let subRuns = (twoRow["subtitle"] as? [String: Any])?["runs"] as? [[String: Any]]
        let artist = extractArtist(from: subRuns) ?? "YouTube Music"

        let nav = twoRow["navigationEndpoint"] as? [String: Any]
        var vid = (nav?["watchEndpoint"] as? [String: Any])?["videoId"] as? String

        if vid == nil {
            let overlay = twoRow["thumbnailOverlay"] as? [String: Any]
            let thumbOverlay = overlay?["musicItemThumbnailOverlayRenderer"] as? [String: Any]
            let btn = (thumbOverlay?["content"] as? [String: Any])?["musicPlayButtonRenderer"] as? [String: Any]
            let playNav = btn?["playNavigationEndpoint"] as? [String: Any]
            let watch = playNav?["watchEndpoint"] as? [String: Any]
            vid = watch?["videoId"] as? String
        }

        let thumb = extractThumbnail(from: twoRow["thumbnailRenderer"] as? [String: Any])
        var duration: Int? = nil
        for r in (subRuns ?? []).reversed() {
            if let t = r["text"] as? String, let d = parseDuration(t) {
                duration = d
                break
            }
        }

        if let vid {
            return SongItem(id: vid, title: title, artist: artist, duration: duration, thumbnail: thumb, kind: .song)
        }

        if let browse = extractBrowse(from: nav) {
            return SongItem(id: browse.browseId, title: title, artist: artist, duration: duration, thumbnail: thumb, kind: browse.kind, browseId: browse.browseId)
        }

        return nil
    }

    private func extractBrowse(from nav: [String: Any]?) -> (browseId: String, kind: MediaItemKind)? {
        guard let be = nav?["browseEndpoint"] as? [String: Any],
              let browseId = be["browseId"] as? String else { return nil }
        let configs = be["browseEndpointContextSupportedConfigs"] as? [String: Any]
        let musicCfg = configs?["browseEndpointContextMusicConfig"] as? [String: Any]
        let pageType = musicCfg?["pageType"] as? String

        switch pageType {
        case "MUSIC_PAGE_TYPE_ALBUM":
            return (browseId, .album)
        case "MUSIC_PAGE_TYPE_PLAYLIST":
            return (browseId, .playlist)
        case "MUSIC_PAGE_TYPE_ARTIST":
            return (browseId, .artist)
        default:
            if browseId.hasPrefix("UC") || browseId.hasPrefix("FEmusic_library_privately_owned_artist") {
                return (browseId, .artist)
            }
            return nil
        }
    }

    private func extractThumbnail(from dict: [String: Any]?) -> String? {
        if let renderer = dict?["musicThumbnailRenderer"] as? [String: Any],
           let container = renderer["thumbnail"] as? [String: Any],
           let thumbs = container["thumbnails"] as? [[String: Any]],
           let url = thumbs.last?["url"] as? String {
            return url
        }
        if let thumbs = dict?["thumbnails"] as? [[String: Any]],
           let url = thumbs.last?["url"] as? String {
            return url
        }
        return nil
    }

    private func runsText(_ runs: [[String: Any]]?) -> String? {
        guard let runs, !runs.isEmpty else { return nil }
        let joined = runs.compactMap { $0["text"] as? String }.joined().trimmingCharacters(in: .whitespaces)
        return joined.isEmpty ? nil : joined
    }

    private func extractArtist(from runs: [[String: Any]]?) -> String? {
        guard let runs, !runs.isEmpty else { return nil }
        let skipKinds: Set<String> = ["Song", "Video", "Album", "Single", "EP", "Playlist"]
        let texts = runs.compactMap { $0["text"] as? String }
        // Split on " • " segments and drop leading media-type label or trailing play/year stats
        let segments = texts.joined().components(separatedBy: " • ")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !segments.isEmpty else { return nil }
        if segments.count >= 2 && skipKinds.contains(segments[0]) {
            return segments[1]
        }
        return segments[0]
    }

    private func parseDuration(_ text: String?) -> Int? {
        guard let text else { return nil }
        let parts = text.split(separator: ":").compactMap { Int($0) }
        switch parts.count {
        case 2: return parts[0] * 60 + parts[1]
        case 3: return parts[0] * 3600 + parts[1] * 60 + parts[2]
        default: return nil
        }
    }
}

private extension URLRequest {
    func withBody(_ body: Data) -> URLRequest {
        var copy = self
        copy.httpBody = body
        return copy
    }
}
