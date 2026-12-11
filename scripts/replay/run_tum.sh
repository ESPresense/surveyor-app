#!/bin/bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
cd "$root"
mkdir -p .build/datasets .build/native-cache .build/replay-results
archive="$root/.build/datasets/freiburg1_xyz.tgz"
if [ ! -f "$archive" ]; then
  curl -fL --retry 3 https://cvg.cit.tum.de/rgbd/dataset/freiburg1/rgbd_dataset_freiburg1_xyz.tgz -o "$archive.part"
  mv "$archive.part" "$archive"
fi
printf '%s  %s\n' a0236d97b8c30cd93b653656d2b6c293ff7c982a4130ef2a1a8beecdb124ef98 "$archive" | shasum -a 256 -c -
dataset="$root/.build/datasets/rgbd_dataset_freiburg1_xyz"
if [ ! -d "$dataset" ]; then tar -xzf "$archive" -C .build/datasets; fi
if [ ! -f "$dataset/surveyor-replay.json" ]; then python3 scripts/replay/prepare_tum.py "$dataset"; fi
dmg="$root/.build/native-cache/RTABMap-0.23.1-Darwin-Apple-Silicon.dmg"
if [ ! -f "$dmg" ]; then
  gh release download 0.23.1 --repo introlab/rtabmap --pattern RTABMap-0.23.1-Darwin-Apple-Silicon.dmg --dir .build/native-cache
fi
printf '%s  %s\n' 4660ad2eef113b06d2066890e33c725aa1fe774f64de688063805e6747421552 "$dmg" | shasum -a 256 -c -
mount="$root/.build/replay-tools-mount"
hdiutil attach "$dmg" -readonly -nobrowse -mountpoint "$mount"
trap 'hdiutil detach "$mount"' EXIT
contents="$mount/RTABMap.app/Contents"
# Both paths are necessary: otherwise installed Homebrew Qt can clash with the bundle.
DYLD_LIBRARY_PATH="$contents/Frameworks" DYLD_FRAMEWORK_PATH="$contents/Frameworks" \
  "$contents/bin/rtabmap-rgbd_dataset" --Rtabmap/DetectionRate 2 \
  --Kp/DetectorStrategy 8 --Vis/FeatureType 8 \
  --output "$root/.build/replay-results" --output_name tum_xyz "$dataset" \
  > "$root/.build/replay-tum.log" 2>&1
tail -12 "$root/.build/replay-tum.log"
