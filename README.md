# Toss

A native macOS app that finds clutter on your Mac and lets you clear it in bulk, by group instead of file by file.

Toss moves items to the Trash, and you can undo that from the app (⌘Z) or put them back from the Trash. The only thing it deletes for good is what's already in the Trash, when you select it there and confirm.

## What it finds

| Group | Safe (redundant or rebuildable) | Worth a look |
| --- | --- | --- |
| Screenshots | | Screenshots older than a month, screen recordings older than a week |
| Images | | Loose images in Downloads and on the Desktop, older than a month |
| Large files | | Files over 200 MB not opened in 3+ months, grouped into videos, disk images, archives, images, documents and other |
| Duplicates | Exact copies (same bytes) in Downloads, Desktop, Documents, Pictures and Movies. The copy outside Downloads, or the oldest one, is kept and never listed | |
| Installers | `.dmg` and `.pkg` files in Downloads for apps you already have | Installers for apps that aren't installed |
| Archives | Archives in Downloads that you already extracted | Archives older than a month that you never extracted |
| Dev caches | Package and build caches for Xcode, SwiftPM, Homebrew, npm, pnpm, Yarn, Bun, pip, uv, Poetry, Cargo, Go, Gradle, Dart, Deno, Playwright, Puppeteer, Cypress, Electron and JetBrains IDEs. In projects untouched for 3+ months: `node_modules` and build output (Rust `target`, Swift `.build`, Gradle `build`, `.next`, `.dart_tool`), each matched by the manifest beside it | Device support files, Xcode archives, the Maven repository, Python virtualenvs in inactive projects |
| Trash | | Everything already in the Trash. Shown only when it isn't empty. Moving files to the Trash frees nothing until they're deleted from it |

## Two ways to clean

- **In bulk:** each group is split into sub-groups that share one reason. Nothing starts selected: click a sub-group to open it, click its circle to select all of it (or ⌘A for the whole group), then **Move to Trash** (⌘⌫). Shift-click selects a range. Hover a file and press Space to Quick Look it.
- **Keep or toss (⇧⌘R):** a card deck, one item at a time. Swipe or press ← to trash, → to keep, ↓ to skip, Space to preview and ⌫ to undo. Nothing happens to your files until you confirm the summary at the end.

**Settings** (⌘,) has a few options: how old downloads, screenshots and images must be before they're suggested (30 days by default), how long a project or large file must be untouched (3 months), how big a large file is (200 MB), and whether removing files moves them to the Trash (the default) or deletes them right away. Deleting right away always asks first and can't be undone, and every button says so in red while it's on.

Anything you **Ignore** (or keep in the deck) won't be suggested again, and Undo brings it straight back. The list is stored in `~/Library/Application Support/Toss/ignored.json`, and Settings can show those items again.

## Building

Requirements: macOS 15 or later, Xcode 26 or later.

```sh
open Toss.xcodeproj   # then ⌘R to run, ⌘U to test
```

From the command line:

```sh
swift test --package-path Packages/TossCore
xcodebuild -project Toss.xcodeproj -scheme Toss -destination 'platform=macOS' build
```

### Trying it safely

`Scripts/make-demo-home.sh` builds a fake home folder full of clutter (installers, screenshots, duplicates, an old `node_modules` and more). Point Toss at it with launch arguments, so nothing of yours is scanned or touched:

```sh
Scripts/make-demo-home.sh /tmp/toss-demo-home
open path/to/Toss.app --args -TossHome /tmp/toss-demo-home -TossLargeFileMB 20
```

In Xcode, add the same arguments under Product › Scheme › Edit Scheme › Run › Arguments. The sidebar shows **Demo folder** while it's active, Keep choices aren't saved, and trashed files go to the demo folder's own `.Trash` instead of yours.

The app is signed to run locally, so no developer account is needed. macOS asks once for access to Downloads. Folders such as `~/Library` and the Trash may need **Full Disk Access** (System Settings → Privacy & Security). Toss points you there if a scan is blocked.

## How it's organized

```
Toss/                    SwiftUI app: window, views and AppModel (state and actions)
Packages/TossCore/       All scanning logic, with no UI. Tested with Swift Testing.
  Sources/TossCore/
    Models.swift         CleanupCategory → Finding (a sub-group with one reason) → FileItem
    Rules/               One Rule per category (screenshots, images, large files, duplicates,
                         installers, archives, developer caches)
    CleanupScanner.swift Runs the rules in parallel and streams each result as it's ready
    Trasher.swift        Moves items to the Trash and back
```

Adding a cleanup type means writing a `Rule`, which returns `Finding`s for a `ScanContext`, and adding it to `CleanupScanner.defaultRules`. Rules read paths only from the `ScanContext`, so tests point them at a temporary folder. See `Tests/TossCoreTests`.

The Xcode project uses folder-synced groups: files you add under `Toss/` are picked up automatically, with no project file changes.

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
