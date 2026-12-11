#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
project_dir="$(cd -- "$(dirname -- "$0")" && pwd)"
app_bundle="$project_dir/Gemini Patcher.app"
mkdir -p "$app_bundle/Contents/MacOS" "$app_bundle/Contents/Resources"
/usr/bin/swiftc -parse-as-library -target arm64-apple-macos15.0 "$project_dir/App.swift" -o "$app_bundle/Contents/MacOS/GeminiPatcher"
cp "$project_dir/gemini-patcher.sh" "$project_dir/recover-google-ai-macos.sh" "$project_dir/PatcherIcon.png" "$project_dir/AppIcon.icns" "$app_bundle/Contents/Resources/"
chmod 755 "$app_bundle/Contents/MacOS/GeminiPatcher" "$app_bundle/Contents/Resources/gemini-patcher.sh" "$app_bundle/Contents/Resources/recover-google-ai-macos.sh"
cat > "$app_bundle/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Gemini Patcher</string>
<key>CFBundleDisplayName</key><string>Gemini Patcher</string>
<key>CFBundleIdentifier</key><string>local.gemini.patcher</string>
<key>CFBundleExecutable</key><string>GeminiPatcher</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.1.0</string>
<key>CFBundleVersion</key><string>2</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
/usr/bin/codesign --force --sign - "$app_bundle"
/usr/bin/codesign --verify --deep --strict "$app_bundle"
printf 'Built: %s\n' "$app_bundle"
