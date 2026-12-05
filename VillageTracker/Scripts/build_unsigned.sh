#!/bin/bash
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$PROJECT_ROOT"
mkdir -p build dist
python3 VillageTracker/Scripts/generate_project.py
xcodebuild -project VillageTracker.xcodeproj -scheme VillageTracker \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath build/Device -jobs 2 CODE_SIGNING_ALLOWED=NO build
python3 VillageTracker/Scripts/package_ipa.py
