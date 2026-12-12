# another.Music desktop (Linux + Windows) — phase 0

The spike that decides whether a desktop app is worth building. It answers one question:
can a desktop app play YouTube Music streams and crossfade between them smoothly?

**Answer: yes.** The self test resolves two real tracks, plays them through libmpv and
crossfades between them, then checks that the ramp stayed smooth.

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
| `player/CrossfadeEngine.kt` | Two decks and the equal-power ramp between them. |
| `SelfTest.kt` | Resolves, plays, crossfades and checks the ramp. |

## libmpv per platform

The app is a JVM program, so it runs on any architecture with a JDK. The only native
dependency is libmpv:

| Platform | x86_64 | arm64 | How |
|---|---|---|---|
| macOS | yes | yes | `brew install mpv` |
| Linux | yes | yes | `apt install libmpv2`, `dnf install libmpv` |
| Windows | yes | needs a build | `mpv.dll` from the mpv.io builds, next to the launcher |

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
  transition mode and blend length live in the shared settings file
- The big player is laid out like the macOS one: the turning deck on the left with the
  title, the transition toggle and the heart, the scrubber, the transport and the volume,
  and the lyrics on the right
- The library and the settings use the same files the macOS app writes

## What is still open

- The screens are plain next to the macOS ones: the layout matches, the styling does not.
- No tray, no media keys, no updater, no signing.
- Windows and Linux were built on runners, never run on a real machine.
- No tray, no media keys, no updater, no library, no settings. That is phase 3 and later.
