#!/bin/sh
# Build the app and render every screen state to PNG (no screen permission needed).
# Output: ~/Library/Application Support/Settle/snapshots/  Usage: sh tools/snapshots.sh [derivedDataPath]
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DD="${1:-$ROOT/.build-snapshots}"
xcodebuild -project "$ROOT/App/Settle.xcodeproj" -scheme Settle -configuration Debug -derivedDataPath "$DD" build 2>&1 | grep -E "error:|BUILD (SUCCEEDED|FAILED)"
timeout 60 "$DD/Build/Products/Debug/Settle.app/Contents/MacOS/Settle" --snapshots 2>&1 | grep -E "snapshots written" || true
ls "$HOME/Library/Application Support/Settle/snapshots/"
