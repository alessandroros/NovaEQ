#!/bin/zsh
# Builds NovaEQ.app (universal: Apple Silicon + Intel).
#   ./build-app.sh             → build/NovaEQ.app
#   ./build-app.sh --install   → also copies it to ~/Applications
set -euo pipefail
cd "${0:A:h}"

VERSION=$(cat VERSION)
BUNDLE_ID="io.github.alessandroros.novaeq"
ARCHS=(--arch arm64 --arch x86_64)

swift build -c release "${ARCHS[@]}" --product NovaEQ
swift build -c release "${ARCHS[@]}" --product novaeq-cli
BIN=$(swift build -c release "${ARCHS[@]}" --show-bin-path)

APP=build/NovaEQ.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/NovaEQ" "$APP/Contents/MacOS/NovaEQ"
cp "$BIN/novaeq-cli" build/novaeq-cli

# Icon: Resources/icon-1024.png (regenerate with scripts/make-icon.swift) → AppIcon.icns
[[ -f Resources/icon-1024.png ]] || swift scripts/make-icon.swift Resources/icon-1024.png
ICONSET=build/AppIcon.iconset
rm -rf "$ICONSET"; mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s Resources/icon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) Resources/icon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# Translations: Resources/<lang>.lproj/Localizable.strings
cp -R Resources/*.lproj "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>NovaEQ</string>
  <key>CFBundleDisplayName</key><string>NovaEQ</string>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleExecutable</key><string>NovaEQ</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key>
  <array><string>en</string><string>it</string><string>de</string><string>fr</string><string>es</string></array>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAudioCaptureUsageDescription</key><string>ChatMix sets separate volumes for game and chat apps. NovaEQ only adjusts the audio going to your headset; nothing is recorded or stored.</string>
  <key>NSHumanReadableCopyright</key><string>GPL-3.0 · Not affiliated with SteelSeries</string>
</dict>
</plist>
PLIST

# Signature. Releases are signed with a self-signed "NovaEQ Code Signing" certificate kept in the
# maintainer's keychain: its identity is stable across builds, so macOS keeps the permissions
# (audio capture for ChatMix) after an update. Without it (e.g. building from source) the app is
# signed ad-hoc and works the same, but macOS asks for the permission again after each rebuild.
# Override with NOVAEQ_SIGN_IDENTITY="…" (e.g. a Developer ID Application certificate).
IDENTITY="${NOVAEQ_SIGN_IDENTITY:-NovaEQ Code Signing}"
if security find-identity -p codesigning | grep -q "\"$IDENTITY\""; then
  codesign --force --sign "$IDENTITY" "$APP"
  echo "Signed with \"$IDENTITY\""
else
  codesign --force --sign - "$APP"
  echo "Signed ad-hoc (no \"$IDENTITY\" certificate in the keychain)"
fi
echo "Built $APP ($VERSION)"

if [[ "${1:-}" == "--install" ]]; then
  pkill -f "Applications/NovaEQ.app/Contents/MacOS/NovaEQ" || true
  mkdir -p ~/Applications
  rm -rf ~/Applications/NovaEQ.app
  cp -R "$APP" ~/Applications/
  echo "Installed to ~/Applications/NovaEQ.app"
fi
