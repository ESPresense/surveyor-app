# ESPresense Surveyor app

A source-available walking survey driver for ESPresense. Carry a BLE tag close to a
LiDAR-equipped iPhone or iPad and record an ARKit world-tracking trajectory for
calibration. This repository is separate from the [Surveyor service](https://github.com/ESPresense/surveyor).

**Initial implementation, not an App Store release.** JavaScript validation and
bundling run in CI. Native compilation and accuracy must be verified on a Mac and
a physical LiDAR device before distribution.

## Stack

- Expo SDK 58, React Native, React 19, TypeScript.
- ui-sdk React rendered in an Expo `use dom` component. ui-sdk uses browser DOM
  APIs; it does not render native React Native controls. Expo embeds the UI locally
  with its DOM WebView, while camera tracking and file recording remain native.
- Local Swift Expo module using ARKit world tracking with scene depth and mesh
  reconstruction enabled. This uses Apple's tracking, not a new LiDAR-only SLAM algorithm.
- PolyForm Perimeter 1.0.1: self-builds remain available alongside a planned paid App Store app.

## Run and self-build

```sh
npm ci
npm test
npm run typecheck
npm run build:web
```

`npm run web` previews the interface; browser builds do not record poses.
Expo Go and simulators cannot run this native LiDAR driver.

On macOS, install Xcode and its command-line tools, connect a LiDAR-equipped
physical iPhone/iPad, and run:

```sh
npm ci
npx expo prebuild --platform ios
npm run ios
```

Select your own Apple signing team in Xcode if prompted. Independent builds
should use their own unique `ios.bundleIdentifier` in `app.json`. Local Xcode
builds do not require an Expo cloud account. Apple's signing restrictions still
apply. Generated `ios/` files are ignored; custom code lives in `modules/`.

For Expo cloud builds, link the project to the owner's Expo account, then use
`eas build --platform ios --profile development` or `--profile production`.
These require account setup and may use paid build capacity; no cloud build is
started automatically. See [the release checklist](docs/app-store.md).

## Walking survey

1. Carry an external ESPresense-visible BLE tag close to the phone and enter its
   exact beacon ID. This version does not advertise the phone as a beacon.
2. Enter the target Companion floor ID. This labels the recording; it does not
   align the ARKit origin to that floor.
3. Start a survey, grant camera permission, and walk slowly with the camera facing
   textured parts of the room. Keep the app in the foreground.
4. Finish and use **Export latest recording** to share the JSONL file. Previous
   files remain in the app's Documents/surveys directory; latest export works
   after an app restart too. Session history, selection, and deletion UI are future work.
5. Register this session's coordinate frame to the floor plan before using its
   positions for calibration. Carrying the tag far from the phone introduces bias.

The recorder writes and synchronizes each pose at up to 5 Hz before updating the
UI. Limited tracking and depth availability are recorded explicitly. Leaving the
foreground or an ARKit interruption ends the session. A new session gets a new
frame ID and needs its own registration. Camera images and reconstructed meshes
are neither persisted nor exported in this version. Exports contain pose and
quality metadata, plus the entered `beaconId` and `floorId` in the session header.

## Surveyor driver boundary

`src/driver/protocol.ts` defines the versioned recording format, and
`src/driver/phone-driver.ts` provides a tested pose-only adapter. It requires a
session-specific, versioned rigid registration, transforms positions into the
floor-plan frame, and rejects mismatched sessions, frames, floors, and reordered
poses. Only normal tracking with scene depth yields calibration candidate poses.
It has no navigation or docking commands: the person supplies movement.

This is an **offline recording adapter**, not a live connection to Companion.
The Surveyor service still needs an import/driver registration point, map-alignment
UI, RSSI/time alignment, and optional live transport. No server endpoint is invented
or assumed here. See [the driver contract](docs/driver-contract.md).

## Validation

```sh
npm run lint
npm run typecheck
npm test
npm run bundle:ios
npm run build:web
npx expo-doctor
swift test  # Foundation-only recorder tests; requires Swift 5.9 or newer
```

`bundle:ios` validates Metro/DOM bundling, not Swift compilation. CI runs the
TypeScript checks, protocol/UI tests, and both exports. Native device testing is a
release gate, including permission denial, interruptions, tracking loss, storage
failure, export after restart, accessibility, and measured trajectory accuracy.

## Distribution

The planned App Store version is a one-time paid download. The source is available
under [PolyForm Perimeter 1.0.1](LICENSE), and you can inspect, build, and modify it
for your own use without a purchase. The license prohibits using this code to
provide a competing product, including a free or paid App Store clone. This is
source-available software; it is not licensed under an OSI open-source license.
This app license applies only to this repository. The separate Surveyor service
and the rest of the ESPresense project remain MIT licensed.
Third-party components retain their own licenses; see
[third-party notices](THIRD_PARTY_NOTICES.md). Pricing is configured in App Store
Connect, not in app code. No subscription, paywall, analytics, or cloud upload is
implemented. The store icon and other generated artwork are placeholders pending
release design. See [privacy](docs/privacy.md) and [release preparation](docs/app-store.md).
