#!/usr/bin/env python3
"""Package the x86_64 simulator app separately from installable device IPAs."""
import hashlib
import plistlib
import re
import stat
import struct
import zipfile
from pathlib import Path

root = Path(__file__).resolve().parents[2]
app = root / "build/Simulator/Build/Products/Debug-iphonesimulator/VillageTracker.app"
config = dict(re.findall(r"^(\w+)\s*=\s*(.+)$", (root / "VillageTracker/Config/Shared.xcconfig").read_text(), re.MULTILINE))
for bundle in (app, app / "PlugIns/VillageTrackerWidget.appex"):
    info = plistlib.loads((bundle / "Info.plist").read_bytes())
    info_name = "App-Info.plist" if bundle == app else "Widget-Info.plist"
    expected = {
        "CFBundleShortVersionString": config["MARKETING_VERSION"].strip(),
        "CFBundleVersion": config["CURRENT_PROJECT_VERSION"].strip(),
        "CFBundleIdentifier": config["APP_BUNDLE_IDENTIFIER"].strip() + ("" if bundle == app else ".widget"),
        "AppGroupIdentifier": config["APP_GROUP_IDENTIFIER"].strip(),
        "CFBundleDisplayName": plistlib.loads((root / "VillageTracker/Config" / info_name).read_bytes())["CFBundleDisplayName"],
    }
    for key, value in expected.items():
        if info.get(key) != value:
            raise SystemExit(f"Stale simulator build: {bundle.name} {key} is {info.get(key)!r}, expected {value!r}. Rebuild before packaging.")
    if info.get("CFBundleSupportedPlatforms") != ["iPhoneSimulator"]:
        raise SystemExit(f"Not a simulator app: {bundle}")
    executable = bundle / info["CFBundleExecutable"]
    if struct.unpack("<II", executable.read_bytes()[:8]) != (0xFEEDFACF, 0x1000007):
        raise SystemExit(f"Expected x86_64 Mach-O executable: {bundle.name}")

info = plistlib.loads((app / "Info.plist").read_bytes())
destination = root / "dist/preview" / f"VillageTracker-{info['CFBundleShortVersionString']}-simulator-x86_64.app.zip"
destination.parent.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile(destination, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
    for path in sorted(app.rglob("*")):
        if path.is_file():
            archive.write(path, "VillageTracker.app/" + str(path.relative_to(app)))
with zipfile.ZipFile(destination) as archive:
    assert archive.testzip() is None
    for name in ("VillageTracker.app/VillageTracker", "VillageTracker.app/PlugIns/VillageTrackerWidget.appex/VillageTrackerWidget"):
        assert archive.getinfo(name).external_attr >> 16 & stat.S_IXUSR
checksum = hashlib.sha256(destination.read_bytes()).hexdigest()
(destination.parent / "SHA256SUMS.txt").write_text(f"{checksum}  {destination.name}\n")
print(f"{destination} ({destination.stat().st_size / 1024 / 1024:.2f} MiB)")
print("x86_64 iOS Simulator app. Extract and install with simctl; not an iPhone IPA.")
