#!/bin/bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
export PATH="$root/.build/native-tools/bin:$PATH"
command -v cmake >/dev/null || { echo "CMake missing: run scripts/native/install_tools.sh" >&2; exit 127; }
"$root/scripts/native/prepare.sh"
staging="$root/.build/native/rtabmap"
mkdir -p "$root/.build/native-logs"
if ! (
  cd "$staging/app/ios/RTABMapApp"
  bash install_deps.sh
) > "$root/.build/native-logs/dependencies.log" 2>&1; then
  tail -n 100 "$root/.build/native-logs/dependencies.log" >&2
  exit 1
fi
