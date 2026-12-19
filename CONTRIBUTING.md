# Contributing to Toss

Thanks for helping. Toss deletes people's files, so the bar for safety is high and the bar for everything else is "simple and readable".

## Ground rules

- **Never test on your real files.** Use the demo home (`Scripts/make-demo-home.sh`) and the `-TossHome` launch argument. See the README.
- **Trash first.** A new feature must not delete anything for good unless the person chose "Delete immediately" in Settings, and it must always confirm.
- **No network.** Toss makes no network calls and collects nothing. Pull requests that add any will be declined.
- **Explain every suggestion.** A new rule gives each finding a plain reason and each file a detail line.

## Getting set up

You need macOS 15 or later and Xcode 26 or later.

```sh
git clone https://github.com/rbgoncalves/toss.git
cd toss
Scripts/make-demo-home.sh /tmp/toss-demo-home
open Toss.xcodeproj
```

Add `-TossHome /tmp/toss-demo-home -TossLargeFileMB 20` under Product › Scheme › Edit Scheme › Run › Arguments, then press ⌘R.

## Before you open a pull request

- Run the tests: `swift test --package-path Packages/TossCore` and ⌘U in Xcode.
- Add tests for new rules in `Packages/TossCore/Tests/TossCoreTests`. Rules read paths only from `ScanContext`, so point them at a `Sandbox` folder.
- Keep the build free of warnings. The project uses Swift 6 strict concurrency.
- Keep pull requests small and focused, and describe what you tried on the demo home.
- For UI changes, add a before and after screenshot.

## Code style

- Plain, short names; comments say *why*, not *what*.
- Scanning logic goes in `Packages/TossCore` with no UI. Views stay thin and call `AppModel`.
- User-facing text is short and plain: say what happens to the person's files.
- Colors and fonts come from `Theme`; buttons use `.toss` styles.

## Reporting bugs

Open an issue with your macOS version, what you expected and what happened. Please don't attach file lists from your own Mac; a description or a demo-home reproduction is enough.
