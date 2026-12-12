#!/bin/bash
# The project generator must work on a clean Crow Xcode agent, not only this Mac.
set -euo pipefail
if ! ruby -e 'gem "xcodeproj", "1.19.0"; require "xcodeproj"' >/dev/null 2>&1; then
    gem install xcodeproj --version 1.19.0 --user-install --no-document
fi

# Keep the CMake fallback inside the workspace on fresh Xcode workers.
root=$(cd "$(dirname "$0")/../.." && pwd)
export PATH="$root/.build/native-tools/bin:$PATH"
if ! command -v cmake >/dev/null; then
    python3 -m venv "$root/.build/native-tools"
    "$root/.build/native-tools/bin/python3" -m pip install --disable-pip-version-check 'cmake==4.0.2'
fi
