#!/usr/bin/env bash
# Copy a built .app bundle to /Applications (current user or system) so it appears in Launchpad
# Usage: scripts/install_macos_app.sh /path/to/Disciplo.app [--user]
set -euo pipefail
APP_BUNDLE="$1"
USER_INSTALL=false
if [[ ${2-} == "--user" ]]; then
  USER_INSTALL=true
fi
if [[ ! -d "$APP_BUNDLE" ]]; then
  echo "App bundle not found: $APP_BUNDLE"
  exit 1
fi
if [[ "$USER_INSTALL" == true ]]; then
  TARGET_DIR="$HOME/Applications"
else
  TARGET_DIR="/Applications"
fi
mkdir -p "$TARGET_DIR"
cp -R "$APP_BUNDLE" "$TARGET_DIR/"
if [[ $? -eq 0 ]]; then
  echo "Installed $(basename "$APP_BUNDLE") to $TARGET_DIR"
  echo "You may need to open the app once to grant permissions. Launchpad should update automatically." 
  exit 0
else
  echo "Failed to copy app bundle"
  exit 2
fi
