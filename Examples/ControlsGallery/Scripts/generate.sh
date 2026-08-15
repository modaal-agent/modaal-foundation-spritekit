#!/bin/bash
# Produces ControlsGallery.xcodeproj (gitignored) from xcodegen.yml.
# Prerequisite: brew install xcodegen
set -euo pipefail

cd "$(dirname "$0")/.."

xcodegen generate --spec xcodegen.yml
