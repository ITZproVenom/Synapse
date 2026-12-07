#!/usr/bin/env bash
# Verify one unsigned OpenMinis-derived arm64 app before locally packaging an IPA.
set -euo pipefail

if [ "$#" -ne 2 ]; then
    echo "Usage: $0 PATH_TO_APP OUTPUT_DIRECTORY" >&2
    exit 64
fi
app="$(cd "$1" && pwd -P)"
mkdir -p "$2"
out="$(cd "$2" && pwd -P)"
staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT

python3 - "$app" <<'PY'
import os
import pathlib
import plistlib
import subprocess
import sys

root = pathlib.Path(sys.argv[1])
bundles = [root] + [root / "PlugIns" / (name + ".appex") for name in (
    "MinisShare", "AgentWidgetExtension", "MinisFileProvider"
)]
def need(check, message):
    if not check:
        raise SystemExit(message)

def read_plist(bundle):
    with (bundle / "Info.plist").open("rb") as src:
        return plistlib.load(src)

bundle_id = read_plist(root)["CFBundleIdentifier"]
need(bool(bundle_id), "Missing app bundle identifier")
expected = os.environ.get("SYNAPSE_EXPECTED_BUNDLE_ID")
need(not expected or bundle_id == expected, f"Unexpected app bundle identifier: {bundle_id}")

for bundle in bundles:
    info = read_plist(bundle)
    executable = info["CFBundleExecutable"]
    need(bool(executable) and pathlib.Path(executable).name == executable, "Invalid executable name")
    if bundle != root:
        need(info["CFBundleIdentifier"].startswith(bundle_id + "."), f"Extension ID is not under app ID: {bundle.name}")
        need("NSExtension" in info, f"Missing extension metadata: {bundle.name}")
    path = bundle / executable
    need(path.is_file() and not path.is_symlink(), f"Missing or invalid executable: {path}")
    need(not (bundle / "embedded.mobileprovision").exists(), f"Unexpected provisioning profile: {bundle.name}")
    archs = subprocess.check_output(["xcrun", "lipo", "-archs", str(path)], text=True).split()
    need(archs == ["arm64"], f"Not thin arm64: {bundle.name}")
    build = subprocess.check_output(["xcrun", "vtool", "-show-build", str(path)], text=True)
    need(any(line.strip().split() == ["platform", "IOS"] for line in build.splitlines()), f"Not an iPhoneOS binary: {bundle.name}")

rootfs = root / "alpine-rootfs.zip"
need(rootfs.is_file() and rootfs.stat().st_size > 0, "Missing bundled Alpine rootfs")
display_name = read_plist(root).get("CFBundleDisplayName", bundle_id)
print(f"Verified {display_name}: arm64 iPhoneOS app, three extensions, Alpine rootfs")
PY

mkdir "$staging/Payload"
# Don't rename the inner .app or its executable, just the IPA filename.
ditto --norsrc "$app" "$staging/Payload/$(basename "$app")"
archive="$staging/Synapse-Minis-unsigned.ipa"
ditto -c -k --norsrc --keepParent "$staging/Payload" "$archive"
unzip -tq "$archive"
mv -f "$archive" "$out/Synapse-Minis-unsigned.ipa"
(
    cd "$out"
    shasum -a 256 Synapse-Minis-unsigned.ipa > Synapse-Minis-unsigned.ipa.sha256
    shasum -a 256 -c Synapse-Minis-unsigned.ipa.sha256
)
