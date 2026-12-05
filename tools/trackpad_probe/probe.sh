#!/bin/sh
# Live trackpad probe for the Settle demo laptop (MacBook with Force Touch trackpad, App Sandbox OFF).
# Prints the enumerated multitouch devices (Touch Bar skipped, trackpad selected), one line per
# contact frame (session time, finger count, raw pressure, normalised), a 1 Hz status line and a
# summary, for ~30 s. Rest two fingers on the trackpad while it runs, then lift.
#
# Usage:  sh tools/trackpad_probe/probe.sh     (log also written to tools/out/trackpad_probe.log)
#
# Builds only the SettleTrackpad test target (so other modules' in-progress code cannot block it)
# and runs the env-gated live probe test directly.
set -e
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$ROOT/tools/out"
cd "$ROOT/Packages/SettleKit"
swift build --target SettleTrackpadTests --scratch-path .build-trackpad
cd .build-trackpad/out/Products/Debug
SETTLE_TRACKPAD_PROBE=1 xcrun xctest -XCTest SettleTrackpadTests.SettleTrackpadLiveProbe/testLiveProbe SettleTrackpadTests.xctest 2>&1 | tee "$ROOT/tools/out/trackpad_probe.log"
