<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Toss app icon: a crumpled paper ball with a green trail">
</p>

<h1 align="center">Toss</h1>

<p align="center">
  <strong>Keep or toss: go through your Mac's clutter like a deck of cards.</strong><br>
  A small, native macOS app that tells you why each file is there. Everything stays on your Mac.
</p>

<p align="center">
  <a href="https://github.com/rbgoncalves/toss/actions/workflows/ci.yml"><img src="https://github.com/rbgoncalves/toss/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-black" alt="macOS 15 or later">
  <img src="https://img.shields.io/badge/Swift-6-orange" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
</p>

<p align="center">
  <img src="docs/keep-or-toss.jpg" width="760" alt="The Keep or toss deck showing a photo from Downloads, with trash and keep buttons and a running total of 627 kB to toss">
</p>

Screenshots from last year, photos saved once and forgotten, exports, installers, duplicate downloads. Most cleaners show you one big number and a Clean button. Toss shows you the actual files, says why each one is there, and lets you decide quickly.

## Keep or toss

Open any group and press **⇧⌘R**. At the end, Toss offers the next group, or press **⇧⌘T** to go through everything worth a look at once, biggest first. Toss deals the files one at a time:

- **←** toss it, **→** keep it, **↓** skip it, **⌫** undo. Or swipe.
- Photos, PDFs and documents show a preview; **videos and audio play right in the card**.
- A running total shows how much you're about to free.
- Nothing happens until you confirm the summary at the end. Tossed files go to the Trash; kept ones aren't suggested again.

## Every suggestion explains itself

Files are grouped by a single reason, and the reason is always on screen: *"Saved over a month ago and left here."*, *"Not opened in 3 months."*, *"Same as Invoice.pdf in Documents."* Each file shows where it lives and when it was last used.

Redundant or rebuildable things are tagged **Safe**. Everything else is **worth a look**. The sidebar keeps the two totals apart, so Toss never overpromises.

## What it finds

| Group | What's in it |
| --- | --- |
| **Screenshots** | Screenshots older than a month, screen recordings older than a week |
| **Images** | Photos and images left in Downloads or on the Desktop |
| **Large files** | Files over 200 MB you haven't opened in 3 months, biggest first, and iPhone and iPad backups Finder hasn't updated in 3 months |
| **Duplicates** | Exact copies (Safe), attachments Mail saved when you opened them (Safe), and similar photos: bursts and retakes, matched on your Mac with Apple's Vision. One of each always stays, and you can choose which |
| **Installers** | `.dmg` and `.pkg` files for apps you already have (Safe), ones for apps you never installed, and macOS installers for the version you run or older (Safe) |
| **Archives** | Archives you already extracted (Safe), and ones you never opened |
| **Apps** | Apps you haven't opened in 6 months, biggest first. Only the app goes; its settings stay, so reinstalling picks up where you left off. Apple's apps and apps that are open are never listed |
| **Trash** | What's already in the Trash, shown only when it isn't empty |

All the ages and sizes can be changed in **Settings** (⌘,), along with the look: light, dark, or matching macOS.

### The Photos library

Toss doesn't look in Photos until you click **Connect** on the *Photos library* row in the sidebar. It reads the library through Apple's PhotoKit and never touches the library's files. The row's page has three groups:

| Group | What's in it |
| --- | --- |
| **Screenshots older than a month** | Screenshots in Photos older than a month |
| **Similar shots** | Bursts and retakes, matched on your Mac with Apple's Vision. The sharpest of each set stays |
| **Videos over 200 MB** | Biggest first |

Favorites are never suggested. Removing goes through Photos, which asks you to confirm and keeps items in **Recently Deleted** for 30 days. With iCloud Photos, they're removed from your other devices too.

### For developers too

Toss also finds developer clutter, in four groups by what happens after you remove it:

- **Build output** (Safe): Xcode DerivedData, Simulator and preview caches, JetBrains indexes, and `target`, `.build`, `build`, `.next` or `.dart_tool` folders in projects you haven't touched in 3 months. Rebuilt on the next build.
- **Package caches** (Safe): Homebrew, npm, pnpm, Yarn, Bun, pip, uv, Poetry, Cargo, Go, Gradle, CocoaPods, SwiftPM, Dart, Deno, Playwright, Puppeteer, Cypress and Electron. Downloaded again when needed.
- **Dependencies in inactive projects** (Safe): `node_modules`. Reinstalled with your package manager.
- **Worth checking first**: device support files, Xcode archives, the Maven repository and Python virtualenvs, each with a note on why it might matter.

<p align="center">
  <img src="docs/dev-caches.jpg" width="760" alt="Toss showing developer caches, each group tagged Safe with its reason, and two package caches selected">
</p>

## Safe by design

- **Trash first.** Files go to the Trash and **⌘Z** puts them back. Deleting right away is an opt-in setting, always confirmed and shown in red.
- **Nothing selected for you.** You choose what goes.
- **Nothing leaves your Mac.** No analytics, no account. The only request Toss makes is checking GitHub for a new version, and only if you allow it when it asks. (Photos may also download a picture from iCloud so Toss can preview it.)
- **Always current.** Toss watches the folders it looks in and rescans by itself when something changes.

## Fast with a keyboard

| | |
| --- | --- |
| **⇧⌘R** | Keep or toss the open group |
| **⇧⌘T** | Keep or toss everything worth a look, across all groups |
| **↑ ↓** | Move through files |
| **Return** | Select the file |
| **Space** | Quick Look |
| **⌘A / ⇧⌘A** | Select all / none |
| **⌘⌫** | Move the selection to the Trash |
| **⌘Z** | Undo |
| **⌘1 – ⌘9** | Jump to a group |

## Install

Toss needs macOS 15 or later.

### With one command

```sh
curl -fsSL https://raw.githubusercontent.com/rbgoncalves/toss/main/install.sh | bash
```

It downloads the latest release, checks it against its published checksum, puts **Toss** in Applications and opens it. [Read the script](install.sh) first if you like: it's short.

### Download

Get the latest `Toss-<version>.zip` from [Releases](https://github.com/rbgoncalves/toss/releases), unzip it and move **Toss** to Applications.

This early release isn't notarized by Apple yet, so macOS blocks it the first time. Open it once, then go to **System Settings › Privacy & Security** and click **Open Anyway** next to Toss. That's only needed once. (The command above avoids this step.)

### Updates

Toss updates itself through [Sparkle](https://sparkle-project.org): it offers new versions as they come out, or use **Toss › Check for Updates…**.

### Build from source

1. Install Xcode 26 or later.
2. Clone the repo and open `Toss.xcodeproj`.
3. Press ⌘R.

No Apple developer account is needed: the app is signed to run locally.

### Permissions

macOS asks once for access to Downloads. To see everything, including the Trash, give Toss **Full Disk Access** in System Settings › Privacy & Security. Toss works without it, with fewer results.

## Try it without touching your files

`Scripts/make-demo-home.sh` builds a fake home folder full of clutter: screenshots, photos, playable videos, PDFs, duplicates, installers, an old `node_modules`, Rust and Swift build folders, and its own Trash. Point Toss at it:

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

## Roadmap

- **On-device help for unclear files**, opt-in, with Apple's Foundation Models: "receipt", "meme", "boarding pass from 2023". Nothing leaves the Mac.
- A notarized release, and a Homebrew cask

## License

[MIT](LICENSE)
