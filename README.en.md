# SwiftInsApp

A pure Swift iOS app skeleton: programmatic UIKit UI, MVVM + Repository layering, Combine bindings, SPM-managed dependencies, and a working real photo feed.

[中文文档](README.md)

## Features

- **Gallery**: fetches the public [picsum.photos](https://picsum.photos) API through Moya and renders a two-column grid; supports pull-to-refresh, pagination (20 items per page), and Kingfisher image loading/caching; long-press a photo to favorite it, add it to a collection, save it to the photo library, share the original, or copy its source link, or select every loaded photo by the same author and jump straight into selection mode; the top-right Select button enters a selection mode that can batch-save to the photo library (cancellable progress with one-tap retry for failures), batch-share, or add every selected photo to a collection at once, or combine 2–9 selected photos into a single collage (one photo fills the canvas, the rest lay out in two or three columns) with a preview before saving or sharing; the top-right menu can also narrow the grid to landscape, portrait, or square photos, keeps loading pages until the filtered grid is filled, and offers a one-tap way to clear the filter when nothing matches; the "Surprise Me" button in the top-left opens a random photo from the loaded list (or the whole catalog once it is loaded), never picking the same photo twice in a row.
- **Daily Picks**: the button in the gallery's top-left corner opens Daily Picks, which deterministically picks six photos from the day's date so the same day always shows the same batch, labels the sheet with today's date, and offers a Shuffle action that moves to a different batch without repeating the same page back to back; tap any pick to open its detail screen and favorite, save, or share it.
- **Daily Picks reminder**: once enabled in the About tab, the app schedules a local notification every day at 9:00 (the first enable asks for notification permission); tapping the notification opens Daily Picks directly. The switch is stored on the device and can be turned off at any time.
- **Grid layout**: gallery, search, author photos, favorites, history, and collection detail all support switching between two and three columns; the choice is stored locally and restored on relaunch.
- **Search**: builds the full Picsum catalog (about 1,000 photos) in the background and filters it by author name or Picsum ID. The idle state shows recent searches, which can be removed one by one with a long press or cleared entirely, plus popular authors; tapping an author opens their photo grid, and an "All Authors" entry opens a full author directory that can be browsed by photo count or searched by name. Input is debounced by 250 ms, and results reuse the gallery grid with a filter for landscape, portrait, or square photos plus sorting by author, size, or photo ID; the filter bar collapses in the idle state, and matching authors are listed above the results (most photos first) so one tap opens that author's grid. Favorite a photo directly, or long-press it to add it to a collection, save it to the photo library, or share the original; the top-right Select button also batch-saves the filtered results (cancellable progress with retry for failures), batch-shares them, or adds them to a collection. Author grids offer the same layout and shortcuts, plus a selection mode that batch-saves their photos to the photo library (cancellable progress with retry for failures), batch-shares them, or adds them to a collection at once.
- **Follow authors**: follow or unfollow an author from the button in the top-right corner of their photo grid, with a confirmation toast. The "Following" entry in the author directory's top-right corner lists every followed author (most recent first, with photo count and cover), opens their photo grid on tap, unfollows with a swipe or a long press, and offers a way back to the directory when the list is empty. The list is stored locally and survives relaunches.
- **Favorites**: save or remove photos from the grid card and the detail screen, browse them in a dedicated tab where the heart button or a long press removes a photo, with undo from the toast, and a long press can also select every favorite in the current list by the same author. The tab supports searching by author or Picsum ID, switching between "recently added" and "author name" sorting, grouping the grid by author (each section header shows the author and how many photos it holds, and grouping stacks with search, sorting, and collection filtering), and filtering by collection so you only see the favorites inside one collection (each entry shows its count, the active filter is noted under the title, and an empty result offers a one-tap way back to all favorites), and a selection mode that can batch-delete, batch-save to the photo library with a live progress banner you can cancel at any time and a one-tap retry for the photos that failed, add every selected photo to a collection at once, or batch-share them through a single share sheet; batch deletions can be undone from the toast. Entries persist as a local JSON file across launches, with no account or backend required.
- **Collections**: create collections from the favorites tab and long-press a photo to add it, long-press a photo in the gallery, search, or author grid for the same shortcut, or use the folder button on the photo detail screen to add the photo or create a collection on the spot. A picker inside the collection lets you multi-select favorites that are not yet in it and add them in one step. Inside a collection you can rename or delete it, remove photos (with undo), long-press the collection in the list to merge it into another collection (photos are deduplicated into the target and the source is removed, with undo from the toast) or pick one of its photos as the cover (automatic first photo by default, and the cover falls back to the first photo if it is removed), search by author or Picsum ID, switch between "recently added" and "author name" sorting, group the grid by author (each section header shows the author and how many photos it holds, and grouping turns off reordering), or enter selection mode to save the batch to the photo library (cancellable progress with one-tap retry for failures), share them together, remove them all at once, or move them to another collection (both removals and moves can be undone); with "recently added" sorting you can also pick "Reorder Photos" and drag photos into your preferred order, which is stored locally, and a collection swiped away in the list can be restored from the toast, and the collections list itself can be filtered by name and sorted by creation time, name, or photo count (the choice is remembered across launches). Data persists locally, and deleting a collection does not unfavorite its photos.
- **Browsing history**: photos you open are recorded locally, newest first, and grouped by calendar day (Today / Yesterday / date). The History tab lets you reopen a photo, search by author or Picsum ID, narrow the list to today, the last 7 days, or the last 30 days (an empty range offers a one-tap jump back to all history), switch on Favorites Only to keep just the favorites you browsed (with a one-tap jump back to all history when nothing matches), group the records by author (each section header shows the author and how many photos it holds), remove a single entry (with undo), batch-save (cancellable progress with one-tap retry for failures), batch-share, or batch-delete a multi-selection, or clear everything; batch deletes and clearing can both be undone from the toast, and the list survives relaunches.
- **Photo detail**: large preview, author, original size, Picsum ID, and up to three dominant colors extracted from the loaded photo (tap a swatch to copy its hex value); an option to open the original image in Safari, one tap to copy the source link or to copy the author, size, Picsum ID, and link as one block, a shortcut to add the photo to a collection, and a long press on the author name for quick actions that copy the author, follow or unfollow them, or open all of their works. Swipe left or right on the detail screen to move through photos from the same list; tap the preview for a full-screen viewer that also pages between them (with a page indicator and a bottom thumbnail strip that jumps to any photo and keeps the current one centered), rotates to landscape for edge-to-edge viewing (and returns to portrait on dismissal), plays an automatic slideshow (3, 5, or 10 seconds per photo, remembered across sessions, and stopped by manual paging, pause, dismissal, or backgrounding), supports pinch / double-tap zoom, and dismisses with a downward swipe. Tap the photo to hide or restore the controls; the bottom bar favorites, saves, or shares the current photo, a long press on the photo favorites or unfavorites it in place with haptic and on-screen feedback, and the top-right button adds it to a collection without leaving the viewer; the detail screen scrolls, and its bottom section lists more photos by the same author so you can jump straight to one; below that, Similar Photos picks photos from the catalog that share its ratio, size, or author and switches to one on tap.
- **Export**: save the original to the system photo library from the detail screen or the full-screen viewer (the first save asks for add-only photo access and links to Settings if denied), or share it through the system share sheet. The save flow shows progress and a result confirmation.
- **Set as wallpaper**: the detail screen opens a wallpaper studio that center-crops the original to a screen, square, classic (4:3), or original ratio without stretching (longest side capped at 2,400 px), shows a live preview, and saves or shares the result in one tap.
- **State handling**: loading, empty, and failure states with retry; empty states also suggest the next step (jump to the gallery from an empty favorites or history tab, jump to favorites from an empty collections list, or reload an empty gallery in place).
- **Accessibility**: key text scales with Dynamic Type through `UIFontMetrics` and is capped to keep compact layouts intact; the full-screen page indicator also exposes a VoiceOver-friendly value; the UI tests include a core-flow smoke test at an accessibility text size.
- **Offline browsing**: the About tab can cache the thumbnails and previews of every favorite on the device with live progress and a cancel option, and "Auto-Cache New Favorites" caches each photo as soon as you favorite it (the choice survives relaunches, and turning it off stops any automatic cache in flight). Once cached, the favorites grid, detail screen, and viewer keep working without a network, and the cached data counts toward the image cache size that can be cleared at any time.
- **Connectivity**: a shared network monitor floats a "No network connection. Cached content is still available." banner above the tab bar while the device is offline, keeps it visible across tabs, and hides it as soon as the connection returns; if the gallery failed to load while offline, it reloads automatically once the network is back.
- **Backup & restore**: the About tab exports your favorites, collections, and browsing history as a single JSON file you can save to Files or send anywhere, and restores it after switching devices or reinstalling. Restoring lets you merge into the current data or replace it, then reports how many favorites, collections, and history entries were restored. The file carries a format version, and empty, damaged, or too-new files are rejected with a clear message.
- **Library stats**: the About tab opens a stats page that summarizes how many favorites, collections, and collection photos you have, how many history entries the app recorded, your top three authors, and the landscape / portrait / square split of your favorites. The numbers refresh as soon as favorites or history change, and an empty library gets a hint pointing to the gallery.
- **About**: app version, architecture notes, dependency list, image cache size and clearing, offline browsing cache, plus links to the repository and privacy policy.
- **Appearance**: follows system Dark Mode by default, and the About tab can switch between Follow System, Light, and Dark with the choice applied instantly and remembered across launches; a consistent accent color and a bundled app icon.
- **Languages**: the About tab switches the interface between Follow System, Simplified Chinese, and English. The UI rebuilds instantly on the current tab, the choice is stored on the device and survives relaunches, and Follow System picks Chinese or English from the device's preferred language, falling back to Chinese for unsupported languages.
- **Privacy Lock**: the About tab can turn on Privacy Lock, which verifies Face ID, Touch ID, or the passcode once when enabling. Afterwards the app shows a lock screen whenever you come back to it, restores the content only after a successful verification, keeps the lock screen and lets you retry on failure, and turns off immediately when disabled. The setting is stored on the device.

## Tech stack

| Item | Description |
| --- | --- |
| Language | Swift 5 |
| UI | UIKit, programmatic, no Storyboards |
| Architecture | MVVM + Repository |
| Binding | Combine |
| Concurrency | async/await + Task |
| Dependency manager | Swift Package Manager |
| Minimum OS | iOS 16.0 |

SPM dependencies:

- [Kingfisher](https://github.com/onevcat/Kingfisher) 8.17.0 — image loading and memory/disk caching
- [Moya](https://github.com/Moya/Moya) 15.0.3 — networking abstraction and plugins (including request logging)
- [SnapKit](https://github.com/SnapKit/SnapKit) 5.7.1 — programmatic Auto Layout

## Project layout

```
SwiftInsApp/
├── App/                    # AppDelegate, SceneDelegate, MainTabBarController
├── Core/
│   ├── Base/               # BaseViewController
│   ├── Networking/         # PhotoAPI, NetworkClient, MoyaNetworkClient, NetworkError, ConnectivityStore
│   ├── Storage/            # local persistence such as FavoritesStore and FollowedAuthorsStore
│   ├── Security/           # privacy lock settings and biometric / passcode wrapper
│   ├── Localization/       # in-app language preference and the localized lookup entry
│   ├── Notifications/      # daily picks local reminder, scheduling, and tap routing
│   ├── Theme/              # AppTheme, UIColor+Hex
│   └── UI/                 # CardView, StateOverlayView, PhotoGridLayout, PhotoGridDensity, OfflineBannerView
├── Features/
│   ├── Photos/
│   │   ├── Model/          # Photo, SimilarPhotoRecommender, ColorPalette (dominant colors)
│   │   ├── Service/        # PhotoService (list/detail), PhotoExportService (download + library save)
│   │   ├── ViewModel/      # PhotoListViewModel, PhotoDetailViewModel
│   │   └── View/           # list, cell, detail, full-screen viewer
│   ├── DailyPicks/         # daily picks (deterministic picks for the day, shuffle)
│   ├── Favorites/          # favorites screen (search, sorting, batch save, collections entry)
│   ├── Collections/        # collections list and detail
│   ├── Search/             # search screen (ViewModel indexes the catalog and filters it)
│   ├── Authors/            # author directory and followed authors
│   ├── History/            # browsing history screen (grouped by day, batch save / delete)
│   ├── Stats/              # library stats (favorites, collections, history, authors, ratios)
│   ├── Collage/            # collage (grid composition and preview screen)
│   ├── Lock/               # privacy lock screen
│   └── About/              # AboutViewController
└── Resources/              # Assets.xcassets, Info.plist

SwiftInsAppUITests/         # XCUITest covering the search flow end to end
```

## Requirements

- Xcode 16 or later
- iOS 16.0 or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (only when regenerating the project from `project.yml`)

## Build and run

```bash
# 1. Regenerate the project (SwiftInsApp.xcodeproj is committed, so this is optional)
xcodegen generate

# 2. Open the workspace
open SwiftInsApp.xcodeproj
```

Command line build:

```bash
xcodebuild -project SwiftInsApp.xcodeproj \
  -scheme SwiftInsApp \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  build
```

SPM dependencies resolve automatically on the first build. `SwiftInsApp.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` is committed to pin versions.

Run the UI tests (launch the app and exercise search, favorites search and batch save, collection organization and batch actions, gallery long-press shortcuts, daily picks, following authors, the privacy lock entry, the in-app language switch, the English core flows (gallery to detail and viewer, search, favorites, history), the offline banner, the Daily Picks reminder, library stats, history grouping and batch actions, history date filtering, collage composition, dominant-color palette, grid density, save-to-library, detail swiping and similar photos, the full-screen viewer, paging, the slideshow, viewer rotation, and its actions):

```bash
xcodebuild test -project SwiftInsApp.xcodeproj \
  -scheme SwiftInsApp \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -only-testing:SwiftInsAppUITests
```

UI tests start from a clean slate: any `-uitest-` launch argument makes the app wipe favorites, collections, browsing history, followed authors, and every preference at launch, storing its data in a separate `SwiftInsAppUITests` directory, so a single test and the full suite behave the same and your own data stays untouched. Tests that verify something survives a relaunch append `-uitest-keep-data` to the second launch.

## Conventions

- Put new files in the matching folder under `SwiftInsApp/`; run `xcodegen generate` if the project does not pick them up.
- All networking goes through `NetworkClient` → `PhotoService`. ViewModels depend on the service protocol, which keeps implementations replaceable and testable.
- Colors, corner radii, and spacing live in `AppTheme`.
- `Info.plist` is generated from `project.yml`; do not edit it manually.

## App Store preparation

Materials that do not require an Apple Developer account live in [docs/app-store](docs/app-store/README.md): store copy, screenshot captions, privacy policy, privacy and export-compliance notes, versioning rules, and a release checklist. Steps that need an account or certificates are listed separately in that checklist.

The privacy policy is published on GitHub Pages: https://platojobs.github.io/SwiftInsApp/app-store/privacy-policy.html

## Data source

Images and metadata come from the public [picsum.photos](https://picsum.photos) API for demonstration purposes only. The app ships no local mock data.

## License

[GPL-3.0](LICENSE)
