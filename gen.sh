#!/usr/bin/env bash
# Regenerate LaDoublure.xcodeproj from project.yml (the .xcodeproj is gitignored).
# Requires XcodeGen: brew install xcodegen
set -euo pipefail
cd "$(dirname "$0")"
xcodegen generate
echo "Generated LaDoublure.xcodeproj — build with:"
echo "  xcodebuild -scheme LaDoublure -destination 'platform=iOS Simulator,name=iPhone 17' build"
