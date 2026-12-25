#!/bin/bash
# The gallery's one-command gate, and what CI runs: generate the project,
# build the app and run its UI tests, then test the GalleryMain package (unit
# specs plus the screenshot comparisons against the committed reference PNGs).
#
# Screenshot record mode — rewrites the committed references and *fails* the
# run, so a recording run is never mistaken for a passing one:
#   TEST_RUNNER_RECORD_SCREENSHOTS=1 Scripts/test.sh
#
# Set TEST_DESTINATION to override the auto-picked simulator. Any further
# arguments are passed through to the package's test invocation.
set -euo pipefail

cd "$(dirname "$0")/.."

DESTINATION="$(../../Scripts/pick-simulator.sh)"
echo "Test destination: $DESTINATION"

Scripts/generate.sh

# Signed to run locally: a UI test's runner does not launch unsigned.
xcodebuild test \
  -project ControlsGallery.xcodeproj \
  -scheme ControlsGallery \
  -destination "$DESTINATION" \
  CODE_SIGN_IDENTITY=-

cd Libraries/GalleryMain
xcodebuild test \
  -scheme GalleryMain \
  -destination "$DESTINATION" \
  "$@"
