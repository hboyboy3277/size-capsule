#!/usr/bin/env bash
set -euo pipefail

EXECUTABLE_NAME="SizeCapsule"
LABEL="io.github.hboyboy3277.sizecapsule"
OLD_LABEL="com.local.sizecapsule"
APP_PATH="$HOME/Applications/Size Capsule.app"
OLD_APP_PATH="$HOME/Applications/体积胶囊.app"
OLD_DESKTOP_APP_PATH="$HOME/Desktop/体积胶囊.app"
LAUNCH_AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
OLD_LAUNCH_AGENT="$HOME/Library/LaunchAgents/$OLD_LABEL.plist"
UID_VALUE="$(id -u)"

launchctl bootout "gui/$UID_VALUE/$LABEL" >/dev/null 2>&1 || true
launchctl bootout "gui/$UID_VALUE/$OLD_LABEL" >/dev/null 2>&1 || true
pkill -x "$EXECUTABLE_NAME" >/dev/null 2>&1 || true
rm -rf "$APP_PATH" "$OLD_APP_PATH" "$OLD_DESKTOP_APP_PATH" "$LAUNCH_AGENT" "$OLD_LAUNCH_AGENT"

echo "Uninstalled Size Capsule"
