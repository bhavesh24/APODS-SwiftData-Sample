# CLAUDE.md

## Overview
iOS 17+ SwiftUI sample app. It fetches the latest 100 NASA APODs (Astronomy Picture of the Day) from NASA's feed at `https://science.nasa.gov/wp-json/wp/v2/apod-basic` and stores them with SwiftData. On launch it fetches only if the store is empty; after that the list comes from the local store.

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
- `APOD/View/APODView.swift`: `@Query` APODs, newest first, in a `LazyVGrid` of adaptive columns (min 160 pt: 2 on iPhone portrait, more on wider screens; cells top-aligned). Its `.task` calls `APODViewModel.loadIfNeeded(context:)`.
- `APOD/ViewModel/APODViewModel.swift`: `@MainActor` `ObservableObject`. `loadIfNeeded` deletes entries saved from the old API (any `url` not on `science.nasa.gov`), then calls `getAPODS` if the store is empty. `getAPODS` fetches pages 1–4 (`per_page=25`) in parallel through `NetworkManager`, removes duplicate dates and hands the result to `BackgroundImporter`. The view model also owns the thumbnail `NSCache`.
- `APOD/Model/Data Importers/BackgroundImporter.swift`: an `actor` that inserts the decoded models into its own `ModelContext` and saves.
- `APOD/Model/APOD.swift`: the `@Model` class, which is also `Decodable` (`CodingKeys` map the API's snake_case fields). `imageURL` returns `hdUrl` for images and videos. `thumbnail` is left over from the old API and is always `nil` now. `credit` is a plain-text line built at decode time by `APOD.creditLine(fromHTML:)` from the feed's `copyright` (or `credit`) HTML; it adds "Credit: " unless the text already has its own label (old entries say e.g. "Illustration Credit & Copyright:"). `APOD.plainText(fromHTML:)` is the shared HTML-to-text helper: line-breaking tags become spaces, inline tags (links, bold) are removed without one, so `<a>ESA</a>’s` stays "ESA’s". `alt` holds the feed's image description. `videoURL` (videos only) comes from `APOD.videoURL(fromHTML:)` on the feed's `basic_html`: only `src` attributes count, a video file (.mp4/.mov/.m4v/.m3u8) wins, else a YouTube embed becomes a watch URL.
- `Network/NetworkManager.swift`: builds URLs (`NetworkConstants`, `QueryParams`), runs async `getData`, and has a file cache for images in the temp directory.
- `APOD/View/APODDetailView.swift`: opened from a row via `.navigationDestination(for: APOD.self)` in `APODView`. Shows the full-size `hdurl` image, title, `displayDate`, credit, `explanationText`, and a "View on NASA" link to `url`. For videos, a ▶︎ over the still frame plays a video file in place with AVKit's `VideoPlayer` (the `AVPlayer` is only created on tap, so nothing downloads before) or opens a YouTube link outside the app; there's no ▶︎ when no playable source was found. VoiceOver reads the image's `alt` text (falls back to the title).
- `APOD/View/APODCard.swift`: one grid cell: a square, cropped thumbnail (▶︎ badge for videos), the title (2 lines) and the credit (1 line). `APODThumbnail` loads the image with `NetworkManager.loadImageData` (file cache in the temp directory), shrinks it to 600 px with ImageIO off the main actor, and keeps the result in the view model's `NSCache`. Don't show full-size `hdurl` images in the grid: they're several MB each.

## Gotchas
- **Files must be registered in `project.pbxproj`.** The project uses classic group references (objectVersion 56), not synchronized folders. Adding, moving or deleting a Swift file on disk alone breaks the build or leaves a dangling reference; that is how a reference to the deleted `Image+Data.swift` was left behind.
- **Swift 6 language mode** (complete strict concurrency) is on at both the project and target level. `SWIFT_VERSION` is set in both places, and the target's value wins, so keep the two in step. Treat new concurrency warnings as bugs: closures that cross threads, such as `URLSession` completion handlers, must be `@Sendable`.
- **The APOD feed (`apod-basic`) is not the old API.** It needs no key and returns at most 25 entries per page, newest first; `count`, random ordering and `?date=` are silently ignored (use `/YYMMDD` for one date). `url` is the APOD **web page**; `hdurl` is the **image** (a still frame for videos) and is full size, a few MB. `explanation`, `credit` and `copyright` contain HTML. `credit` and `copyright` hold identical text, and neither says whether an image is copyrighted, so don't show a © sign. The old `api.nasa.gov/planetary/apod` returns 503.
- **Adding a stored field that existing rows need:** bump `APODViewModel.currentDataVersion`. On launch, a store saved under an older version (UserDefaults `apodDataVersion`) is emptied once and refilled. Don't detect missing fields from the data itself (e.g. "video without `videoURL`"): some entries legitimately lack them, which would refetch on every launch.
- **Values sent to `BackgroundImporter` must stay in a disconnected region.** Building the `[APOD]` array through a closure that captures local state (e.g. `filter` with a captured `Set`) fails the Swift 6 `sending` check; use a plain loop.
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
