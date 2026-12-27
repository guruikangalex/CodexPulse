#!/bin/zsh
set -eu
# Sign on local storage. File Provider may restore Finder metadata while signing.
staging=$(mktemp -d "$TMPDIR/CodexPulse.XXXXXXXX")
app="Codex Pulse.app"
plugin="Contents/PlugIns/PulseWidget.appex"
ditto --norsrc --noextattr "$app" "$staging/$app"
identity="-"
if [[ "${PULSE_SIGN_LOCAL:-no}" == "yes" ]]; then
    identity=$(security find-identity -v -p codesigning | awk '/Apple Development:/{print $2}')
    test "${#identity}" = 40
fi
codesign --force --timestamp=none --sign "$identity" --entitlements Widget.entitlements "$staging/$app/$plugin"
codesign --force --timestamp=none --sign "$identity" "$staging/$app"
codesign --verify --deep --strict "$staging/$app"
if [[ "$identity" != "-" ]]; then
    print -r -- "$staging" > .pulse/sign-location.txt
    echo 'Verified local signed build in temporary staging directory.'
    exit 0
fi
ditto --norsrc --noextattr "$staging/$app" "$app"
codesign --verify --deep "$app"
