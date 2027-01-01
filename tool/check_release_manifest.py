#!/usr/bin/env python3
"""Fails when the merged release manifest and the lists below differ (S430, S431).

Plugins add permissions and components of their own, so this reads what the build
made, not the manifest in the repo. Build a release first, then run:

  (cd apps/mobile && flutter build appbundle --release)
  python3 tool/check_release_manifest.py

In CI it runs after the build in check-android-release.yml.
"""

import sys
import xml.etree.ElementTree as ET
from pathlib import Path

APP = "org.rsapps.rewizyta"

# S430: each permission the app asks for, and why.
PERMISSIONS = {
    "android.permission.INTERNET": "sync, error reports, analytics and the platform geocoder",
    "android.permission.READ_CONTACTS": "picking and importing contacts; the caller card for a saved number",
    "android.permission.SYSTEM_ALERT_WINDOW": "the caller card is an overlay window",
    "android.permission.ACCESS_NETWORK_STATE": "connectivity_plus: sync when the network is back",
    "android.permission.WAKE_LOCK": "WorkManager: finish a background sync",
    "android.permission.RECEIVE_BOOT_COMPLETED": "WorkManager: keep the background sync after a restart",
    f"{APP}.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION": "androidx.core: keeps other apps out of receivers registered in code",
}

# Each permission the app declares, and who can hold it.
DECLARED = {f"{APP}.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION": "signature"}  # only apps signed with our key

# S431: each component another app can reach, and the permission it needs for that.
EXPORTED = {
    f"activity {APP}.MainActivity": None,  # the launcher starts it
    f"activity {APP}.PostCallActivity": "android.permission.BIND_SCREENING_SERVICE",
    f"service {APP}.CallerCardService": "android.permission.BIND_SCREENING_SERVICE",
    "service androidx.work.impl.background.systemjob.SystemJobService": "android.permission.BIND_JOB_SERVICE",
    "receiver androidx.work.impl.diagnostics.DiagnosticsReceiver": "android.permission.DUMP",
    "receiver androidx.profileinstaller.ProfileInstallReceiver": "android.permission.DUMP",
}

# S431: what no cloud backup and no transfer to another phone, iPhone included, may take.
BACKUP_DOMAINS = {
    prefix + domain
    for prefix in ("", "device_")
    for domain in ("root", "file", "database", "sharedpref")
} | {"external"}

MOBILE = Path(__file__).resolve().parent.parent / "apps/mobile"
MANIFEST = MOBILE / "build/app/intermediates/merged_manifests/release/processReleaseManifest/AndroidManifest.xml"
BACKUP_RULES = MOBILE / "android/app/src/main/res/xml/data_extraction_rules.xml"
ANDROID = "{http://schemas.android.com/apk/res/android}"


def compare(what, found, listed):
    return [f"{what} not on the list: {item}" for item in sorted(found - listed)] + [
        f"{what} on the list, not in the manifest: {item}" for item in sorted(listed - found)
    ]


def main():
    if not MANIFEST.is_file():
        sys.exit(f"{MANIFEST} is missing: build a release first")
    root = ET.parse(MANIFEST).getroot()
    application = root.find("application")

    permissions = {
        element.get(ANDROID + "name")
        for element in root
        if element.tag.startswith("uses-permission")
    }
    declared = {
        f"{element.get(ANDROID + 'name')}, {element.get(ANDROID + 'protectionLevel', 'normal')}"
        for element in root.iter("permission")
    }

    exported = set()
    for element in application:
        if element.tag not in ("activity", "activity-alias", "service", "receiver", "provider"):
            continue
        # Without the attribute a component with an intent filter is exported.
        default = "false" if element.find("intent-filter") is None else "true"
        if element.get(ANDROID + "exported", default) != "false":
            guard = element.get(ANDROID + "permission")
            for name in ("readPermission", "writePermission"):
                if element.get(ANDROID + name):
                    guard = f"{guard}, {name} {element.get(ANDROID + name)}"
            exported.add(f"{element.tag} {element.get(ANDROID + 'name')}, guarded by {guard}")

    problems = compare("permission", permissions, set(PERMISSIONS))
    problems += compare("declared permission", declared, {f"{name}, {level}" for name, level in DECLARED.items()})
    problems += compare(
        "exported component", exported, {f"{name}, guarded by {guard}" for name, guard in EXPORTED.items()}
    )

    if application.get(ANDROID + "allowBackup") != "false":
        problems.append("android:allowBackup is not false")
    if application.get(ANDROID + "dataExtractionRules") != "@xml/data_extraction_rules":
        problems.append("android:dataExtractionRules is not @xml/data_extraction_rules")
    # A copy in another source set or for some Android versions would replace this one.
    if list(MOBILE.glob("android/app/src/**/data_extraction_rules.xml")) != [BACKUP_RULES]:
        problems.append(f"{BACKUP_RULES.name}: expected one copy, in src/main/res/xml")
    rules = ET.parse(BACKUP_RULES).getroot()
    for section in ("cloud-backup", "device-transfer", "cross-platform-transfer[@platform='ios']"):
        entries = rules.findall(f"{section}/*")
        excluded = {e.get("domain") for e in entries if e.tag == "exclude" and e.get("path") == "."}
        if excluded != BACKUP_DOMAINS or any(e.tag != "exclude" for e in entries):
            problems.append(f"{BACKUP_RULES.name}: {section} does not exclude every domain")

    if problems:
        sys.exit("\n".join(problems))
    print(f"{len(permissions)} permissions and {len(exported)} exported components, as listed")


if __name__ == "__main__":
    main()
