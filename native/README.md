# Native localization POC

The native base is RTAB-Map, pinned as `vendor/rtabmap`. Original Surveyor
code is covered by the root PolyForm Perimeter license. RTAB-Map retains its
BSD license; see its LICENSE and the root THIRD_PARTY_NOTICES.md.

## Build a device app

Requires macOS, Xcode, CMake, Python 3, GitHub CLI (`gh`), and network access.

```sh
git submodule update --init vendor/rtabmap
./scripts/native/build.sh
```

The preparation step stages a working copy in `.build/native/rtabmap`, verifies
the SHA-256 of upstream's dependency archive, and raises upstream's deployment
target to iOS 17 for current Xcode. It never modifies the pinned checkout.
Build logs live in `.build/native-logs/`. The unsigned output must be signed
with your own development team before installation on a physical LiDAR iPhone.
Open the staged Xcode project to select the team and run on that device.

This is an evaluation build using upstream's prebuilt libraries, **not an
approved commercial distribution configuration**. The archive includes optional
nonfree/mixed-license components. Select/rebuild the dependency subset and
complete its notice review before distributing the product.

The staged app replaces the upstream mesh UI with Surveyor’s SwiftUI workflow.
It uses a single ARSession and upstream's RTABMap.postOdometryEvent capture path.
The bridge reads the physical device pose at the frame timestamp and applies
the latest SLAM correction in the native Z-up basis. No second basis conversion
or orbit camera is involved. Camera speed uses only local ARKit samples.

The archive contains iPhoneOS libraries. Do not link them into an iOS Simulator
binary. Recorded-dataset replay can test the SLAM backend with a separately built
host/simulator backend; it does not emulate Apple's ARKit visual-inertial
tracking. Keep reference/ground-truth poses out of the estimator's input when
benchmarking estimated localization or speed.

## TestFlight

The archive/upload pipeline is adapted from cash-maniac. The registered bundle
ID is `com.espresense.surveyor`; all generated target configurations read
`app.yaml`. See [deployment setup](../docs/testflight.md).

## Floor plan and walk output

- Quick Map runs graph SLAM on disk, without creating a mesh or retaining a
  rendered point cloud. RTAB-Map selects at most two keyframes per second.
  It keeps the descriptors and RGB-D data used for recognition, downsampling
  stored color after feature detection and saving depth in 16-bit format.
  The plan is rebuilt from corrected keyframes at save. Old scans with
  calibrated depth and optimized poses can be projected one node at a time.
- Live Walk starts with no assumed location and opens the database read-only.
  A geometrically accepted loop or proximity match enables map XYZ. For two
  seconds, depth observations may add new cells. After that the orange marker
  indicates odometry only. After ten seconds the marker and XYZ disappear.
  A tracking failure clears the fix immediately. A new match is required.
  Filling a wall does not train new visual landmarks or move the map origin.
- Floor-plan generation takes a ±65 cm band around the camera and looks for
  at least 35 cm of vertical support within a narrow range and bearing.
  It traces observed space up to those surfaces and requires repeated hits.
  Tall furniture, glass, reflections and missing depth can mislead this
  approximation. Use one map per level; Z is relative to the mapping origin.
- The app stops and attempts to save on backgrounding, interruptions, low
  memory or low storage. A new scan never intentionally overwrites another
  named database. The floor grid is limited to 250,000 cells; the walk retains
  up to 32,000 sampled positions. The database itself grows during Quick Map.

Share **`<name>.db.floorplan.json`** from the toolbar, or use Files/Finder.
Keep **`<name>.db`** for relocalization. The plan is versioned and contains:

| Field | Meaning |
| --- | --- |
| `version` | 1 |
| `databaseSHA256` | Lowercase SHA-256 of the exact saved database |
| `inputFrame` | `rtabmap_z_up_meters`; X/Y floor, Z up |
| `cellSizeMeters` | 0.08; grid resolution, not an accuracy claim |
| `walls`, `observed` | Unordered arrays of integer [i,j] cells, occupied and seen clear respectively. Missing cells are unknown. Cell centers in meters: [(i+0.5)×0.08, (j+0.5)×0.08]. |
| `mapPath` | Corrected Quick Map keyframe path, as an array of segments of [x,y,z] meter samples |
| `lastWalk` | Latest completed localized walk in the same format. Don't connect different segments. |

The path is spatially sampled, not a timed velocity signal. The live view
gets pose, tracking quality, speed and optional house position together through
`SurveyCapture.onSnapshot`. A walk with no confirmed positions leaves the
previously saved walk intact. Saving another walk replaces just the last route
and merges the additional observed cells.

## House alignment

When saving or opening a map, Surveyor hashes the saved database and
writes `<name>.db.identity.json` next to it. The external map matcher should
return `<name>.db.alignment.json` into the same app Documents directory (via
Files/Finder file sharing). Stop/restart localization to load a new alignment.
The SHA-256 binds the transform to those exact saved database bytes; saving a
modified map invalidates it. This avoids silently reusing a transform with a
different map/session origin.

Example structure (substitute the emitted digest and your transform):

```json
{
  "databaseSHA256": "digest-from-identity-file",
  "inputFrame": "rtabmap_z_up_meters",
  "outputUnits": "m",
  "mapToHouse": [1,0,0,0, 0,1,0,0, 0,0,1,0, 10,20,0,1]
}
```

The matrix is column-major and maps RTAB-Map's corrected Z-up coordinates to the
house frame. Translation above is (10,20,0). Proper rigid transforms and uniform
positive-scale similarities are accepted; shears, reflections, invalid matrices,
and mismatched maps are rejected. Output coordinates use `outputUnits`; physical
camera speed remains m/s even if the drawing uses pixels. A 2D drawing alone
cannot establish an absolute building-wide vertical datum.

The display distinguishes mapping, seeking a saved-map match, recent localization,
aging odometry-only localization, and unavailable tracking. These are operational
states, not calibrated accuracy bounds. At 10 seconds without an accepted map
match it suppresses the map/house coordinates. Those initial timing thresholds
need real-device evaluation. Speed uses only healthy local ARKit tracking;
position jumps, gaps, and invalid times restart its estimator window.

## Recorded camera replay

```sh
./scripts/replay/run_tum.sh
./scripts/replay/build_simulator.sh
```

The first command downloads/verifies TUM's small debugging sequence and the
upstream macOS tools, associates RGB/depth timestamps, estimates motion with
RGB-D odometry, and saves a SLAM database/trajectory. It uses GFTT/ORB features;
reference poses are used only for scoring. Each rerun replaces these derived
`.build/replay-results/tum_xyz*` results, never real app recordings.

The second command bundles estimated keyframes, color and paired 16-bit
depth images. The viewer converts RTAB-Map's format-1 trajectory back to
the map basis, applies Freiburg 1 calibration, and runs the same wall detector,
grid and floor-plan drawing code. The desktop sequence has no ARKit speed
samples. The separate `--two-rooms` test uses generated depth rays and known
poses to check geometry only. Neither mode tests iPhone tracking.

Export after Quick Map finishes. If an external tool optimizes or edits the
database, reopen it, export again and compute a fresh alignment.

To exercise saved-map localization on a second traversal:

```sh
./scripts/replay/run_relocalization.sh desk true
```

This creates a map from `freiburg1_desk`, then localizes the separate
`freiburg1_xyz` capture against it with null initial localization and external
pose/landmark priors disabled. Optional arguments `xyz false` test a smaller map
against the larger traversal with spatial matching disabled. The script writes
a summary and raw logs under `.build/`; match counts are not position accuracy.

Observed development runs with upstream's **desktop 0.23.1 binary**:

- xyz mapping: 792 paired RGB-D frames; translational RMSE 0.010649 m on the
  initial run and 0.012356 m on a repeat. Feature/optimization results are not
  bit-for-bit deterministic.
- desk map → xyz localization, spatial matching enabled: 26 accepted matches
  in 52 processed nodes, first accepted match at node-observation 2.
- xyz map → desk localization, spatial matching disabled: only 1 accepted match
  in 39 nodes. Sparse map coverage and constrained matching are significant.

These are short, partly overlapping office captures, not whole-house or
physical-iPhone results. The native app builds the separately pinned source
revision listed in THIRD_PARTY_NOTICES.md; desktop replay is not a binary-identical
benchmark of that device build. House-scale drift and recovery remain device
acceptance gates.
