#!/bin/bash
set -euo pipefail
if [[ $# -lt 1 ]]; then
  printf 'Usage: bash VillageTracker/Scripts/build_signed.sh TEAM_ID [BUNDLE_ID] [APP_GROUP_ID] [EXPORT_METHOD]\n'
  exit 1
fi
PROJECT_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$PROJECT_ROOT"
TEAM_IDENTIFIER="$1"
BUNDLE_IDENTIFIER="${2:-com.raps.villagetracker}"
GROUP_IDENTIFIER="${3:-group.$BUNDLE_IDENTIFIER}"
EXPORT_METHOD="${4:-debugging}"
case "$EXPORT_METHOD" in
  debugging|enterprise|app-store-connect) ;;
  *) printf 'Unsupported export method: %s\n' "$EXPORT_METHOD" >&2; exit 2 ;;
esac
mkdir -p build dist/signed
python3 VillageTracker/Scripts/generate_project.py
xcodebuild -project VillageTracker.xcodeproj -scheme VillageTracker -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/VillageTracker.xcarchive \
  -derivedDataPath build/Signed -jobs 2 -allowProvisioningUpdates \
  "DEVELOPMENT_TEAM=$TEAM_IDENTIFIER" "APP_BUNDLE_IDENTIFIER=$BUNDLE_IDENTIFIER" \
  "APP_GROUP_IDENTIFIER=$GROUP_IDENTIFIER" archive
python3 - "$TEAM_IDENTIFIER" "$EXPORT_METHOD" <<'PY'
import plistlib,sys
with open('build/ExportOptions.plist','wb') as f:
    plistlib.dump({'method':sys.argv[2],'teamID':sys.argv[1],'signingStyle':'automatic','destination':'export'},f)
PY
xcodebuild -exportArchive -archivePath build/VillageTracker.xcarchive \
  -exportPath dist/signed -exportOptionsPlist build/ExportOptions.plist -allowProvisioningUpdates
FOUND_IPA=0
for IPA_PATH in dist/signed/*.ipa; do
  if [[ ! -f "$IPA_PATH" ]]; then
    continue
  fi
  FOUND_IPA=1
  python3 VillageTracker/Scripts/inspect_signed_ipa.py "$IPA_PATH" \
    --output build/signed-ipa-signing.json --fail-on-issues
done
if [[ "$FOUND_IPA" -eq 0 ]]; then
  printf 'Xcode did not export an IPA into dist/signed.\n' >&2
  exit 1
fi
