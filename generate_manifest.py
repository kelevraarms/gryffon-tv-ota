import hashlib
import json
import sys
from pathlib import Path
from androguard.core.apk import APK

GITHUB_USER = "kelevraarms"
GITHUB_REPO = "gryffon-tv-ota"
RELEASE_TAG = "v1.1.0"

# Core apps ordered by priority on the home dashboard and provisioning pipeline
PRIORITY_APPS = {
    "gryffonsports": "Gryffon Sports",
    "gryffonstudio": "Gryffon Studio",
    "crexify": "Crexify TV",
    "sportzx": "SportzX TV",
    "sportis": "SportzX TV",
    "youtube": "YouTube",
    "chrome": "Google Chrome",
    "firefox": "Firefox",
    "clipbox": "Clipbox",
    "spotify": "Spotify",
    "nordvpn": "NordVPN",
    "downloader": "Downloader",
    "vlc": "VLC",
    "nextplayer": "Next Player",
}

# Packages to remove during provisioning / OTA sync
REMOVED_PACKAGES = [
    "com.tvbro.app",
    "com.tvbro",
    "com.falconnew.live",
    "app.aksports.live",
]

# File/package stems excluded from core auto-install
EXCLUDED_KEYWORDS = ("tvbro", "falcon", "ak47", "aksports")

# Apps excluded from core auto-install and exposed as opt-in sideloads
OPTIONAL_KEYWORDS = ()


def build_release_url(filename: str) -> str:
    return f"https://github.com/{GITHUB_USER}/{GITHUB_REPO}/releases/download/{RELEASE_TAG}/{filename}"


def compute_sha256(file_path: Path) -> str:
    sha256 = hashlib.sha256()
    with open(file_path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            sha256.update(chunk)
    return sha256.hexdigest().upper()


def scan_apks(folder_path: str):
    apk_dir = Path(folder_path)
    if not apk_dir.is_dir():
        print(f"Error: Directory '{folder_path}' does not exist.")
        sys.exit(1)

    boot_zip = apk_dir / "bootanimation.zip"
    boot_entry = {
        "version": 1,
        "zipUrl": build_release_url("bootanimation.zip"),
    }
    if boot_zip.is_file():
        boot_entry["sha256"] = compute_sha256(boot_zip)

    manifest = {
        "manifestVersion": "1.1.0",
        "launcher": {
            "name": "Gryffon TV",
            "packageName": "com.gryffontv.launcher",
            "versionCode": 1,
            "versionName": "1.0",
            "apkUrl": build_release_url("GryffonTV-Launcher.apk"),
        },
        "bootAnimation": boot_entry,
        "removePackages": REMOVED_PACKAGES,
        "apps": [],
        "optionalApps": [],
    }

    core_apps = []
    optional_apps = []
    removed_pkg_set = {p.lower() for p in REMOVED_PACKAGES}

    for file in sorted(apk_dir.glob("*.apk")):
        try:
            apk = APK(str(file))
            pkg_name = apk.get_package() or ""
            ver_code = int(apk.get_androidversion_code() or 1)
            ver_name = apk.get_androidversion_name() or "1.0"
            app_label = apk.get_app_name() or file.stem
            sha256_hash = compute_sha256(file)

            lower_stem = file.stem.lower()
            lower_pkg = pkg_name.lower()

            if lower_pkg in removed_pkg_set or any(
                k in lower_stem or k in lower_pkg for k in EXCLUDED_KEYWORDS
            ):
                print(f"[SKIP/REMOVE] {file.name} -> {pkg_name}")
                continue

            is_optional = bool(OPTIONAL_KEYWORDS) and any(
                k in lower_stem or k in lower_pkg for k in OPTIONAL_KEYWORDS
            )

            for key, clean_name in PRIORITY_APPS.items():
                if key in lower_stem or key in lower_pkg:
                    app_label = clean_name
                    break

            entry = {
                "name": app_label,
                "packageName": pkg_name,
                "versionCode": ver_code,
                "versionName": ver_name,
                "apkUrl": build_release_url(file.name),
                "sha256": sha256_hash,
            }

            if pkg_name == "com.gryffontv.launcher":
                manifest["launcher"] = entry
                print(f"[LAUNCHER] {file.name} -> {pkg_name} (v{ver_name} / code {ver_code})")
            elif is_optional:
                entry["optional"] = True
                optional_apps.append(entry)
                print(f"[OPTIONAL] {file.name} -> {pkg_name} (v{ver_name} / code {ver_code})")
            else:
                core_apps.append(entry)
                print(f"[CORE]     {file.name} -> {pkg_name} (v{ver_name} / code {ver_code})")

        except Exception as e:
            print(f"[FAIL] Could not parse {file.name}: {e}")

    priority_keys = list(dict.fromkeys(PRIORITY_APPS.values()))
    core_apps.sort(
        key=lambda x: priority_keys.index(x["name"]) if x["name"] in priority_keys else 999
    )
    manifest["apps"] = core_apps
    manifest["optionalApps"] = optional_apps

    output_file = apk_dir / "manifest.json"
    with open(output_file, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)

    print(f"\nManifest v1.1.0 successfully generated at: {output_file}")


if __name__ == "__main__":
    target_dir = sys.argv[1] if len(sys.argv) > 1 else "."
    scan_apks(target_dir)