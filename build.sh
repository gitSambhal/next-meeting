#!/bin/zsh
# Build "Next Meeting.app". Pass "install" to copy it to ~/Applications and start it.
set -euo pipefail
cd "$(dirname "$0")"
NAME="Next Meeting"
swift build -c release
APP="build/$NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/NextMeeting" "$APP/Contents/MacOS/NextMeeting"
cp Info.plist "$APP/Contents/Info.plist"
cp Icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"
echo "Built $APP"
if [[ "${1:-}" == "install" ]]; then
  pkill -x NextMeeting 2>/dev/null || true
  mkdir -p ~/Applications
  rm -rf ~/Applications/"$NAME.app"
  cp -R "$APP" ~/Applications/"$NAME.app"
  open ~/Applications/"$NAME.app"
  echo "Installed to ~/Applications/$NAME.app"
fi
