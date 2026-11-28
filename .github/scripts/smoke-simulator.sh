#!/bin/sh
set -eu
app=$1
out=$2
mkdir -p "$out"
devices=$(xcrun simctl list devices available --json)
udid=$(printf '%s' "$devices" | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
available = []
for runtime, instances in devices.items():
    if ".iOS-" not in runtime:
        continue
    version = tuple(map(int, runtime.split(".iOS-")[1].split("-")))
    for device in instances:
        if device["isAvailable"] and "iPhone" in device.get("deviceTypeIdentifier", ""):
            available.append((device["state"] == "Booted", version, device["name"], device["udid"]))
if not available:
    sys.exit("No available iPhone simulator runtime on this runner.")
print(max(available)[3])
')
xcrun simctl bootstatus "$udid" -b
xcrun simctl install "$udid" "$app"
bundle=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
launch=$(xcrun simctl launch "$udid" "$bundle")
printf '%s\n' "$launch"
pid=${launch##*: }
case "$pid" in ''|*[!0-9]*) exit 1 ;; esac
sleep 4
kill -0 "$pid"
xcrun simctl io "$udid" screenshot "$out/iPhone-home.png"
ditto -c -k --keepParent "$app" "$out/AppTimeLimit-simulator.zip"
