#!/bin/bash
# Builds a stand-in home folder full of fake clutter, so you can try Sift
# (and trash things) without touching your own files.
#
#   Scripts/make-demo-home.sh [folder]        default folder: /tmp/sift-demo-home
#
# Then run Sift against it:
#   open Sift.app --args -SiftHome /tmp/sift-demo-home -SiftLargeFileMB 20
# or in Xcode: Product > Scheme > Edit Scheme > Run > Arguments.
set -euo pipefail

DEMO="${1:-/tmp/sift-demo-home}"
MARKER="$DEMO/.sift-demo"

if [[ -e "$DEMO" && ! -e "$MARKER" ]]; then
  echo "Refusing to overwrite $DEMO: it isn't a Sift demo folder." >&2
  exit 1
fi
rm -rf "$DEMO"
mkdir -p "$DEMO"
touch "$MARKER"
cd "$DEMO"

OLD=202401151200        # January 2024
OLDER=202304011000      # April 2023
ICONS=/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources

# A file of random bytes, so unrelated files never look like duplicates. Size in KB.
blob() { mkdir -p "$(dirname "$1")"; head -c $(($2 * 1024)) /dev/urandom > "$1"; }
# A real PNG (rendered from a system icon), so thumbnails have something to show.
picture() { mkdir -p "$(dirname "$1")"; sips -s format "${3:-png}" -Z 640 "$ICONS/$2.icns" --out "$1" >/dev/null 2>&1; }
old() { touch -t "$OLD" "$@"; }

# Apps, and installers for them in Downloads
mkdir -p "Applications/Firefox.app" "Applications/Slack.app" "Applications/Utilities/Docker.app"
blob "Downloads/Firefox 120.0.dmg" 2048
blob "Downloads/Slack-4.41.105-macOS.dmg" 3072
blob "Downloads/Install Docker.dmg" 4096
blob "Downloads/SomeTool-2.1.pkg" 1024

# Archives: one already extracted, one old and never opened
blob "Downloads/Fonts.zip" 1536 && mkdir -p "Downloads/Fonts" && blob "Downloads/Fonts/Inter.ttf" 300
blob "Downloads/old-report.tar.gz" 900 && old "Downloads/old-report.tar.gz"

# Screenshots and a screen recording on the Desktop
# Twelve different system icons stand in for screenshots.
i=0
for icon in $(ls "$ICONS" | grep '\.icns$' | grep -E 'Alert|Bookmark|Favorite|Network|Folder|Trash|Info|Burning|Computer|Clipping' | sed 's/\.icns$//' | head -12); do
  i=$((i + 1))
  file="Desktop/Screenshot 2024-01-$(printf %02d $i) at 10.$(printf %02d $i).00.png"
  picture "$file" "$icon" && old "$file"
done
picture "Desktop/Screenshot 2026-12-18 at 09.30.00.png" GenericDocumentIcon   # recent: left alone
blob "Desktop/Screen Recording 2024-02-01 at 09.00.00.mov" 6144 && old "Desktop/Screen Recording 2024-02-01 at 09.00.00.mov"

# Loose images in Downloads and on the Desktop
picture "Downloads/meme.jpg" GenericApplicationIcon jpeg && old "Downloads/meme.jpg"
picture "Downloads/IMG_2041.jpg" UserIcon jpeg && old "Downloads/IMG_2041.jpg"
picture "Downloads/IMG_2042.jpg" com.apple.macbookpro-16-space-gray jpeg || picture "Downloads/IMG_2042.jpg" GenericDocumentIcon jpeg
old "Downloads/IMG_2042.jpg"
picture "Downloads/wallpaper-final.jpg" ApplicationsFolderIcon jpeg && old "Downloads/wallpaper-final.jpg"
picture "Desktop/inspiration.png" HomeFolderIcon && old "Desktop/inspiration.png"

# Large files nobody opened in a while (use -SiftLargeFileMB 20)
blob "Movies/Old Export.mov" 46000 && old "Movies/Old Export.mov"
blob "Documents/Backups/VM Snapshot.dmg" 31000 && touch -t "$OLDER" "Documents/Backups/VM Snapshot.dmg"
blob "Documents/dataset.csv" 24000 && old "Documents/dataset.csv"

# Exact duplicates
blob "Documents/Invoice-2024.pdf" 800 && old "Documents/Invoice-2024.pdf"
cp "Documents/Invoice-2024.pdf" "Downloads/Invoice-2024 (1).pdf"
cp "Documents/Invoice-2024.pdf" "Desktop/Invoice-2024 copy.pdf"
blob "Pictures/Trip/IMG_0001.heic" 1200
cp "Pictures/Trip/IMG_0001.heic" "Downloads/IMG_0001.heic"

# Developer caches and an inactive project
blob "Library/Developer/Xcode/DerivedData/MyApp-abc/Build/Intermediates.noindex/out.o" 8192
blob "Library/Caches/Homebrew/downloads/node--22.tar.gz" 3072
blob "Developer/old-site/node_modules/left-pad/index.js" 2048
echo '{"name":"old-site"}' > "Developer/old-site/package.json" && touch -t "$OLDER" "Developer/old-site/package.json"
blob "Developer/old-script/.venv/lib/site.py" 1024
echo "home = /usr/bin" > "Developer/old-script/.venv/pyvenv.cfg"
echo "requests" > "Developer/old-script/requirements.txt" && touch -t "$OLDER" "Developer/old-script/requirements.txt"
blob "Developer/active-app/node_modules/react/index.js" 512
echo '{"name":"active-app"}' > "Developer/active-app/package.json"

echo "Demo home ready: $DEMO ($(du -sh "$DEMO" | cut -f1))"
