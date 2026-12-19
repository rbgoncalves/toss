#!/bin/bash
# Sets up signed updates for Toss releases. Run it once, from the repo:
#
#   Scripts/set-up-updates.sh
#
# 1. Creates the update signing key with Sparkle's generate_keys, or reuses the one already
#    in your login keychain. The private key never leaves your Mac except as step 3.
# 2. Saves the public key as the repo variable SPARKLE_PUBLIC_KEY (built into each release).
# 3. Saves the private key as the repo secret SPARKLE_PRIVATE_KEY (signs each release),
#    through a temporary file that's deleted right after.
#
# Needs Xcode and the GitHub CLI (gh), signed in with access to the repo.
set -euo pipefail
cd "$(dirname "$0")/.."
REPO="rbgoncalves/toss"

command -v gh >/dev/null || { echo "Install the GitHub CLI first: brew install gh"; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "Sign in to GitHub first: gh auth login"; exit 1; }

echo "Getting Sparkle's tools…"
xcodebuild -resolvePackageDependencies -project Toss.xcodeproj -scheme Toss \
  -clonedSourcePackagesDirPath build/SourcePackages >/dev/null
tool="build/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys"
[ -x "$tool" ] || { echo "Couldn't find Sparkle's generate_keys at $tool"; exit 1; }

echo "Creating the signing key (or reusing yours). If macOS asks about the keychain, click Allow."
"$tool" >/dev/null
public_key=$("$tool" -p)

echo "Saving the public key to ${REPO}…"
gh variable set SPARKLE_PUBLIC_KEY --repo "$REPO" --body "$public_key"

echo "Saving the private key to ${REPO} as a secret…"
folder=$(mktemp -d)
trap 'rm -rf "$folder"' EXIT
"$tool" -x "$folder/key"
gh secret set SPARKLE_PRIVATE_KEY --repo "$REPO" < "$folder/key"

echo
echo "Done. The next tagged release (e.g. v0.1.1) will update itself."
echo "Keep the key in your keychain: without it, installed copies can't be updated."
