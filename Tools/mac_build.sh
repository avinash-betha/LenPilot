#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [ "$(uname -s)" != "Darwin" ]; then
  echo "Run this script on a Mac with full Xcode installed." >&2
  exit 1
fi
if ! xcodebuild -version; then
  echo "Install full Xcode, open it once, and select its developer directory with xcode-select." >&2
  exit 1
fi
swift test --package-path Packages/PhotographyCore
xcodebuild -resolvePackageDependencies -project LensPilotAI.xcodeproj -scheme LensPilotAI
xcodebuild -project LensPilotAI.xcodeproj -scheme LensPilotAI \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
if [ "${1:-}" = "--test" ]; then
  lenspilot_simulator=$(xcrun simctl list devices available --json | python3 -c '
import json,sys
data=json.load(sys.stdin)
choices=[d for runtime,devices in data["devices"].items() if "iOS" in runtime for d in devices if d.get("isAvailable") and "iPhone" in d["name"]]
if not choices: raise SystemExit("Install an iPhone simulator runtime in Xcode Settings > Components.")
print(choices[0]["udid"])
')
  xcodebuild -project LensPilotAI.xcodeproj -scheme LensPilotAI \
    -configuration Debug -destination "platform=iOS Simulator,id=$lenspilot_simulator" \
    -derivedDataPath build/DerivedData -parallel-testing-enabled NO \
    -resultBundlePath "build/NativeTests-$(date +%Y%m%d-%H%M%S).xcresult" CODE_SIGNING_ALLOWED=NO test
fi
echo "Native build completed. Use Xcode with your signing team to install on a physical iPhone."
