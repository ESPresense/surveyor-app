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

The upstream app provides map recording, saved database loading, localization
mode, loop closure, and map export. Surveyor-specific live telemetry, house
alignment import, and replay controls will be layered on this base. Device
build success does not establish localization accuracy.

The archive contains iPhoneOS libraries. Do not link them into an iOS Simulator
binary. Recorded-dataset replay can test the SLAM backend with a separately built
host/simulator backend; it does not emulate Apple's ARKit visual-inertial
tracking. Keep reference/ground-truth poses out of the estimator's input when
benchmarking estimated localization or speed.

## TestFlight

The archive/upload pipeline is adapted from cash-maniac. The registered bundle
ID is `com.espresense.surveyor`; all generated target configurations read
`app.yaml`. See [deployment setup](../docs/testflight.md).

## House alignment

When entering saved-map localization, the HUD hashes the saved database and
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

The HUD distinguishes mapping, seeking a saved-map match, recent localization,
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

The second command bundles the resulting estimated keyframe trajectory and
paired recorded color images into a simulator playback app. It does not run
ARKit or SLAM inside the simulator. It can validate replay UI/playback separately
from physical-phone tracking. See `docs/camera-replay-datasets.md` for additional
loop-closure and relocalization datasets.

For alignment, finish any graph optimization, save the map, and reopen that
saved database before exporting geometry and aligning it. The fingerprint binds
to saved database bytes; it cannot identify unsaved graph edits in upstream's
in-memory map. Do not optimize/resume mapping and reuse an old alignment without
saving/re-exporting/revalidating the map.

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
