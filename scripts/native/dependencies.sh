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
