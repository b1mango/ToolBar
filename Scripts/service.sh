#!/bin/sh
# Install only the bundled helper. All privileged paths and launch arguments are fixed.
set -eu
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
umask 077
label=cc.b1mango.toolbar.shaper
helper=/Library/PrivilegedHelperTools/$label
plist=/Library/LaunchDaemons/$label.plist
[ "$(id -u)" -eq 0 ] || exit 77
[ ! -L "$helper" ] && [ ! -L "$plist" ] || exit 78
if [ -e "$helper" ]; then
    [ -f "$helper" ] && [ "$(stat -f %u "$helper")" = 0 ] || exit 78
    codesign -d "$helper" --verbose=3 2>&1 | grep -Fx "Identifier=$label" >/dev/null || exit 78
fi
if [ -e "$plist" ]; then
    [ -f "$plist" ] && [ "$(stat -f %u "$plist")" = 0 ] || exit 78
    [ "$(plutil -extract Label raw -o - "$plist")" = "$label" ] || exit 78
    [ "$(plutil -extract ProgramArguments.0 raw -o - "$plist")" = "$helper" ] || exit 78
elif launchctl print "system/$label" >/dev/null 2>&1; then
    exit 78
fi
stop_service() {
    if launchctl print "system/$label" >/dev/null 2>&1; then
        launchctl bootout "system/$label"
        for n in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
            [ ! -S /var/run/cc.b1mango.toolbar.sock ] && break
            sleep 0.2
        done
        [ ! -S /var/run/cc.b1mango.toolbar.sock ] || exit 70
    fi
}
if [ "$1" = uninstall ];then
    stop_service
    [ ! -e /var/run/cc.b1mango.toolbar.state ] || exit 70
    rm -f "$plist" "$helper" /var/run/cc.b1mango.toolbar.lock
    exit 0
fi
[ "$1" = install ] && [ "$#" -eq 4 ] || exit 64
app=$2
owner=$3
case "$owner" in ''|*[!0-9]*|0) exit 64;; esac
[ "$(stat -f %u /dev/console)" = "$owner" ] || exit 64
source="$app/Contents/Helpers/ToolBarShaper"
[ -f "$source" ] && [ ! -L "$source" ] || exit 66
codesign --verify --deep --strict "$app"
[ "$(plutil -extract CFBundleIdentifier raw -o - "$app/Contents/Info.plist")" = cc.b1mango.toolbar ] || exit 65
client=$(codesign -dv --verbose=3 "$app" 2>&1 | awk -F= '/^CDHash=/ {print $2}')
case "$client" in ''|*[!a-f0-9]*) exit 65;; esac
[ "${#client}" -eq 40 ] || exit 65
staged=$(mktemp /Library/PrivilegedHelperTools/.toolbar.XXXXXX)
config=$(mktemp /Library/LaunchDaemons/.toolbar.XXXXXX)
trap 'rm -f "$staged" "$config"' EXIT
install -o root -g wheel -m 755 "$source" "$staged"
[ "$(shasum -a 256 "$staged" | awk '{print $1}')" = "$4" ] || exit 65
codesign --verify --strict "$staged"
codesign -d "$staged" --verbose=3 2>&1 | grep -Fx "Identifier=$label" >/dev/null || exit 65
cat > "$config" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$label</string>
<key>ProgramArguments</key><array><string>$helper</string><string>$owner</string><string>$client</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><true/>
<key>ThrottleInterval</key><integer>3</integer>
<key>ProcessType</key><string>Background</string>
<key>ExitTimeOut</key><integer>10</integer>
</dict></plist>
PLIST
plutil -lint "$config" >/dev/null
chmod 644 "$config"
chown root:wheel "$config"
stop_service
mv -f "$staged" "$helper"
mv -f "$config" "$plist"
launchctl bootstrap system "$plist"
