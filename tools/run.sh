#!/bin/sh
# Build the current code and (re)start Settle.   Usage: sh tools/run.sh
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DD="$ROOT/.build-run"
xcodebuild -project "$ROOT/App/Settle.xcodeproj" -scheme Settle -configuration Debug -derivedDataPath "$DD" build 2>&1 | grep -E "error:|BUILD (SUCCEEDED|FAILED)"
pkill -x Settle || true   # quit the running copy (this script is Kuba's restart button)
sleep 1
open "$DD/Build/Products/Debug/Settle.app"
