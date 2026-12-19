# Sift

A native macOS app that finds clutter on your Mac and lets you clear it in bulk, by group instead of file by file.

Sift never deletes anything. It moves items to the Trash, and you can undo that from the app (⌘Z) or put them back from the Trash.

## What it finds

| Group | Safe (selected by default) | Review (you decide) |
| --- | --- | --- |
| Screenshots | | Screenshots older than a month, screen recordings older than a week |
| Photos and images | | Loose images in Downloads and on the Desktop, older than a month |
| Large files | | Files over 200 MB not opened in 3+ months, grouped into videos, disk images, archives, images, documents and other |
| Duplicates | Exact copies (same bytes) in Downloads, Desktop, Documents, Pictures and Movies. The copy outside Downloads, or the oldest one, is kept and never listed | |
| Installers | `.dmg` and `.pkg` files in Downloads for apps you already have | Installers for apps that aren't installed |
| Archives | Archives in Downloads that you already extracted | Archives older than a month that you never extracted |
| Developer caches | Xcode DerivedData, Homebrew, npm, pip, Yarn, CocoaPods, Gradle and Go caches; `node_modules` in projects untouched for 3+ months | iOS device support files, Xcode archives, Python virtualenvs in inactive projects |

## Two ways to clean

- **In bulk:** each group is split into sub-groups that share one reason. Tick a sub-group and press **Move to Trash** (⌘⌫). Picture groups show a thumbnail grid. Double-click any file to Quick Look it.
- **One by one (⇧⌘R):** a card deck. Swipe or press ← to trash, → to keep, ↓ to skip, Space to preview and ⌫ to undo. Nothing happens to your files until you confirm the summary at the end.

Anything you mark **Keep** won't be suggested again. The list is stored in `~/Library/Application Support/Sift/ignored.json`.

## Building

Requirements: macOS 15 or later, Xcode 26 or later.

```sh
open Sift.xcodeproj   # then ⌘R to run, ⌘U to test
```

From the command line:

```sh
swift test --package-path Packages/SiftCore
xcodebuild -project Sift.xcodeproj -scheme Sift -destination 'platform=macOS' build
```

### Trying it safely

`Scripts/make-demo-home.sh` builds a fake home folder full of clutter (installers, screenshots, duplicates, an old `node_modules` and more). Point Sift at it with launch arguments, so nothing of yours is scanned or touched:

```sh
Scripts/make-demo-home.sh /tmp/sift-demo-home
open path/to/Sift.app --args -SiftHome /tmp/sift-demo-home -SiftLargeFileMB 20
```

In Xcode, add the same arguments under Product › Scheme › Edit Scheme › Run › Arguments. The sidebar shows **Demo folder** while it's active, and Keep choices aren't saved.

The app is signed to run locally, so no developer account is needed. macOS asks once for access to Downloads. Folders such as `~/Library` may need **Full Disk Access** (System Settings → Privacy & Security). Sift points you there if a scan is blocked.

## How it's organized

```
Sift/                    SwiftUI app: window, views and AppModel (state and actions)
Packages/SiftCore/       All scanning logic, with no UI. Tested with Swift Testing.
  Sources/SiftCore/
    Models.swift         CleanupCategory → Finding (a sub-group with one reason) → FileItem
    Rules/               One Rule per category (screenshots, images, large files, duplicates,
                         installers, archives, developer caches)
    CleanupScanner.swift Runs the rules in parallel and streams each result as it's ready
    Trasher.swift        Moves items to the Trash and back
```

Adding a cleanup type means writing a `Rule`, which returns `Finding`s for a `ScanContext`, and adding it to `CleanupScanner.defaultRules`. Rules read paths only from the `ScanContext`, so tests point them at a temporary folder. See `Tests/SiftCoreTests`.

The Xcode project uses folder-synced groups: files you add under `Sift/` are picked up automatically, with no project file changes.

## Principles

- **Nothing leaves the Mac.** No network calls, no analytics.
- **Trash, never delete.** Every action can be undone.
- **Explain every suggestion.** Each group says why it's there, and each file says what matched.
- **Bulk first.** You act on groups. Single files are one click away when you want to look closer.

## Roadmap

- The Photos library (through PhotoKit, so deletions land in Recently Deleted)
- App leftovers in `~/Library` from apps that were removed
- On-device sorting of unclear files with Apple's Foundation Models (macOS 26), opt-in
- Settings for project folders and time thresholds
- Keyboard navigation between groups and items in the list

## License

Not chosen yet.
