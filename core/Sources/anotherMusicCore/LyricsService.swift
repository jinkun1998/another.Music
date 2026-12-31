import Foundation
#if canImport(FoundationNetworking)
// On Linux the networking types live in their own module.
import FoundationNetworking
#endif

public final class LyricsService: Sendable {
    public static let shared = LyricsService()

    private let session: URLSession
    private static let noMatchCacheKey = "lyricsNoMatchCacheV1"
    private static let noMatchTTL: TimeInterval = 7 * 24 * 60 * 60

    private static var isRunningUnitTests: Bool {
        #if canImport(ObjectiveC)
        if NSClassFromString("XCTestCase") != nil { return true }
        #endif
        return ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 6
        self.session = URLSession(configuration: config)
    }

    public func clearNoMatchCache(for videoId: String) {
        guard !Self.isRunningUnitTests, !videoId.isEmpty else { return }
        var map = UserDefaults.standard.dictionary(forKey: Self.noMatchCacheKey) as? [String: TimeInterval] ?? [:]
        map.removeValue(forKey: videoId)
        UserDefaults.standard.set(map, forKey: Self.noMatchCacheKey)
    }

    private func isNegativelyCached(videoId: String, now: TimeInterval = Date().timeIntervalSince1970) -> Bool {
        guard !Self.isRunningUnitTests, !videoId.isEmpty else { return false }
        let map = UserDefaults.standard.dictionary(forKey: Self.noMatchCacheKey) as? [String: TimeInterval] ?? [:]
        guard let cachedAt = map[videoId] else { return false }
        return (now - cachedAt) < Self.noMatchTTL
    }

    private func recordNoMatch(videoId: String, now: TimeInterval = Date().timeIntervalSince1970) {
        guard !Self.isRunningUnitTests, !videoId.isEmpty else { return }
        var map = UserDefaults.standard.dictionary(forKey: Self.noMatchCacheKey) as? [String: TimeInterval] ?? [:]
        map = map.filter { (now - $0.value) < Self.noMatchTTL }
        map[videoId] = now
        UserDefaults.standard.set(map, forKey: Self.noMatchCacheKey)
    }

    private let cleanupPatterns: [NSRegularExpression] = [
        #"\s*(\(|\[).*?(official|video|audio|lyrics|lyric|visualizer|hd|hq|4k|remaster|remix|mv|live|acoustic|version|edit|extended|radio|clean|explicit|prod\.|feat\.|ft\.).*?(\)|\])"#,
        #"\s*【.*?】"#,
        #"\s*\|.*$"#,
        #"\s*[-–—]\s*.*?\b(remaster(?:ed)?|official|video|audio|lyrics?|visuali[sz]er|mv|m/v|hd|4k|hq|topic)\b.*$"#,
        #"\s*(feat\.|ft\.|featuring)\s+.*$"#
    ].compactMap { try? NSRegularExpression(pattern: $0, options: .caseInsensitive) }

    public func cleanTitle(_ title: String) -> String {
        var res = title.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        for regex in cleanupPatterns {
            let range = NSRange(location: 0, length: res.utf16.count)
            res = regex.stringByReplacingMatches(in: res, range: range, withTemplate: "")
        }
        return res.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
    }

    private func cleanArtist(_ artist: String) -> String {
        var res = artist
            .replacingOccurrences(of: " - Topic", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "VEVO", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let separators = [" & ", " and ", ", ", " x ", " X ", " feat. ", " ft. ", " featuring ", " with ", " • "]
        for sep in separators {
            if let range = res.range(of: sep, options: .caseInsensitive) {
                res = String(res[..<range.lowerBound])
                break
            }
        }
        return res.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // ponytail: cascades SimpMusic(videoId) || LRCLIB in parallel -> YouTube Captions(json3) -> YouTube Music(MPLYt) matching Android LyricsHelper
    public func fetchLyrics(videoId: String = "", title: String, artist: String, durationSec: Int = 0) async -> [LyricLine] {
        if isNegativelyCached(videoId: videoId) {
            return []
        }

        let cTitle = cleanTitle(title)
        let cArtist = cleanArtist(artist)

        // 1. Query SimpMusic and LRCLIB in parallel for faster resolution
        async let simpTask: (lines: [LyricLine]?, hadTransportError: Bool) = {
            guard !videoId.isEmpty else { return (nil, false) }
            return await trySimpMusic(videoId: videoId, durationSec: durationSec)
        }()
        async let lrcTask: (lines: [LyricLine], isSynced: Bool, plainFallback: [LyricLine]?, hadTransportError: Bool) = fetchLrcLibCascade(cTitle: cTitle, cArtist: cArtist, durationSec: durationSec)

        // Prefer synced LRCLIB over SimpMusic: SimpMusic occasionally serves lines with
        // missing leading characters, so keep it as a fallback when LRCLIB has no synced copy.
        let lrcResult = await lrcTask
        if lrcResult.isSynced && !lrcResult.lines.isEmpty {
            return lrcResult.lines
        }

        let simpResult = await simpTask
        if let simp = simpResult.lines, !simp.isEmpty {
            return simp
        }

        // 2. YouTube Captions (timed json3 track from InnerTube player)
        if !videoId.isEmpty, let ytCaptions = await tryYouTubeCaptions(videoId: videoId), !ytCaptions.isEmpty {
            return ytCaptions
        }

        // 3. YouTube Music InnerTube lyrics tab (MPLYt_...)
        if !videoId.isEmpty, let ytPlain = await tryYouTubeMusicLyrics(videoId: videoId), !ytPlain.isEmpty {
            return ytPlain
        }

        if let plain = lrcResult.plainFallback, !plain.isEmpty {
            return plain
        }

        if !lrcResult.hadTransportError && !simpResult.hadTransportError {
            recordNoMatch(videoId: videoId)
        }
        return []
    }

    private func fetchLrcLibCascade(cTitle: String, cArtist: String, durationSec: Int) async -> (lines: [LyricLine], isSynced: Bool, plainFallback: [LyricLine]?, hadTransportError: Bool) {
        var plainFallback: [LyricLine]? = nil
        var candidatePairs: [(String, String)] = [(cTitle, cArtist)]
        if cTitle.contains(" - ") {
            let parts = cTitle.components(separatedBy: " - ").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if parts.count >= 2 {
                candidatePairs.append((parts[1], parts[0]))
                candidatePairs.append((parts[0], parts[1]))
            }
        }

        for (t, a) in candidatePairs {
            let exact = await tryGetLrcLib(title: t, artist: a, durationSec: durationSec)
            if exact.hadTransportError { return ([], false, plainFallback, true) }
            if let hit = exact.result {
                if hit.isSynced { return (hit.lines, true, hit.lines, false) }
                if plainFallback == nil { plainFallback = hit.lines }
            }
            let searched = await trySearchLrcLib(trackName: t, artistName: a, query: nil, durationSec: durationSec)
            if searched.hadTransportError { return ([], false, plainFallback, true) }
            if let hit = searched.result {
                if hit.isSynced { return (hit.lines, true, hit.lines, false) }
                if plainFallback == nil { plainFallback = hit.lines }
            }
            let searchedQ = await trySearchLrcLib(trackName: nil, artistName: nil, query: "\(a) \(t)", durationSec: durationSec)
            if searchedQ.hadTransportError { return ([], false, plainFallback, true) }
            if let hit = searchedQ.result {
                if hit.isSynced { return (hit.lines, true, hit.lines, false) }
                if plainFallback == nil { plainFallback = hit.lines }
            }
            let searchedTitle = await trySearchLrcLib(trackName: nil, artistName: nil, query: t, durationSec: durationSec)
            if searchedTitle.hadTransportError { return ([], false, plainFallback, true) }
            if let hit = searchedTitle.result {
                if hit.isSynced { return (hit.lines, true, hit.lines, false) }
                if plainFallback == nil { plainFallback = hit.lines }
            }
        }
        return ([], false, plainFallback, false)
    }

    private func trySimpMusic(videoId: String, durationSec: Int) async -> (lines: [LyricLine]?, hadTransportError: Bool) {
        guard let url = URL(string: "https://api-lyrics.simpmusic.org/v1/\(videoId)") else { return (nil, false) }
        var req = URLRequest(url: url)
        req.setValue("SimpMusicLyrics/1.0", forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await session.data(for: req)
        } catch {
            return (nil, true)
        }
        guard (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (json["success"] as? Bool) == true,
              let list = json["data"] as? [[String: Any]], !list.isEmpty else {
            return (nil, false)
        }

        let best = list.first(where: { ($0["syncedLyrics"] as? String)?.isEmpty == false }) ?? list.first
        guard let best else { return (nil, false) }
        let lrc = (best["syncedLyrics"] as? String) ?? (best["plainLyrics"] as? String) ?? ""
        let parsed = parseLrc(lrc)
        return (parsed.isEmpty ? nil : parsed, false)
    }

    private func tryGetLrcLib(title: String, artist: String, durationSec: Int) async -> (result: (lines: [LyricLine], isSynced: Bool)?, hadTransportError: Bool) {
        var comp = URLComponents(string: "https://lrclib.net/api/get")
        var qItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        if durationSec > 0 {
            qItems.append(URLQueryItem(name: "duration", value: String(durationSec)))
        }
        comp?.queryItems = qItems
        guard let url = comp?.url else { return (nil, false) }
        var req = URLRequest(url: url)
        req.setValue("Mochy (+https://github.com/realidkroo/Mochy-Music)", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            return (nil, true)
        }
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return (nil, false)
        }

        if let synced = json["syncedLyrics"] as? String, !synced.isEmpty {
            let lines = parseLrc(synced)
            if !lines.isEmpty { return ((lines, true), false) }
        }
        if let plain = json["plainLyrics"] as? String, !plain.isEmpty {
            let lines = parseLrc(plain)
            if !lines.isEmpty { return ((lines, false), false) }
        }
        return (nil, false)
    }

    private func trySearchLrcLib(trackName: String?, artistName: String?, query: String?, durationSec: Int) async -> (result: (lines: [LyricLine], isSynced: Bool)?, hadTransportError: Bool) {
        var comp = URLComponents(string: "https://lrclib.net/api/search")
        var items: [URLQueryItem] = []
        if let q = query, !q.isEmpty { items.append(URLQueryItem(name: "q", value: q)) }
        if let t = trackName, !t.isEmpty { items.append(URLQueryItem(name: "track_name", value: t)) }
        if let a = artistName, !a.isEmpty && a.lowercased() != "youtube music" { items.append(URLQueryItem(name: "artist_name", value: a)) }
        comp?.queryItems = items

        guard let url = comp?.url else { return (nil, false) }
        var req = URLRequest(url: url)
        req.setValue("Mochy (+https://github.com/realidkroo/Mochy-Music)", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            return (nil, true)
        }
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              !array.isEmpty else {
            return (nil, false)
        }

        let sorted: [[String: Any]]
        if durationSec > 0 {
            sorted = array.sorted {
                let d1 = ($0["duration"] as? Double).map(Int.init) ?? ($0["duration"] as? Int) ?? 9999
                let d2 = ($1["duration"] as? Double).map(Int.init) ?? ($1["duration"] as? Int) ?? 9999
                return abs(d1 - durationSec) < abs(d2 - durationSec)
            }
        } else {
            sorted = array
        }

        if let syncedMatch = sorted.first(where: { ($0["syncedLyrics"] as? String)?.isEmpty == false }),
           let synced = syncedMatch["syncedLyrics"] as? String {
            let lines = parseLrc(synced)
            if !lines.isEmpty { return ((lines, true), false) }
        }

        if let plainMatch = sorted.first(where: { ($0["plainLyrics"] as? String)?.isEmpty == false }),
           let plain = plainMatch["plainLyrics"] as? String {
            let lines = parseLrc(plain)
            if !lines.isEmpty { return ((lines, false), false) }
        }
        return (nil, false)
    }

    private func tryYouTubeCaptions(videoId: String) async -> [LyricLine]? {
        guard let url = URL(string: "https://music.youtube.com/youtubei/v1/player") else { return nil }
        let visitor = await InnerTubeService.shared.ensureVisitorData()

        var clientCtx: [String: Any] = [
            "clientName": "IOS",
            "clientVersion": "20.10.4",
            "osName": "iOS",
            "osVersion": "18.3.2.22D82",
            "deviceMake": "Apple",
            "deviceModel": "iPhone16,2",
            "hl": "en",
            "gl": "US"
        ]
        if let visitor { clientCtx["visitorData"] = visitor }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)", forHTTPHeaderField: "User-Agent")
        if let visitor { req.setValue(visitor, forHTTPHeaderField: "X-Goog-Visitor-Id") }
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["context": ["client": clientCtx], "videoId": videoId])

        guard let (data, resp) = try? await session.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let captions = (json["captions"] as? [String: Any])?["playerCaptionsTracklistRenderer"] as? [String: Any],
              let tracks = captions["captionTracks"] as? [[String: Any]],
              !tracks.isEmpty else {
            return nil
        }

        let uploaded = tracks.first(where: { ($0["kind"] as? String) != "asr" }) ?? tracks.first
        guard let baseUrl = uploaded?["baseUrl"] as? String,
              let capUrl = URL(string: baseUrl + "&fmt=json3") else {
            return nil
        }

        var capReq = URLRequest(url: capUrl)
        capReq.setValue("com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)", forHTTPHeaderField: "User-Agent")
        guard let (capData, capResp) = try? await session.data(for: capReq),
              (capResp as? HTTPURLResponse)?.statusCode == 200,
              let capJson = try? JSONSerialization.jsonObject(with: capData) as? [String: Any],
              let events = capJson["events"] as? [[String: Any]] else {
            return nil
        }

        var lines: [LyricLine] = []
        var prevText = ""
        let bracketRegex = try? NSRegularExpression(pattern: #"\[[^\]]*\]"#)

        for ev in events {
            guard let startMs = (ev["tStartMs"] as? Int64) ?? (ev["tStartMs"] as? Int).map(Int64.init),
                  let segs = ev["segs"] as? [[String: Any]] else { continue }
            var text = segs.compactMap { $0["utf8"] as? String }.joined()
            if let bracketRegex {
                let r = NSRange(location: 0, length: text.utf16.count)
                text = bracketRegex.stringByReplacingMatches(in: text, range: r, withTemplate: " ")
            }
            text = text
                .replacingOccurrences(of: "♪", with: " ")
                .replacingOccurrences(of: "\n", with: " ")
                .components(separatedBy: .whitespaces)
                .filter { !$0.isEmpty }
                .joined(separator: " ")

            guard !text.isEmpty && text != prevText else { continue }
            prevText = text
            lines.append(LyricLine(timeMs: startMs, text: text))
        }
        return lines.count >= 3 ? lines : nil
    }

    private func tryYouTubeMusicLyrics(videoId: String) async -> [LyricLine]? {
        guard let nextUrl = URL(string: "https://music.youtube.com/youtubei/v1/next"),
              let browseUrl = URL(string: "https://music.youtube.com/youtubei/v1/browse") else { return nil }
        let visitor = await InnerTubeService.shared.ensureVisitorData()

        var clientDict: [String: Any] = [
            "clientName": "WEB_REMIX",
            "clientVersion": "1.20260707.12.00",
            "hl": "en",
            "gl": "US"
        ]
        if let visitor { clientDict["visitorData"] = visitor }

        var nextReq = URLRequest(url: nextUrl)
        nextReq.httpMethod = "POST"
        nextReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        nextReq.setValue("Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0", forHTTPHeaderField: "User-Agent")
        if let visitor { nextReq.setValue(visitor, forHTTPHeaderField: "X-Goog-Visitor-Id") }
        nextReq.httpBody = try? JSONSerialization.data(withJSONObject: [
            "context": ["client": clientDict],
            "videoId": videoId
        ])

        guard let (nData, nResp) = try? await session.data(for: nextReq),
              (nResp as? HTTPURLResponse)?.statusCode == 200,
              let nJson = try? JSONSerialization.jsonObject(with: nData) as? [String: Any],
              let contents = nJson["contents"] as? [String: Any],
              let single = contents["singleColumnMusicWatchNextResultsRenderer"] as? [String: Any],
              let tabbed = (single["tabbedRenderer"] as? [String: Any])?["watchNextTabbedResultsRenderer"] as? [String: Any],
              let tabs = tabbed["tabs"] as? [[String: Any]],
              tabs.count > 1,
              let tabRenderer = tabs[1]["tabRenderer"] as? [String: Any],
              let browseEndpoint = (tabRenderer["endpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any],
              let browseId = browseEndpoint["browseId"] as? String else {
            return nil
        }

        var bReq = URLRequest(url: browseUrl)
        bReq.httpMethod = "POST"
        bReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        bReq.setValue("Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0", forHTTPHeaderField: "User-Agent")
        if let visitor { bReq.setValue(visitor, forHTTPHeaderField: "X-Goog-Visitor-Id") }
        bReq.httpBody = try? JSONSerialization.data(withJSONObject: [
            "context": ["client": clientDict],
            "browseId": browseId
        ])

        guard let (bData, bResp) = try? await session.data(for: bReq),
              (bResp as? HTTPURLResponse)?.statusCode == 200,
              let bJson = try? JSONSerialization.jsonObject(with: bData) as? [String: Any],
              let bContents = (bJson["contents"] as? [String: Any])?["sectionListRenderer"] as? [String: Any],
              let secList = bContents["contents"] as? [[String: Any]] else {
            return nil
        }

        for sec in secList {
            if let descShelf = sec["musicDescriptionShelfRenderer"] as? [String: Any],
               let runs = (descShelf["description"] as? [String: Any])?["runs"] as? [[String: Any]] {
                let raw = runs.compactMap { $0["text"] as? String }.joined()
                let parsed = parseLrc(raw)
                if !parsed.isEmpty { return parsed }
            }
        }
        return nil
    }

    public func parseLrc(_ lrc: String) -> [LyricLine] {
        guard !lrc.isEmpty else { return [] }
        var lines: [LyricLine] = []
        let regex = try? NSRegularExpression(pattern: #"^\[(\d{1,2}):(\d{2})(?:[\.:](\d{1,3}))?\](.*)$"#)
        let wordTagRegex = try? NSRegularExpression(pattern: #"<[^>]+>"#)

        for rawLine in lrc.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }

            let range = NSRange(location: 0, length: trimmed.utf16.count)
            if let match = regex?.firstMatch(in: trimmed, range: range) {
                let minRange = match.range(at: 1)
                let secRange = match.range(at: 2)
                let fracRange = match.range(at: 3)
                let textRange = match.range(at: 4)

                let minStr = (trimmed as NSString).substring(with: minRange)
                let secStr = (trimmed as NSString).substring(with: secRange)
                var fracStr = fracRange.location != NSNotFound ? (trimmed as NSString).substring(with: fracRange) : "0"
                let rawText = textRange.location != NSNotFound ? (trimmed as NSString).substring(with: textRange) : ""

                let min = Int64(minStr) ?? 0
                let sec = Int64(secStr) ?? 0
                if fracStr.count == 1 { fracStr += "00" }
                else if fracStr.count == 2 { fracStr += "0" }
                let frac = Int64(fracStr.prefix(3)) ?? 0

                let timeMs = (min * 60 + sec) * 1000 + frac
                let cleanText: String
                if let wordTagRegex {
                    let wRange = NSRange(location: 0, length: rawText.utf16.count)
                    cleanText = wordTagRegex.stringByReplacingMatches(in: rawText, range: wRange, withTemplate: "").trimmingCharacters(in: .whitespaces)
                } else {
                    cleanText = rawText.trimmingCharacters(in: .whitespaces)
                }

                if !cleanText.isEmpty {
                    lines.append(LyricLine(timeMs: timeMs, text: cleanText))
                }
            }
        }

        if !lines.isEmpty {
            return lines.sorted(by: { $0.timeMs < $1.timeMs })
        }

        // Plain lyrics fallback when no [mm:ss] timestamps exist
        var plainLines: [LyricLine] = []
        for (idx, rawLine) in lrc.components(separatedBy: .newlines).enumerated() {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty && !trimmed.hasPrefix("[") {
                plainLines.append(LyricLine(timeMs: Int64(idx) * 4000, text: trimmed))
            }
        }
        return plainLines
    }
}
