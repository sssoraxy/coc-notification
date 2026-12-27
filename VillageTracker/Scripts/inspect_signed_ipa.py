#!/usr/bin/env python3
"""Read-only signing diagnostics for this project's thin arm64 device IPAs.

This is a debugging tool, not an iOS installation validator. It checks local
signatures and compares selected provisioning fields. CMS checks use -noverify:
they verify signed bytes, not Apple trust, revocation, or device eligibility.
No private keys, device identifiers, or profile names are written to the report.
"""
import argparse
import hashlib
import json
import plistlib
import stat
import struct
import subprocess
import tempfile
import zipfile
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo


GROUPS = "com.apple.security.application-groups"
APP_ID = "application-identifier"
TEAM = "com.apple.developer.team-identifier"


def run(*args, data=None):
    return subprocess.run(args, input=data, capture_output=True, timeout=30)


def signature_blobs(data):
    if data[:4] != b"\xcf\xfa\xed\xfe":
        raise ValueError("Only thin little-endian Mach-O 64 device builds are supported")
    pos = 32
    for _ in range(struct.unpack_from("<I", data, 16)[0]):
        command, size = struct.unpack_from("<II", data, pos)
        if size < 8 or pos + size > len(data):
            raise ValueError("Invalid Mach-O load command")
        if command == 0x1D:
            offset, size = struct.unpack_from("<II", data, pos + 8)
            signature = data[offset:offset + size]
            break
        pos += size
    else:
        raise ValueError("Missing LC_CODE_SIGNATURE")
    magic, size, count = struct.unpack_from(">III", signature)
    if magic != 0xFADE0CC0 or size > len(signature) or 12 + count * 8 > size:
        raise ValueError("Invalid signature container")
    blobs = {}
    for i in range(count):
        slot, offset = struct.unpack_from(">II", signature, 12 + i * 8)
        _, length = struct.unpack_from(">II", signature, offset)
        if length < 8 or offset + length > size or slot in blobs:
            raise ValueError("Invalid signature slot")
        blobs[slot] = signature[offset:offset + length]
    return blobs


def der_nodes(data):
    """Decode bounded TLVs for diagnostics; do not judge Apple's DER policy."""
    pos = 0
    nodes = []
    while pos < len(data):
        tag, length = data[pos:pos + 2]
        pos += 2
        if length & 0x80:
            count = length & 0x7F
            if not count or count > 4 or pos + count > len(data):
                raise ValueError("Unsupported DER length")
            length = int.from_bytes(data[pos:pos + count], "big")
            pos += count
        if tag & 0x1F == 0x1F or pos + length > len(data):
            raise ValueError("Unsupported or truncated DER value")
        body = data[pos:pos + length]
        nodes.append((tag, der_nodes(body) if tag & 0x20 else body))
        pos += length
    return nodes


def der_value(node):
    tag, body = node
    if tag & 0x20:
        return [der_value(child) for child in body]
    if tag in (0x0C, 0x13, 0x16, 0x17, 0x18):
        return body.decode()
    if tag == 0x01:
        return body != b"\x00"
    if tag == 0x02:
        return int.from_bytes(body, "big")
    return body.hex()


def der_fields(nodes):
    result = {}
    for tag, body in nodes:
        if tag & 0x20:
            if tag == 0x30 and len(body) == 2 and body[0][0] == 0x0C:
                result[der_value(body[0])] = der_value(body[1])
            result.update(der_fields(body))
    return result


def code_hashes(data, blobs, bundle):
    reports = []
    for slot, cd in blobs.items():
        if slot != 0 and not 0x1000 <= slot < 0x1005:
            continue
        _, _, _, _, offset, _, special, count, limit = struct.unpack_from(">9I", cd)
        size, kind, _, page = struct.unpack_from(">4B", cd, 36)
        algorithm = {1: "sha1", 2: "sha256", 3: "sha256", 4: "sha384"}[kind]
        if page > 30 or limit > len(data) or offset + count * size > len(cd) or offset < special * size:
            raise ValueError("Unsupported code directory bounds")
        def digest(value):
            return hashlib.new(algorithm, value).digest()[:size]
        mismatches = sum(
            digest(data[i * (1 << page):min((i + 1) * (1 << page), limit)])
            != cd[offset + i * size:offset + (i + 1) * size]
            for i in range(count)
        )
        specials = {}
        for index, value in ((1, (bundle / "Info.plist").read_bytes()),
                             (2, blobs.get(2)),
                             (3, (bundle / "_CodeSignature/CodeResources").read_bytes()),
                             (5, blobs.get(5)), (7, blobs.get(7))):
            if index <= special:
                stored = cd[offset - index * size:offset - (index - 1) * size]
                specials[str(index)] = digest(value) == stored if value is not None else not any(stored)
        reports.append({"algorithm": algorithm, "code_pages": count,
                        "mismatched_pages": mismatches, "special_slot_hashes_match": specials})
    return reports


def inspect_bundle(bundle, scratch):
    info = plistlib.loads((bundle / "Info.plist").read_bytes())
    executable = info["CFBundleExecutable"]
    if Path(executable).name != executable:
        raise ValueError("Invalid executable path")
    data = (bundle / executable).read_bytes()
    blobs = signature_blobs(data)
    entitlements = plistlib.loads(blobs[5][8:]) if 5 in blobs else {}
    der_entitlements = der_fields(der_nodes(blobs[7][8:])) if 7 in blobs else None
    verify = run("/usr/bin/codesign", "--verify", "--strict", "--verbose=4", str(bundle))
    display = run("/usr/bin/codesign", "--display", "--entitlements", "-", "--xml", str(bundle))
    result = {
        "bundle": bundle.name, "bundle_id": info["CFBundleIdentifier"],
        "version": info["CFBundleShortVersionString"], "build": info["CFBundleVersion"],
        "configured_app_group": info.get("AppGroupIdentifier"),
        "xml_entitlements": entitlements, "der_entitlements": der_entitlements,
        "entitlement_values_agree": entitlements == der_entitlements,
        "codesign_verify_exit": verify.returncode,
        "codesign_verify_diagnostic": verify.stderr.decode(errors="replace").replace(str(scratch), "<temporary>"),
        "codesign_entitlements_diagnostic": display.stderr.decode(errors="replace").replace(str(scratch), "<temporary>"),
        "code_directory_checks": code_hashes(data, blobs, bundle),
        "issues": [],
    }
    issues = result["issues"]
    if verify.returncode:
        issues.append("local_codesign_verification_failed")
    if not entitlements.get(APP_ID):
        issues.append("missing_application_identifier_entitlement")
    if not entitlements.get(TEAM):
        issues.append("missing_team_identifier_entitlement")
    profile_path = bundle / "embedded.mobileprovision"
    if not profile_path.exists():
        result["profile"] = None
        issues.append("no_installation_provisioning_profile")
        return result
    cms = run("/usr/bin/openssl", "cms", "-verify", "-noverify", "-inform", "DER", "-in", str(profile_path))
    if cms.returncode:
        raise ValueError("Profile CMS content verification failed")
    profile = plistlib.loads(cms.stdout)
    allowed = profile["Entitlements"]
    binary_fields = {}
    if "DER-Encoded-Profile" in profile:
        binary = run("/usr/bin/openssl", "cms", "-verify", "-noverify", "-inform", "DER", data=profile["DER-Encoded-Profile"])
        if binary.returncode:
            raise ValueError("DER profile CMS content verification failed")
        binary_fields = der_fields(der_nodes(binary.stdout))
    selected = [APP_ID, GROUPS, TEAM]
    fields_match = all(allowed.get(key) == binary_fields.get(key) for key in selected) if binary_fields else None
    def date_text(value):
        return value.replace(tzinfo=ZoneInfo("UTC")).astimezone(ZoneInfo("Asia/Shanghai")).isoformat()
    result["profile"] = {
        "sha256": hashlib.sha256(profile_path.read_bytes()).hexdigest(),
        "cms_content_integrity": True, "der_cms_content_integrity": bool(binary_fields),
        "xml_identity_and_groups": {key: allowed.get(key) for key in selected},
        "der_identity_and_groups": {key: binary_fields.get(key) for key in selected},
        "xml_der_identity_and_groups_agree": fields_match,
        "distribution_type": binary_fields.get("ProfileDistributionType"),
        "provisioned_device_count": len(profile.get("ProvisionedDevices", [])),
        "provisions_all_devices": profile.get("ProvisionsAllDevices", False),
        "created_at": date_text(profile["CreationDate"]),
        "expires_at": date_text(profile["ExpirationDate"]),
    }
    if fields_match is False:
        issues.append("profile_xml_der_fields_disagree")
    effective = binary_fields if binary_fields else allowed
    expected_ids = [prefix + "." + info["CFBundleIdentifier"] for prefix in profile["ApplicationIdentifierPrefix"]]
    allowed_id = effective.get(APP_ID, "")
    def allows(value):
        return value == allowed_id or (allowed_id.endswith("*") and value.startswith(allowed_id[:-1]))
    if not any(allows(value) for value in expected_ids):
        issues.append("profile_does_not_authorize_bundle_identifier")
    if entitlements.get(APP_ID) and entitlements[APP_ID] not in expected_ids:
        issues.append("signed_application_identifier_disagrees_with_bundle")
    if entitlements.get(TEAM) and entitlements[TEAM] != effective.get(TEAM):
        issues.append("signed_team_identifier_disagrees_with_profile")
    unauthorized = sorted(set(entitlements.get(GROUPS, [])) - set(effective.get(GROUPS, [])))
    result["unauthorized_app_groups"] = unauthorized
    if unauthorized:
        issues.append("signed_app_group_not_authorized_by_profile")
    configured_group = info.get("AppGroupIdentifier")
    if configured_group and configured_group not in entitlements.get(GROUPS, []):
        issues.append("configured_app_group_missing_from_signature")
    if info.get("AppGroupIdentifier") not in effective.get(GROUPS, []):
        issues.append("configured_app_group_not_authorized_by_profile")
    # A matching content signature does not establish certificate trust.
    if 65536 in blobs and len(blobs[65536]) > 8:
        signature = scratch / (bundle.name + ".cms")
        content = scratch / (bundle.name + ".codedirectory")
        signer = scratch / (bundle.name + ".signer.pem")
        signature.write_bytes(blobs[65536][8:])
        content.write_bytes(blobs[0])
        signed = run("/usr/bin/openssl", "cms", "-verify", "-noverify", "-binary", "-inform", "DER",
                     "-in", str(signature), "-content", str(content), "-signer", str(signer))
        result["code_cms_content_integrity"] = signed.returncode == 0
        if signed.returncode == 0:
            cert = run("/usr/bin/openssl", "x509", "-in", str(signer), "-outform", "DER")
            fingerprint = hashlib.sha256(cert.stdout).hexdigest()
            result["signer_certificate_in_profile"] = cert.returncode == 0 and any(
                fingerprint == hashlib.sha256(value).hexdigest() for value in profile["DeveloperCertificates"])
            result["signer_certificate_dates"] = run("/usr/bin/openssl", "x509", "-in", str(signer), "-noout", "-dates").stdout.decode().strip()
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipa", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--fail-on-issues", action="store_true", help="Return failure when the selected signing checks find issues.")
    args = parser.parse_args()
    report = {"ipa": args.ipa.name, "sha256": hashlib.sha256(args.ipa.read_bytes()).hexdigest(),
              "inspected_at": datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(),
              "installation_verified": False,
              "limitations": ["Certificate trust and revocation not checked", "Target device membership not checked",
                              "Selected identity and App Group fields only; not a complete entitlement validator",
                              "Local codesign results are not an iPhone installation test"]}
    with tempfile.TemporaryDirectory(prefix="villagetracker-signing-") as temporary:
        scratch = Path(temporary)
        with zipfile.ZipFile(args.ipa) as archive:
            bad = archive.testzip()
            if bad:
                raise ValueError("ZIP CRC failed: " + bad)
            for item in archive.infolist():
                path = (scratch / item.filename).resolve()
                if not path.is_relative_to(scratch.resolve()) or stat.S_ISLNK(item.external_attr >> 16):
                    raise ValueError("Unsafe archive entry")
                archive.extract(item, scratch)
                if path.is_file():
                    path.chmod((item.external_attr >> 16) & 0o777 or 0o644)
        report["zip_crc_verified"] = True
        apps = sorted((scratch / "Payload").glob("*.app"))
        if len(apps) != 1:
            raise ValueError("Expected exactly one main application")
        bundles = [apps[0], *sorted((apps[0] / "PlugIns").glob("*.appex"))]
        report["bundles"] = [inspect_bundle(bundle, scratch) for bundle in bundles]
        report["bundle_relationship_issues"] = []
        if len(bundles) != 2:
            report["bundle_relationship_issues"].append("expected_one_widget_extension")
        else:
            app_info = plistlib.loads((bundles[0] / "Info.plist").read_bytes())
            widget_info = plistlib.loads((bundles[1] / "Info.plist").read_bytes())
            if widget_info["CFBundleIdentifier"] != app_info["CFBundleIdentifier"] + ".widget":
                report["bundle_relationship_issues"].append("widget_bundle_identifier_does_not_match_app")
            if widget_info.get("AppGroupIdentifier") != app_info.get("AppGroupIdentifier"):
                report["bundle_relationship_issues"].append("app_and_widget_configure_different_app_groups")
            app_profile = report["bundles"][0].get("profile") or {}
            widget_profile = report["bundles"][1].get("profile") or {}
            app_team = (app_profile.get("xml_identity_and_groups") or {}).get(TEAM)
            widget_team = (widget_profile.get("xml_identity_and_groups") or {}).get(TEAM)
            if app_team and widget_team and app_team != widget_team:
                report["bundle_relationship_issues"].append("app_and_widget_use_different_teams")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
    print(f"Saved diagnostic report: {args.output}")
    for bundle in report["bundles"]:
        print(bundle["bundle"], ", ".join(bundle["issues"]) or "No issues in selected checks")
    if report.get("bundle_relationship_issues"):
        print("Bundle relationship:", ", ".join(report["bundle_relationship_issues"]))
    if args.fail_on_issues and (report.get("bundle_relationship_issues") or any(bundle["issues"] for bundle in report["bundles"])):
        raise SystemExit("Signed IPA failed App ID, App Group, identity, or provisioning checks")


if __name__ == "__main__":
    main()
