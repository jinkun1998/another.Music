# another.Music

Modern music player for macOS, Windows, Linux, and Android with intelligent AutoMix, turntable vinyl UI, and synced lyrics.

[![Website](https://img.shields.io/badge/Website-another.Music-fa2d48?style=flat&logo=googlechrome&logoColor=white)](https://jinkun1998.github.io/another.Music/)
[![Latest Release](https://img.shields.io/github/v/release/jinkun1998/another.Music?color=2997ff)](https://github.com/jinkun1998/another.Music/releases/latest)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](https://www.gnu.org/licenses/gpl-3.0)
[![Platform](https://img.shields.io/badge/Platform-macOS%20%7C%20Windows%20%7C%20Linux%20%7C%20Android-green.svg)](#features)

Website: **[https://jinkun1998.github.io/another.Music/](https://jinkun1998.github.io/another.Music/)**

---

## Highlights

- **Multi-Platform Native Architecture**: Swift / SwiftUI / AVFoundation on macOS, Kotlin / Jetpack Compose / mpv on Windows and Linux, and Kotlin / Jetpack Compose / Media3 on Android. No heavy web runtimes.
- **Intelligent AutoMix**: Beat-aligned transitions and 3-band EQ bass swaps between tracks, plus standard crossfade and gapless playback.
- **Interactive Turntable Vinyl**: Realistic spinning record with direct tonearm needle scrubbing and haptic feedback.
- **Foldable & Tablet Optimized**: Responsive dual-pane layouts tailored for inner/outer foldable displays and tablets.
- **Synced Lyrics**: Real-time line-by-line synchronized LRC lyrics powered by LRCLIB and SimpMusic.
- **macOS System Integration**: Menu bar mini controller, MediaRemote Now Playing info, and companion cover art export for [anotherNotch](https://jinkun1998.github.io/another.notch/).
- **iCloud Sync**: Seamless library, favorites, and playlist synchronization across Apple devices.

---

## Download & Installation

Visit the [Website](https://jinkun1998.github.io/another.Music/) or download from [Releases](https://github.com/jinkun1998/another.Music/releases/latest):

- **macOS**: `anotherMusic-macOS.dmg` or portable `.app` (macOS 14 Sonoma or later)
  *(If Gatekeeper blocks first launch: `xattr -cr /Applications/anotherMusic.app`)*
- **Android**: `anotherMusic-android.apk` (Android 8.0 Oreo or later, optimized for foldables)
- **Windows**: ARM64 and x86_64 MSI installers built from the shared desktop core
- **Linux**: ARM64 and x86_64 packages built from the same shared desktop core

---

## Building from Source

### macOS (Swift 6 / macOS 14+)

```bash
# Build standalone bundle and test
./macos/bundle.sh run

# Generate DMG installer
./macos/bundle.sh dmg
```

### Android (JDK 17 / Android SDK 35)

```bash
# Assemble debug APK
./gradlew assembleDebug

# Assemble release APK
./gradlew assembleRelease
```

### Windows and Linux (JDK 17+)

```bash
swift build -c release --package-path core-service
cd desktop
gradle packageDistributionForCurrentOS
```

---

## Attribution & Thanks

another.Music is based on and forked from [Mochy-Music](https://github.com/realidkroo/Mochy-Music) by [realidkroo](https://github.com/realidkroo). Sincere thanks to realidkroo and upstream contributors for the original Android design and InnerTube architecture.

Upstream dependencies and inspirations:
- [ViviMusic](https://github.com/vivizzz007/vivi-music) & [Metrolist](https://github.com/mostafaalagamy/Metrolist)
- [RiMusic / InnerTube](https://github.com/fast4x/RiMusic)
- [LRCLIB](https://lrclib.net/) & [SimpMusic](https://github.com/maxrave-dev/SimpMusic)

---

## Contributing

Want to send a fix? Read [CONTRIBUTING](.github/CONTRIBUTING.md) first. The short version:

1. Fork, make a short branch, keep one fix or feature per pull request.
2. Match the code around you, and guard newer Android APIs with `SDK_INT` (Mochy supports Android 8+).
3. Don't trade a feature or animation for speed. Show before/after screenshots for UI changes.
4. Test it on a device, then open the pull request.

> [!NOTE]
> AI written code is fine, blind AI slop is not. Read it, run it and understand it before you send it.

Found a bug? Report it on [issues](https://github.com/realidkroo/mochy-music/issues) with your Mochy version, Android version, device, and what happened. Logs (`adb logcat`) and a screenshot help a lot.

---

## Disclaimer

Mochy is an independent, unofficial project made for personal and educational use. It is provided as is, without warranty of any kind.

- Mochy is a fully open source project that is created purely for educational and personal use. That's why we don't sell this software or monetize it. We do not have any intent to add commercial values in the future. Thanks!
- We deeply respect the hard work of artists, musicians and content creators. Without them there is also no Mochy: I strongly suggest that you, as a user, subscribe to Apple Music or YouTube Premium, to support the creators you listen to. I do not intend to hurt creators with this app.
- It is **not affiliated with, endorsed by, or sponsored by** YouTube, YouTube Music, Google, Spotify, Apple, Last.fm, Shazam, Discord or any other service it can connect to. All names, logos and brands belong to their respective owners.
- Mochy does not host, store or distribute any music. Everything is fetched from third-party services when you ask for it, and those services can change or stop working at any time.
- You are responsible for how you use the app, including the terms of service of the accounts and services you connect and the copyright laws where you live.
- Importing from other services (Spotify, etc.) uses your own account. Don't share your login data or tokens with anyone.
- Importing music MAY need your own account with its password. WE'RE NEVER see your password.

---

<!-- mochy-credit:start · f208ad37 -->
## Forking Mochy

Forks are welcome, that's what open source is for! Just two asks:

- **Keep the credit.** If you rename it, please keep credits of this app, the other project that helped mochy possible.
- **Keep it free.** Mochy is not monetized and never will be. Please don't put features behind a paywall. A donation page is fine.

<!-- mochy-credit:end -->

---

## These incredible project helped mochy a lot! check them out too :3

- **ViviMusic** by [vivizzz007Z](https://github.com/vivizzz007Z) )[Their repo](https://github.com/vivizzz007/vivi-music)) -- For the base app. This app is a fork from this project.
- **Metrolist** by [Mostafa Alagamy](https://github.com/mostafaalagamy) ([Repository](https://github.com/mostafaalagamy/Metrolist)) -- For the base framework.
- **SimpMusic** by [maxrave-dev](https://github.com/maxrave-dev) ([Repository](https://github.com/maxrave-dev/SimpMusic)) -- For the lyrics API provider.
- **Archivetune** by [Rukamori](https://github.com/rukamori) ([Repository](https://github.com/rukamori/ArchiveTune)) -- For design and architectural inspiration.
- **RiMusic / InnerTube** by [fast4x](https://github.com/fast4x) ([Repository](https://github.com/fast4x/RiMusic)) -- For YouTube Music InnerTube API service wrapper.
- **LRCLib** by [tranxuanthang](https://github.com/tranxuanthang) ([Repository](https://github.com/tranxuanthang/lrclib) / [Website](https://lrclib.net/)) -- For synchronized LRC lyrics provider integration.
- **Monochrome Music** by [monochrome-music](https://github.com/monochrome-music) ([Repository](https://github.com/monochrome-music/monochrome) / ([Website](https://monochrome.st)) -- Flac streams, visit their web, very cool one.
- **Auto Eq** ([Web](https://autoeq.app)) -- The equalizer database
- **lrc.red** ([Web](https://lrc.red)) -- Word-timed lyrics for millions of songs, free for everyone
- **InnertubeX** by [nyxiereal](https://github.com/nyxiereal) [Their repo](https://github.com/metrolistGroup/innertubex) For The Youtube stream extration lib
- **Kurl** by [John Shields](https://github.com/johnshields) [Their repo](https://github.com/johnshields/kurl) The default music link resolver for "Share to streaming apps", and it can be self-hosted (see [docs/notes/link-resolvers.md](docs/notes/link-resolvers.md))
- **Redomi** by [acszo](https://github.com/acszo) [Their repo](https://github.com/acszo/Redomi) Inspiration for finding a song across streaming services

---

## Open source APIs mochy talks to!!

These are the open source apis and server we get gets its lyrics, streams and data from. They r free for everyone because of these good people, so go give them a star!

- **LyricsPlus** by [Ibra Al Tabian](https://github.com/ibratabian17) ([repos](https://github.com/ibratabian17/LyricsPlus)) s
- **Better Lyrics API** by [Boidushya](https://github.com/boidushya) ([repos](https://github.com/better-lyrics/api)) 
- **LRCLIB** by [tranxuanthang](https://github.com/tranxuanthang) ([repos](https://github.com/tranxuanthang/lrclib) / [Website](https://lrclib.net/)) 
- **SimpMusic Lyrics** by [maxrave-dev](https://github.com/maxrave-dev) ([repos](https://github.com/maxrave-dev/SimpMusic))
- **Unison Lyrics** ([repos](https://github.com/better-lyrics/unison))

---
## Star History

<a href="https://www.star-history.com/?repos=realidkroo%2Fmochy-music&type=date&legend=top-left">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/chart?repos=realidkroo/mochy-music&type=date&theme=dark&legend=top-left" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/chart?repos=realidkroo/mochy-music&type=date&legend=top-left" />
   <img alt="Star History Chart" src="https://api.star-history.com/chart?repos=realidkroo/mochy-music&type=date&legend=top-left" />
 </picture>
</a>

<div align="center">
  <sub>star the repo plssss apreciate it!!!!!</sub>
</div>

---

## License

Licensed under the [GNU General Public License v3.0](https://www.gnu.org/licenses/gpl-3.0.html). Original copyright and GPL-3.0 notices are retained.
