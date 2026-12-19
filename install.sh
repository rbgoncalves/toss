#!/bin/bash
# Installs the latest Toss into /Applications (or ~/Applications), checks it, and opens it:
#
#   curl -fsSL https://raw.githubusercontent.com/rbgoncalves/toss/main/install.sh | bash
#
# What it does, so you can check before running it:
#   1. Finds the latest release on GitHub and downloads Toss-<version>.zip.
#   2. Checks the download against the release's SHA256SUMS.txt, and stops if it doesn't match.
#   3. Replaces any Toss already in Applications, quitting it first.
#   4. Opens Toss. From then on, Toss updates itself.
#
# Files downloaded with curl aren't marked as downloaded from the internet, so macOS doesn't
# ask to approve this not-yet-notarized app. That's why it matters that the checksum matches.
set -euo pipefail

REPO="rbgoncalves/toss"
# For testing: TOSS_ZIP=path/to/Toss.zip installs a local zip; TOSS_APPS=folder installs there.
apps="${TOSS_APPS:-/Applications}"

say() { printf '\033[1m%s\033[0m\n' "$1"; }
fail() { printf 'Error: %s\n' "$1" >&2; exit 1; }

[ "$(uname)" = "Darwin" ] || fail "Toss is a Mac app."
major=$(sw_vers -productVersion | cut -d. -f1)
[ "$major" -ge 15 ] || fail "Toss needs macOS 15 or later."

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

if [ -n "${TOSS_ZIP:-}" ]; then
  cp "$TOSS_ZIP" "$work/Toss.zip"
else
  say "Finding the latest Toss…"
  zip_url=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" \
    | grep -o '"browser_download_url": *"[^"]*Toss-[^"]*\.zip"' | head -1 | sed 's/.*"\(https[^"]*\)"/\1/')
  [ -n "$zip_url" ] || fail "Couldn't find a release to download."
  name=$(basename "$zip_url")

  say "Downloading ${name}…"
  curl -fL --progress-bar "$zip_url" -o "$work/$name"
  curl -fsSL "https://github.com/$REPO/releases/latest/download/SHA256SUMS.txt" -o "$work/SHA256SUMS.txt"

  say "Checking the download…"
  (cd "$work" && grep " $name\$" SHA256SUMS.txt | shasum -a 256 -c - >/dev/null) \
    || fail "The download doesn't match its checksum. Nothing was installed."
  mv "$work/$name" "$work/Toss.zip"
fi

ditto -x -k "$work/Toss.zip" "$work/unzipped"
[ -d "$work/unzipped/Toss.app" ] || fail "The download doesn't contain Toss.app."

# /Applications if it can be written to, otherwise the user's own Applications folder.
if [ -z "${TOSS_APPS:-}" ] && [ ! -w "$apps" ]; then
  apps="$HOME/Applications"
fi
mkdir -p "$apps"

if pgrep -x Toss >/dev/null; then
  say "Quitting Toss…"
  osascript -e 'quit app "Toss"' 2>/dev/null || true
  sleep 1
fi

say "Installing to ${apps}…"
rm -rf "$apps/Toss.app"
ditto "$work/unzipped/Toss.app" "$apps/Toss.app"

say "Done. Opening Toss."
[ -n "${TOSS_APPS:-}" ] || open "$apps/Toss.app"
