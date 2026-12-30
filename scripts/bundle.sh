#!/bin/sh
# Builds build/Bloodline.app, signed for this Mac only.
set -e
cd "$(dirname "$0")/.."
export PATH="$HOME/.blood/bin:$PATH"
app=build/Bloodline.app
new=$(mktemp -d "${TMPDIR:-/tmp}/bloodline-app.XXXXXX")
trap 'rm -rf "$new"' EXIT
mkdir -p "$new/Contents/MacOS" "$new/Contents/Resources" build
cp assets/Bloodline.icns "$new/Contents/Resources/"
blood build app --release -o "$new/Contents/MacOS/Bloodline"
cat > "$new/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>Bloodline</string>
    <key>CFBundleIconFile</key><string>Bloodline</string>
    <key>CFBundleIdentifier</key><string>local.bloodline</string>
    <key>CFBundleName</key><string>Bloodline</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
plutil -lint -s "$new/Contents/Info.plist"
codesign --force -s - "$new"
codesign --verify --strict "$new"
# The old one goes only once the new one is whole.
rm -rf "$app"
mv "$new" "$app"
chmod 755 "$app"
echo "$app"
