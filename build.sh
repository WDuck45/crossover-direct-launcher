#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_PATH="$SCRIPT_DIR/CrossOver Direct Launcher.app"
PLIST_PATH="$APP_PATH/Contents/Info.plist"

rm -rf "$APP_PATH"
osacompile -o "$APP_PATH" "$SCRIPT_DIR/launcher.applescript"

/usr/bin/python3 - "$PLIST_PATH" <<'PYEOF'
import plistlib
import sys

plist_path = sys.argv[1]
with open(plist_path, "rb") as f:
    data = plistlib.load(f)

data["CFBundleDisplayName"] = "CrossOver Direct Launcher"
data["CFBundleIdentifier"] = "com.macos.crossover-direct-launcher"
data["CFBundleName"] = "CrossOver Direct Launcher"
data["CFBundleShortVersionString"] = "1.0"
data["CFBundleVersion"] = "1"
data["CFBundleDocumentTypes"] = [
    {
        "CFBundleTypeExtensions": ["exe", "EXE"],
        "CFBundleTypeName": "Windows Executable",
        "CFBundleTypeRole": "Viewer",
        "LSHandlerRank": "Alternate",
        "LSItemContentTypes": ["com.microsoft.windows-executable"],
    }
]
data["UTImportedTypeDeclarations"] = [
    {
        "UTTypeConformsTo": ["public.data", "public.executable"],
        "UTTypeDescription": "Windows Executable",
        "UTTypeIdentifier": "com.microsoft.windows-executable",
        "UTTypeTagSpecification": {
            "public.filename-extension": ["exe", "EXE"],
        },
    }
]

with open(plist_path, "wb") as f:
    plistlib.dump(data, f)
PYEOF

plutil -lint "$PLIST_PATH"
codesign --force --deep --sign - "$APP_PATH"
echo "Built: $APP_PATH"
