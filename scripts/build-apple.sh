#!/bin/sh
# openOMSI for iPhone and iPad: the game library (Rust) and the Swift app around it
# (apple/, an Xcode project made by XcodeGen from apple/project.yml). Needs Xcode, Rust
# (https://rustup.rs) and XcodeGen (brew install xcodegen).
#
#   scripts/build-apple.sh project            the Xcode project (apple/openOMSI.xcodeproj)
#   scripts/build-apple.sh rust ios|ios-sim   the game library
#   scripts/build-apple.sh sim [device]       build for the iOS Simulator, install, start
#   scripts/build-apple.sh ipa                dist/apple/openOMSI.ipa (an App Store build)
#
# Signing: OPENOMSI_TEAM_ID (the Apple Developer team), and for the App Store an App Store
# Connect API key: OPENOMSI_ASC_KEY_ID, OPENOMSI_ASC_ISSUER, OPENOMSI_ASC_KEY (the .p8 file).
# OPENOMSI_RUST_TARGET is cargo's target folder (default: target).
set -eu
root="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:$PATH"
target_dir="${OPENOMSI_RUST_TARGET:-${CARGO_TARGET_DIR:-$root/target}}"
export CARGO_TARGET_DIR="$target_dir"
profile="${OPENOMSI_RUST_PROFILE:-release}"
version="${OPENOMSI_VERSION:-0.3.60}"
export OPENOMSI_VERSION="$version"
# the store wants numbers only (a test build's -pr<number> left out); the build number is the
# commit count, as every upload needs a higher one
marketing="${version%%-*}"
build_number="$(git -C "$root" rev-list --count HEAD 2>/dev/null || echo 1)"
team="${OPENOMSI_TEAM_ID:-}"
dist="$root/dist/apple"
apple="$root/apple"

cargo_flags() {
    [ "$profile" = release ] && echo "--release" || true
}

rust() {
    case "$1" in
    ios)
        rustup target add aarch64-apple-ios >/dev/null
        IPHONEOS_DEPLOYMENT_TARGET=18.0 cargo rustc --locked $(cargo_flags) --manifest-path "$root/crates/omsi-app/Cargo.toml" --lib --crate-type staticlib --target aarch64-apple-ios
        ;;
    ios-sim)
        rustup target add aarch64-apple-ios-sim >/dev/null
        IPHONEOS_DEPLOYMENT_TARGET=18.0 cargo rustc --locked $(cargo_flags) --manifest-path "$root/crates/omsi-app/Cargo.toml" --lib --crate-type staticlib --target aarch64-apple-ios-sim
        ;;
    *)
        echo "rust: ios or ios-sim" >&2
        exit 2
        ;;
    esac
}

# Called by Xcode before the Swift sources are built (the project's build phase).
rust_for_xcode() {
    [ "${OPENOMSI_SKIP_RUST:-}" = 1 ] && exit 0
    case "${PLATFORM_NAME:-}" in
    iphoneos) rust ios ;;
    iphonesimulator) rust ios-sim ;;
    *) echo "unknown platform ${PLATFORM_NAME:-}" >&2; exit 2 ;;
    esac
}

project() {
    command -v xcodegen >/dev/null || { echo "Install XcodeGen: brew install xcodegen" >&2; exit 1; }
    # (project.yml takes the version and the team from the environment)
    OPENOMSI_MARKETING_VERSION="$marketing" OPENOMSI_BUILD_NUMBER="$build_number" OPENOMSI_TEAM_ID="$team" \
        xcodegen generate --quiet --spec "$apple/project.yml" --project "$apple"
}

xcb() {
    xcodebuild -project "$apple/openOMSI.xcodeproj" OPENOMSI_RUST_TARGET="$target_dir" OPENOMSI_RUST_PROFILE="$profile" "$@"
}

sim() {
    device="${1:-iPhone 17 Pro}"
    rust ios-sim
    project
    xcb -scheme openOMSI-iOS -configuration Release -sdk iphonesimulator -destination "platform=iOS Simulator,name=$device" \
        -derivedDataPath "$dist/derived" OPENOMSI_SKIP_RUST=1 CODE_SIGNING_ALLOWED=NO build
    app="$dist/derived/Build/Products/Release-iphonesimulator/openOMSI.app"
    xcrun simctl boot "$device" 2>/dev/null || true
    xcrun simctl install "$device" "$app"
    xcrun simctl launch "$device" io.github.turbo-devv.openomsi
}

# The App Store Connect API key, for xcodebuild's automatic signing on a machine that is
# signed in to no Apple account (the CI).
asc_auth() {
    if [ -n "${OPENOMSI_ASC_KEY_ID:-}" ]; then
        echo "-allowProvisioningUpdates -authenticationKeyPath $OPENOMSI_ASC_KEY -authenticationKeyID $OPENOMSI_ASC_KEY_ID -authenticationKeyIssuerID $OPENOMSI_ASC_ISSUER"
    fi
}

# Export signing with a distribution certificate and profile installed beforehand
# (OPENOMSI_IOS_PROFILE, the profile's name): cloud signing needs an Admin API key.
ios_export_signing() {
    if [ -n "${OPENOMSI_IOS_PROFILE:-}" ]; then
        printf '<key>signingStyle</key><string>manual</string>\n<key>signingCertificate</key><string>Apple Distribution</string>\n<key>provisioningProfiles</key><dict><key>io.github.turbo-devv.openomsi</key><string>%s</string></dict>\n' "$OPENOMSI_IOS_PROFILE"
    else
        echo '<key>signingStyle</key><string>automatic</string>'
    fi
}

ipa() {
    [ -n "$team" ] || { echo "An App Store build needs OPENOMSI_TEAM_ID" >&2; exit 1; }
    rust ios
    project
    mkdir -p "$dist"
    # with a profile named, the archive is signed with it too (no Apple account in Xcode needed)
    set --
    if [ -n "${OPENOMSI_IOS_PROFILE:-}" ]; then
        set -- CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=Apple Distribution" "PROVISIONING_PROFILE_SPECIFIER=$OPENOMSI_IOS_PROFILE"
    fi
    xcb -scheme openOMSI-iOS -configuration Release -destination "generic/platform=iOS" -archivePath "$dist/openOMSI-iOS.xcarchive" OPENOMSI_SKIP_RUST=1 "$@" $(asc_auth) archive
    cat > "$dist/export-ios.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>teamID</key><string>$team</string>
$(ios_export_signing)
<key>destination</key><string>export</string>
</dict></plist>
EOF
    xcb -exportArchive -archivePath "$dist/openOMSI-iOS.xcarchive" -exportPath "$dist" -exportOptionsPlist "$dist/export-ios.plist" $(asc_auth)
    printf '\nopenOMSI %s for iPhone and iPad: %s\n' "$version" "$dist/openOMSI.ipa"
}

cmd="${1:-}"
[ $# -gt 0 ] && shift
case "$cmd" in
project) project ;;
rust) rust "$@" ;;
rust-for-xcode) rust_for_xcode ;;
sim) sim "$@" ;;
ipa) ipa ;;
*)
    sed -n '2,15p' "$0"
    exit 2
    ;;
esac
