<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Toss app icon: a crumpled paper ball with a green trail">
</p>

<h1 align="center">Toss</h1>

<p align="center">
  <strong>Clear out what your Mac collects over time, in bulk.</strong><br>
  A small, native macOS app. Everything stays on your Mac.
</p>

<p align="center">
  <a href="https://github.com/rbgoncalves/toss/actions/workflows/ci.yml"><img src="https://github.com/rbgoncalves/toss/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-black" alt="macOS 15 or later">
  <img src="https://img.shields.io/badge/Swift-6-orange" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
</p>

<p align="center">
  <img src="docs/screenshot.jpg" width="820" alt="Toss showing developer caches, with two build folders selected and a Move to Trash bar">
</p>

Old installers, forgotten screenshots, duplicate downloads, `node_modules` from projects you stopped touching years ago. Toss finds them, groups them by reason, and lets you clear a whole group at once instead of hunting file by file.

## Highlights

- **Grouped by reason.** Every group says why it's there ("Untouched for over 3 months. Rebuilt on the next build."), and every file says what matched.
- **Safe or worth a look.** Redundant or rebuildable things are tagged **Safe**. The sidebar shows both totals separately, so it never overpromises.
- **Keep or toss (⇧⌘R).** A card deck for going through a group one item at a time: ← trash, → keep, ↓ skip. Videos and audio play right in the card.
- **Trash first.** Files go to the Trash and ⌘Z puts them back. Deleting right away is an opt-in setting, always confirmed, and shown in red.
- **Keyboard friendly.** ↑↓ to move, Return to select, Space for Quick Look, ⌘A, ⌘⌫, ⌘Z.
- **Private.** No network calls, no analytics, no account.

## What it finds

| Group | Safe | Worth a look |
| --- | --- | --- |
| Screenshots | | Screenshots older than a month, screen recordings older than a week |
| Images | | Loose images in Downloads and on the Desktop, older than a month |
| Large files | | Files over 200 MB not opened in 3 months, in one list, biggest first |
| Duplicates | Exact copies in Downloads, Desktop, Documents, Pictures and Movies. One copy always stays, and you can choose which | |
| Installers | `.dmg` and `.pkg` files for apps you already have | Installers for apps that aren't installed |
| Archives | Archives you already extracted | Archives older than a month that you never opened |
| Dev caches | Caches for Xcode, SwiftPM, Homebrew, npm, pnpm, Yarn, Bun, pip, uv, Poetry, Cargo, Go, Gradle, Dart, Deno, Playwright, Puppeteer, Cypress, Electron and JetBrains IDEs. `node_modules` and build output (`target`, `.build`, `build`, `.next`, `.dart_tool`) in projects untouched for 3 months | Device support files, Xcode archives, the Maven repository, Python virtualenvs |
| Trash | | What's already in the Trash, shown only when it isn't empty |

All the ages and sizes can be changed in **Settings** (⌘,).

## Install

There's no signed release yet. Build it from source:

1. Install Xcode 26 or later (macOS 15 or later).
2. Clone the repo and open `Toss.xcodeproj`.
3. Press ⌘R.

No Apple developer account is needed: the app is signed to run locally. macOS asks once for access to Downloads. To see everything, including the Trash, give Toss **Full Disk Access** in System Settings › Privacy & Security. Toss works without it, with fewer results.

## Try it without touching your files

`Scripts/make-demo-home.sh` builds a fake home folder full of clutter: installers, screenshots, real playable videos, photos and PDFs, duplicates, an old `node_modules`, Rust and Swift build folders, and its own Trash. Point Toss at it:

```sh
Scripts/make-demo-home.sh /tmp/toss-demo-home
open path/to/Toss.app --args -TossHome /tmp/toss-demo-home -TossLargeFileMB 20
```

In Xcode, add the same arguments under Product › Scheme › Edit Scheme › Run › Arguments. While demo mode is on, the sidebar says so, trashed files go to the demo folder's own `.Trash`, and nothing is remembered.

## Development

```sh
swift test --package-path Packages/TossCore     # the scanning logic
xcodebuild -project Toss.xcodeproj -scheme Toss -destination 'platform=macOS' test
```

```
Toss/                    SwiftUI app: window, views, and AppModel (state and actions)
Packages/TossCore/       All scanning logic, with no UI, tested with Swift Testing
  Sources/TossCore/
    Models.swift         CleanupCategory → Finding (one reason) → FileItem
    Rules/               One Rule per group
    CleanupScanner.swift Runs the rules in parallel and streams each result
    Trasher.swift        Moves items to the Trash and back
Scripts/                 Demo home, demo media and the app icon
```

Adding a cleanup type means writing a `Rule` that returns `Finding`s for a `ScanContext`, and adding it to `CleanupScanner.defaultRules`. Rules only read paths from the `ScanContext`, so tests run against a temporary folder. The Xcode project uses folder-synced groups, so new files under `Toss/` are picked up without editing the project.

See [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.

## Principles

- **Nothing leaves the Mac.**
- **Trash first.** Every default action can be undone.
- **Explain every suggestion.**
- **Bulk first.** Act on groups; single files are one click away.
- **Nothing selected for you.** You choose what goes.

## Roadmap

- The Photos library, through PhotoKit, so deletions land in Recently Deleted
- Leftovers in `~/Library` from apps that were removed
- Opt-in, on-device sorting of unclear files with Apple's Foundation Models
- A signed, notarized release

## License

[MIT](LICENSE)
