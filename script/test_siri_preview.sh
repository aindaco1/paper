#!/usr/bin/env bash
# Signed, isolated Xcode test host. This never installs or replaces Paper.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
case "${1:---build}" in
    --build|--intents|--siri) mode="${1:---build}" ;;
    *) echo "usage: $0 [--build|--intents|--siri]" >&2; exit 64 ;;
esac
: "${DEVELOPMENT_TEAM:?Set your local Xcode team for the test app and runner}"
platform="$(cd "${PAPER_PREVIEW_PLATFORM:-shared/dust-wave-platform}" && pwd -P)"
config="$platform/tools/macos-development"
[[ -f "$config/SiriPreview.xcconfig" ]] || {
    echo "Set PAPER_PREVIEW_PLATFORM to a Platform checkout with the test settings." >&2; exit 1
}
stage="$(mktemp -d "${TMPDIR:-/tmp}/paper-pilot.XXXXXXXX")"
echo "PaperPilot test workspace $stage"
mkdir "$stage/Tests"
cp Tests/SiriPreview/project.yml "$config/"*.xcconfig "$stage/"
cp Tests/SiriPreview/PilotTests.swift "$stage/Tests/"
if [[ "$mode" != --intents ]]; then
    cp Tests/SiriPreview/SnoozeEvaluation.swift "$stage/Tests/"
fi
# Keep the app's package dependencies on its own checked-in Platform revision.
for src in Sources Configuration shared/dust-wave-platform/{desktop,support}; do
    rsync -a --exclude .build --exclude .swiftpm "$src" "$stage/"
done
cp Package.resolved "$stage/"
cd "$stage"
for key in CFBundleName CFBundleDisplayName CFBundleExecutable; do
    plutil -replace "$key" -string PaperPilot Configuration/Info.plist
done
plutil -replace CFBundleIdentifier -string xyz.dustwave.paper.siripilot Configuration/Info.plist
xcodegen generate
pins=PaperPilot.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
mkdir -p "$pins"
cp Package.resolved "$pins/"
build=(xcodebuild -scheme Pilot -project PaperPilot.xcodeproj -configuration Debug
       -derivedDataPath "$PWD/DD" -destination 'platform=macOS,arch=arm64'
       -disableAutomaticPackageResolution -parallel-testing-enabled NO "DEVELOPMENT_TEAM=$DEVELOPMENT_TEAM")
"${build[@]}" build-for-testing
for product in PaperPilot PilotTests-Runner; do
    node "$platform/scripts/check-mac-development.mjs" "$PWD/DD/Build/Products/Debug/$product.app"
done
# Use the same path on each run so App Intents doesn't keep a deleted copy
# as the canonical app. Never take over an existing folder or running pilot.
if [[ "$mode" != --build ]]; then
    apps=/Applications
    if [[ ! -w "$apps" ]]; then
        apps="$HOME/Applications"
        mkdir -p "$apps"
    fi
    slot="$apps/Dust Wave PaperPilot Tests"
    direct="$(uuidgen)"
    voice="$(uuidgen)"
    if pgrep -x PaperPilot >/dev/null || ! mkdir -m 700 "$slot"; then
        echo "PaperPilot is already running or its test folder is occupied. Leaving it untouched." >&2
        exit 1
    fi
    slot_id="$(stat -f '%d:%i' "$slot")"
    # shellcheck disable=SC2329  # Invoked by the exit trap.
    cleanup_pilot() {
        for suite in "$direct" "$voice"; do
            /usr/bin/defaults delete "xyz.dustwave.paper.test.$suite" >/dev/null 2>&1 || true
        done
        if [[ ! -L "$slot" && "$(stat -f '%d:%i' "$slot" 2>/dev/null)" == "$slot_id" ]]; then
            rm -rf -- "$slot"
        fi
        rm -rf -- "$stage/DD"
    }
    trap cleanup_pilot EXIT
    mkdir "$slot/Debug"
    for product in PaperPilot PilotTests-Runner; do
        ditto "$PWD/DD/Build/Products/Debug/$product.app" "$slot/Debug/$product.app"
        codesign --verify --strict --deep "$slot/Debug/$product.app"
    done
    app="$slot/Debug/PaperPilot.app"
    # Spotlight may find the bundle even when Launch Services can't resolve
    # its identifier. Only register the signed, disposable copy we just made.
    xcrun swift - "$app" <<'SWIFT'
import AppKit
import CoreServices
let app = URL(fileURLWithPath: CommandLine.arguments[1]).resolvingSymlinksInPath()
let id = "xyz.dustwave.paper.siripilot"
guard Bundle(url: app)?.bundleIdentifier == id, LSRegisterURL(app as CFURL, true) == noErr else {
    print("Launch Services could not register PaperPilot. No tests ran.")
    exit(1)
}
for _ in 0..<20 {
    if NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.resolvingSymlinksInPath() == app {
        print("Launch Services resolved the signed PaperPilot test copy.")
        exit(0)
    }
    Thread.sleep(forTimeInterval: 0.25)
}
print("Launch Services did not resolve the current PaperPilot test copy. No tests ran.")
exit(1)
SWIFT
    if [[ "$mode" == --siri ]]; then
        xcrun sirimetadataanalyzer "$app"
        mdimport -i "$app" || echo "Spotlight import unavailable." >&2
        indexed=false
        for _ in {1..20}; do
            if [[ "$(mdls -raw -name kMDItemCFBundleIdentifier "$app" 2>/dev/null)" == xyz.dustwave.paper.siripilot ]]; then
                indexed=true
                break
            fi
            sleep 0.5
        done
        if [[ "$indexed" == true ]]; then
            echo "Spotlight indexed PaperPilot."
        else
            echo "Spotlight has not indexed PaperPilot. Verify discovery before relying on Siri." >&2
        fi
    fi
    run="$slot/Pilot.xctestrun"
    cp DD/Build/Products/*.xctestrun "$run"
    plutil -insert PilotTests.EnvironmentVariables.PAPER_DIRECT_SUITE -string "$direct" "$run"
    plutil -insert PilotTests.EnvironmentVariables.PAPER_VOICE_SUITE -string "$voice" "$run"
    start="$(date +%s)"
    result=0
    xcodebuild -xctestrun "$run" -destination 'platform=macOS,arch=arm64' \
        -parallel-testing-enabled NO -collect-test-diagnostics never \
        -resultBundlePath "$PWD/Pilot.xcresult" test-without-building 2>&1 | awk '
            # Only summarize diagnostics. pipefail preserves the Xcode exit status.
            { print; fflush() }
            /PaperPilot check —/ { check = substr($0, index($0, "PaperPilot check —")) }
            /receiveEvent: the App Intents index was not confirmed current/ { stale = 1 }
            END {
                if (stale) print "Siri started before macOS confirmed the App Intents index was ready."
                if (check) print check
            }
        ' || result=$?
    # A successful runner exit or a matched Siri call alone is insufficient.
    # A fresh domain per case also fails closed if Xcode ran zero tests.
    verify_deadline() {
        /usr/bin/defaults export "xyz.dustwave.paper.test.$1" - | python3 -c '
import json, plistlib, sys, time
try:
    data = plistlib.loads(sys.stdin.buffer.read())
    deadline = json.loads(data["settings.v1"])["snoozeUntil"] + 978307200
    if not float(sys.argv[1]) + 1199 <= deadline <= time.time() + 1201:
        raise ValueError()
except (ValueError, TypeError, KeyError, plistlib.InvalidFileException):
    sys.exit(sys.argv[2] + " did not save a 20-minute snooze.")
print(sys.argv[2] + " saved a 20-minute snooze in its disposable suite.")
' "$start" "$2"
    }
    verify_deadline "$direct" "App Intents Testing" || result=1
    if [[ "$mode" == --siri ]]; then
        verify_deadline "$voice" "Siri" || result=1
    fi
    if [[ "$result" != 0 && -d "$PWD/Pilot.xcresult" ]]; then
        echo "Open the test report in Xcode for details."
        echo "$PWD/Pilot.xcresult"
    fi
    exit "$result"
fi
