#!/bin/zsh
# Independent Apple Silicon build. Never writes SnowTale.app or its login item.
set -euo pipefail
cd "$(dirname "$0")"
DEST="${1:-$PWD/dist}"
mkdir -p "$DEST"
DEST="${DEST:A}"
APP="$DEST/SnowTale MultiDisplay.app"
if [[ -e "$APP" ]]; then
    print -u2 "目标已存在，请先移走旧的多屏版，或指定其他输出目录：$APP"
    exit 1
fi
STAGE="$(mktemp -d "$DEST/.snowtale-build.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
BUNDLE="$STAGE/SnowTale MultiDisplay.app"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources/Music"
swiftc -O -target arm64-apple-macos13.0 -Xlinker -dead_strip Sources/*.swift -o "$BUNDLE/Contents/MacOS/SnowTaleMultiDisplay"
strip -x "$BUNDLE/Contents/MacOS/SnowTaleMultiDisplay"
cp assets/music/*.mp3 "$BUNDLE/Contents/Resources/Music/"
cp assets/AppIcon.icns assets/screensaver_bg.jpg "$BUNDLE/Contents/Resources/"
cat > "$BUNDLE/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>SnowTale MultiDisplay</string>
<key>CFBundleDisplayName</key><string>SnowTale MultiDisplay</string>
<key>CFBundleExecutable</key><string>SnowTaleMultiDisplay</string>
<key>CFBundleIdentifier</key><string>com.snowtale.multidisplay</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleShortVersionString</key><string>1.6.0</string>
<key>CFBundleVersion</key><string>16003</string>
<key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
<key>CFBundleLocalizations</key><array><string>zh_CN</string></array>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
plutil -lint "$BUNDLE/Contents/Info.plist"
codesign --force --sign - --identifier com.snowtale.multidisplay "$BUNDLE"
codesign --verify --deep --strict "$BUNDLE"
mv "$BUNDLE" "$APP"
print "已构建 Apple Silicon 多屏版：$APP"
