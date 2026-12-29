#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-1.0.0}"
BUILD_DIR="$ROOT_DIR/build"
STAGE_DIR="$BUILD_DIR/deb_stage"
DYLIB_OUT="$BUILD_DIR/WCHelper.dylib"
DEB_OUT="$BUILD_DIR/WCHelper-${VERSION}.deb"

trap 'rm -rf "$STAGE_DIR"' EXIT

SDK_PATH="$(xcrun --sdk iphoneos --show-sdk-path)"
echo "[1/3] Compiling arm64 WCHelper.dylib (SDK: $SDK_PATH)..."
mkdir -p "$BUILD_DIR"

xcrun --sdk iphoneos clang \
  -arch arm64 \
  -isysroot "$SDK_PATH" \
  -mios-version-min=14.0 \
  -dynamiclib \
  -fobjc-arc \
  -fmodules \
  -fmodules-cache-path="$BUILD_DIR/module-cache" \
  -O2 \
  -Wall -Wextra -Wno-unused-parameter \
  -install_name "@rpath/WCHelper.dylib" \
  -current_version "$VERSION" \
  -compatibility_version "1.0.0" \
  -framework Foundation \
  -framework UIKit \
  -I"$ROOT_DIR/src" \
  "$ROOT_DIR/src/Common/WCHRuntimeUtils.m" \
  "$ROOT_DIR/src/Core/WCHConfigManager.m" \
  "$ROOT_DIR/src/Core/WCHMomentsRuleEngine.m" \
  "$ROOT_DIR/src/Hooks/WCHAntiRevokeHook.m" \
  "$ROOT_DIR/src/Hooks/WCHTypingStatusHook.m" \
  "$ROOT_DIR/src/Hooks/WCHIpadModeHook.m" \
  "$ROOT_DIR/src/Hooks/WCHMomentsFilterHook.m" \
  "$ROOT_DIR/src/Hooks/WCHSettingsHook.m" \
  "$ROOT_DIR/src/UI/WCHSettingsViewController.m" \
  "$ROOT_DIR/src/WCHelperEntry.m" \
  -o "$DYLIB_OUT"

codesign --force --sign - "$DYLIB_OUT"
chmod 755 "$DYLIB_OUT"
echo "      Built & signed: $DYLIB_OUT ($(stat -f%z "$DYLIB_OUT") bytes)"

echo "[2/3] Staging Debian package payload..."
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/control_root"
mkdir -p "$STAGE_DIR/data_root/Library/MobileSubstrate/DynamicLibraries"

cp "$DYLIB_OUT" "$STAGE_DIR/data_root/Library/MobileSubstrate/DynamicLibraries/WCHelper.dylib"
chmod 755 "$STAGE_DIR/data_root/Library/MobileSubstrate/DynamicLibraries/WCHelper.dylib"

cat > "$STAGE_DIR/data_root/Library/MobileSubstrate/DynamicLibraries/WCHelper.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Filter</key>
	<dict>
		<key>Bundles</key>
		<array>
			<string>com.tencent.xin</string>
		</array>
	</dict>
</dict>
</plist>
PLIST
chmod 644 "$STAGE_DIR/data_root/Library/MobileSubstrate/DynamicLibraries/WCHelper.plist"

INSTALLED_KB=$(( ($(stat -f%z "$DYLIB_OUT") + 4096) / 1024 ))
cat > "$STAGE_DIR/control_root/control" << CTRL
Package: com.wchelper.wechat
Name: WCHelper
Version: ${VERSION}
Architecture: iphoneos-arm
Description: WeChat iOS plugin (anti-revoke, hide typing status, Moments ad block & marketing filter, iPad login mode). Zero Substrate dependency.
Maintainer: WCHelper
Author: WCHelper
Section: Tweaks
Installed-Size: ${INSTALLED_KB}
CTRL
chmod 644 "$STAGE_DIR/control_root/control"

echo "[3/3] Packing standard Debian .deb archive..."
COPYFILE_DISABLE=1 tar --format ustar --uid 0 --gid 0 --uname root --gname wheel -czf "$STAGE_DIR/control.tar.gz" -C "$STAGE_DIR/control_root" ./control
COPYFILE_DISABLE=1 tar --format ustar --uid 0 --gid 0 --uname root --gname wheel -czf "$STAGE_DIR/data.tar.gz" -C "$STAGE_DIR/data_root" ./Library

python3 - "$STAGE_DIR" "$DEB_OUT" << 'PYEOF'
import os, sys, time

stage_dir, deb_out = sys.argv[1], sys.argv[2]
now = int(time.time())

def make_ar_entry(name: str, payload: bytes) -> bytes:
    # Standard POSIX/Debian ar header (60 bytes)
    hdr = (
        f"{name:<16}"
        f"{now:<12}"
        f"{0:<6}"
        f"{0:<6}"
        f"{'100644':<8}"
        f"{len(payload):<10}"
        "`\n"
    ).encode("ascii")
    assert len(hdr) == 60
    pad = b"\n" if (len(payload) % 2 == 1) else b""
    return hdr + payload + pad

debian_binary = b"2.0\n"
with open(os.path.join(stage_dir, "control.tar.gz"), "rb") as f:
    control_tar = f.read()
with open(os.path.join(stage_dir, "data.tar.gz"), "rb") as f:
    data_tar = f.read()

with open(deb_out, "wb") as out:
    out.write(b"!<arch>\n")
    out.write(make_ar_entry("debian-binary", debian_binary))
    out.write(make_ar_entry("control.tar.gz", control_tar))
    out.write(make_ar_entry("data.tar.gz", data_tar))
PYEOF

echo "Done! Output files:"
ls -lh "$DEB_OUT" "$DYLIB_OUT"
