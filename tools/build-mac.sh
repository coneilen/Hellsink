#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
godot=${GODOT:-"$HOME/Applications/Godot.app/Contents/MacOS/Godot"}
if [[ ! -x "$godot" ]]; then
    echo 'Set GODOT to your Godot 4.8 editor executable.' >&2
    exit 1
fi

mkdir -p builds
touch builds/.gdignore
app="${HELLSINK_APP:-$PWD/builds/HELLSINK.app}"
run_checked() {
    local log="builds/$1.log"
    shift
    "$godot" --headless --path "$PWD" "$@" 2>&1 | tee "$log"
    if grep -Eq 'SCRIPT ERROR:|ERROR:|SHADER ERROR:' "$log"; then
        echo "Build stopped: check $log" >&2
        return 1
    fi
}

run_checked import --import
run_checked mission --script res://tests/mission.gd --fixed-fps 90 --quit-after 5200
grep -Eq '^Dead Shift: [0-9]+ defeated, 0 failures' builds/mission.log
run_checked release --export-release 'Apple Silicon' "$app"
exe=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Contents/Info.plist")
[[ $(lipo -archs "$app/Contents/MacOS/$exe") == arm64 ]]
codesign --verify --deep --strict "$app"
echo "Built and verified: $app"
