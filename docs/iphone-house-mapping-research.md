# iPhone SLAM and continuous localization POC

Research snapshot before implementation. See `native/README.md` for current build, replay, and validation instructions.

Research date: 2026-12-11. Revised after clarifying that locating the phone continuously is the primary requirement. No scanner/localizer has been built or benchmarked on a phone yet.

## Objective and constraints

The product is an indoor phone localizer. A rough house map supports alignment to a hand-drawn plan; a detailed architectural model is secondary. Room sizes and their relationships must remain reasonably consistent across a house-scale walk.

- Require a rear-LiDAR iPhone for the POC.
- Produce live metric x/y/z and orientation, camera-derived speed, and explicit localization health.
- Use camera/IMU/depth; wheel encoders are not required. ESP32 wheels are a possible later experiment.
- Guide the user to hold the camera approximately level and about one meter above the floor, moving smoothly and revisiting recognizable places.
- A separate application aligns the rough SLAM map to a hand-drawn map. Preserve that alignment as a named, versioned transform.
- Optionally record reception from iBeacons at known coordinates.
- Original application code is intended for PolyForm Perimeter. MIT is not a strict dependency requirement: BSD attribution is acceptable to the user.

## Revised recommendation

**Evaluate RTAB-Map's existing native iOS application first, then adapt its Swift/C++ capture and localization stack.** Retain ARKit as the visual-inertial odometry front end and use RTAB-Map for place recognition, geometrically verified loop closure, graph optimization, and localization against saved map data.

The earlier RoomPlan-first recommendation put too much weight on producing clean walls. RoomPlan remains a potential optional output, but the POC should prove reliable phone localization and global consistency first.

RTAB-Map's [project overview](https://introlab.github.io/rtabmap/) describes RGB-D graph SLAM with appearance-based loop detection and graph optimization. It also links a [free official iPhone app](https://apps.apple.com/us/app/rtab-map-3d-lidar-scanner/id1564774365), allowing an initial whole-house capture/relocalization experiment before building another app. Its [iOS source](https://github.com/introlab/rtabmap/tree/master/app/ios) is public.

The inspected [RTABMap.swift](https://github.com/introlab/rtabmap/blob/master/app/ios/RTABMapApp/RTABMap.swift) already ingests ARKit pose, timestamp, RGB, depth, and confidence. It exposes database save/open, localization mode, graph optimization, mapping statistics, postprocessing, and geometry export. That substantially reduces the initial integration work compared with porting a desktop SLAM engine.

The shared [RTABMapApp.cpp](https://github.com/introlab/rtabmap/blob/master/app/android/jni/RTABMapApp.cpp), also used by iOS, implements the important distinction between local odometry and global map coordinates: it updates a map-to-odometry transform from SLAM statistics, applies it to camera poses, and moves existing keyframe clouds to their optimized poses. Its localization mode disables incremental map growth. This is a real SLAM/localization backend rather than an uncorrected accumulation of depth frames.

## What the linked SLAM list changes

The [RTAB-Map list of open-source SLAM projects](https://github.com/introlab/rtabmap/wiki/List-of-Open-Source-SLAM-projects) was read, including its [raw contents](https://raw.githubusercontent.com/wiki/introlab/rtabmap/List-of-Open-Source-SLAM-projects.md). It is a useful discovery index, but its maintenance classifications are an October 2024 snapshot.

Filter by sensor compatibility, global correction, saved-map localization, and iOS practicality—not star count or the word LiDAR alone.

| Candidate | Global consistency/localization | iPhone practicality | License/evidence |
| --- | --- | --- | --- |
| [RTAB-Map](https://github.com/introlab/rtabmap) | Loop detection, geometric verification, graph optimization, persistent map and localization mode. | Strongest first trial: existing iOS capture, native bridge, and published app. | [BSD-3-Clause](https://github.com/introlab/rtabmap/blob/master/LICENSE); dependencies require separate review. |
| [stella_vslam](https://github.com/stella-cv/stella_vslam) | RGB-D/mono/stereo SLAM, loop closing, pose-graph optimization, loop bundle adjustment, save/reload. | Closest complete alternative; no turnkey iPhone adapter verified. Would need capture integration and depth reintegration for rough geometry. | Current README declares BSD-2-Clause; [license](https://github.com/stella-cv/stella_vslam/blob/main/LICENSE) delegates to component texts. Versions before 0.3 are explicitly GPL derivatives; avoid those. |
| [Kimera-VIO](https://github.com/MIT-SPARK/Kimera-VIO) + [Kimera-RPGO](https://github.com/MIT-SPARK/Kimera-RPGO) | VIO plus optional loop closure/global optimization. RPGO can be used as a separate robust optimizer. | More custom work. RPGO alone does not supply loop detection/geometric verification; no verified ready-made iOS app. | [VIO BSD-2](https://github.com/MIT-SPARK/Kimera-VIO/blob/master/LICENSE.BSD), [RPGO BSD-2](https://github.com/MIT-SPARK/Kimera-RPGO/blob/master/LICENSE.BSD). |
| [maplab](https://github.com/ethz-asl/maplab) | Visual-inertial mapping, optimization, and localization. | Desktop/ROS research framework; possible offline comparison rather than first phone implementation. | [Apache-2.0](https://github.com/ethz-asl/maplab/blob/master/LICENSE). |

The [stella global-optimization implementation](https://github.com/stella-cv/stella_vslam/blob/main/src/stella_vslam/global_optimization_module.cc) was checked for actual loop-detection/optimization behavior. Full device performance and dependency compatibility remain untested.

Do not assume a robotic LiDAR package accepts iPhone depth directly. For example, [LIO-SAM's documented input requirements](https://github.com/TixiaoShan/LIO-SAM#prepare-lidar-data) include per-point scan timing and ring organization for LiDAR deskewing; the phone exposes depth images instead. That makes it a less direct starting point.

Other exclusions: [ORB-SLAM3](https://github.com/UZ-SLAMLab/ORB_SLAM3) is GPLv3 unless separately licensed; [ElasticFusion](https://github.com/mp3guy/ElasticFusion) currently states non-commercial-only use and requires desktop GPU infrastructure. [Record3D](https://github.com/marek-simonik/record3d) publishes desktop receiver code, not its iOS app, under LGPL-2.1. [KISS-ICP](https://github.com/PRBonn/kiss-icp) is principally LiDAR odometry; it is not by itself the saved-map global localization system needed here.

## Architecture: locate first, render second

Keep three explicitly named coordinate frames:

1. **Odometry frame:** fast local camera motion from ARKit; suitable for short-window speed estimation while tracking is healthy.
2. **SLAM map frame:** corrected by loop closures and saved-map localization.
3. **House-plan frame:** the hand-drawn/reference-map frame, aligned by the separate application.

The proposed transform composition is:

`T_house_camera(t) = T_house_map × T_map_odom(t) × T_odom_camera(t)`

Here `T_A_B` maps coordinates in frame B into frame A. This describes our integration contract, not a claim that every native callback exposes this exact notation. The native backend already maintains the map/odometry distinction; expose its correction and health through a small interface.

ARKit remains useful even though the emphasis is SLAM: it supplies camera/IMU local tracking without wheel encoders. RTAB-Map supplies the additional persistent/global localization layer we need to evaluate. The [core interface](https://github.com/introlab/rtabmap/blob/master/corelib/include/rtabmap/core/Rtabmap.h) documents mapping/localization modes and their graph behavior.

### Mapping, alignment, and subsequent use

- **Create the localization map:** walk connected rooms, observe room entrances from multiple angles, and revisit earlier locations. Retain keyframes, visual features, depths, and graph data in the RTAB-Map database.
- **Make a rough display map:** project optimized keyframe geometry to a floor plan or extract coarse wall segments. It needs enough room shape/adjacency for the existing matcher, not architectural detail.
- **Align:** the separate application estimates the house-plan transform. A sketch may have arbitrary scale or local distortion; use translation/rotation/scale as needed and report residuals. A single transform cannot make a distorted sketch metrically exact. Keep SLAM coordinates and speed in meters regardless of display scaling.
- **Locate continuously:** use the saved SLAM database to recognize mapped places and correct the current map-to-odometry relationship while local odometry supplies intervening poses. Test both uninterrupted operation and restarting in an already mapped room.
- **Handle loss honestly:** distinguish local tracking from a verified match to the saved map. After restarting, local x/y/z may be valid relative to a new origin but is not yet house-referenced. Publish no authoritative house position until relocalized; mark stale/extrapolated positions clearly.

An exported PLY/OBJ mesh or wall JSON is not the localization database. Keep the visual/keyframe information needed to recognize places. When map optimization changes old geometry, update the rough map from corrected keyframe poses. Do not assume a final alignment remains valid after a major map revision: version the map and recompute/revalidate alignment when needed. Freezing the accepted map for routine localization makes this simpler.

## Camera-derived speed and simple capture guidance

The inspected iOS source already has timestamped ARKit camera transforms. We can derive camera velocity from these poses; no wheel input is necessary. Apple's [camera transform](https://developer.apple.com/documentation/arkit/arcamera/transform) and [frame timestamp](https://developer.apple.com/documentation/arkit/arframe/timestamp) provide the underlying measurements.

Proposed estimator: fit position versus time over a short rolling window (initially about 0.3–0.5 seconds, then tune). Use the fitted velocity projected onto the gravity-aligned floor plane for walking speed, and retain 3D velocity separately. Use capture timestamps rather than callback intervals. Suppress or invalidate estimates across tracking loss, session resets, relocalization discontinuities, invalid timestamps, and implausible jumps.

**Do not differentiate globally corrected map positions directly.** A loop closure can shift the map position even while the camera is stationary. Use local odometry increments for physical speed, then rotate velocity into the map frame if needed. ARKit itself may also make corrections, so track discontinuities instead of assuming perfect local continuity.

Suggested user guidance:

- Camera facing approximately horizontally, held roughly one meter above the floor.
- Move smoothly; turn slowly enough to retain recognizable scene overlap.
- Observe textured walls, furnishings, and doorways; avoid pointing only at a blank wall or floor.
- Revisit a recognizable junction/start location when asked to close a loop or recover localization.

One-meter height is a capture convention, not a measurement that magically fixes scale or z. Use estimated gravity/floor geometry and retain measured vertical motion; do not force z to a constant. The estimated speed is camera speed, so hand sway can differ from the user's body motion. The short window reduces that effect but must be validated.

## POC output contract

| Output | Purpose |
| --- | --- |
| `localization.db` | Persistent SLAM/keyframe/feature data required for later place recognition and optimization. |
| Live pose stream | Timestamp, map ID/version, position/orientation, coordinate frame, tracking/localization status, last accepted map match, correction/discontinuity markers. |
| Live motion stream | Smoothed planar speed and 3D velocity, validity, timestamp, estimator window/latency. |
| Raw odometry log | Timestamped local poses and tracking states for diagnosis and replay. |
| Optimized graph/keyframes | Corrected node poses and links for geometry reconstruction and checking drift. |
| Rough-map export | Metric points/occupancy/wall segments, floor elevation, origin/axes, plus optional preview geometry. |
| House alignment | Direction, scale if relevant, units, floor ID, map version, matching residuals. |
| Beacon observations | Optional identity/RSSI/times and known positions in a named reference frame. |

The output schema is proposed, not an assertion that the existing app already exports every field. Native adaptations must expose the required telemetry. Do not label a heuristic status value as calibrated position uncertainty.

Declare axes and matrix layout. ARKit is Y-up, while a house-plan consumer may expect Z-up; apply an explicit basis conversion to both geometry and poses. RTAB-Map's bridge has its own conversions, so verify the complete chain with controlled translations/rotations rather than applying an axis swap twice. Distinguish camera position from floor projection.

## Known iBeacons

Record beacons as optional survey/association data. They can provide room identity or coarse consistency checks, but do not replace visual/depth localization. Apple's [ranging guidance](https://developer.apple.com/documentation/corelocation/determining-the-proximity-to-an-ibeacon-device) cautions against treating signal strength as precise distance. A known beacon coordinate plus noisy RSSI is not an exact phone position.

Preserve beacon observation/receipt timestamps and the conversion between wall-clock time and AR capture time. Keep known beacon coordinates in their declared house/reference frame until alignment is available. Any subsequent fusion needs a robust, weak measurement model; it is not automatically enabled by adding CoreLocation ranging.

## Licensing decision

The user's intended application license is **PolyForm Perimeter**; attribution is acceptable. BSD-3-Clause is consequently an acceptable candidate license for research/integration, rather than a reason to reject RTAB-Map.

From the actual [RTAB-Map license](https://github.com/introlab/rtabmap/blob/master/LICENSE), source distributions must retain copyright, conditions, and disclaimer; binary distributions must reproduce them in accompanying material. Author/contributor names cannot imply endorsement without permission. BSD does not require releasing our source or licensing our original code under BSD. Keep third-party code under its applicable terms and our original code under the chosen application license. A competitor can still obtain/use upstream RTAB-Map independently under BSD.

[PolyForm Perimeter 1.0.1](https://polyformproject.org/licenses/perimeter/1.0.1) restricts providing competing products using the licensed software. Those restrictions can apply to our original protected code, but cannot erase rights granted by upstream BSD code. Perimeter is a source-available license with use restrictions, not a permissive open-source license.

The complete RTAB-Map build is not covered by its root license alone. Its [licensing page](https://introlab.github.io/rtabmap/#license) specifically distinguishes OpenCV builds with/without nonfree features. The inspected [iOS dependency script](https://github.com/introlab/rtabmap/blob/master/app/ios/RTABMapApp/install_deps.sh) enables nonfree OpenCV and builds several solver/geometry libraries. For our product, select an appropriate feature/solver configuration and verify the linked dependency terms rather than copying that build unexamined. The root application LICENSE is PolyForm Perimeter; upstream files retain their own terms.

## Evaluation sequence and success criteria

Start with the existing RTAB-Map iOS app to establish feasibility, then add the required pose/speed/status stream in the native code. Swift plus its C++ backend is the preferred POC path. Expo can host it later through a native module, but it is not the first technical risk. No ROS runtime or wheels are inherently required by the existing iOS path.

1. **Local motion:** stand still, rotate in place, and walk a measured corridor at timed slow/normal speeds. Check zero-speed bias, speed error/latency, and axis/unit correctness.
2. **Whole-floor loop:** map connected rooms and return to a marked start. Record accepted/rejected loop closures and compare raw versus optimized paths. Check independent room widths and relative doorway positions after correction, not only the endpoint.
3. **Continuous localization:** revisit every room using the saved map. At marked checkpoints compare reported house position to known references. Track wrong-room matches, time since last verified match, position error, and update latency.
4. **Recovery:** cover/uncover the camera, leave/reenter a mapped area, and restart in several rooms. Measure time to relocalize, failure rate, and whether status correctly indicates uncertainty.
5. **Practical robustness:** repeat with different lighting, reverse viewing directions, minor furniture changes, and a longer capture; monitor thermal throttling, battery, memory, and frame processing delays.
6. **Sketch alignment:** fit the transform with the separate matcher and check held-out room/checkpoint residuals. Distinguish sketch distortion from SLAM error. Absolute building-wide z needs a vertical reference in addition to a 2D sketch.

No accuracy promise is established yet. Success means a useful, stable phone position in the house frame with honest recovery behavior; visual map quality alone is not sufficient. Choose numerical acceptance thresholds from the actual positioning use case before judging a recorded run.

## Validation status

This revision is research/documentation only. Sources were retrieved through the connected Wigolo tools; repository code/license files and the linked project index were inspected. No iPhone performance or localization result is claimed.

Repository lint/typecheck attempts from the initial research could not execute: dependencies are absent and npm registry DNS failed (`ENOTFOUND registry.npmjs.org`). No application code or dependencies were changed. The earlier RoomPlan-first design is superseded by this localization-first SLAM design.
