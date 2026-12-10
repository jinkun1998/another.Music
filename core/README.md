# anotherMusicCore

The part of another.Music that is not tied to Apple. It builds on macOS, Linux and Windows and
holds the logic the desktop apps and the macOS app share:

| File | What it does |
|---|---|
| `InnerTubeService.swift` | Resolves YouTube Music streams, home shelves and search. |
| `LyricsService.swift` | Fetches lyrics from LRCLIB and SimpMusic. |
| `RecapEngine.swift` | Builds the listening recap. |
| `LinkResolver.swift` | Finds the same song on other streaming services. |
| `LibraryRules.swift` | Artist credits, the block list and the usual-listen ranking. |
| `YouTubeAuth.swift` | The signed-in session shape and the request header YouTube expects. |
| `Sha1.swift` | SHA-1, so the core needs no crypto library. |
| `StreamFormatInfo.swift` | What the resolver found out about a stream. |

## What the platform has to hand over

The core cannot reach the Keychain, the network stack of the system or the file system, so the
platform app gives it what it needs:

```swift
// The signed-in YouTube Music session, if there is one.
InnerTubeService.authProvider = YouTubeAuthManager.shared
```

Everything else is pure logic.

## Check it still builds for Linux

```bash
scripts/check-portability.sh
```

The Linux check needs the [static Linux SDK](https://www.swift.org/download/) and the matching
Swift toolchain. The SDK is installed with `swift sdk install <bundle>`; the toolchain has to be
the same version as the SDK. Point the script at it with `SWIFT_6_2_TOOLCHAIN=/path/to/swift`.
