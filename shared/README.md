# The shared feature spec

`feature-spec.json` holds the numbers every app has to agree on: the transition modes, the
blend curves, the blend durations, the link resolver endpoint and the platforms it knows, and
the user agent the streams are fetched with.

It exists because the same behaviour lives in three places: the macOS app in Swift, the
desktop app in Kotlin and the Android app in Kotlin. AutoMix, the link resolver and the
offline artwork all had to be ported by hand, and nothing stopped the two copies from
drifting apart.

## How it is used

The file is a contract, not a runtime dependency. Each app keeps its own implementation and
has a test that checks it against this file:

| App | Test |
|---|---|
| macOS | `macos/Tests/anotherMusicTests/FeatureSpecTests.swift` |
| desktop | `desktop/src/test/kotlin/dev/anothermusic/desktop/FeatureSpecTest.kt` |
| Android | `app/src/test/kotlin/com/mochyy/mochymusic/linkresolver/FeatureSpecTest.kt` |

So when a curve changes in one app, the other apps' tests fail until they catch up.

## Changing something

1. Change the implementation in the app you are working on.
2. Change the numbers in `feature-spec.json`.
3. Run the tests of every app. If one fails, that app still has the old behaviour.

The tests find the file by walking up from their own source file, so the path does not have to
be configured anywhere.

## What is in it

- `transitions.modes` — the names the shared settings file uses
- `transitions.automix` and `transitions.crossfade` — the durations and the gain curve, sampled
  at 21 points, plus the rule for the headroom
- `transitions.pause` — the pause fade
- `linkResolver` — the Kurl endpoint, the path and the platform ids
- `stream` — the user agent and the visitor id url the streams are fetched with
