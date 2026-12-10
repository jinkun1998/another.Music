# anotherMusicCoreService

A small executable that exposes the shared core over stdin and stdout, so the Linux and Windows
apps use the same resolving, lyrics and library logic the macOS app runs.

## The protocol

One JSON object per line, in and out.

```
-> {"id":"1","method":"search","params":{"query":"daft punk"}}
<- {"id":"1","result":[ ... ]}
<- {"id":"1","error":"something went wrong"}
```

The `id` is whatever the caller picks, so several requests can be in flight.

## Methods

| Method | Params | Result |
|---|---|---|
| `ping` | – | `"pong"` |
| `setAuth` | `cookie`, `sapisid`, `visitorData?`, `dataSyncId?` | `null` |
| `search` | `query`, `params?` | songs |
| `home` | `history?`, `liked?`, `playStats?`, `youtubeHistory?`, `avoidSongIds?`, `avoidArtists?` | sections |
| `browse` | `browseId` | album or playlist |
| `radio` | `videoId` | songs |
| `resolveStream` | `videoId` | the stream url, format and the user agent to download it with |
| `lyrics` | `videoId?`, `title`, `artist`, `durationSec?` | lyric lines |
| `translate` | `trackId`, `lines`, `targetLanguage`, `provider`, `customEndpoint?`, `customModel?` | translated lines |
| `linkResolve` | `videoId`, `platform` | the same song on another service |
| `accountInfo` | – | the signed-in account |
| `youtubeHistory` | `maxPages?` | songs |
| `youtubeLiked` | `maxPages?` | songs |

## Build and run

```bash
swift build --package-path core-service
.build/debug/anotherMusicCoreService
```

It reads until end of input, so it can be driven from a pipe:

```bash
echo '{"id":"1","method":"ping"}' | .build/debug/anotherMusicCoreService
```

The service has no ports and no authentication, because it only ever listens on the pipes of
the process that started it.
