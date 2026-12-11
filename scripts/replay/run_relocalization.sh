#!/bin/bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
cd "$root"
map_sequence=${1:-desk}
proximity=${2:-true}
case "$map_sequence" in
  desk) test_sequence=xyz ;;
  xyz) test_sequence=desk ;;
  *) echo 'Usage: run_relocalization.sh [desk|xyz] [true|false]' >&2; exit 1 ;;
esac
case "$proximity" in true|false) ;; *) exit 1 ;; esac
if [ ! -f .build/replay-results/tum_xyz.db ]; then ./scripts/replay/run_tum.sh; fi
archive="$root/.build/datasets/freiburg1_desk.tgz"
if [ ! -f "$archive" ]; then
  curl -fL --retry 3 https://cvg.cit.tum.de/rgbd/dataset/freiburg1/rgbd_dataset_freiburg1_desk.tgz -o "$archive.part"
  mv "$archive.part" "$archive"
fi
printf '%s  %s\n' e983d6830916e66dc4a46a71368046b149b283de87769690e7aa4e0b9483530c "$archive" | shasum -a 256 -c -
dataset="$root/.build/datasets/rgbd_dataset_freiburg1_desk"
if [ ! -d "$dataset" ]; then tar -xzf "$archive" -C .build/datasets; fi
if [ ! -f "$dataset/surveyor-replay.json" ]; then python3 scripts/replay/prepare_tum.py "$dataset"; fi
dmg="$root/.build/native-cache/RTABMap-0.23.1-Darwin-Apple-Silicon.dmg"
printf '%s  %s\n' 4660ad2eef113b06d2066890e33c725aa1fe774f64de688063805e6747421552 "$dmg" | shasum -a 256 -c -
mount="$root/.build/relocalization-tools-mount"
hdiutil attach "$dmg" -readonly -nobrowse -mountpoint "$mount"
trap 'hdiutil detach "$mount"' EXIT
contents="$mount/RTABMap.app/Contents"
export DYLD_LIBRARY_PATH="$contents/Frameworks"
export DYLD_FRAMEWORK_PATH="$contents/Frameworks"
"$contents/bin/rtabmap-rgbd_dataset" --Rtabmap/DetectionRate 2 \
  --Kp/DetectorStrategy 8 --Vis/FeatureType 8 \
  --output "$root/.build/replay-results" --output_name tum_desk "$dataset" \
  > .build/replay-desk.log 2>&1
# Initialize with a frozen map; test only a different recorded traversal.
# Null initial localization and disable external pose/landmark priors. Odometry was
# estimated from RGB-D frames, not taken from the reference trajectory.
"$contents/bin/rtabmap-reprocess" -loc_null -nopriors -nolandmark -noimu -p \
  --Mem/IncrementalMemory false --Mem/InitWMWithAllNodes true \
  --RGBD/ProximityBySpace "$proximity" \
  "$root/.build/replay-results/tum_${map_sequence}.db;$root/.build/replay-results/tum_${test_sequence}.db" \
  "$root/.build/replay-results/tum_localization.db" \
  > .build/relocalization.log 2>&1
python3 - "$map_sequence" "$test_sequence" "$proximity" <<'PY'
from pathlib import Path
import json,re,sys
s=Path('.build/relocalization.log').read_text()
counts=re.findall(r'Total localizations on previous session\s*=\s*(\d+)/(\d+)',s)
if not counts: raise RuntimeError('No localization statistics found; inspect .build/relocalization.log')
matched,total=map(int,counts[-1])
frames=re.findall(r'\[([0-9.]+)\] Processed [^\n]+',s)
first_match=re.search(r'\[([0-9.]+)\] Processed [^\n]*ms (?:Loop|Prox) on',s)
first_observation=re.search(r'Processed (\d+)/\d+ nodes[^\n]*ms (?:Loop|Prox) on',s)
result=dict(first_match_observation=int(first_observation[1]) if first_observation else None,
    map_sequence='freiburg1_'+sys.argv[1],test_sequence='freiburg1_'+sys.argv[2],
    spatial_matching=sys.argv[3]=='true',
    accepted_map_matches=matched,processed_nodes=total,
    time_to_first_match_seconds=float(first_match[1])-float(frames[0]) if first_match and frames else None,
    prior_pose_used=False,ground_truth_role='evaluation only',
    caveat='Short partially overlapping office captures, not a house-scale or phone-ARKit benchmark')
Path(f'.build/replay-results/localization-{sys.argv[1]}-{sys.argv[3]}.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps(result,indent=2))
if matched==0: raise RuntimeError('No accepted saved-map matches; this trial failed')
PY
