import json
import sys
from pathlib import Path
from androguard.core.apk import APK

GITHUB_USER = "kelevraarms"
GITHUB_REPO = "gryffon-tv-ota"
RELEASE_TAG = "v1.0.0"

PRIORITY_APPS = {
    "clipbox": "Clipbox",
    "ak47": "AK47",
    "falcon": "Falcon Cast",
    "spotify": "Spotify",
    "tvbro": "TV Bro",
    "nordvpn": "NordVPN",
    "downloader": "Downloader",
    "vlc": "VLC",
    "nextplayer": "Next Player",
}

def build_release_url(filename: str) -> str:
    return f"https://github.com/{GITHUB_USER}/{GITHUB_REPO}/releases/download/{RELEASE_TAG}/{filename}"

def scan_apks(folder_path: str):
    apk_dir = Path(folder_path)
    if not apk_dir.is_dir():
        print(f"Error: Directory '{folder_path}' does not exist.")
        sys.exit(1)

    manifest = {
        "launcher": {
            "name": "Gryffon TV Launcher",
            "versionCode": 1,
            "versionName": "1.0",
            "packageName": "com.gryffontv.launcher",
            "apkUrl": build_release_url("GryffonTV-Launcher.apk")
        },
        "bootAnimation": {
            "version": 1,
            "zipUrl": build_release_url("bootanimation.zip")
        },
        "apps": []
    }

    extracted_apps = []

    for file in sorted(apk_dir.glob("*.apk")):
        try:
            apk = APK(str(file))
            pkg_name = apk.get_package()
            ver_code = int(apk.get_androidversion_code() or 1)
            ver_name = apk.get_androidversion_name() or "1.0"
            app_label = apk.get_app_name() or file.stem

            lower_stem = file.stem.lower()
            for key, clean_name in PRIORITY_APPS.items():
                if key in lower_stem or key in pkg_name.lower():
                    app_label = clean_name
                    break

            entry = {
                "name": app_label,
                "packageName": pkg_name,
                "versionCode": ver_code,
                "versionName": ver_name,
                "apkUrl": build_release_url(file.name)
            }

            if pkg_name == "com.gryffontv.launcher":
                manifest["launcher"] = entry
            else:
                extracted_apps.append(entry)

            print(f"[OK] {file.name} -> {pkg_name} (v{ver_name} / code {ver_code})")

        except Exception as e:
            print(f"[FAIL] Could not parse {file.name}: {e}")

    priority_keys = list(PRIORITY_APPS.values())
    extracted_apps.sort(
        key=lambda x: priority_keys.index(x["name"]) if x["name"] in priority_keys else 999
    )
    manifest["apps"] = extracted_apps

    output_file = apk_dir / "manifest.json"
    with open(output_file, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)

    print(f"\nManifest successfully generated at: {output_file}")

if __name__ == "__main__":
    target_dir = sys.argv[1] if len(sys.argv) > 1 else "."
    scan_apks(target_dir)