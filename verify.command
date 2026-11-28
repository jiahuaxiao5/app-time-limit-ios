#!/bin/sh
set -eu
cd "$(dirname "$0")"
if [ "$#" -eq 0 ]; then
  work_dir=$(mktemp -d)
  trap 'rm -rf "$work_dir"' EXIT
else
  work_dir=$1
  mkdir -p "$work_dir"
fi
xcrun swiftc Shared/LimitLedger.swift Tests/main.swift -o "$work_dir/LimitChecks"
"$work_dir/LimitChecks"
xcodebuild -project AppTimeLimit.xcodeproj -scheme AppTimeLimit -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$work_dir/DerivedData" \
  CODE_SIGN_IDENTITY=- build
