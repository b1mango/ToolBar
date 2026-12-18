#!/bin/bash
# Build a double-clickable, unprivileged copy alongside the installed ToolBar.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p artifacts
swift build -c release --product ToolBar -Xswiftc -Osize -Xswiftc -gnone
bin=$(swift build -c release --show-bin-path)
if [[ ! -x "$bin/ToolBar" ]]; then bin=.build/release; fi
stage=$(mktemp -d "$PWD/artifacts/test-app.XXXXXX")
version=$(plutil -extract CFBundleShortVersionString raw -o - Resources/Info.plist)
name='ToolBar 测试版'
identifier="cc.b1mango.toolbar.testing.v$version"
if [[ "${1:-}" == "--autopilot" ]]; then
    name='ToolBar 托管预览'
    identifier='cc.b1mango.toolbar.testing.autopilot'
fi
app="$stage/$name.app"
plist="$app/Contents/Info.plist"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$plist"
plutil -replace CFBundleIdentifier -string "$identifier" "$plist"
plutil -replace CFBundleExecutable -string ToolBarTest "$plist"
plutil -replace CFBundleName -string "$name" "$plist"
plutil -replace CFBundleDisplayName -string "$name" "$plist"
plutil -lint "$plist"
install -m644 LICENSE "$app/Contents/Resources/LICENSE"
install -m755 "$bin/ToolBar" "$app/Contents/MacOS/ToolBarTest"
strip -x -S "$app/Contents/MacOS/ToolBarTest"
/usr/bin/swift Scripts/Icon.swift "$stage/AppIcon.iconset"
iconutil -c icns -o "$app/Contents/Resources/AppIcon.icns" "$stage/AppIcon.iconset"
codesign --force --sign - --options runtime --timestamp=none "$app"
codesign --verify --deep --strict "$app"

# Avoid overwriting an existing package or a user-created link.
destination_dir="${TOOLBAR_TEST_DESTINATION:-$HOME/Desktop}"
mkdir -p "$destination_dir"
dest="$destination_dir/$name.app"
number=1
while [[ -e "$dest" || -L "$dest" ]]; do
    number=$((number + 1))
    dest="$destination_dir/$name $number.app"
done
mv -n "$app" "$dest"
[[ ! -d "$app" ]]
codesign --verify --deep --strict --verbose=2 "$dest"
if [[ "$destination_dir" -ef "$HOME/Desktop" ]]; then
    # FinderInfo is incompatible with --strict. Keep the signed Contents intact.
    /usr/bin/swift Scripts/SetTestIcon.swift "$dest"
    codesign --verify --deep --verbose=2 "$dest"
fi
printf '%s\n' "$dest"
