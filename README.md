# ESPresense Surveyor

Native iPhone SLAM/localization proof of concept. The goal is continuous phone
position in a house coordinate frame; the rough map exists to support alignment
to a hand-drawn plan.

Surveyor uses RTAB-Map's iOS capture path, ARKit local odometry and LiDAR
depth. A top-down floor plan shows walls in charcoal, observed space in mint,
and the walking route in blue. Speed comes from local camera motion.

## On the phone

1. **Quick Map**: name the floor, hold the rear camera level about 1 m up,
   and walk through the rooms. Look at walls and textured doorways as you
   go. Return to the start to give SLAM a chance to correct drift. Tap
   **Save map**. No mesh assembly or export step is needed.
2. **Live Walk**: open a saved map, including a compatible scan from build
   120. Start facing a familiar doorway and move slowly until **Located**.
   Follow the blue path and map XYZ. The old route is dashed. Pinch or drag
   to inspect the plan, tap the arrow to follow the phone, or fit the floor.
3. **Finish walk**: save the latest route and fill in newly seen walls.
   Live Walk keeps the localization database fixed. For reliable recognition
   in a room you missed altogether, make a new Quick Map including that room.
4. Share the floor plan from the toolbar for external alignment. The camera
   database stays on the phone. See the [JSON contract](native/README.md#floor-plan-and-walk-output).

## Device build

Requires macOS, Xcode, CMake, Ruby with the `xcodeproj` gem, Python 3, and GitHub
CLI. Native dependencies are pinned; generated sources and build output stay
under `.build/` rather than modifying the upstream submodule.

```sh
git submodule update --init vendor/rtabmap
./scripts/native/build.sh
```

The output is an **unsigned iPhoneOS app**. To install, open the staged project
at `.build/native/rtabmap/app/ios/RTABMapApp.xcodeproj`, select your own development
team, and run on a rear-LiDAR iPhone with iOS 17+.

This is an evaluation build, not a release/distribution configuration. The
upstream prebuilt dependency archive includes optional mixed-license/nonfree
components. See [native build and licensing notes](native/README.md) and
[third-party notices](THIRD_PARTY_NOTICES.md).

## Recorded camera replay

```sh
./scripts/replay/run_tum.sh
./scripts/replay/run_relocalization.sh desk true
./scripts/replay/build_simulator.sh
```

The replay script downloads/verifies the TUM `freiburg1_xyz` RGB-D sequence and
upstream macOS SLAM tools, then estimates a trajectory and saves a SLAM database.
Ground truth is used only for evaluation. The simulator projects the paired
depth images at estimated keyframe poses using the same wall extraction and
drawing code. It does **not** run ARKit/SLAM in the simulator.
See [dataset research](docs/camera-replay-datasets.md).

To run the built playback app, use a simulator UDID from `xcrun simctl list`:

```sh
xcrun simctl install <UDID> .build/simulator-derived/Build/Products/Debug-iphonesimulator/SurveyorReplay.app
xcrun simctl launch <UDID> io.espresense.surveyor.replay
```

Use `--show-all` to view the completed recording. Launch with `--two-rooms`
for a separate, clearly labeled synthetic wall/doorway projection test.

## TestFlight

Apply the `alpha` PR label to create an immutable-SHA deployment; Crow then signs
and uploads it to internal TestFlight Alpha. Apple identity is canonical in
`app.yaml`. See [setup, credentials, and recovery](docs/testflight.md).

## Checks

```sh
swift test --package-path native --scratch-path .build/native-core-tests
python3 -m unittest discover -s scripts/replay -p 'test_*.py'
python3 -m unittest discover -s scripts/release -p 'test_*.py'
for script in scripts/native/*.sh scripts/crow/*.sh scripts/replay/*.sh; do bash -n "$script" || exit; done
ruby -c scripts/native/configure.rb
```

Native Swift compilation replaces the removed Expo/TypeScript checks.
[Detailed integration and house-alignment contract](native/README.md).

## Validation so far

- Unsigned native iPhoneOS app builds with Xcode 27.2.
- Motion and house-transform unit tests pass.
- A real RGB-D replay processed 792 paired frames. The upstream 0.23.1 tool
  reported 0.010649 m translational RMSE on this short laboratory sequence.
  This does not measure house-scale accuracy or Apple's live tracking.
- Saved-map replay on a separate traversal accepted 26/52 processed observations
  with no supplied initial location. This is a capability smoke test, not a
  measure of continuous positioning accuracy.
- Recorded-image/estimated-trajectory playback builds and launches in iOS Simulator.
- Physical-phone localization, lighting changes, tracking recovery, thermal
  behavior, and whole-house room relationships remain to be validated.

Application code: [PolyForm Perimeter 1.0.1](LICENSE). Upstream RTAB-Map: BSD-3-Clause.
