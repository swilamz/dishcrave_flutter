"""Register the Firebase Auth emulator callback in an isolated iOS demo copy."""
import plistlib
import sys
from pathlib import Path

runner = Path(sys.argv[1]) / "ios/Runner"
config = plistlib.loads((runner / "GoogleService-Info.plist").read_bytes())
if (config.get("PROJECT_ID") != "demo-dishcrave"
        or not config.get("BUNDLE_ID", "").endswith(".demo")
        or config.get("CLIENT_ID")):
    sys.exit("Expected a demo-dishcrave iOS copy without production OAuth.")
scheme = "app-" + config["GOOGLE_APP_ID"].replace(":", "-")
for filename in ("Info.plist", "Info-Profile.plist", "Info-Debug.plist"):
    path = runner / filename
    info = plistlib.loads(path.read_bytes())
    entries = info.setdefault("CFBundleURLTypes", [])
    if not any(scheme in entry.get("CFBundleURLSchemes", []) for entry in entries):
        entries.append({"CFBundleTypeRole": "Editor", "CFBundleURLSchemes": [scheme]})
        path.write_bytes(plistlib.dumps(info))
