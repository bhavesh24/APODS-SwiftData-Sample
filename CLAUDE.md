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

## Git and pull requests
- Branch from `develop` as `feature/<name>` or `fix/<name>`, and open PRs against `develop`. `main` takes changes from `develop` by PR.
- A PreToolUse hook (`.claude/hooks/block-protected-branch.sh`, wired up in `.claude/settings.json`) blocks `git commit` and `git push` on `develop`/`main`.
- On GitHub, the rulesets "Protect develop" and "Protect main" require a PR with a passing `Build` check, resolved review threads, and no force pushes or deletion. `develop` takes squash or rebase merges (linear history); `main` takes merge commits only, so `develop` → `main` PRs keep both branches' history joined.
- CI (`.github/workflows/ci.yml`, GitHub Actions on `macos-26` with the latest stable Xcode) runs the `Build` job on PRs and on pushes to `develop`/`main`. It builds for the iOS Simulator with `SWIFT_TREAT_WARNINGS_AS_ERRORS=YES`, so any Swift warning fails the check.
- Commit subjects: imperative, sentence case, no trailing period, ≤72 chars.
- Before opening a PR, build locally with no Swift warnings. One logical change per PR.
