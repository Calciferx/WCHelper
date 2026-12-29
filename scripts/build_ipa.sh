#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
IPA_SRC="$ROOT_DIR/微信-8.0.62.ipa"
CLONE_MODE=0
CLONE_BUNDLE_ID="com.tencent.xin.wchelper"
CLONE_DISPLAY_NAME="微信调试"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --clone)
      CLONE_MODE=1
      shift
      ;;
    --bundle-id)
      CLONE_BUNDLE_ID="$2"
      shift 2
      ;;
    --display-name)
      CLONE_DISPLAY_NAME="$2"
      shift 2
      ;;
    -h|--help)
      echo "Usage: $0 [source.ipa] [--clone] [--bundle-id com.tencent.xin.wchelper] [--display-name 微信调试]"
      exit 0
      ;;
    *)
      IPA_SRC="$1"
      shift
      ;;
  esac
done

BUILD_DIR="$ROOT_DIR/build"
WORK_DIR="$BUILD_DIR/work"
DYLIB_OUT="$BUILD_DIR/WCHelper.dylib"
if [[ "$CLONE_MODE" -eq 1 ]]; then
  IPA_OUT="$BUILD_DIR/WeChat-8.0.62-WCHelper-Clone.ipa"
else
  IPA_OUT="$BUILD_DIR/WeChat-8.0.62-WCHelper-TrollStore.ipa"
fi

if [[ ! -f "$IPA_SRC" ]]; then
  echo "Error: Source IPA not found at $IPA_SRC"
  exit 1
fi

trap 'rm -rf "$WORK_DIR"' EXIT

SDK_PATH="$(xcrun --sdk iphoneos --show-sdk-path)"
echo "[1/5] Compiling arm64 WCHelper.dylib (SDK: $SDK_PATH)..."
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

echo "      Built: $DYLIB_OUT ($(stat -f%z "$DYLIB_OUT") bytes)"

echo "[2/5] Unpacking source IPA..."
rm -rf "$WORK_DIR"
mkdir -p "$WORK_DIR"
unzip -q "$IPA_SRC" -d "$WORK_DIR"

APP_DIR="$WORK_DIR/Payload/WeChat.app"
BIN_PATH="$APP_DIR/WeChat"
FW_DIR="$APP_DIR/Frameworks"

if [[ ! -f "$BIN_PATH" ]]; then
  echo "Error: Payload/WeChat.app/WeChat not found after unzip!"
  exit 1
fi

echo "[3/5] Extracting original entitlements, embedding WCHelper.dylib & injecting LC_LOAD_DYLIB..."
ENT_FILE="$WORK_DIR/wechat.entitlements"
python3 - "$BIN_PATH" "$ENT_FILE" << 'PYEOF'
import struct, sys
bin_path, out_path = sys.argv[1], sys.argv[2]
with open(bin_path, "rb") as f:
    hdr = f.read(32)
    magic, _, _, _, ncmds, sizeofcmds, _, _ = struct.unpack("<IIIIIIII", hdr)
    cmds = f.read(sizeofcmds)
    off = 0
    sig_off = sig_size = 0
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", cmds, off)
        if cmd == 0x1D:  # LC_CODE_SIGNATURE
            sig_off, sig_size = struct.unpack_from("<II", cmds, off + 8)
            break
        off += cmdsize
    if sig_off and sig_size:
        f.seek(sig_off)
        blob = f.read(sig_size)
        idx = blob.find(b"<?xml")
        if idx != -1:
            end = blob.find(b"</plist>", idx)
            if end != -1:
                with open(out_path, "wb") as out:
                    out.write(blob[idx:end + 8])
                print(f"[entitlements] Extracted {end + 8 - idx} bytes to {out_path}")
                sys.exit(0)
print("[entitlements] Warning: No XML entitlements found in original binary")
PYEOF

if [[ "$CLONE_MODE" -eq 1 ]]; then
  echo "      [clone] Configuring coexist bundle: id=$CLONE_BUNDLE_ID name=$CLONE_DISPLAY_NAME"
  # Remove PlugIns, Watch, and WatchPlaceholder to avoid extension bundle ID prefix / App Group conflicts
  rm -rf "$APP_DIR/PlugIns" "$APP_DIR/Watch" "$APP_DIR/com.apple.WatchPlaceholder"

  # Patch main Info.plist and localized InfoPlist.strings
  python3 - "$APP_DIR" "$CLONE_BUNDLE_ID" "$CLONE_DISPLAY_NAME" "$ENT_FILE" << 'PYEOF'
import glob, os, plistlib, sys

app_dir, new_bid, new_name, ent_file = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]

# 1. Main Info.plist
info_path = os.path.join(app_dir, "Info.plist")
with open(info_path, "rb") as f:
    info = plistlib.load(f)
info["CFBundleIdentifier"] = new_bid
info["CFBundleDisplayName"] = new_name
# Remove URL schemes so external weixin:// links stay routed to official WeChat
info.pop("CFBundleURLTypes", None)
with open(info_path, "wb") as f:
    plistlib.dump(info, f, fmt=plistlib.FMT_BINARY)
print(f"[clone] Updated {info_path}")

# 2. Localized InfoPlist.strings (overrides display name on Chinese/English iOS)
patched_lproj = 0
for strings_path in glob.glob(os.path.join(app_dir, "*.lproj", "InfoPlist.strings")):
    try:
        with open(strings_path, "rb") as f:
            sdict = plistlib.load(f)
        if "CFBundleDisplayName" in sdict:
            sdict["CFBundleDisplayName"] = new_name
            with open(strings_path, "wb") as f:
                plistlib.dump(sdict, f, fmt=plistlib.FMT_BINARY)
            patched_lproj += 1
    except Exception:
        pass
print(f"[clone] Updated CFBundleDisplayName in {patched_lproj} localized InfoPlist.strings")

# 3. Entitlements isolation (avoid sharing App Group / Associated Domains with official WeChat)
if os.path.exists(ent_file):
    with open(ent_file, "rb") as f:
        ent = plistlib.load(f)
    app_id = ent.get("application-identifier", "")
    prefix = app_id.split(".", 1)[0] if "." in app_id else "532LCLCWL8"
    ent["application-identifier"] = f"{prefix}.{new_bid}"
    ent["com.apple.security.application-groups"] = [f"group.{new_bid}"]
    ent.pop("com.apple.developer.associated-domains", None)
    ent.pop("com.apple.developer.in-app-payments", None)
    with open(ent_file, "wb") as f:
        plistlib.dump(ent, f, fmt=plistlib.FMT_XML)
    print(f"[clone] Isolated entitlements: application-identifier={ent['application-identifier']}, group=group.{new_bid}")
PYEOF
fi

mkdir -p "$FW_DIR"
cp "$DYLIB_OUT" "$FW_DIR/WCHelper.dylib"
chmod 755 "$FW_DIR/WCHelper.dylib"

python3 "$ROOT_DIR/scripts/inject_dylib.py" "$BIN_PATH" "@rpath/WCHelper.dylib"

echo "[4/5] Ad-hoc signing WCHelper.dylib and WeChat executable (preserving entitlements)..."
codesign --force --sign - "$FW_DIR/WCHelper.dylib"
if [[ -s "$ENT_FILE" ]]; then
  codesign --force --sign - --entitlements "$ENT_FILE" "$BIN_PATH"
else
  codesign --force --sign - "$BIN_PATH"
fi

echo "      Verifying load command & entitlements:"
otool -L "$BIN_PATH" | grep "WCHelper.dylib"
codesign -d --entitlements :- "$BIN_PATH" 2>&1 | grep -E "application-identifier|team-identifier|application-groups" | head -n 10 || true

echo "[5/5] Repackaging TrollStore IPA..."
rm -f "$IPA_OUT"
(
  cd "$WORK_DIR"
  zip -qr -1 "$IPA_OUT" Payload
)

echo "Done! Output IPA:"
ls -lh "$IPA_OUT"
