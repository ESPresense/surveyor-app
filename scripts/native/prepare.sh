#!/bin/bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
source_root="$root/vendor/rtabmap"
staging="$root/.build/native/rtabmap"
cache="$root/.build/native-cache"
archive="$cache/libraries-ios-xcode26.5.zip"
expected=ec84a34adacb09a851e14dff4f351114f92aca261ad36df8906b8c2945a28747
if [ ! -f "$source_root/app/ios/RTABMapApp/install_deps.sh" ]; then
  echo 'Initialize the pinned dependency: git submodule update --init vendor/rtabmap' >&2
  exit 1
fi
mkdir -p "$staging" "$cache"
# Never patch or build inside the pinned upstream checkout.
rsync -a --exclude=.git --exclude=Libraries "$source_root/" "$staging/"
if [ ! -f "$archive" ]; then
  curl --fail --location --retry 3 \
    https://github.com/introlab/rtabmap/releases/download/0.23.1/libraries-ios-xcode26.5.zip \
    -o "$archive.part"
  mv "$archive.part" "$archive"
fi
printf '%s  %s\n' "$expected" "$archive" | shasum -a 256 -c -
libraries="$staging/app/ios/RTABMapApp/Libraries"
if [ ! -f "$libraries/.surveyor-archive" ]; then
  mkdir -p "$libraries"
  unzip -q -o "$archive" -d "$libraries"
  printf '%s\n' "$expected" > "$libraries/.surveyor-archive"
fi
# Xcode 27 no longer supports upstream's iOS 12 deployment target.
python3 - "$staging/app/ios/RTABMapApp/install_deps.sh" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1])
p.write_text(p.read_text().replace('CMAKE_OSX_DEPLOYMENT_TARGET=12.0',
                                 'CMAKE_OSX_DEPLOYMENT_TARGET=17.0'))
PY
for patch_file in "$root"/native/patches/*.patch; do
  [ -f "$patch_file" ] || continue
  (cd "$staging" && git apply "$patch_file")
done
ruby "$root/scripts/native/configure.rb"
printf 'Prepared native source: %s\n' "$staging"
