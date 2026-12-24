#!/usr/bin/env bash
set -euo pipefail
umask 077

readonly bundle_id=com.ktravelhtml.asterlauncher
readonly signing_mode="${ASTER_SIGNING_MODE:-manual}"
if [[ "$signing_mode" != automatic && "$signing_mode" != manual ]]; then
    echo "::error::Invalid signing mode: $signing_mode"
    exit 1
fi
if [[ "${ASTER_VALIDATE_SIGNING_ONLY:-false}" == true ]]; then
    required=(APPLE_TEAM_ID APPLE_DISTRIBUTION_P12_BASE64 APPLE_DISTRIBUTION_P12_PASSWORD
              APPLE_APPSTORE_PROFILE_BASE64 RUNNER_TEMP GITHUB_RUN_NUMBER GITHUB_RUN_ATTEMPT)
elif [[ "$signing_mode" == automatic ]]; then
    required=(APPLE_TEAM_ID ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8_BASE64
              RUNNER_TEMP GITHUB_RUN_NUMBER GITHUB_RUN_ATTEMPT)
else
    required=(APPLE_TEAM_ID APPLE_DISTRIBUTION_P12_BASE64 APPLE_DISTRIBUTION_P12_PASSWORD
              APPLE_APPSTORE_PROFILE_BASE64 ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8_BASE64
              RUNNER_TEMP GITHUB_RUN_NUMBER GITHUB_RUN_ATTEMPT)
fi
for name in "${required[@]}"; do
    if [[ -z "${!name:-}" ]]; then
        echo "::error::Missing TestFlight setting: $name"
        exit 1
    fi
done

if [[ ! "$APPLE_TEAM_ID" =~ ^[A-Z0-9]{10}$ || ! "$GITHUB_RUN_NUMBER" =~ ^[1-9][0-9]{0,3}$ ||
      ! "$GITHUB_RUN_ATTEMPT" =~ ^[1-9][0-9]?$ ]]; then
    echo "::error::Check the Apple team ID and build number."
    exit 1
fi
readonly build_number="$GITHUB_RUN_NUMBER.$GITHUB_RUN_ATTEMPT"

signing_dir="$(mktemp -d "$RUNNER_TEMP/aster-testflight.XXXXXX")"
readonly signing_dir
readonly keychain="$signing_dir/signing.keychain-db"
installed_profiles=()
profile_uuid=""
profile_name=""
identity=""
cleanup() {
    if ((${#installed_profiles[@]} > 0)); then
        for item in "${installed_profiles[@]}"; do
            rm -f -- "$item"
        done
    fi
    security delete-keychain "$keychain" >/dev/null 2>&1 || true
    rm -rf -- "$signing_dir"
}
trap cleanup EXIT

if [[ "${ASTER_VALIDATE_SIGNING_ONLY:-false}" != true ]]; then
    if [[ ! "$ASC_KEY_ID" =~ ^[A-Z0-9]{10}$ || ! "$ASC_ISSUER_ID" =~ ^[a-fA-F0-9-]{36}$ ]]; then
        echo "::error::Check the App Store Connect key ID and issuer ID."
        exit 1
    fi
    readonly key_path="$signing_dir/AuthKey_${ASC_KEY_ID}.p8"
    printf '%s' "$ASC_KEY_P8_BASE64" | base64 -D > "$key_path"
fi

if [[ "$signing_mode" == automatic && "${ASTER_VALIDATE_SIGNING_ONLY:-false}" != true ]]; then
    unset APPLE_DISTRIBUTION_P12_BASE64 APPLE_DISTRIBUTION_P12_PASSWORD APPLE_APPSTORE_PROFILE_BASE64 ASC_KEY_P8_BASE64
    python3 - "$signing_dir" "$APPLE_TEAM_ID" <<'PY'
import pathlib
import plistlib
import sys

directory = pathlib.Path(sys.argv[1])
team = sys.argv[2]
(directory / "export.plist").write_bytes(plistlib.dumps({
    "destination": "upload",
    "method": "app-store-connect",
    "manageAppVersionAndBuildNumber": False,
    "signingStyle": "automatic",
    "teamID": team,
    "uploadSymbols": True,
    "testFlightInternalTestingOnly": True,
}))
PY
else
    printf '%s' "$APPLE_DISTRIBUTION_P12_BASE64" | base64 -D > "$signing_dir/distribution.p12"
    printf '%s' "$APPLE_APPSTORE_PROFILE_BASE64" | base64 -D > "$signing_dir/app.mobileprovision"
    unset APPLE_DISTRIBUTION_P12_BASE64 APPLE_APPSTORE_PROFILE_BASE64 ASC_KEY_P8_BASE64

    security cms -D -i "$signing_dir/app.mobileprovision" > "$signing_dir/profile.plist"
    python3 - "$signing_dir" "$APPLE_TEAM_ID" "$bundle_id" <<'PY'
import datetime
import hashlib
import pathlib
import plistlib
import sys
import uuid

directory = pathlib.Path(sys.argv[1])
team, bundle = sys.argv[2:]
with (directory / "profile.plist").open("rb") as file:
    profile = plistlib.load(file)

entitlements = profile.get("Entitlements", {})
app_id = entitlements.get("application-identifier", "")
if team not in profile.get("TeamIdentifier", []) or app_id.partition(".")[2] != bundle:
    sys.exit("The provisioning profile is for a different Apple team or bundle ID.")
if profile.get("ProvisionedDevices") or profile.get("ProvisionsAllDevices") or entitlements.get("get-task-allow"):
    sys.exit("Use an App Store Connect distribution profile.")
if profile["ExpirationDate"] <= datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None):
    sys.exit("The App Store Connect profile has expired.")

profile_uuid = str(uuid.UUID(profile["UUID"])).upper()
(directory / "profile-uuid").write_text(profile_uuid)
(directory / "profile-name").write_text(profile["Name"])
identity = hashlib.sha1(profile["DeveloperCertificates"][0]).hexdigest().upper()
(directory / "identity").write_text(identity)
(directory / "export.plist").write_bytes(plistlib.dumps({
    "destination": "upload",
    "method": "app-store-connect",
    "manageAppVersionAndBuildNumber": False,
    "provisioningProfiles": {bundle: profile["Name"]},
    "signingStyle": "manual",
    "signingCertificate": identity,
    "teamID": team,
    "testFlightInternalTestingOnly": True,
}))
PY

    profile_uuid="$(cat "$signing_dir/profile-uuid")"
    profile_name="$(cat "$signing_dir/profile-name")"
    identity="$(cat "$signing_dir/identity")"
    for profile_dir in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles" \
        "$HOME/Library/MobileDevice/Provisioning Profiles"; do
        mkdir -p "$profile_dir"
        profile_path="$profile_dir/$profile_uuid.mobileprovision"
        if [[ ! -e "$profile_path" ]]; then
            cp "$signing_dir/app.mobileprovision" "$profile_path"
            installed_profiles+=("$profile_path")
        fi
    done

    keychain_password="$(openssl rand -hex 24)"
    security create-keychain -p "$keychain_password" "$keychain"
    security set-keychain-settings -lut 3600 "$keychain"
    security unlock-keychain -p "$keychain_password" "$keychain"
    curl --proto '=https' --fail --silent --show-error --max-time 20 \
        'https://www.apple.com/certificateauthority/AppleWWDRCAG3.cer' -o "$signing_dir/wwdr.cer"
    security import "$signing_dir/wwdr.cer" -k "$keychain" >/dev/null
    security import "$signing_dir/distribution.p12" -P "$APPLE_DISTRIBUTION_P12_PASSWORD" \
        -T /usr/bin/codesign -t cert -f pkcs12 -k "$keychain" >/dev/null
    unset APPLE_DISTRIBUTION_P12_PASSWORD
    rm -f -- "$signing_dir/distribution.p12"
    security set-key-partition-list -S apple-tool:,apple: -s -k "$keychain_password" "$keychain" >/dev/null
    security list-keychains -d user -s "$keychain"
    if ! security find-identity -v -p codesigning "$keychain" | grep -q "$identity"; then
        echo "::error::The keychain has no valid signing identity matching the certificate embedded in the Aster profile."
        exit 1
    fi
    echo "Verified the trusted signing identity matches the Aster profile."
    unset keychain_password
fi

# Fail closed if the installed Xcode cannot mark an upload as internal-only.
xcode_help="$(xcodebuild -help 2>&1 || true)"
if [[ "$xcode_help" != *testFlightInternalTestingOnly* ]]; then
    echo "::error::This Xcode does not advertise TestFlight Internal Only exports."
    exit 1
fi

# Keep Apple signing identities and export diagnostics out of public runner logs.
run_xcode() {
    local action="$1"
    shift
    if ! xcodebuild "$@" > "$signing_dir/xcode.log" 2>&1; then
        if grep -qiE 'no profiles for|no profile for|no provisioning profiles|couldn.t find any.*provisioning profiles' "$signing_dir/xcode.log"; then
            echo "::error::$action could not locate the installed Aster provisioning profile."
        elif grep -qiE 'no signing certificate|no matching signing identity' "$signing_dir/xcode.log"; then
            echo "::error::$action could not use the profile certificate as its signing identity."
        elif grep -qiE 'doesn.t include.*certificate|does not include.*certificate' "$signing_dir/xcode.log"; then
            echo "::error::$action found a distribution certificate that is absent from the provisioning profile."
        elif grep -qiE 'provisioning profile|code signing is required|code object is not signed' "$signing_dir/xcode.log"; then
            echo "::error::$action rejected the Aster profile's signing settings."
        elif grep -qiE 'authentication|unauthorized|not authenticated' "$signing_dir/xcode.log"; then
            echo "::error::$action failed authentication. Check the App Store Connect API credentials."
        elif grep -qiE 'no suitable application records|app record|bundle identifier.*registered' "$signing_dir/xcode.log"; then
            echo "::error::$action could not locate Aster in App Store Connect. Check the app record and bundle ID."
        elif grep -qiE 'agreement|contract|paid applications|program license' "$signing_dir/xcode.log"; then
            echo "::error::$action was blocked by a pending Apple Developer or App Store Connect agreement."
        elif grep -qiE 'icon|appicon|CFBundleIcon' "$signing_dir/xcode.log"; then
            echo "::error::$action rejected the app icon asset."
        elif grep -qiE 'ITMS-|CFBundleVersion|bundle version|redundant|already exists|duplicate' "$signing_dir/xcode.log"; then
            echo "::error::$action was rejected by App Store Connect validation."
        else
            echo "::error::$action failed. Review Apple's build status and verify the Xcode signing configuration."
        fi
        python3 - "$signing_dir/xcode.log" "$APPLE_TEAM_ID" "${ASC_KEY_ID:-}" "${ASC_ISSUER_ID:-}" "${profile_uuid:-}" "${profile_name:-}" "${identity:-}" "$signing_dir" "$HOME" <<'PY'
import pathlib
import re
import sys

log_path = pathlib.Path(sys.argv[1])
exact_secrets = [s for s in sys.argv[2:] if s]
text = log_path.read_text(errors="replace")
patterns = [
    r"(?i)(?:error|validation failed|itms-\d+|nslocalizeddescription|localizedrecoverysuggestion|missing|invalid|forbidden|unauthorized|failed|rejected|denied|cannot|could not|unable to|does not|doesn't|unsupported|expired|duplicate|already exists|agreement|contract|license|icon)",
]
combined = re.compile("|".join(patterns))
selected = []
seen = set()
for raw in text.splitlines():
    line = raw.strip()
    if not line or not combined.search(line):
        continue
    for s in exact_secrets:
        line = line.replace(s, "[REDACTED]")
    line = re.sub(r"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}", "[UUID]", line)
    line = re.sub(r"\b[0-9a-fA-F]{40}\b", "[SHA1]", line)
    line = re.sub(r"[\w.+-]+@[\w-]+\.[\w.-]+", "[EMAIL]", line)
    line = re.sub(r'(Apple (?:Distribution|Development):\s*)[^"\',)]+', r'\1[REDACTED]', line)
    if line not in seen:
        seen.add(line)
        selected.append(line[:240])
    if len(selected) >= 25:
        break

if selected:
    print("Redacted diagnostics:")
    for item in selected:
        print("  " + item)
PY
        return 1
    fi
}

if [[ "$signing_mode" == automatic && "${ASTER_VALIDATE_SIGNING_ONLY:-false}" != true ]]; then
    run_xcode "Archive" -project Aster.xcodeproj -scheme Aster -configuration Release \
        -destination 'generic/platform=iOS' -archivePath "$signing_dir/Aster.xcarchive" \
        DEVELOPMENT_TEAM="$APPLE_TEAM_ID" CURRENT_PROJECT_VERSION="$build_number" \
        CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO archive
else
    run_xcode "Archive" -project Aster.xcodeproj -scheme Aster -configuration Release \
        -destination 'generic/platform=iOS' -archivePath "$signing_dir/Aster.xcarchive" \
        DEVELOPMENT_TEAM="$APPLE_TEAM_ID" CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$identity" \
        PROVISIONING_PROFILE_SPECIFIER="$profile_name" OTHER_CODE_SIGN_FLAGS="--keychain $keychain" \
        CURRENT_PROJECT_VERSION="$build_number" archive

    app="$signing_dir/Aster.xcarchive/Products/Applications/Aster.app"
    codesign --verify --strict "$app"
    if [[ "${ASTER_VALIDATE_SIGNING_ONLY:-false}" == true ]]; then
        echo "Verified the signed Aster archive. No upload was performed."
        exit 0
    fi
fi

if [[ "$signing_mode" == automatic && "${ASTER_VALIDATE_SIGNING_ONLY:-false}" != true ]]; then
    run_xcode "Internal TestFlight upload" -exportArchive -archivePath "$signing_dir/Aster.xcarchive" \
        -exportOptionsPlist "$signing_dir/export.plist" -exportPath "$signing_dir/export" \
        -allowProvisioningUpdates -authenticationKeyPath "$key_path" \
        -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID"
else
    run_xcode "Internal TestFlight upload" -exportArchive -archivePath "$signing_dir/Aster.xcarchive" \
        -exportOptionsPlist "$signing_dir/export.plist" -exportPath "$signing_dir/export" \
        -authenticationKeyPath "$key_path" \
        -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID"
fi

echo "Uploaded Aster build $build_number to App Store Connect for internal TestFlight processing."
