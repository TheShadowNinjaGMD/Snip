#!/bin/bash
# Builds build/Snip.app. Set CODESIGN_IDENTITY to your Apple Development certificate
# to keep granted permissions across rebuilds (ad-hoc "-" gets a new identity each time).
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Snip"

APP="build/Snip.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Snip"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/MenuBarIcon.pdf "$APP/Contents/Resources/MenuBarIcon.pdf"

# App icon: compile the Icon Composer file (Resources/Snip.icon) with Xcode 26's actool.
if xcrun --find actool >/dev/null 2>&1; then
    PARTIAL="$(mktemp)"
    xcrun actool Resources/Snip.icon \
        --compile "$APP/Contents/Resources" \
        --output-format human-readable-text --notices --warnings --errors \
        --output-partial-info-plist "$PARTIAL" \
        --app-icon Snip --include-all-app-icons \
        --enable-on-demand-resources NO \
        --development-region en --target-device mac \
        --minimum-deployment-target 26.0 --platform macosx \
        || echo "warning: couldn't compile the app icon; Snip will have the default icon"
    rm -f "$PARTIAL"
else
    echo "warning: actool not found (install Xcode 26); Snip will have the default icon"
fi

codesign --force --sign "${CODESIGN_IDENTITY:--}" "$APP"
echo "Built $APP"
