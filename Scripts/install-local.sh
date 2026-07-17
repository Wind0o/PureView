#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
SOURCE_APP="$ROOT/build/PureView.app"
TARGET_APP="/Applications/PureView.app"
BACKUP_APP="/Applications/PureView.app.previous"
SET_DEFAULT=false

if [[ "${1:-}" == "--set-default" ]]; then
    SET_DEFAULT=true
elif [[ "${1:-}" == "--no-default" || $# -eq 0 ]]; then
    SET_DEFAULT=false
elif [[ $# -gt 0 ]]; then
    echo "Usage: $0 [--set-default]" >&2
    exit 2
fi

"$ROOT/Scripts/build-app.sh"
if [[ -d "$TARGET_APP" ]]; then
    rm -rf "$BACKUP_APP"
    mv "$TARGET_APP" "$BACKUP_APP"
fi
ditto "$SOURCE_APP" "$TARGET_APP"
codesign --verify --deep --strict --verbose=2 "$TARGET_APP"

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
"$LSREGISTER" -f "$TARGET_APP"
if $SET_DEFAULT; then
    swift "$ROOT/Scripts/set-default-image-viewer.swift" "$TARGET_APP"
fi
echo "$TARGET_APP"
