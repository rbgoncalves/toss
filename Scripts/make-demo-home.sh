#!/bin/bash
# Builds a stand-in home folder full of fake clutter, so you can try Toss
# (and trash things) without touching your own files. It has its own .Trash, so
# Toss never moves anything into your real Trash while you test.
#
#   Scripts/make-demo-home.sh [folder]        default folder: /tmp/toss-demo-home
#
# Then run Toss against it:
#   open Toss.app --args -TossHome /tmp/toss-demo-home -TossLargeFileMB 20
# or in Xcode: Product > Scheme > Edit Scheme > Run > Arguments.
set -euo pipefail
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"

DEMO="${1:-/tmp/toss-demo-home}"
MARKER="$DEMO/.toss-demo"

if [[ -e "$DEMO" && ! -e "$MARKER" ]]; then
  echo "Refusing to overwrite $DEMO: it isn't a Toss demo folder." >&2
  exit 1
fi
rm -rf "$DEMO"
mkdir -p "$DEMO"
touch "$MARKER"
cd "$DEMO"

OLD=202401151200        # January 2024
OLDER=202304011000      # April 2023

# A file of random bytes, so unrelated files never look like duplicates. Size in KB.
blob() { mkdir -p "$(dirname "$1")"; head -c $(($2 * 1024)) /dev/urandom > "$1"; }
old() { touch -t "$OLD" "$@"; }

# A real, playable clip of about the given size in MB, so Quick Look can play it.
# Falls back to random bytes if Swift isn't available.
TOOLS="$(mktemp -d)"
trap 'rm -rf "$TOOLS"' EXIT
VIDEO_TOOL="$TOOLS/make-demo-video"
swiftc -O "$SCRIPTS/make-demo-video.swift" -o "$VIDEO_TOOL" 2>/dev/null || VIDEO_TOOL=""
# Real photos and PDFs, so Quick Look can show them. Same fallback.
FILE_TOOL="$TOOLS/make-demo-file"
swiftc -O "$SCRIPTS/make-demo-file.swift" -o "$FILE_TOOL" 2>/dev/null || FILE_TOOL=""
document() { mkdir -p "$(dirname "$1")"; [ -n "$FILE_TOOL" ] && "$FILE_TOOL" "$1" "$2" || blob "$1" "$3"; }
video() {
  mkdir -p "$(dirname "$1")"
  if [[ -n "$VIDEO_TOOL" ]]; then "$VIDEO_TOOL" "$1" "$2" "${3:-$(basename "${1%.*}")}"
  else blob "$1" $(($2 * 1024)); fi
}

# Apps, and installers for them in Downloads
mkdir -p "Applications/Firefox.app" "Applications/Slack.app" "Applications/Utilities/Docker.app"
blob "Downloads/Firefox 120.0.dmg" 2048
blob "Downloads/Slack-4.41.105-macOS.dmg" 3072
blob "Downloads/Install Docker.dmg" 4096
blob "Downloads/SomeTool-2.1.pkg" 1024

# An old macOS installer (this Mac runs something newer), an iPhone backup nobody updated
# in years, and attachments Mail saved when they were opened.
installer="Applications/Install macOS Ventura.app"
mkdir -p "$installer/Contents/SharedSupport"
cat > "$installer/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.apple.InstallAssistant.macOSVentura</string>
<key>CFBundleName</key><string>Install macOS Ventura</string>
</dict></plist>
PLIST
blob "$installer/Contents/SharedSupport/SharedSupport.dmg" 12288
backup="Library/Application Support/MobileSync/Backup/00008101-001A2B3C4D5E"
blob "$backup/Manifest.db" 22528
cat > "$backup/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>Device Name</key><string>Old iPhone</string>
<key>Last Backup Date</key><date>2023-04-01T10:00:00Z</date>
</dict></plist>
PLIST
mail="Library/Containers/com.apple.mail/Data/Library/Mail Downloads"
document "$mail/6F2A0C1E/Lease agreement.pdf" "Lease agreement" 300
document "$mail/B81D44F0/IMG_5521.jpg" "IMG_5521" 400

# Apps nobody opened in years: a real Info.plist, a made-up binary, an old date.
# Pass "appstore" to add the receipt the App Store leaves behind.
app() {
  local bundle="Applications/$1.app"
  mkdir -p "$bundle/Contents/MacOS"
  cat > "$bundle/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$2</string>
<key>CFBundleName</key><string>$1</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
  blob "$bundle/Contents/MacOS/$1" $(($3 * 1024))
  [[ "${4:-}" == appstore ]] && mkdir -p "$bundle/Contents/_MASReceipt" && blob "$bundle/Contents/_MASReceipt/receipt" 4
  find "$bundle" -exec touch -t "$OLDER" {} +
}
app "Pixel Studio" com.example.pixelstudio 30
app "Space Puzzler" com.example.spacepuzzler 18 appstore
app "Video Converter" com.example.videoconverter 9

# Archives: one already extracted, one old and never opened
blob "Downloads/Fonts.zip" 1536 && mkdir -p "Downloads/Fonts" && blob "Downloads/Fonts/Inter.ttf" 300
blob "Downloads/old-report.tar.gz" 900 && old "Downloads/old-report.tar.gz"

# Screenshots and a screen recording on the Desktop
for i in $(seq 1 12); do
  file="Desktop/Screenshot 2024-01-$(printf %02d $i) at 10.$(printf %02d $i).00.png"
  # Dated like its name, one a day, as real screenshots would be.
  document "$file" "shot-$i" 300 && touch -t "202401$(printf %02d $i)10$(printf %02d $i)" "$file"
done
document "Desktop/Screenshot 2026-12-18 at 09.30.00.png" "shot-recent" 300   # recent: left alone
video "Desktop/Screen Recording 2024-02-01 at 09.00.00.mov" 6 "Screen Recording" && old "Desktop/Screen Recording 2024-02-01 at 09.00.00.mov"

# Loose photos in Downloads and on the Desktop, saved hours apart (so they aren't a burst)
hour=10
for name in Downloads/meme.jpg Downloads/IMG_2041.jpg Downloads/IMG_2042.jpg Downloads/wallpaper-final.jpg Desktop/inspiration.png; do
  document "$name" "$(basename "$name")" 400 && touch -t "${OLD:0:8}${hour}00" "$name"
  hour=$((hour + 1))
done

# A burst: three takes of one shot, seconds apart. Toss keeps one and suggests the others.
for take in 0 1 2; do
  document "Pictures/Trip/IMG_031$take.jpg" "lake#$take" 400 && touch -t "${OLD:0:8}1500.0$take" "Pictures/Trip/IMG_031$take.jpg"
done

# A stand-in Photos library. Toss only looks after "Connect" in the sidebar, and in the demo
# removed items go to a hidden "Recently Deleted" folder inside it.
library="Pictures/Photos Library.photoslibrary/originals"
for i in 1 2 3 4; do
  file="$library/$i/Screenshot 2024-03-0$i at 18.0$i.00.png"
  document "$file" "shot-$((i + 20))" 300 && touch -t "2024030${i}180${i}" "$file"
done
document "$library/5/Screenshot 2026-12-18 at 09.30.00.png" "shot-recent" 300   # recent: left alone
for take in 0 1 2 3; do
  document "$library/6/IMG_120$take.jpg" "beach#$take" 400 && touch -t "${OLDER:0:8}1200.0$take" "$library/6/IMG_120$take.jpg"
done
document "$library/7/IMG_1300 favorite.jpg" "beach#4" 400 && touch -t "${OLDER:0:8}1200.10" "$library/7/IMG_1300 favorite.jpg"
video "$library/8/IMG_1402.mov" 38 "Birthday" && old "$library/8/IMG_1402.mov"
video "$library/9/IMG_1418.mov" 24 "Concert" && old "$library/9/IMG_1418.mov"

# Large files nobody opened in a while (use -TossLargeFileMB 20)
video "Movies/Old Export.mov" 46 && old "Movies/Old Export.mov"
blob "Documents/Backups/VM Snapshot.dmg" 31000 && touch -t "$OLDER" "Documents/Backups/VM Snapshot.dmg"
blob "Documents/dataset.csv" 24000 && old "Documents/dataset.csv"

# Exact duplicates
document "Documents/Invoice-2024.pdf" "Invoice 2024-031" 800 && old "Documents/Invoice-2024.pdf"
cp "Documents/Invoice-2024.pdf" "Downloads/Invoice-2024 (1).pdf"
cp "Documents/Invoice-2024.pdf" "Desktop/Invoice-2024 copy.pdf"
document "Pictures/Trip/IMG_0001.heic" "IMG_0001" 1200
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

# More tool caches, and build output in projects nobody touched for months
blob "Library/Caches/ms-playwright/chromium-1140/chrome-mac/Chromium" 6144
blob ".cargo/registry/cache/index.crates.io/serde-1.0.200.crate" 2048
blob "Library/Caches/JetBrains/IntelliJIdea2024.1/index/data" 3072
blob "Developer/old-crate/target/debug/old-crate" 4096
echo '[package]' > "Developer/old-crate/Cargo.toml" && touch -t "$OLDER" "Developer/old-crate/Cargo.toml"
blob "Developer/OldKit/.build/debug/OldKit.build/OldKit.o" 3072
echo '// swift-tools-version:5.9' > "Developer/OldKit/Package.swift" && touch -t "$OLDER" "Developer/OldKit/Package.swift"

# The demo's own Trash: Toss moves demo files here instead of your real Trash.
blob ".Trash/Old Presentation.key" 5120
video ".Trash/screen-recording-draft.mov" 9
mkdir -p ".Trash/old-photos" && blob ".Trash/old-photos/IMG_2001.jpg" 2048

echo "Demo home ready: $DEMO ($(du -sh "$DEMO" | cut -f1))"
