# APODS-SwiftData-Sample

[![CI](https://github.com/bhavesh24/APODS-SwiftData-Sample/actions/workflows/ci.yml/badge.svg?branch=develop)](https://github.com/bhavesh24/APODS-SwiftData-Sample/actions/workflows/ci.yml?query=branch%3Adevelop)

A SwiftUI sample app that fetches NASA's latest 100 APODs (Astronomy Picture of the Day) and stores them on the device with **SwiftData**.

The first launch downloads the list; later launches read it from the local store, so the titles still show when you're offline. Thumbnails are loaded from the network and cached only in memory.

## Features
- Latest 100 APODs, newest first, in a grid with a thumbnail, title and image credit for each
- A detail screen for each APOD: the full-size image, date, credit, explanation and a link to NASA's page
- Video APODs play in the app (NASA's video files) or open in YouTube
- Saved locally with SwiftData; writes happen off the main thread through a background `actor`
- An error message with a **Retry** button if loading fails
- Swift 6 language mode (strict concurrency checking)

## Requirements
- iOS 17 or later
- Xcode 16 or later (Swift 6); built and tested with Xcode 27.3
- No API key needed

## Getting started
1. Clone the repo and open `SwiftData-Sample/SwiftData-Sample.xcodeproj`.
2. Choose the **SwiftData-Sample** scheme and an iPhone simulator.
3. Run (⌘R).

Or build from the command line:
```sh
xcodebuild -project SwiftData-Sample/SwiftData-Sample.xcodeproj \
  -scheme SwiftData-Sample \
  -destination 'generic/platform=iOS Simulator' build
```

## Tests
- **Unit tests** (Swift Testing): the model and its HTML parsing, networking, the view model, and every screen state.
- **UI tests** (XCTest): the grid, the detail screen, video playback, YouTube links, and the error screen with Retry.

Both run on a canned feed, so they need no network, and each must cover at least 80% of the app's code. Run them in Xcode with ⌘U, or:
```sh
xcodebuild test -project SwiftData-Sample/SwiftData-Sample.xcodeproj -scheme SwiftData-Sample \
  -destination "id=$(scripts/pick-simulator.sh)" -resultBundlePath build/Tests.xcresult
scripts/check-coverage.sh build/Tests.xcresult
```
CI runs the two suites as separate checks on every pull request.

## How it works
```
APODView ──.task──▶ APODViewModel.loadIfNeeded
                       │  store empty?
                       ▼
                    NetworkManager ──▶ apod-basic feed (4 pages × 25, in parallel)
                       │  decode [APOD], drop duplicate dates
                       ▼
                    BackgroundImporter (actor) ──▶ SwiftData store
                                                       │
APODView ◀──────────── @Query (newest first) ──────────┘
```

| Layer | File |
|---|---|
| App entry, model container | `SwiftData_SampleApp.swift` |
| Model (`@Model`, `Decodable`) | `APOD/Model/APOD.swift` |
| Background import | `APOD/Model/Data Importers/BackgroundImporter.swift` |
| View model | `APOD/ViewModel/APODViewModel.swift` |
| Views | `APOD/View/APODView.swift`, `APOD/View/APODCard.swift`, `APOD/View/APODDetailView.swift` |
| Networking | `Network/NetworkManager.swift`, `Network/UITestStubURLProtocol.swift` (canned feed for tests) |

## Data source
The app uses NASA's APOD feed at `https://science.nasa.gov/wp-json/wp/v2/apod-basic`.

NASA replaced the old `api.nasa.gov/planetary/apod` API with this feed in late 2026 (see the [nasa/apod-api README](https://github.com/nasa/apod-api)). The old API no longer responds, so the app moved over. The new feed has no "random" option, so the app now shows the **latest** 100 instead of 100 random ones.

On first launch after updating, entries saved from the old API are replaced with a fresh set, because their image links no longer load.

Many APOD images belong to their photographers rather than NASA, so the app shows each image's credit under its title. Check the credit on [science.nasa.gov/apod](https://science.nasa.gov/apod/) before reusing an image.
