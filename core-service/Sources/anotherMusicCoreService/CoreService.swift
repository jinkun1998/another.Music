import Foundation
import anotherMusicCore

// The protocol is one JSON object per line, in and out:
//
//   -> {"id":"1","method":"search","params":{"query":"daft punk"}}
//   <- {"id":"1","result":[ ... ]}
//   <- {"id":"1","error":"something went wrong"}
//
// It runs over stdin and stdout rather than a socket, so there is no port to pick, no
// firewall prompt and nothing to authenticate.

struct Request: Decodable, Sendable {
    let id: String
    let method: String
    let params: JSONValue?
}

struct Response: Encodable, Sendable {
    let id: String
    let result: JSONValue?
    let error: String?
}

@main
struct CoreService {
    static func main() async {
        let service = CoreService()
        await service.run()
    }

    private func run() async {
        let writer = ResponseWriter()
        await withTaskGroup(of: Void.self) { group in
            while let line = readLine(strippingNewline: true), !line.isEmpty {
                guard let data = line.data(using: .utf8),
                      let request = try? JSONDecoder().decode(Request.self, from: data) else {
                    continue
                }
                group.addTask {
                    let response = await handle(request)
                    await writer.write(response)
                }
            }
        }
    }

    private func handle(_ request: Request) async -> Response {
        do {
            let result = try await dispatch(request.method, params: request.params)
            return Response(id: request.id, result: result, error: nil)
        } catch {
            return Response(id: request.id, result: nil, error: error.localizedDescription)
        }
    }

    private func dispatch(_ method: String, params: JSONValue?) async throws -> JSONValue {
        switch method {
        case "ping":
            return .string("pong")

        case "appMetadata":
            return .object([
                "name": .string(AppIdentity.displayName),
                "tagline": .string(AppIdentity.tagline),
                "familyName": .string(AppIdentity.familyName),
                "navigationSections": .array(AppIdentity.navigationSections.map { .string($0) }),
                "transitionModes": .array(TransitionMode.allCases.map { .string($0.rawValue) }),
                "repeatModes": .array(RepeatMode.allCases.map { .string($0.rawValue) }),
                "sleepTimerOptions": .array(SleepTimerOption.allCases.map { .string($0.rawValue) }),
                "searchFilters": .array(SearchFilterType.allCases.map { .string($0.rawValue) }),
                "compatibility": .string(AppMetadata.compatibility),
                "mochyCredit": .string(AppMetadata.mochyCredit),
                "mochyURL": .string(AppMetadata.mochyURL),
                "sponsorURL": .string(AppMetadata.sponsorURL),
                "releasesURL": .string(AppMetadata.releasesURL),
                "apps": .array(AppMetadata.anotherApps.map { app in
                    .object([
                        "id": .string(app.id),
                        "name": .string(app.name),
                        "subtitle": .string(app.subtitle),
                        "symbolName": .string(app.symbolName),
                        "accentHex": .string(app.accentHex),
                        "downloadURL": .string(app.downloadURL)
                    ])
                })
            ])

        case "setAuth":
            let auth = try decode(AuthPayload.self, params)
            let snapshot = YouTubeAuthSnapshot(
                cookie: auth.cookie,
                sapisid: auth.sapisid,
                visitorData: auth.visitorData,
                dataSyncId: auth.dataSyncId
            )
            InnerTubeService.authProvider = StaticAuthProvider(snapshot: snapshot)
            return .null

        case "search":
            let payload = try decode(SearchPayload.self, params)
            return .array(await InnerTubeService.shared.search(query: payload.query, params: payload.params).map { .song($0) })

        case "searchSuggestions":
            let payload = try decode(SearchPayload.self, params)
            return .array(await InnerTubeService.shared.getSearchSuggestions(query: payload.query).map { .string($0) })

        case "searchParams":
            let payload = try decode(SearchParamsPayload.self, params)
            guard let filter = SearchFilterType(rawValue: payload.filter) else { return .null }
            return filter.params.map { .string($0) } ?? .null

        case "home":
            let payload = try decode(HomePayload.self, params)
            let sections = await InnerTubeService.shared.fetchHome(
                history: payload.history ?? [],
                liked: payload.liked ?? [],
                playStats: payload.playStats ?? [:],
                youtubeHistory: payload.youtubeHistory ?? [],
                avoidSongIds: Set(payload.avoidSongIds ?? []),
                avoidArtists: Set(payload.avoidArtists ?? [])
            )
            var result: [JSONValue] = []
            for section in sections {
                let label = section.label.map { JSONValue.string($0) } ?? JSONValue.null
                let items = JSONValue.array(section.items.map { JSONValue.song($0) })
                result.append(.object([
                    "id": .string(section.id),
                    "title": .string(section.title),
                    "label": label,
                    "isTrackGrid": .bool(section.isTrackGrid),
                    "items": items
                ]))
            }
            return .array(result)

        case "randomCandidates":
            let payload = try decode(RandomCandidatesPayload.self, params)
            let candidates = buildRandomPlaybackCandidates(
                history: payload.history,
                liked: payload.liked,
                recommendations: payload.recommendations
            )
            return .array(candidates.map { .song($0) })

        case "browse":
            let payload = try decode(BrowsePayload.self, params)
            guard let browse = await InnerTubeService.shared.fetchBrowseAlbumOrPlaylist(browseId: payload.browseId) else {
                return .null
            }
            return .object([
                "title": .string(browse.title),
                "artist": .string(browse.artist),
                "thumbnail": browse.thumbnail.map { JSONValue.string($0) } ?? .null,
                "tracks": .array(browse.tracks.map { .song($0) })
            ])

        case "radio":
            let payload = try decode(VideoPayload.self, params)
            return .array(await InnerTubeService.shared.fetchRadio(videoId: payload.videoId).map { .song($0) })

        case "resolveStream":
            let payload = try decode(VideoPayload.self, params)
            guard let stream = await InnerTubeService.shared.resolveStreamDetailed(videoId: payload.videoId) else {
                return .null
            }
            var fields: [String: JSONValue] = [:]
            fields["url"] = .string(stream.url)
            fields["durationMs"] = .long(stream.durationMs)
            fields["itag"] = stream.itag.map { JSONValue.int($0) } ?? JSONValue.null
            fields["mimeType"] = stream.mimeType.map { JSONValue.string($0) } ?? JSONValue.null
            fields["codecName"] = .string(stream.codecName)
            fields["bitrateBps"] = stream.bitrateBps.map { JSONValue.int($0) } ?? JSONValue.null
            fields["sampleRateHz"] = stream.sampleRateHz.map { JSONValue.int($0) } ?? JSONValue.null
            fields["channels"] = stream.channels.map { JSONValue.int($0) } ?? JSONValue.null
            fields["contentLengthBytes"] = stream.contentLengthBytes.map { JSONValue.long($0) } ?? JSONValue.null
            fields["audioQualityLabel"] = stream.audioQualityLabel.map { JSONValue.string($0) } ?? JSONValue.null
            fields["loudnessDb"] = stream.loudnessDb.map { JSONValue.double($0) } ?? JSONValue.null
            fields["clientName"] = .string(stream.clientName)
            fields["userAgent"] = .string(stream.userAgent)
            return .object(fields)

        case "lyrics":
            let payload = try decode(LyricsPayload.self, params)
            let lines = await LyricsService.shared.fetchLyrics(
                videoId: payload.videoId ?? "",
                title: payload.title,
                artist: payload.artist,
                durationSec: payload.durationSec ?? 0
            )
            var lyricResult: [JSONValue] = []
            for line in lines {
                lyricResult.append(.object([
                    "timeMs": .int(Int(line.timeMs)),
                    "text": .string(line.text)
                ]))
            }
            return .array(lyricResult)

        case "translate":
            let payload = try decode(TranslatePayload.self, params)
            let lines = payload.lines.map { LyricLine(timeMs: $0.timeMs, text: $0.text) }
            let translated = await LyricsTranslationService.shared.translate(
                trackId: payload.trackId,
                lines: lines,
                targetLanguage: payload.targetLanguage,
                provider: payload.provider,
                customEndpoint: payload.customEndpoint ?? "",
                customModel: payload.customModel ?? ""
            )
            guard let translated else { return .null }
            return .array(translated.map { JSONValue.string($0) })

        case "linkResolve":
            let payload = try decode(LinkPayload.self, params)
            let sourceUrl = "https://music.youtube.com/watch?v=\(payload.videoId)"
            let session = await LinkResolverService.shared.session(sourceUrl: sourceUrl)
            let link = try await session.resolve(payload.platform)
            return .object([
                "url": .string(link.url),
                "title": link.title.map { JSONValue.string($0) } ?? .null,
                "artist": link.artist.map { JSONValue.string($0) } ?? .null,
                "exact": .bool(link.exact),
                "via": link.via.map { JSONValue.string($0) } ?? .null,
                "resolver": .string(link.resolver)
            ])

        case "libraryRead":
            let payload = try decode(PathPayload.self, params)
            guard let snapshot = LibraryFile.read(at: URL(fileURLWithPath: payload.path)) else {
                return .null
            }
            return try libraryJSON(snapshot)

        case "libraryWrite":
            let payload = try decode(LibraryWritePayload.self, params)
            let snapshot = try decode(LibrarySnapshot.self, payload.snapshot)
            let saved = LibraryFile.write(snapshot, to: URL(fileURLWithPath: payload.path))
            return .bool(saved)

        case "settingsRead":
            let payload = try decode(PathPayload.self, params)
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: payload.path)) else {
                return .null
            }
            guard let settings = try? JSONDecoder().decode(SyncedSettings.self, from: data) else {
                return .null
            }
            return try settingsJSON(settings)

        case "settingsWrite":
            let payload = try decode(SettingsWritePayload.self, params)
            let url = URL(fileURLWithPath: payload.path)
            do {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                let existing = try? Data(contentsOf: url)
                let data = try mergedSettingsData(existing: existing, updates: payload.settings)
                try data.write(to: url, options: .atomic)
                return .bool(true)
            } catch {
                return .bool(false)
            }

        case "accountInfo":
            let summary = await InnerTubeService.shared.fetchAccountInfo()
            guard let summary else { return .null }
            return .object([
                "name": .string(summary.name),
                "email": summary.email.map { JSONValue.string($0) } ?? .null,
                "handle": summary.handle.map { JSONValue.string($0) } ?? .null,
                "avatarUrl": summary.avatarUrl.map { JSONValue.string($0) } ?? .null
            ])

        case "youtubeHistory":
            let payload = try decode(PagesPayload.self, params)
            return .array(await InnerTubeService.shared.fetchYouTubeHistory(maxPages: payload.maxPages ?? 2).map { .song($0) })

        case "youtubeLiked":
            let payload = try decode(PagesPayload.self, params)
            return .array(await InnerTubeService.shared.fetchYouTubeLikedSongs(maxPages: payload.maxPages ?? 2).map { .song($0) })

        default:
            throw ServiceError.unknownMethod(method)
        }
    }

    private func libraryJSON(_ snapshot: LibrarySnapshot) throws -> JSONValue {
        let data = try JSONEncoder().encode(snapshot)
        return try JSONDecoder().decode(JSONValue.self, from: data)
    }

    private func decode<T: Decodable>(_ type: T.Type, _ params: JSONValue?) throws -> T {
        guard let params else {
            throw ServiceError.missingParams
        }
        let data = try JSONEncoder().encode(params)
        return try JSONDecoder().decode(type, from: data)
    }

}

private actor ResponseWriter {
    func write(_ response: Response) {
        guard let data = try? JSONEncoder().encode(response) else { return }
        var line = data
        line.append(0x0A)
        FileHandle.standardOutput.write(line)
    }
}

func mergedSettingsData(existing: Data?, updates: JSONValue) throws -> Data {
    let current = existing.flatMap { try? JSONDecoder().decode(SyncedSettings.self, from: $0) } ?? SyncedSettings()
    guard case .object(let currentFields) = try settingsJSON(current),
          case .object(let updateFields) = updates else {
        throw ServiceError.missingParams
    }
    var fields = currentFields
    for (key, value) in updateFields {
        fields[key] = value
    }
    let merged = try JSONEncoder().encode(JSONValue.object(fields))
    let settings = try JSONDecoder().decode(SyncedSettings.self, from: merged)
    return try JSONEncoder().encode(settings)
}

func settingsJSON(_ settings: SyncedSettings) throws -> JSONValue {
    let data = try JSONEncoder().encode(settings)
    return try JSONDecoder().decode(JSONValue.self, from: data)
}

enum ServiceError: LocalizedError {
    case unknownMethod(String)
    case missingParams

    var errorDescription: String? {
        switch self {
        case .unknownMethod(let method): return "Unknown method \(method)"
        case .missingParams: return "Missing params"
        }
    }
}

/// The signed-in session the desktop app hands over.
private final class StaticAuthProvider: YouTubeAuthProviding, @unchecked Sendable {
    let snapshot: YouTubeAuthSnapshot

    init(snapshot: YouTubeAuthSnapshot) {
        self.snapshot = snapshot
    }

    @MainActor func currentAuthSnapshot() -> YouTubeAuthSnapshot? { snapshot }
}
