#!/usr/bin/env bash
# Sparkle inside-out signing adapted from Record (MIT).
set -euo pipefail
app="$1"
staging=""
# File Provider can restore FinderInfo during nested signing. Keep the normal
# dist path, but sign and strictly verify a clean copy on a local volume.
if xattr "$app" | grep -q '^com.apple.fileprovider\.'; then
    destination="$app"
    staging="$(mktemp -d "${TMPDIR:-/tmp}/paper-sign.XXXXXXXX")"
    trap 'rm -rf "$staging"' EXIT
    app="$staging/Paper.app"
    ditto --norsrc --noextattr "$destination" "$app"
fi
identity="${PAPER_SIGNING_IDENTITY:--}"
flags=(--force --sign "$identity")
if [[ "$identity" == - ]]; then
    flags+=(--timestamp=none --options 0)
else
    flags+=(--timestamp --options runtime)
fi
framework="$app/Contents/Frameworks/Sparkle.framework"
current="$framework/Versions/Current"
xattr -cr "$app"
codesign "${flags[@]}" "$current/XPCServices/Installer.xpc"
codesign "${flags[@]}" --preserve-metadata=entitlements "$current/XPCServices/Downloader.xpc"
codesign "${flags[@]}" "$current/Autoupdate"
codesign "${flags[@]}" "$current/Updater.app"
codesign "${flags[@]}" "$framework"
codesign "${flags[@]}" "$app"
codesign --verify --deep --strict "$app"
if [[ -n "${staging:-}" ]]; then
    ditto --norsrc --noextattr "$app" "$destination"
    ditto --norsrc --noextattr "$destination" "$staging/Verified.app"
    codesign --verify --deep --strict "$staging/Verified.app"
fi
