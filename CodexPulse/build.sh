#!/bin/zsh
set -eu
cd "$(dirname "$0")"
host="Codex Pulse.app/Contents"
plugin="$host/PlugIns/PulseWidget.appex"
mkdir -p "$host"/{MacOS,Resources} "$plugin/Contents/MacOS" .pulse/modules
flags=(-target arm64-apple-macosx14.0 -module-cache-path .pulse/modules)
# WidgetKit must enter through NSExtensionMain, provided by Xcode's extension target.
xcodebuild -project PulseWidget.xcodeproj -scheme PulseWidget -configuration Release \
    -derivedDataPath "$TMPDIR/CodexPulseWidgetBuild" -destination 'platform=macOS,arch=arm64' \
    CODE_SIGNING_ALLOWED=NO build
ditto --norsrc --noextattr "$TMPDIR/CodexPulseWidgetBuild/Build/Products/Release/PulseWidget.appex" "$plugin"
nm -u "$plugin/Contents/MacOS/PulseWidget" | grep -x '_NSExtensionMain' >/dev/null
swiftc "${flags[@]}" Model.swift Plot.swift Views.swift Reading.swift Widget.swift main.swift -o "$host/MacOS/CodexPulse"
swift -module-cache-path .pulse/modules Icon.swift
iconutil -c icns .pulse/Pulse.iconset -o "$host/Resources/Pulse.icns"
cp monitor.py "$host/Resources/monitor.py"
cp Info.plist "$host/Info.plist"
zsh sign.sh
if [[ "${PULSE_SIGN_LOCAL:-no}" == "yes" ]]; then
    /usr/bin/python3 -B check_widget.py "$(cat .pulse/sign-location.txt)/Codex Pulse.app"
else
    /usr/bin/python3 -B check_widget.py "Codex Pulse.app"
fi
