#!/bin/zsh
# Build and install AwaitDog:
#   swift build -c release -> generate AppIcon.icns -> assemble .build/stage/AwaitDog.app
#   -> install to /Applications/AwaitDog.app -> ad-hoc codesign + refresh LaunchServices
#   -> install `awaitdog` CLI (plus `awakecat` compatibility alias)
# Set INSTALL=0 to build without installing.
set -euo pipefail

cd "$(dirname "$0")"

echo "==> swift build -c release"
swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

# Remove any stale root bundle so Spotlight/LaunchServices only indexes /Applications/AwaitDog.app
rm -rf "AwaitDog.app"

STAGE_DIR=".build/stage"
APP="$STAGE_DIR/AwaitDog.app"
ICONSET="$STAGE_DIR/AppIcon.iconset"

echo "==> Generating AppIcon.icns"
rm -rf "$STAGE_DIR"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$ICONSET"
AWAITDOG_EXPORT_APPICON="$ICONSET" "$BIN_DIR/AwaitDog"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

echo "==> Assembling $APP"
cp "$BIN_DIR/AwaitDog" "$APP/Contents/MacOS/AwaitDog"
chmod +x "$APP/Contents/MacOS/AwaitDog"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>AwaitDog</string>
    <key>CFBundleExecutable</key>
    <string>AwaitDog</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.yanguangjie.awaitdog</string>
    <key>CFBundleName</key>
    <string>AwaitDog</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>2</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>CFBundleURLName</key>
            <string>com.yanguangjie.awaitdog</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>awaitdog</string>
                <string>awakecat</string>
            </array>
        </dict>
    </array>
    <key>NSHumanReadableCopyright</key>
    <string>AwaitDog — RunCat-style keep-awake menu bar utility</string>
</dict>
</plist>
PLIST

xattr -cr "$APP" 2>/dev/null || true
echo "==> Ad-hoc codesigning"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"

if [[ "${INSTALL:-1}" == "0" ]]; then
    echo "==> INSTALL=0, built at: $PWD/$APP"
    exit 0
fi

# Quit existing instance if running
if [[ -x "/opt/homebrew/bin/awaitdog" ]]; then
    /opt/homebrew/bin/awaitdog quit >/dev/null 2>&1 || true
    sleep 0.5
fi

DEST="/Applications/AwaitDog.app"
echo "==> Installing to $DEST"
rm -rf "$DEST" 2>/dev/null || sudo rm -rf "$DEST"
ditto "$APP" "$DEST" 2>/dev/null || sudo ditto "$APP" "$DEST"
xattr -cr "$DEST" 2>/dev/null || true
codesign --force --deep --sign - "$DEST"
codesign --verify --deep --strict "$DEST"

# Refresh LaunchServices so AppIcon and URL schemes register immediately
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST" >/dev/null 2>&1 || true

# Install CLI into the first writable PATH bin directory
CLI_DIR=""
for dir in /opt/homebrew/bin /usr/local/bin "$HOME/.local/bin"; do
    if [[ -d "$dir" && -w "$dir" ]]; then
        CLI_DIR="$dir"
        break
    fi
done
if [[ -z "$CLI_DIR" ]]; then
    mkdir -p "$HOME/.local/bin"
    CLI_DIR="$HOME/.local/bin"
fi
echo "==> Installing CLI to $CLI_DIR/awaitdog"
cp "$BIN_DIR/AwaitDogCLI" "$CLI_DIR/awaitdog"
chmod +x "$CLI_DIR/awaitdog"
cp "$BIN_DIR/AwaitDogCLI" "$CLI_DIR/awakecat"
chmod +x "$CLI_DIR/awakecat"

echo ""
echo "Done. Launch AwaitDog:"
echo "  open /Applications/AwaitDog.app"
echo "Or control from terminal (auto-launches in background):"
echo "  awaitdog on --for 2h"
