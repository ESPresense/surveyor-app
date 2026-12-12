#!/bin/bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
"$root/scripts/native/dependencies.sh"
staging="$root/.build/native/rtabmap"
xcodebuild -project "$staging/app/ios/RTABMapApp.xcodeproj" \
  -scheme RTABMapApp -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$root/.build/native-app" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY='' \
  DEVELOPMENT_TEAM='' IPHONEOS_DEPLOYMENT_TARGET=17.0 \
  build \
  > "$root/.build/native-logs/application.log" 2>&1
printf 'Unsigned device app: %s\n' "$root/.build/native-app/Build/Products/Release-iphoneos/RTABMapApp.app"
