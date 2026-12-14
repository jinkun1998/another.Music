# another.Music desktop (Linux + Windows)

Built on top of Mochy Music by realidkroo: https://github.com/realidkroo/mochy-music

The desktop app shares its music logic with the macOS and Android apps while keeping a
platform-native visual style. Its self test proves the same player path used by the app:
resolve two real tracks, play them through mpv, crossfade between them, and check that the
ramp stayed smooth.

## Run it

```bash
# needs libmpv (see below) and a JDK 17+
swift build --package-path ../core-service   # the shared core
gradle run                       # the window
gradle run --args=selftest       # headless check, prints PASS or FAIL
gradle packageDistributionForCurrentOS   # native bundle + dmg
```

## Package it

The shared core travels with the app, so build it in release first:

```bash
swift build -c release --package-path ../core-service
gradle packageDistributionForCurrentOS
```

The core ends up next to the jars inside the app bundle, and the app starts it from there.

## What is in here

| File | What it does |
|---|---|
| `core/CoreClient.kt` | Talks to the shared Swift core over stdin and stdout. |
| `core/CoreResolver.kt` | Search, stream resolving and lyrics, answered by the shared core. |
| `player/PlayerEngine.kt` | The contract every audio backend fills. The macOS app plays through AVPlayer, this plays through libmpv. |
| `player/Mpv.kt` | The JNA binding for libmpv, plus the C locale mpv insists on. |
| `player/MpvDeck.kt` | One libmpv instance: a single deck in the crossfade. |
| `player/MpvIpcDeck.kt` | Drives the mpv program over a Unix socket or Windows named pipe. |
| `player/CrossfadeEngine.kt` | Two decks and the equal-power ramp between them. |
| `SelfTest.kt` | Resolves, plays, crossfades and checks the ramp. |

## libmpv per platform

The app is a JVM program, so it runs on any architecture with a JDK. The only native
dependency is libmpv:

| Platform | x86_64 | arm64 | How |
|---|---|---|---|
| macOS | yes | yes | `brew install mpv` |
| Linux | yes | yes | `apt install libmpv2`, `dnf install libmpv` |
| Windows | yes | yes | bundled native `mpv.exe`, driven over its JSON IPC named pipe |

Skiko, the Compose Desktop renderer, ships native binaries for all three operating
systems and both architectures, so nothing else is architecture specific.

## Why mpv and not libVLC

The Java bindings for libVLC (`org.videolan.vlc:libvlc-all`) only live on VideoLAN's own
Maven repository, which is behind an anti-bot wall that Gradle cannot pass. mpv ships as a
normal library, its C API is small enough to bind by hand, and it plays the direct
`googlevideo` URLs the resolver hands out.

## The shared core

The desktop app does not keep its own copy of the resolving logic. It starts the Swift core
from `../core-service` and asks it over a pipe:

```
-> {"id":"1","method":"search","params":{"query":"daft punk"}}
<- {"id":"1","result":[ ... ]}
```

Build the core first:

```bash
swift build --package-path ../core-service
```

Point the app at a different binary with `ANOTHERMUSIC_CORE=/path/to/anotherMusicCoreService`.

## What the app does

- Home, Search, Library, Account and Settings, all through the shared core
- Plays through libmpv, fades with the same AutoMix curve the macOS app uses, and the
  transition mode, blend length and volume live in the shared settings file
- The mpv IPC reader keeps queued command replies separate from position reads, so the
  progress ticker cannot block volume fades or the incoming track
- Pausing fades to silence over the shared half-second pause curve, and resume restores the
  saved volume without resetting it on later tracks
- The Home screen keeps the macOS structure: greeting, hero picks, quick-pick columns and
  track rows
- The big player keeps the macOS layout: turning deck, title, transition toggle, heart,
  scrubber, transport, shuffle, repeat, queue drawer, sleep timer, stream details, sharing,
  volume and lyrics
- Sharing resolves real Spotify, Apple Music, SoundCloud, Tidal and Deezer links through the
  shared resolver instead of copying only the YouTube URL
- The bottom bar keeps the macOS layout: current song, transport, progress and four tabs
- The Library uses Liked and History filters, while Account keeps profile stats, top artists
  and recently played cards
- Autoplay can extend the queue with dynamic radio picks, and the queue drawer exposes the
  same control
- Player style, rotating disc, backdrop glow, lyrics translation language and recent searches
  are shared with the macOS settings file without overwriting macOS-only options
- The library and the settings use the same files the macOS app writes

## What is still open

- Platform-native controls and rendering differ slightly from SwiftUI, but feature set and
  screen structure stay aligned with the macOS app.
- Romanization stays inside the macOS app because it uses the macOS Latin transliteration
  service; translated lyrics use the shared core on every desktop platform.
- Linux x86_64 runs on GitHub runners and Linux arm64 runs on a real Ubuntu VM. Windows x86_64
  runs on GitHub runners, while Windows arm64 was built and tested on a real Windows ARM64 VM.
- No tray, no media keys, no updater, and no signing.
