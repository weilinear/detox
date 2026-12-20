#!/bin/zsh -f
set -eu
cd "${0:A:h}"
mkdir -p build
cd build
xcrun swift -module-cache-path "$PWD/swift-cache" ../icons/Render.swift
xcrun clang -arch arm64 -mmacosx-version-min=13.0 -O2 -Wall -Wextra -fobjc-arc -framework Cocoa -framework IOKit ../g9.m -o g9
for mode in Work Game; do
    app="G9 $mode.app"
    mkdir -p "$app/Contents/"{MacOS,Resources}
    cp g9 "$app/Contents/MacOS/G9 $mode"
    cp "$mode.icns" "$app/Contents/Resources/$mode.icns"
    cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "https://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>G9 $mode</string>
    <key>CFBundleDisplayName</key><string>G9 $mode</string>
    <key>CFBundleExecutable</key><string>G9 $mode</string>
    <key>CFBundleIdentifier</key><string>local.g95nc.${mode:l}</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleIconFile</key><string>$mode.icns</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSAppSleepDisabled</key><true/>
</dict>
</plist>
PLIST
    plutil -lint "$app/Contents/Info.plist"
    codesign --force --sign - "$app"
    codesign --verify --strict --verbose=1 "$app"
done
