#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist artifacts
swift build -c release --product ToolBar -Xswiftc -Osize -Xswiftc -gnone
swift build -c release --product ToolBarShaper -Xswiftc -Osize -Xswiftc -gnone
bin=$(swift build -c release --show-bin-path)
if [[ ! -x "$bin/ToolBar" ]]; then bin=.build/release; fi
app="$PWD/dist/ToolBar.app"
mkdir -p "$app/Contents/Helpers" "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/Info.plist"
install -m755 "$bin/ToolBar" "$app/Contents/MacOS/ToolBar"
install -m755 "$bin/ToolBarShaper" "$app/Contents/Helpers/ToolBarShaper"
strip -x -S "$app/Contents/MacOS/ToolBar" "$app/Contents/Helpers/ToolBarShaper"
codesign --force --sign - --options runtime --timestamp=none --identifier cc.b1mango.toolbar.shaper "$app/Contents/Helpers/ToolBarShaper"
install -m644 LICENSE "$app/Contents/Resources/LICENSE"
install -m755 Scripts/service.sh "$app/Contents/Resources/service.sh"
/usr/bin/swift Scripts/Icon.swift "$PWD/artifacts/AppIcon.iconset"
iconutil -c icns -o "$app/Contents/Resources/AppIcon.icns" artifacts/AppIcon.iconset
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - --options runtime --timestamp=none "$app"
codesign --verify --deep --strict --verbose=2 "$app"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
archive="dist/ToolBar-$version-mac-$(uname -m).zip"
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$app" "$archive"
shasum -a 256 "$archive"
