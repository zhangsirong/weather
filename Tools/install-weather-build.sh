#!/bin/bash
# Installs the credential utility outside the worktree. Reuse the same binary so that
# macOS can recognize its keychain access on subsequent builds.
set -euo pipefail
umask 077
source_dir="$(cd "$(dirname "$0")" && pwd)"
bundle="$HOME/Library/Application Support/PigWeather/WeatherBuild.app"
bin="$bundle/Contents/MacOS/WeatherBuild"
if [[ ! -x "$bin" || "$(shasum -a 256 < "$source_dir/WeatherBuild.swift" | cut -d' ' -f1)" != "$(cat "$bundle.sha256" 2>/dev/null || true)" ]]; then
    mkdir -p "$bundle/Contents/MacOS"
    xcrun --sdk macosx swiftc -O "$source_dir/WeatherBuild.swift" -o "$bin.next"
    mv "$bin.next" "$bin"
    cat > "$bundle/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>WeatherBuild</string>
<key>CFBundleIdentifier</key><string>com.zhang.myweather.localbuilder</string>
<key>CFBundleName</key><string>WeatherBuild</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
    codesign --force --sign - "$bundle"
    shasum -a 256 < "$source_dir/WeatherBuild.swift" | cut -d' ' -f1 > "$bundle.sha256"
fi
exec "$bin" --setup
