#!/usr/bin/env python3
"""Validate the current device IPA against its build products and test logs."""
import argparse
import hashlib
import json
import os
import plistlib
import re
import stat
import subprocess
import tempfile
import zipfile
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

root = Path(__file__).resolve().parents[2]
parser = argparse.ArgumentParser(description="Validate the current device IPA.")
parser.add_argument("--sidestore", action="store_true", help="Validate the SideStore-compatible IPA variant.")
arguments = parser.parse_args()
config = {}
for line in (root / "VillageTracker/Config/Shared.xcconfig").read_text().splitlines():
    if "=" in line:
        key, value = line.split("=", 1)
        config[key.strip()] = value.strip()

version = config["MARKETING_VERSION"]
build = config["CURRENT_PROJECT_VERSION"]
log_suffix = f"v{version}-b{build}"
variant = "SideStore" if arguments.sidestore else "resign"
ipa_name = f"VillageTracker-{version}.ipa" if arguments.sidestore else f"VillageTracker-{version}-resign.ipa"
ipa = root / "dist" / ipa_name
build_log = root / "build" / f"device-build-{log_suffix}.log"
core_log = root / "build" / f"core-tests-{log_suffix}.log"
counts = re.findall(r"Executed (\d+) tests?, with (\d+) failures", core_log.read_text())
assert counts and int(counts[-1][0]) > 0 and int(counts[-1][1]) == 0
assert "Test Suite 'All tests' passed" in core_log.read_text()
source_app = root / "build/Device/Build/Products/Release-iphoneos/VillageTracker.app"

def run(*arguments):
    result = subprocess.run(arguments, capture_output=True, check=True)
    return result.stdout, result.stderr

assert "** BUILD SUCCEEDED **" in build_log.read_text()
report = {
    "ipa": ipa.name,
    "validated_at": datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(),
    "size_bytes": ipa.stat().st_size,
    "sha256": hashlib.sha256(ipa.read_bytes()).hexdigest(),
    "device_release_build": "succeeded",
    "build_log": str(build_log.relative_to(root)),
    "bundles": [],
    "core_tests_passed": int(counts[-1][0]),
    "core_tests_source": str(core_log.relative_to(root)),
    "signature_type": "ad-hoc; valid installation signing and provisioning profiles still required",
    "lc_sign_entitlements_file": "LCSign-AppGroups.plist",
    "real_device_test": "not performed",
    "widget_desktop_verified": None,
    "widget_desktop_test": "not assessed by static IPA validation",
}
checksum_lines = (root / "dist/SHA256SUMS.txt").read_text().splitlines()
assert f"{report['sha256']}  {ipa.name}" in checksum_lines
entitlements_file = plistlib.loads((root / "dist/LCSign-AppGroups.plist").read_bytes())
expected_group = [config["APP_GROUP_IDENTIFIER"]]
assert entitlements_file["com.apple.security.application-groups"] == expected_group

with tempfile.TemporaryDirectory(prefix=f"validate-ipa-b{build}-", dir=root / "build") as temporary:
    stage = Path(temporary)
    with zipfile.ZipFile(ipa) as archive:
        assert archive.testzip() is None
        catalogs = [name for name in archive.namelist() if name.endswith("/UpgradeIcons.plist")]
        assert catalogs == ["Payload/VillageTracker.app/UpgradeIcons.plist"], catalogs
        report["zip_crc_verified"] = True
        for item in archive.infolist():
            relative = Path(item.filename)
            assert not relative.is_absolute() and ".." not in relative.parts
            assert relative.parts[:2] == ("Payload", "VillageTracker.app")
            assert not stat.S_ISLNK(item.external_attr >> 16)
            archive.extract(item, stage)
            if not item.is_dir():
                os.chmod(stage / relative, stat.S_IMODE(item.external_attr >> 16))

    app = stage / "Payload/VillageTracker.app"
    assert (app / "UpgradeIcons.plist").read_bytes() == (source_app / "UpgradeIcons.plist").read_bytes()
    bundles = (app, app / "PlugIns/VillageTrackerWidget.appex")
    assert list((app / "PlugIns").glob("*.appex")) == [bundles[1]]
    assert not list(app.rglob("*.xctest"))
    assert not list(app.rglob("*.debug.dylib"))
    run("/usr/bin/codesign", "--verify", "--strict", "--deep", str(app))
    for index, bundle in enumerate(bundles):
        info = plistlib.loads((bundle / "Info.plist").read_bytes())
        expected_id = config["APP_BUNDLE_IDENTIFIER"] + (".widget" if index else "")
        assert info["CFBundleIdentifier"] == expected_id
        assert info["CFBundleDisplayName"] == "COC小助手"
        assert info["CFBundleShortVersionString"] == version
        assert info["CFBundleVersion"] == build
        assert info["MinimumOSVersion"] == config["IPHONEOS_DEPLOYMENT_TARGET"]
        assert info["CFBundleSupportedPlatforms"] == ["iPhoneOS"]
        assert info["AppGroupIdentifier"] == config["APP_GROUP_IDENTIFIER"]
        if index:
            assert info["NSExtension"]["NSExtensionPointIdentifier"] == "com.apple.widgetkit-extension"
        executable = bundle / info["CFBundleExecutable"]
        assert executable.stat().st_mode & stat.S_IXUSR
        architecture = run("/usr/bin/lipo", "-archs", str(executable))[0].decode().strip()
        assert architecture == "arm64"
        # Re-signing changes signature bytes but retains the linked binary UUID.
        # This catches packaging an older build with the same version number.
        built_executable = source_app / bundle.relative_to(app) / info["CFBundleExecutable"]
        uuid = run("/usr/bin/dwarfdump", "--uuid", str(executable))[0].decode().splitlines()[0].split()[1]
        built_uuid = run("/usr/bin/dwarfdump", "--uuid", str(built_executable))[0].decode().splitlines()[0].split()[1]
        assert uuid == built_uuid, f"Stale executable in IPA: {bundle.name}"
        build_version = run("/usr/bin/xcrun", "vtool", "-show-build", str(executable))[0].decode()
        assert "platform IOS\n" in build_version and "minos " + config["IPHONEOS_DEPLOYMENT_TARGET"] in build_version
        run("/usr/bin/codesign", "--verify", "--strict", str(bundle))
        entitlement_data = run("/usr/bin/codesign", "--display", "--entitlements", "-", "--xml", str(bundle))[0]
        entitlement = plistlib.loads(entitlement_data)
        assert entitlement["com.apple.security.application-groups"] == expected_group
        signature = run("/usr/bin/codesign", "--display", "--verbose=4", str(bundle))[1].decode()
        assert "Signature=adhoc" in signature
        assert not (bundle / "embedded.mobileprovision").exists()
        metadata = json.loads((bundle / "Metadata.appintents/extract.actionsdata").read_bytes())
        assert "VillageEntity" in metadata["entities"] and "VillageQuery" in metadata["queries"]
        intent = metadata["actions"]["VillageWidgetIntent"]
        parameters = {parameter["name"]: parameter for parameter in intent["parameters"]}
        assert parameters["account"]["isOptional"] and parameters["accountID"]["isOptional"]
        assert parameters["account"]["valueType"]["entity"]["wrapper"]["typeName"] == "VillageEntity"
        # AppIntents encodes String as primitive type 0. Input type order varies between targets.
        assert parameters["accountID"]["valueType"]["primitive"]["wrapper"]["typeIdentifier"] == 0
        summary = intent["actionConfiguration"]["actionSummary"]["wrapper"]["otherParameterIdentifiers"]
        assert sorted(summary) == ["accountID", "style", "theme"], (bundle.name, summary)
        assert set(summary) <= parameters.keys()
        binary = executable.read_bytes()
        for kind in (b"VillageTrackerCurrentV2", b"VillageTrackerConfiguredV2"):
            assert kind in binary, (bundle.name, kind)
        report["bundles"].append({
            "name": bundle.name,
            "display_name": info["CFBundleDisplayName"],
            "bundle_id": expected_id,
            "version": info["CFBundleShortVersionString"],
            "build": info["CFBundleVersion"],
            "minimum_ios": info["MinimumOSVersion"],
            "architecture": architecture,
            "matches_build_product_uuid": uuid,
            "macho_platform": "IOS",
            "executable_permission_verified": True,
            "signature_verified": True,
            "app_group": entitlement["com.apple.security.application-groups"][0],
            "widget_query_metadata": True,
        })

output = root / "build" / f"ipa-validation-{log_suffix}-{variant}.json"
output.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
print(json.dumps(report, ensure_ascii=False, indent=2))
