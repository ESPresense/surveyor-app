#!/bin/bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
"$root/scripts/native/prepare.sh"
staging="$root/.build/native/rtabmap"
mkdir -p "$root/.build/native-logs"
(
  cd "$staging/app/ios/RTABMapApp"
  bash install_deps.sh
) > "$root/.build/native-logs/dependencies.log" 2>&1
xcodebuild -project "$staging/app/ios/RTABMapApp.xcodeproj" \
  -scheme RTABMapApp -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$root/.build/native-app" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY='' \
  DEVELOPMENT_TEAM='' IPHONEOS_DEPLOYMENT_TARGET=17.0 \
  PRODUCT_BUNDLE_IDENTIFIER=io.espresense.surveyor build \
  > "$root/.build/native-logs/application.log" 2>&1
printf 'Unsigned device app: %s\n' "$root/.build/native-app/Build/Products/Release-iphoneos/RTABMapApp.app"
