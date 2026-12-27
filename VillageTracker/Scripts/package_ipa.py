#!/usr/bin/env python3
"""Stage a device IPA with ad-hoc signatures so re-signers can retain App Groups.

The ad-hoc signature does not provision the app for an iPhone. Both bundles still
need a valid installation signature and profiles authorizing the same App Group.
"""
import argparse
import hashlib
import plistlib
import shutil
import stat
import subprocess
import tempfile
import zipfile
from pathlib import Path

root = Path(__file__).resolve().parents[2]
source_app = root / "build/Device/Build/Products/Release-iphoneos/VillageTracker.app"
extension_path = Path("PlugIns/VillageTrackerWidget.appex")
codesign = "/usr/bin/codesign"
parser = argparse.ArgumentParser(description="Package a device app for re-signing.")
parser.add_argument("--sidestore", action="store_true", help="Use the SideStore-compatible display name and IPA filename.")
arguments = parser.parse_args()


def bundle_info(bundle):
    info = plistlib.loads((bundle / "Info.plist").read_bytes())
    executable = bundle / info["CFBundleExecutable"]
    if not executable.is_file() or executable.stat().st_size < 1000:
        raise SystemExit(f"Missing executable: {executable}")
    if info.get("CFBundleSupportedPlatforms") != ["iPhoneOS"]:
        raise SystemExit(f"Not a device build: {bundle}")
    group = info.get("AppGroupIdentifier", "")
    if not group.startswith("group.") or "$" in group:
        raise SystemExit(f"Invalid App Group in {bundle.name}: {group}")
    return info


def run_codesign(*arguments):
    result = subprocess.run([codesign, *arguments], capture_output=True)
    if result.returncode:
        raise SystemExit(result.stderr.decode(errors="replace") or "codesign failed")
    return result


app_info = bundle_info(source_app)
widget_info = bundle_info(source_app / extension_path)
for key in ("AppGroupIdentifier", "CFBundleShortVersionString", "CFBundleVersion"):
    if app_info[key] != widget_info[key]:
        raise SystemExit(f"App and widget disagree on {key}")
if not widget_info["CFBundleIdentifier"].startswith(app_info["CFBundleIdentifier"] + "."):
    raise SystemExit("Widget bundle identifier must be nested under the app identifier")

version = app_info["CFBundleShortVersionString"]
variant = "SideStore" if arguments.sidestore else "resign"
filename = f"VillageTracker-{version}.ipa" if arguments.sidestore else f"VillageTracker-{version}-resign.ipa"
destination = root / "dist" / filename
destination.parent.mkdir(exist_ok=True)

with tempfile.TemporaryDirectory(prefix="ipa-stage-", dir=root / "build") as temporary:
    stage = Path(temporary)
    app = stage / "Payload/VillageTracker.app"
    shutil.copytree(source_app, app)
    if arguments.sidestore:
        for bundle in (app, app / extension_path):
            info_file = bundle / "Info.plist"
            info = plistlib.loads(info_file.read_bytes())
            info["CFBundleDisplayName"] = "VillageTracker"
            info_file.write_bytes(plistlib.dumps(info))
    entitlements_file = stage / "AppGroups.plist"
    entitlements = {"com.apple.security.application-groups": [app_info["AppGroupIdentifier"]]}
    entitlements_file.write_bytes(plistlib.dumps(entitlements))
    (destination.parent / "LCSign-AppGroups.plist").write_bytes(plistlib.dumps(entitlements))

    # Sign nested code first. Do not use recursive signing, which can replace
    # the widget's entitlement set with the main application's defaults.
    for bundle in (app / extension_path, app):
        run_codesign("--force", "--sign", "-", "--timestamp=none",
                     "--generate-entitlement-der", "--entitlements", str(entitlements_file), str(bundle))
        result = run_codesign("--display", "--entitlements", "-", "--xml", str(bundle))
        actual = plistlib.loads(result.stdout)
        if actual.get("com.apple.security.application-groups") != entitlements["com.apple.security.application-groups"]:
            raise SystemExit(f"App Group entitlement missing from {bundle.name}")
    run_codesign("--verify", "--strict", "--deep", str(app))

    candidate = stage / destination.name
    with zipfile.ZipFile(candidate, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for path in sorted(app.rglob("*")):
            if path.is_file():
                archive.write(path, "Payload/VillageTracker.app/" + str(path.relative_to(app)))
    with zipfile.ZipFile(candidate) as archive:
        bad = archive.testzip()
        if bad:
            raise SystemExit(f"Corrupt IPA entry: {bad}")
        for bundle in (app, app / extension_path):
            executable = bundle_info(bundle)["CFBundleExecutable"]
            name = str(bundle.relative_to(stage) / executable)
            if not archive.getinfo(name).external_attr >> 16 & stat.S_IXUSR:
                raise SystemExit(f"Executable bit lost: {name}")
    shutil.move(candidate, destination)

checksums = []
for path in sorted(destination.parent.glob("*.ipa")):
    checksum = hashlib.sha256(path.read_bytes()).hexdigest()
    checksums.append(f"{checksum}  {path.name}\n")
(destination.parent / "SHA256SUMS.txt").write_text("".join(checksums))
print(f"{destination} ({destination.stat().st_size / 1024 / 1024:.2f} MiB)")
print(f"App and widget have verified ad-hoc App Group entitlements: {app_info['AppGroupIdentifier']}")
print("Re-sign both bundles with matching, App Group-capable provisioning profiles before installing.")
