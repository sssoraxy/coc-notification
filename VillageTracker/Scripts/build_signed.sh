#!/bin/bash
set -euo pipefail
if [[ $# -lt 1 ]]; then
  printf 'Usage: bash VillageTracker/Scripts/build_signed.sh TEAM_ID [BUNDLE_ID] [APP_GROUP_ID]\n'
  exit 1
fi
PROJECT_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$PROJECT_ROOT"
TEAM_IDENTIFIER="$1"
BUNDLE_IDENTIFIER="${2:-com.raps.villagetracker}"
GROUP_IDENTIFIER="${3:-group.$BUNDLE_IDENTIFIER}"
mkdir -p build dist/signed
python3 VillageTracker/Scripts/generate_project.py
xcodebuild -project VillageTracker.xcodeproj -scheme VillageTracker -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/VillageTracker.xcarchive \
  -derivedDataPath build/Signed -jobs 2 -allowProvisioningUpdates \
  "DEVELOPMENT_TEAM=$TEAM_IDENTIFIER" "APP_BUNDLE_IDENTIFIER=$BUNDLE_IDENTIFIER" \
  "APP_GROUP_IDENTIFIER=$GROUP_IDENTIFIER" archive
python3 - "$TEAM_IDENTIFIER" <<'PY'
import plistlib,sys
with open('build/ExportOptions.plist','wb') as f:
    plistlib.dump({'method':'debugging','teamID':sys.argv[1],'signingStyle':'automatic','destination':'export'},f)
PY
xcodebuild -exportArchive -archivePath build/VillageTracker.xcarchive \
  -exportPath dist/signed -exportOptionsPlist build/ExportOptions.plist -allowProvisioningUpdates
