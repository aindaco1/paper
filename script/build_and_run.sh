#!/usr/bin/env bash
set -euo pipefail
task_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$task_root"
mode="${1:-run}"
case "$mode" in run|--verify|--build-only|--siri-preview|--debug|--logs|--telemetry) ;; *) echo "usage: $0 [--verify|--build-only|--siri-preview|--debug|--logs|--telemetry]" >&2; exit 2;; esac
app_bundle="$task_root/dist/Paper.app"
build=(swift build -c release --arch arm64)
if [[ "$mode" == --siri-preview || ( "$mode" == --verify && -n "${PAPER_TEST_SUITE:-}" ) ]]; then
    # iCloud can attach Finder attributes between nested signing steps.
    # Keep the local preview out of the normal package and updater directories.
    preview_dir="$(mktemp -d "${TMPDIR:-/tmp}/paper-siri.XXXXXXXX")"
    app_bundle="$(cd "$preview_dir" && pwd -P)/Paper.app"
fi
if [[ "$mode" == --siri-preview ]]; then
    build+=(-Xswiftc -DSIRI_PREVIEW)
fi
# Stop both project copies so overlays cannot stack or steal each other's shortcut.
if [[ "$app_bundle" == "$task_root/dist/Paper.app" ]]; then
    python3 - "$app_bundle/Contents/MacOS/Paper" "$task_root/outputs/Paper.app/Contents/MacOS/Paper" <<'PY'
import os,signal,subprocess,sys
for row in subprocess.check_output(['/bin/ps','-axo','pid=,comm='],text=True).splitlines():
    fields=row.strip().split(None,1)
    if len(fields)==2 and fields[1] in sys.argv[1:]:
        try: os.kill(int(fields[0]),signal.SIGTERM)
        except ProcessLookupError: pass
PY
fi
"${build[@]}"
binary_root="$("${build[@]}" --show-bin-path)"
mkdir -p "$app_bundle/Contents/Frameworks" "$app_bundle/Contents/MacOS" "$app_bundle/Contents/Resources/Licenses"
install -m 0755 "$binary_root/Paper" "$app_bundle/Contents/MacOS/Paper"
install -m 0644 Configuration/Info.plist "$app_bundle/Contents/Info.plist"
cp Licenses/*.txt "$app_bundle/Contents/Resources/Licenses/"
cp LICENSE "$app_bundle/Contents/Resources/Licenses/Paper-MIT.txt"
cp THIRD_PARTY_NOTICES.md "$app_bundle/Contents/Resources/"
swift script/generate_icon.swift "$task_root/dist"
iconutil -c icns "$task_root/dist/Paper.iconset" -o "$app_bundle/Contents/Resources/Paper.icns"
python3 script/generate_intents.py "$app_bundle" "$mode"
ditto --norsrc --noextattr "$task_root/.build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework" "$app_bundle/Contents/Frameworks/Sparkle.framework"
cp shared/dust-wave-platform/desktop/LICENSE.* "$app_bundle/Contents/Resources/Licenses/"
cp shared/dust-wave-platform/support/LICENSE.* "$app_bundle/Contents/Resources/Licenses/"
cp shared/dust-wave-platform/LICENSE "$app_bundle/Contents/Resources/Licenses/DustWavePlatform-MIT.txt"
install -m 0644 .build/checkouts/Sparkle/LICENSE "$app_bundle/Contents/Resources/Licenses/Sparkle.txt"
./script/sign_app.sh "$app_bundle"
plutil -lint "$app_bundle/Contents/Info.plist"
[[ "$(lipo -archs "$app_bundle/Contents/MacOS/Paper")" == "arm64" ]]
case "$mode" in
    --build-only|--siri-preview) echo "$app_bundle" ;;
    --debug) lldb -- "$app_bundle/Contents/MacOS/Paper" ;;
    --logs|--telemetry)
        open -n "$app_bundle"
        /usr/bin/log stream --info --style compact --predicate 'process == "Paper"'
        ;;
    --verify)
        if [[ -n "${PAPER_TEST_SUITE:-}" ]]; then
            [[ "$PAPER_TEST_SUITE" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]] || exit 2
            "$app_bundle/Contents/MacOS/Paper" --background &
            test_pid=$!
            trap 'kill "$test_pid" 2>/dev/null || true' EXIT
        else
            open -n "$app_bundle"
        fi
        sleep 2
        python3 - "$app_bundle/Contents/MacOS/Paper" <<'PY'
import subprocess,sys
paths=subprocess.check_output(['/bin/ps','-axo','comm='],text=True).splitlines()
if sys.argv[1] not in (path.strip() for path in paths):
    sys.exit('The newly built Paper app did not stay running.')
PY
        echo "Paper built and launched at $app_bundle"
        ;;
    run) open -n "$app_bundle" ;;
esac
