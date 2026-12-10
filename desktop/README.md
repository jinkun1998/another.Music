# another.Music desktop (Linux + Windows) — phase 0

The spike that decides whether a desktop app is worth building. It answers one question:
can a desktop app play YouTube Music streams and crossfade between them smoothly?

**Answer: yes.** The self test resolves two real tracks, plays them through libmpv and
crossfades between them, then checks that the ramp stayed smooth.

## Run it

```bash
# needs libmpv (see below) and a JDK 17+
gradle run              # the window
gradle run --args=selftest   # headless check, prints PASS or FAIL
gradle packageDistributionForCurrentOS   # native bundle + dmg
```

## What is in here

| File | What it does |
|---|---|
| `core/InnerTubeResolver.kt` | Resolves a YouTube Music stream URL. Mirrors the macOS core for now. |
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

## What is still open

- The resolver here is a stopgap. In the real app the shared Swift core answers instead.
- The ramp uses the plain equal-power curve. The AutoMix curve moves over in phase 2.
- No tray, no media keys, no updater, no library, no settings. That is phase 3 and later.
