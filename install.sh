#!/bin/zsh
# Installs (or updates) the Mic Music Pause menu bar app for this macOS user
# (macOS 14.2+) and starts it at login. "Quit" in its menu stops it until
# the next login or until it is opened from ~/Applications; a crash restarts it.
# Run from this directory: zsh install.sh   Remove: zsh install.sh --remove
set -eu
HERE="${0:A:h}"
LABEL=io.github.ainurminibaev.mac-mic-music-pause
NAME="Mic Music Pause"
APP="$HOME/Applications/$NAME.app"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/mac-mic-music-pause.log"
stop() {
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
  pkill -f "$APP/Contents/MacOS/" 2>/dev/null || true
}
if [ "${1:-}" = "--remove" ]; then
  stop; rm -rf "$APP" "$PLIST" "$LOG"
  echo "removed (media-control stays: brew uninstall media-control)"; exit 0
fi
command -v swiftc >/dev/null || { echo "swiftc not found: run xcode-select --install" >&2; exit 1; }
command -v media-control >/dev/null || { echo "media-control not found: run brew install media-control" >&2; exit 1; }

BUILD="$(mktemp -d)"; trap 'rm -rf "$BUILD"' EXIT
swiftc -O "$HERE/MicMusicPause.swift" -o "$BUILD/app"
stop
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "${PLIST:h}" "${LOG:h}"
mv "$BUILD/app" "$APP/Contents/MacOS/$NAME"
cat > "$APP/Contents/Info.plist" <<X
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$LABEL</string>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleExecutable</key><string>$NAME</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.1</string>
  <key>LSUIElement</key><true/>
</dict></plist>
X
codesign --force --sign - "$APP"
cat > "$PLIST" <<X
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>AssociatedBundleIdentifiers</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$APP/Contents/MacOS/$NAME</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>ProcessType</key><string>Interactive</string>
  <key>StandardOutPath</key><string>$LOG</string>
  <key>StandardErrorPath</key><string>$LOG</string>
</dict></plist>
X
plutil -lint "$PLIST" "$APP/Contents/Info.plist"
sleep 1
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "installed: $APP"
