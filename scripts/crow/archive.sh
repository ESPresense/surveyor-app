#!/bin/bash
# Archive only the source already prepared/compiled without Apple credentials.
set -euo pipefail
umask 077
mode="${1:?expected validate or release}"
[[ "$mode" == validate || "$mode" == release ]]
[[ "$(git rev-parse HEAD)" == "${CI_COMMIT_SHA:?}" ]]
cli=tools/release/node_modules/.bin/release-tools
work=".build/crow/${CI_PIPELINE_NUMBER:?}"
mkdir -p .build/crow
# A retry must not accidentally upload an archive left by an earlier attempt.
mkdir "$work"
project=.build/native/rtabmap/app/ios/RTABMapApp.xcodeproj
[[ -d "$project" ]]
"$cli" apple version --project "$project" > "$work/version.json"
build_number="$(jq -er .buildNumber "$work/version.json")"
export BUILD_NUMBER="$build_number"
export MARKETING_VERSION="$(jq -er .marketingVersion "$work/version.json")"
archive="$work/App.xcarchive"
options=(-project "$project" -scheme RTABMapApp -configuration Release
         -destination generic/platform=iOS -archivePath "$archive"
         -derivedDataPath "$work/DerivedData")
signing=(CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY='' DEVELOPMENT_TEAM='')
if [[ "$mode" == release ]]; then
    : "${APPLE_TEAM_ID:?}" "${ASC_PRIVATE_KEY:?}" "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}"
    credential_dir="$(mktemp -d)"
    trap 'rm -rf "$credential_dir"' EXIT
    printf '%s\n' "$ASC_PRIVATE_KEY" > "$credential_dir/AuthKey.p8"
    unset ASC_PRIVATE_KEY BWS_ACCESS_TOKEN
    signing=(-allowProvisioningUpdates -authenticationKeyPath "$credential_dir/AuthKey.p8"
             -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID"
             "DEVELOPMENT_TEAM=$APPLE_TEAM_ID" CODE_SIGN_STYLE=Automatic)
fi
if ! xcodebuild archive "${options[@]}" "CURRENT_PROJECT_VERSION=$build_number" \
    "MARKETING_VERSION=$MARKETING_VERSION" "${signing[@]}" > "$work/archive.log" 2>&1; then
    tail -n 100 "$work/archive.log"
    exit 1
fi
python3 scripts/release/verify_archive_names.py "$archive"
"$cli" apple verify --archive "$archive"
