#!/bin/sh
# Build the app and render every screen state to PNG (no screen permission, never touches a
# running Settle: it runs a copy with a different bundle id).
# Output: ~/Library/Application Support/Settle/snapshots/   Usage: sh tools/snapshots.sh
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DD="$ROOT/.build-snapshots"
xcodebuild -project "$ROOT/App/Settle.xcodeproj" -scheme Settle -configuration Debug -derivedDataPath "$DD" build 2>&1 | grep -E "error:|BUILD (SUCCEEDED|FAILED)"
APP="$DD/SettleSnap.app"
rm -rf "$APP"; cp -R "$DD/Build/Products/Debug/Settle.app" "$APP"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier dev.hackathon.settle.snapshots" "$APP/Contents/Info.plist"
codesign -f -s - --deep "$APP" >/dev/null 2>&1
timeout 60 "$APP/Contents/MacOS/Settle" --snapshots 2>&1 | grep -E "snapshots written" || echo "snapshot run failed"
ls "$HOME/Library/Application Support/Settle/snapshots/"
