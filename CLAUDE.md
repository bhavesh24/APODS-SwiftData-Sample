# CLAUDE.md

## Overview
iOS 17+ SwiftUI sample app. It fetches 100 random NASA APODs (Astronomy Picture of the Day) from `https://api.nasa.gov/planetary/apod` and stores them with SwiftData. On launch it fetches only if the store is empty; after that the list comes from the local store.

## Build
```sh
xcodebuild -project SwiftData-Sample/SwiftData-Sample.xcodeproj \
  -scheme SwiftData-Sample \
  -destination 'generic/platform=iOS Simulator' build
```
There is no test target, so the build is the only automated check.

## Architecture
All paths are under `SwiftData-Sample/SwiftData-Sample/`.

- `SwiftData_SampleApp.swift`: app entry point; sets up `.modelContainer(for: APOD.self)`.
- `APOD/View/APODView.swift`: `@Query` list of APODs. It calls `APODViewModel.getAPODS(context:)` when the store is empty.
- `APOD/ViewModel/APODViewModel.swift`: `@MainActor` `ObservableObject`. It fetches through `NetworkManager`, decodes `[APOD]` and hands the result to `BackgroundImporter`. It also owns the thumbnail `NSCache`.
- `APOD/Model/Data Importers/BackgroundImporter.swift`: an `actor` that inserts the decoded models into its own `ModelContext` and saves.
- `APOD/Model/APOD.swift`: the `@Model` class, which is also `Decodable` (`CodingKeys` map the API's snake_case fields). `imageURL` returns `url` for images and `thumbnail` for videos.
- `Network/NetworkManager.swift`: builds URLs (`NetworkConstants`, `QueryParams`), runs async `getData`, and has a file cache for images in the temp directory.
- `APOD/View/APODRow.swift`: row with an `AsyncImage` thumbnail, cached in the view model's `NSCache` through `View.snapshot()`.

## Gotchas
- **Files must be registered in `project.pbxproj`.** The project uses classic group references (objectVersion 56), not synchronized folders. Adding, moving or deleting a Swift file on disk alone breaks the build or leaves a dangling reference; that is how a reference to the deleted `Image+Data.swift` was left behind.
- **Swift 6 language mode** (complete strict concurrency) is on at both the project and target level. `SWIFT_VERSION` is set in both places, and the target's value wins, so keep the two in step. Treat new concurrency warnings as bugs: closures that cross threads, such as `URLSession` completion handlers, must be `@Sendable`.
- **The NASA API key is hard-coded** in `NetworkConstants`. Don't copy it into other files, logs or docs.
- `xcuserdata/` is in `.gitignore`; never commit per-user Xcode state.

## Conventions
- MVVM, with the feature folder split into `Model/`, `View/` and `ViewModel/` under `APOD/`.
- async/await for networking and data import; SwiftData writes happen off the main actor through `BackgroundImporter`.
- `develop` is the main branch; open PRs against it.
