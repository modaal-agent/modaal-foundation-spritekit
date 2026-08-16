#!/bin/bash
# Runs every suite against an available iOS Simulator.
#
# The suites use Quick and Nimble, which need a simulator host, so this is
# `xcodebuild test` rather than `swift test`. CI runs this same file.
#
# Set TEST_DESTINATION to override the auto-picked simulator, e.g.
#   TEST_DESTINATION='platform=iOS Simulator,name=iPhone 17 Pro' Scripts/test.sh
# Any further arguments are passed through to xcodebuild.
set -euo pipefail

cd "$(dirname "$0")/.."

DESTINATION="$(Scripts/pick-simulator.sh)"
echo "Test destination: $DESTINATION"

xcodebuild test \
  -scheme ModaalFoundationSpriteKit-Package \
  -destination "$DESTINATION" \
  "$@"
