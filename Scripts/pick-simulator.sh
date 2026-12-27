#!/bin/bash
# Prints an `xcodebuild -destination` string for an available iOS Simulator:
# the newest installed iOS runtime's first available iPhone, picked by UDID
# rather than by name so it keeps working as Xcode's device set changes
# between releases.
#
# `TEST_DESTINATION`, when set, is printed as-is instead, e.g.
#   TEST_DESTINATION='platform=iOS Simulator,name=iPhone 17 Pro'
#
# Used by Scripts/test.sh and Examples/ControlsGallery/Scripts/test.sh.
set -euo pipefail

if [ -n "${TEST_DESTINATION:-}" ]; then
  echo "$TEST_DESTINATION"
  exit 0
fi

UDID="$(xcrun simctl list devices available --json | python3 -c '
import itertools, json, sys

best = None
for runtime, devices in json.load(sys.stdin)["devices"].items():
    if ".SimRuntime.iOS-" not in runtime:
        continue
    # A runtime made for one device goes on after the version: "27-2-iPhone19-4".
    parts = runtime.rsplit("iOS-", 1)[1].split("-")
    version = tuple(int(part) for part in itertools.takewhile(str.isdigit, parts))
    for device in devices:
        if device.get("isAvailable") and device["name"].startswith("iPhone"):
            if best is None or version > best[0]:
                best = (version, device["udid"])
            break
print(best[1] if best else "")
')"

if [ -z "$UDID" ]; then
  echo "No available iOS simulator. Install one from Xcode > Settings > Components." >&2
  exit 1
fi

echo "platform=iOS Simulator,id=$UDID"
