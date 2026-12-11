# Alpha deployments and TestFlight

Adapted from `TerastarLabs/cash-maniac` using the same Crow/shared-release-tools
architecture, not a second Fastlane uploader or paid macOS GitHub build.

Canonical app identity is in `app.yaml`:

- App Store name: ESPresense Surveyor
- Bundle short name: ESP Surveyor (`ios.bundleName`, at most 15 characters)
- Home-screen display name: ESPresense Surveyor (`ios.displayName`)
- Bundle: `com.espresense.surveyor`
- App Store Connect ID: `6846175486`

The registered bundle ID alone is not an App Store Connect app record; both
have been supplied for this app. Signing uses the Apple team resolved from
Bitwarden, never the upstream RTAB-Map development team.

## Routing

1. Apply the exact **`alpha` PR label** to an open, same-repository PR.
2. `.crow/alpha.yaml` invokes the pinned `release-tools deploy alpha`. It reads
   the live PR and creates a GitHub `alpha` deployment pinned to its exact head
   SHA, with auto-merge disabled. Further pushes/label edits re-evaluate the PR.
3. `.crow/testflight.yaml` runs only for that deployment event. It verifies the
   checked-out SHA, tests and prepares the native dependency tree without Apple
   credentials, then signs an archive with the Bitwarden Apple credentials.
4. Shared `release-tools apple verify` checks bundle/version/build, source SHA,
   and UUID-matched symbols. `apple upload` rechecks the live release candidate,
   validates the Apple app/group, retains a diagnosable archive, uploads through
   Xcode, waits for processing, and assigns it to the internal **Alpha** group.

Removing the alpha label or moving the PR head invalidates a queued candidate.
This does not merge the PR or publish to the public App Store. No Beta/main
uploader is configured. Merely opening a PR does not upload a build.

`.crow/validate.yaml` performs credential-free tests and unsigned archiving for
PRs/main. `.crow/apple-inspect.yaml` is a manual read-only identity/group check
with `APPLE_INSPECT=true`. `.crow/distribute.yaml` is manual recovery using
`DISTRIBUTE_BUILD`: it distributes an already uploaded build from its retained
manifest, rather than rebuilding/reuploading a potentially ambiguous result.

## Crow and credential setup

Surveyor is enabled in Crow. Its webhook must retain `pull_request`, `push`, and
`deployment` subscriptions; deployment-triggered pipelines must be enabled.
Do not print the webhook URL because it contains a signed credential.

Configure a repository secret named `bws_access_token` in Crow, scoped to
`pull_request`, `pull_request_edited`, `deployment`, and `manual` events.
Its Bitwarden project must supply exactly one nonempty value for:

- `GH_TOKEN_ESPRESENSE`: GitHub token with read access to this ESPresense repo
  and its PRs, plus deployment-write permission. Use the ESPresense-owned
  token so cash-maniac keeps its TerastarLabs credentials. If another vault key
  is used, set `GH_TOKEN_BWS_KEY` in the caller environment.
- `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY`: credentials
  for the Apple team owning this app and its registered bundle ID.

The wrapper resolves only the selected command's credentials and removes the
Bitwarden access token from the child. Signing keys are written only into a
private temporary directory and removed on exit. Tool installation and native
source/dependency compilation run before credential exposure.

The Apple app needs an internal `Alpha` group with automatic distribution off.
The inspect job verifies its identity/group metadata without uploading. The
shared uploader rejects missing/mismatched groups and wrong app IDs.

## Privacy manifest

The app bundles `native/Resources/PrivacyInfo.xcprivacy`: app-only preferences
(CA92.1), elapsed-time tracking (35F9.1), and app-container file metadata
(C617.1). These correspond to the current settings, tracking HUD, and database
browser, using [Apple's approved reasons](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons).
Mapping data stays on-device unless the user exports it; the manifest declares
no tracking or developer data collection. Revisit it if remote telemetry or
additional SDKs are introduced.

## Versions and tooling

`tools/release/package.json` and lockfile copy cash-maniac's 0.5.7 release and
integrity. Runtime is Node 22.12+, with `bws`, `jq`, CMake, Python 3 and Xcode on
the macOS Crow agents. `scripts/native/install_tools.sh` installs the pinned
Ruby xcodeproj generator if absent. The native dependency archive is public,
checksum-verified, and downloaded without a GitHub credential.

Build number = `CI_PIPELINE_NUMBER + 100`. Marketing version follows shared
release-tools: `<project major>.<build // 1000>.<build % 1000>`.
For the configured major 1, pipeline 1 produces `1.0.101 (101)`. Both values are
stamped into the archive; upload does not silently replace them.

A reused pipeline work directory is rejected to avoid accepting a stale archive.
A recovery keeps the original build/version and verifies its retained source.

## Local unsigned validation

```sh
npm ci --prefix tools/release --no-audit --no-fund
bash scripts/native/install_tools.sh
bash scripts/native/dependencies.sh
# Use an unused local pipeline number. No Apple credentials are involved.
CI_REPO=ESPresense/surveyor-app CI_COMMIT_SHA=$(git rev-parse HEAD) \
  CI_PIPELINE_NUMBER=1 bash scripts/crow/archive.sh validate
crow-cli --disable-update-check lint --strict .crow/
python3 -m unittest discover -s scripts/release -p 'test_*.py'
```

Native device archives passed unsigned and signed validation: app identity,
source SHA, UUID-matched symbols, privacy manifest, and final packaged names.
Crow inspection and the App Store Connect UI confirmed the correct app record,
bundle ID, and Apple ID, and internal Alpha/Beta groups with automatic
build distribution disabled. Alpha currently has no testers.

Apple accepted transport of builds 108, 114, and 117 but subsequently rejected
all three with ITMS-90129. Rejected deliveries did not appear in the builds API,
so the uploader reported a processing timeout; Apple's email supplied the actual
validation error. A successful upload alone must not be reported as a testable
TestFlight build.

Build 108 used short bundle name `Surveyor`; build 114 used the registered
19-character name, which exceeds Apple's documented 15-character short-name
limit. Build 117 corrected the short name to `ESP Surveyor`, but still failed
with display name `Surveyor`. The length correction was therefore not sufficient
to resolve ITMS-90129.

The next controlled delivery retains short name `ESP Surveyor` and bundle ID
`com.espresense.surveyor`, and changes only the display name to the registered
`ESPresense Surveyor` name, as approved by the user. The generic name `Surveyor`
is a suspect, not a confirmed cause; final acceptance still needs verification.
Archive validation enforces both configured names and the short-name limit.

The existing dependency-set distribution review noted in `native/README.md`
still applies; this plumbing does not change third-party license terms.
