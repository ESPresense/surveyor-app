# App Store release preparation

Distribution goal: one-time paid download, with source available under PolyForm Perimeter
1.0.1 for self-builds. A launch price of a few dollars is a product decision;
no price or store listing has been set. No in-app purchase SDK is needed for this
paid-download model. The source-available license permits personal self-builds
and modifications, but prohibits providing competing products, whether free or
paid. The official purchase offers a conveniently signed, reviewed installation
and updates. Third-party dependencies retain their own licenses.

## Owner setup

- Choose the publishing Apple Developer account and app ownership.
- Confirm/reserve `org.espresense.surveyor`, or set the owned bundle identifier.
- Link the Expo project to the owner's account to generate its EAS project ID.
- Create the App Store Connect record and configure build/signing credentials.
- Accept Apple's Paid Apps Agreement and complete required tax/banking setup.
- Select base-country pricing in App Store Connect before submission.
- Supply real support/privacy URLs and a publisher contact address.

No credentials or Apple team IDs are committed. The `eas.json` profiles prepare
internal development/preview builds and an auto-incremented production build.
Submission is intentionally manual after setup and release validation.

## Release gates

- Compile Swift and run on a physical LiDAR iPhone and iPad; test more than one
  supported model/OS. iOS bundle export alone is insufficient.
- Validate a closed walking loop, revisit reference points, and quantify drift,
  floor registration residuals, timing error, and BLE tag/camera offset.
- Complete service import or live driver integration and demonstrate a useful
  end-to-end ESPresense calibration survey before selling the app.
- Add registration UX, recording history/deletion, and useful scan feedback.
- Verify camera-denied/settings recovery, foreground/background transitions,
  interruptions, low storage, crash recovery, and exports after restart.
- Check VoiceOver, Dynamic Type, contrast, and control focus in the embedded DOM
  UI on a physical device; ensure the interface provides a useful native app.
- Replace generated icon/assets, prepare screenshots and honest feature claims.
- Prominently state LiDAR hardware and external BLE-tag requirements before
  purchase. ARKit capability filtering does not guarantee a LiDAR scanner.
- Review the dependency inventory/privacy manifests, App Privacy declarations,
  export-compliance answers, current review requirements, and content rating.
- Resolve or explicitly assess dependency advisories before release. The initial
  SDK 58 scaffold reports a transitive minimatch advisory via @expo/fingerprint;
  do not use `npm audit fix --force` to downgrade Expo to an unrelated SDK.
- Distribute a TestFlight build and verify actual behavior before review.

After those gates and account setup, use:

```sh
npx eas-cli build --platform ios --profile production
npx eas-cli submit --platform ios --profile production
```

These commands may incur charges and submit externally; they have not been run.

## Primary references

- [Paid app pricing and agreement](https://developer.apple.com/help/app-store-connect/manage-app-pricing/set-a-price/)
- [Expo local builds](https://docs.expo.dev/build-reference/local-builds/)
- [Expo DOM components](https://docs.expo.dev/guides/dom-components/)
- [ARKit scene reconstruction](https://developer.apple.com/documentation/arkit/arworldtrackingconfiguration/scenereconstruction)
