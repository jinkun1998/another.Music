# Desktop port (Linux + Windows) — scope

Goal: run another.Music on Linux and Windows desktops. Decision taken: go through the
Kotlin/Compose side (the Android app), not the Swift/macOS app.

## Why not the macOS app

`macos/Sources` is 19,641 lines. 14,722 of them (75%) are SwiftUI/AppKit UI, and the
audio engine is AVPlayer + CoreAudio + MTAudioProcessingTap. Sparkle, MediaPlayer,
Security and CryptoKit are Apple-only too. Swift has a Linux toolchain, but none of
those frameworks exist there.

About 4,000 lines of platform-neutral logic would survive (InnerTube resolving, lyrics,
recap, settings sync, link resolver, models), but that is the small half, and it would
still need a new UI, a new audio engine and a new updater.

## Why the Kotlin side

`app/src/main/kotlin` is 336,845 lines across 1,352 files, already Jetpack Compose
1.10.2 / Kotlin 2.3.10, and Compose Multiplatform runs the same composables on desktop.

| Area | Lines | Verdict |
|---|---|---|
| `ui/` | 222,080 | mostly reusable — 235 of 749 files import `android.*` |
| `playback/` | 24,307 | **rewrite** — built on AndroidX Media3, no desktop target exists |
| `modules/` | 12,934 | Android-only (packs are APKs loaded over a bridge) |
| `viewmodels/` | 10,857 | mostly reusable |
| `db/` | 4,545 | Room → Room KMP |
| `lyrics/`, `eq/`, `link/` | 16,360 | mostly reusable |

## The three things that decide the effort

### 1. Playback — the real rewrite

Media3 usage in `playback/`: `MediaItem` 385, `DataSource` 93, `ExoPlayer` 83,
`MediaSession` 50, `SimpleCache` 11, `DownloadService` 10.

Media3 has no desktop build, so desktop needs its own engine. libVLC (JVM) plays the
direct `googlevideo` progressive URLs the app already resolves, so the network layer is
fine — but its API is nothing like ExoPlayer's.

Plan: define a `PlayerEngine` interface covering the subset actually used — transport
controls, queue, seek, volume, rate, per-item HTTP headers, cache, offline downloads —
then implement it twice: ExoPlayer on Android, libVLC on desktop. This is the only
approach that keeps one codebase, and it is the largest single chunk of work.

### 2. UI — mechanical, but wide

235 UI files import `android.*`. The heavy hitters: `Context` 89, `Build` 73, `Uri` 38,
`Toast` 30, `Intent` 29, `Bitmap` 24. These become `expect/actual` or small interfaces
(`Context` → a service locator, `Toast` → a desktop notification, `Intent` → an
external-link launcher). Nothing here is hard, but it is a lot of files, and every
screen has to be checked on a desktop window size.

### 3. Platform services — one by one

| Service | Android | Desktop |
|---|---|---|
| DI | Hilt (102 files use its annotations) | Koin |
| Settings | DataStore (53 files) | KMP DataStore — works as-is |
| Database | Room (4,545 lines) | Room KMP with SQLite/JDBC |
| Keychain | Android Keystore | libsecret (Linux) / Credential Manager (Windows) |
| Updater | Play Store / in-app | GitHub release + AppImage/zsync, WinSparkle |
| Now Playing | MediaSession | MPRemoteCommandCenter equivalent per OS |
| Background service | foreground service | no equivalent — tray only |

## Feature decisions

**Keep**: search and browse, YouTube Music playback, queue, library, favourites, lyrics
and translation, crossfade/AutoMix, EQ, Recap and share cards, sleep timer, settings
sync, Discord rich presence, the link resolver.

**Adapt**: modules/packs (would need a desktop extension format, or ship as built-in
providers), Chromecast, iCloud sync (needs a different backend), floating lyrics
overlay (desktop window), USB DAC and audio-path inspector (CoreAudio is gone).

**Drop on desktop**: Android Auto (`car/`), home-screen widget, notification/foreground
service, TV mode, app shortcuts, foldable layouts.

## Phases

| Phase | Work | Rough size |
|---|---|---|
| 0. Spike | Compose Desktop window + libVLC playing one resolved YouTube track + crossfade | 3–5 days |
| 1. Extract core | Move platform-neutral code into `core` KMP module; `ui` KMP module; replace Hilt with Koin | 4–6 weeks |
| 2. Desktop engine | `PlayerEngine` interface, libVLC implementation, queue/cache/downloads on desktop | 4–6 weeks |
| 3. Desktop services | Keychain, notifications, tray, Now Playing, updater, packaging | 3–4 weeks |
| 4. Polish | Desktop layout pass, media keys, installer signing | 2–3 weeks |

Rough total: **14–24 weeks** for a desktop beta that covers the core listening
experience. Not a "port the app" job — a second frontend on top of a shared core.

## Risks

1. **libVLC on Linux packaging** — needs system libs, or a bundled build per distro.
   Biggest unknown; phase 0 exists to answer it.
2. **Media3 → libVLC behavioural drift** — buffering, gapless, crossfade timing, cache
   invalidation. Crossfade in particular is timing-sensitive.
3. **Room KMP migration** — 4,545 lines plus DAOs and migrations; Room KMP is newer
   than Room for Android.
4. **Android release cadence** — upstream Mochy moves fast (58 commits in three days
   last sync). A long parallel branch will drift and merge badly.
5. **Scope creep** — 222,080 UI lines tempt you into porting every screen. Ship a
   subset.

## Recommendation

Run **phase 0 only** before committing to anything. A spike that plays a YouTube track
through libVLC in a Compose Desktop window answers the one question that decides
everything else: whether the audio engine can be replaced at an acceptable price.

If the spike works, the honest framing is "a new desktop app sharing the Android
app's core", not "another.Music on Linux". If it does not, stay Apple-only and keep
the macOS app as the desktop product.

## Also worth deciding

- The macOS app and the Android app will drift apart on shared features (AutoMix,
  link resolver, offline art). Both were ported into macOS by hand this cycle.
  A shared spec or a shared core would stop that.
- macOS localisation does not exist at all while upstream Android ships 6 languages.

## Chosen direction: keep the Swift macOS app, share its core

Decision: the macOS app stays exactly as it is — same SwiftUI, same visuals, same
release cadence. Linux and Windows get new apps that run **the same logic** the macOS
app runs, with the same screens and the same features, rendered with a different
toolkit.

### The honest constraint

Same layout **by construction** and "keep the hand-written SwiftUI UI" cannot both be
true. SwiftUI has no Linux or Windows build, so the desktop UI is a different
codebase. Layout parity therefore has to be *enforced*, not *guaranteed*:

- one written UI spec (screens, states, layout constants, empty/loading/error states)
- one design-token file (spacing, radii, type scale) read by both codebases
- screenshot tests per platform against the same reference frames

Two UI codebases will always cost double on shared features. The alternative — one
web UI for all three — would satisfy parity perfectly but would replace the SwiftUI
app that is the reason for keeping this path.

### Shared core, in Swift

The macOS app's logic is already mostly portable Swift. Current state:

| File | Lines | Portable as-is? |
|---|---|---|
| InnerTubeService | 1,338 | yes — Foundation only |
| LyricsService | 442 | yes — Foundation only |
| RecapEngine | 306 | yes — Foundation only |
| LinkResolver | 459 | yes — Foundation only |
| SettingsSyncStore | 251 | yes — Foundation only |
| Models | 103 | yes — Foundation only |
| LibraryStore | 949 | needs a platform-services interface (Combine, AppKit) |
| LyricsEnhancementService | 676 | needs a Keychain interface |
| YouTubeAuthManager | 245 | needs Keychain + a hash interface |

About **2,900 lines are portable today**; another **1,900 need small abstractions**.
What is not portable and must be abstracted: AVFoundation + MediaPlayer (playback),
CoreAudio + Accelerate + MediaToolbox (live audio analysis), Sparkle (updater),
AppKit (shell integration), Security/CryptoKit (keychain, Google sign-in hash).

Swift 6.4 has official Linux and Windows toolchains and Foundation on both, so this
core compiles for all three targets from one source tree.

### Player engine

Same problem as the Kotlin route: AVPlayer is Apple-only, so the core needs a
`PlayerEngine` protocol with an AVPlayer implementation on Apple and a libVLC one on
desktop. libVLC also gives desktop the PCM callback that the audio tap needs, so the
live spectrum and VU meters can survive the port.

### Bridging to the desktop UI

Two choices:

1. **Swift core as a local service** (JSON over localhost, the pattern
   `AnotherMusicIPCService` already uses). The Compose client is thin, the audio
   engine lives in the service so playback stays local and smooth, and the core can
   be restarted without stopping playback. Cost: a richer protocol than today's 20
   playback commands — search, library, lyrics and settings all need to cross it.
2. **Swift core as a shared library behind a C ABI**, loaded by the desktop app via
   JNA. One process, but every Swift async call needs a hand-written C wrapper.

Option 1 is the better trade: it is debuggable with ordinary HTTP tools, it has
precedent in this codebase, and the extra process is invisible to the user.

### Desktop UI

Compose Multiplatform (Kotlin) — one UI codebase for Linux **and** Windows, native
desktop apps, and no need for a web view. Visual style can differ per platform
(platform theme, different controls) while the layout follows the shared spec.

### Phases for this direction

| Phase | Work | Rough size |
|---|---|---|
| 1. Core extraction | Move portable files into `anotherMusicCore`, add `PlatformServices`, `Keychain`, `Hashing` interfaces; macOS keeps working | 3–4 weeks |
| 2. Player engine | `PlayerEngine` protocol, libVLC backend, crossfade timing, audio tap replacement | 4–6 weeks |
| 3. Core as a service | JSON protocol for search, library, lyrics, settings, playback state | 3–4 weeks |
| 4. Desktop UI | Compose Multiplatform shell, then mirror the macOS screens; start with Home, Search, Player, Library, Settings | 8–12 weeks |
| 5. Packaging | Linux AppImage/deb, Windows MSI/winget, tray, media keys, updater | 3–4 weeks |

**21–30 weeks** for Linux and Windows with the full macOS feature set and matching
layout. A subset build (Home, Search, Player, Library, Settings, AutoMix) is
reachable around week 14.

### Risks, specific to this direction

1. **Layout drift.** Two UI codebases. Mitigated only by the spec and screenshot
   tests. This is the risk that does not go away.
2. **Combine and CryptoKit are Apple-only.** The core needs OpenCombine on Linux and
   swift-crypto, or the affected code is rewritten against async/await.
3. **The macOS app must not regress.** Phase 1 touches the macOS app's own files;
   every phase needs the macOS build and tests to stay green.
4. **Core API churn.** Once the core is behind a service boundary for desktop, every
   core change is a protocol change too.

### First step

Phase 0, same as before and still the cheapest way to learn something: a Compose
Desktop window that plays one resolved YouTube track through libVLC with a crossfade.
It answers whether the audio engine swap and the Swift↔Compose boundary are worth
their cost before any of the 21 weeks starts.

## Phase 0 result: the spike works

`desktop/` holds the spike. It resolves two YouTube Music tracks, plays them through
libmpv and crossfades between them, then checks that the ramp stayed smooth.

```
$ gradle run --args=selftest
== another.Music desktop phase 0 self test ==
resolved track 1: Queen – Bohemian Rhapsody (359491ms)
resolved track 2: Rick Astley - Never Gonna Give You Up (213089ms)
deck A is playing, position 0.18s
fade ran 160 ticks, deck B now at 6.10s
PASS: the ramp was smooth
```

The check fails the run when the outgoing deck steps by more than 0.12 in a tick, when
the blend does not start or end at full volume, or when the acoustic power leaves the
0.85–1.15 band, which is what a dip in the middle of a blend looks like.

### Engine: mpv, not libVLC

The Java bindings for libVLC (`org.videolan.vlc:libvlc-all`) exist only on VideoLAN's own
Maven repository, which is behind an anti-bot wall that Gradle cannot pass. mpv ships as
an ordinary library, its C API is small enough to bind by hand, and it plays the direct
`googlevideo` URLs the resolver hands out. `mpv_command` in mpv 0.42 takes an argument
array, the single string form is `mpv_command_string` — passing the wrong one crashes.

### Two things the spike had to discover

- YouTube only hands out streams to a client that carries a visitor id, taken from
  `https://music.youtube.com/sw.js_data`. Without it the player endpoint answers
  "Sign in to confirm you're not a bot".
- mpv refuses to start outside the C locale, so the app sets `LC_NUMERIC` to C through
  libc before it creates the first deck.

### Architecture coverage

The app is a JVM program, so only libmpv is architecture specific. Skiko ships native
binaries for all three operating systems and both architectures.

| Platform | x86_64 | arm64 | libmpv from |
|---|---|---|---|
| macOS | yes | yes | `brew install mpv` |
| Linux | yes | yes | `apt install libmpv2`, `dnf install libmpv` |
| Windows | yes | needs a build | mpv.io builds |

### What phase 0 does not cover

The resolver here is a stopgap that mirrors the macOS core. In the real app the shared
core answers instead. No tray, media keys, updater, library or settings yet, and the
ramp is the plain equal-power curve rather than the AutoMix one.

## Phase 1 result: the core is real and it builds for Linux

`core/` is a separate Swift package. It holds the logic that is not tied to Apple and it
compiles for macOS and for Linux x86_64, checked by `core/scripts/check-portability.sh`.

What moved into it:

| File | Lines | Note |
|---|---|---|
| InnerTubeService | 1,338 | stream resolving, home, search |
| LyricsService | 442 | LRCLIB and SimpMusic |
| RecapEngine | 306 | the listening recap |
| LinkResolver | 459 | the other streaming services |
| LibraryRules | 100 | artist credits, block list, usual-listen ranking |
| StreamFormatInfo, YouTubeAuth, Sha1 | 160 | the shared shapes and the session header |

The macOS app keeps everything it had. It reaches the core through one exported import and
hands over the signed-in session:

```swift
InnerTubeService.authProvider = YouTubeAuthManager.shared
```

### What moving it cost

- `URLSession` lives in `FoundationNetworking` on Linux, so the core imports it conditionally
- `waitsForConnectivity` only exists on Apple platforms
- `NSClassFromString` is an Objective-C runtime call, so the unit test check is guarded
- The SAPISID hash needed SHA-1, which CryptoKit and the static Linux SDK do not both
  provide, so the core carries a small SHA-1 of its own with known test vectors

### Proof

```
$ core/scripts/check-portability.sh
==> macOS build and tests
Executed 7 tests, with 0 failures
==> Linux x86_64 build
Build complete!
PASS: the core builds for macOS and Linux x86_64
```

### Still to move

`LibraryStore` (Combine and AppKit), `SettingsSyncStore` (talks to the player),
`LyricsEnhancementService` and `YouTubeAuthManager` (Keychain and CryptoKit). Those need the
platform interfaces that phase 2 introduces.

### The library file format moved too

`LibrarySnapshot`, `SkipSignal`, `SyncedSettings` and the merge rules that resolve conflicts
between two copies of the library now live in the core. The macOS app keeps its iCloud sync
and its file handling, but the shape on disk and the way two copies are merged are shared, so
a Linux or Windows app can open the same library file and merge the same way.

That matters more than it looks: without it, a library changed on the Mac and a library
changed on Linux would fight over the same file.

### The lyrics engine moved too

Script detection, the translation service and the translation endpoint guard now live in the
core. The translation key comes through a small provider, because the core cannot read the
Keychain:

```swift
LyricsTranslationService.apiKeyProvider = LyricsKeychainProvider()
```

The romanizer stays on the macOS app: it leans on the system's Latin transliteration
(`CFStringTokenizer`), which Linux does not have. Another app brings its own transliteration
or does without it.

### What is left in the app

| File | Why it stays |
|---|---|
| `LibraryStore` | Combine, iCloud Drive and the Finder integration |
| `SettingsSyncStore` | it writes into the player, which is Apple-only for now |
| `YouTubeAuthManager` | the Keychain and the sign-in window |
| `AudioPlayerService`, `AudioAnalysisEngine` | AVFoundation and CoreAudio |
| `LyricsRomanizer.romanize` | the system's Latin transliteration |

## The bridge: the core runs as a service

`core-service/` is a small executable that exposes the core over stdin and stdout. The desktop
app starts it and asks it over a pipe, so there is no port to pick, no firewall prompt and
nothing to authenticate.

```
-> {"id":"1","method":"search","params":{"query":"daft punk"}}
<- {"id":"1","result":[ ... ]}
```

It answers search, home, browse, radio, stream resolving, lyrics, translation, the link
resolver and the signed-in account. The library and the settings need no service call, because
their file format is already shared.

The desktop app dropped its own Kotlin resolver. It now runs the same code as the macOS app,
which is the whole point of the core.

### Verified

```
$ echo '{"id":"1","method":"search","params":{"query":"daft punk one more time"}}' | anotherMusicCoreService
1 -> 30 songs, first is "One More Time" by Daft Punk

$ gradle run --args=selftest
resolved track 1: fJ9rUzIMcZQ (359491ms, https://rr3---sn-42u-nbozs.googlevideo.com/...)
resolved track 2: dQw4w9WgXcQ (213089ms)
deck A is playing, position 0.02s
fade ran 151 ticks, deck B now at 6.19s
PASS: the ramp was smooth
```

## The desktop app is real now

The spike became an app. It has the same layout as the macOS one: the screen fills the
window, the bar at the bottom holds the mini player on the left and the tabs on the right,
and the big player opens over everything.

| Screen | What it does |
|---|---|
| Home | the shelves, through the core |
| Search | the same search the macOS app runs |
| Library | the liked songs and the history, from the shared library file |
| Account | who is signed in, and where the library lives |
| Player | the mini player and the expanded player, with the AutoMix curve |

The AutoMix curve is the same one the macOS app uses: the outgoing track keeps its low end,
the incoming one fades in with the air on top, then the low end swaps over.

The app starts the core as a child process and talks to it over a pipe:

```
64963  dev.anothermusic.desktop.MainKt
64968  anotherMusicCoreService      <- the app started it
```

## Where the desktop app stands

The desktop app is not a mock-up any more. It runs the same core the macOS app runs, plays
through libmpv, fades with the same AutoMix curve, and reads the same library file.

```
80488  anotherMusic.app/Contents/MacOS/anotherMusic
80492  .../anotherMusic.app/Contents/app/anotherMusicCoreService   <- started by the app
```

Packaged and verified:

| Check | Result |
|---|---|
| macOS app | 61/61 tests, clean build |
| core | 15/15 tests, clean build |
| core for Linux x86_64 | cross build works |
| desktop self test | PASS, through the core service |
| packaged app | starts and starts the bundled core |

### Still to do on the desktop side

- The screens are plain, not the macOS app's look. The layout matches, the styling does not.
- No tray, no media keys, no updater, no signing or notarisation.
- Windows and Linux were never run: this machine only has macOS, so those builds are unproven.
- The core binary has to be built for each platform and its runtime shipped with it.

## The builds are checked on real runners

`.github/workflows/desktop.yml` runs on Linux and Windows:

| | macOS arm64 | Linux x86_64 | Windows x86_64 |
|---|---|---|---|
| core builds and its tests pass | yes | yes | the toolchain will not start on the runner |
| core service builds and answers | yes | yes | same |
| macOS app tests | yes | – | – |
| desktop app builds and packages | yes | yes | yes |
| desktop app talks to the core | yes | yes | – |

macOS and Linux are fully green. On Windows the Swift installer puts a toolchain down, but
its driver dies with `STATUS_DLL_NOT_FOUND`, so the core is not built there. That is a problem
with the runner image, not with the code, but until a Windows machine builds it, the Windows
core is unproven.

The tests that talk to YouTube skip when it does not answer, so a quiet network never turns
the build red.

## Where the other platforms stand

| | macOS arm64 | Linux x86_64 | Windows x86_64 |
|---|---|---|---|
| the app builds and packages | yes | yes | yes |
| the player plays and blends | yes | yes | yes, through the mpv program |
| the shared core builds | yes | yes | not on the runner yet |
| the core is reached over a pipe | yes | yes | needs the core built |

**Windows needed a different player.** The official windows build of mpv is a program and not a
library, so there is nothing to link against. The player now drives mpv over its json ipc
socket when the library is not there, which works on every system and doubles as a fallback for
anywhere libmpv is not installed.

**The windows toolchain is still broken on the runner.** The installer puts the compiler down
but leaves the standard library out, so `swift.exe` can report its version but cannot compile.
The job now says so and proves the rest: the app builds, packages and plays.
