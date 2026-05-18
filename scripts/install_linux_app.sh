#!/usr/bin/env bash
set -euo pipefail

# Installer: register the built Linux bundle as a desktop application for the current user.
# Usage: ./scripts/install_linux_app.sh [App Name]

APP_NAME=${1:-Disciplo}
BUNDLE_DIR=build/linux/x64/release/bundle

if [ ! -d "$BUNDLE_DIR" ]; then
  echo "Bundle directory not found: $BUNDLE_DIR"
  echo "Run: flutter build linux --release --dart-define-from-file=.env"
  exit 1
fi

# Find first executable file in the bundle directory
EXECUTABLE_PATH=$(find "$BUNDLE_DIR" -maxdepth 1 -type f -executable | head -n 1 || true)
if [ -z "$EXECUTABLE_PATH" ]; then
  echo "No executable found in $BUNDLE_DIR"
  ls -la "$BUNDLE_DIR"
  exit 1
fi

ABS_EXECUTABLE=$(realpath "$EXECUTABLE_PATH")

# Locate an icon. Prefer repository root icon.png, then linux/runner/icon.png, then ask user.
PREFERRED_ICON_PATHS=("icon.png" "linux/runner/icon.png" "assets/icon.png" "assets/images/icon.png")
ICON_SRC=""
for p in "${PREFERRED_ICON_PATHS[@]}"; do
  if [ -f "$p" ]; then
    ICON_SRC="$PWD/$p"
    break
  fi
done

if [ -z "$ICON_SRC" ]; then
  echo "No icon.png found in common locations. Please provide a PNG icon path." 
  echo "You can re-run: $0 '$APP_NAME' with ICON_SRC set in the script or copy your icon to 'icon.png'"
fi

# Install locations
DESKTOP_DIR="$HOME/.local/share/applications"
ICON_DIR_BASE="$HOME/.local/share/icons/hicolor"

mkdir -p "$DESKTOP_DIR"
mkdir -p "$ICON_DIR_BASE/512x512/apps"
mkdir -p "$ICON_DIR_BASE/256x256/apps"
mkdir -p "$ICON_DIR_BASE/128x128/apps"
mkdir -p "$ICON_DIR_BASE/64x64/apps"

APP_ID=$(echo "$APP_NAME" | tr '[:upper:]' '[:lower:]' | tr ' ' '-')
DESKTOP_FILE="$DESKTOP_DIR/$APP_ID.desktop"

if [ -n "$ICON_SRC" ]; then
  # copy icon to multiple sizes (if convert is available, resize; otherwise copy)
  if command -v magick >/dev/null 2>&1; then
    magick "$ICON_SRC" -resize 512x512 "$ICON_DIR_BASE/512x512/apps/$APP_ID.png"
    magick "$ICON_SRC" -resize 256x256 "$ICON_DIR_BASE/256x256/apps/$APP_ID.png"
    magick "$ICON_SRC" -resize 128x128 "$ICON_DIR_BASE/128x128/apps/$APP_ID.png"
    magick "$ICON_SRC" -resize 64x64 "$ICON_DIR_BASE/64x64/apps/$APP_ID.png"
  elif command -v convert >/dev/null 2>&1; then
    convert "$ICON_SRC" -resize 512x512 "$ICON_DIR_BASE/512x512/apps/$APP_ID.png"
    convert "$ICON_SRC" -resize 256x256 "$ICON_DIR_BASE/256x256/apps/$APP_ID.png"
    convert "$ICON_SRC" -resize 128x128 "$ICON_DIR_BASE/128x128/apps/$APP_ID.png"
    convert "$ICON_SRC" -resize 64x64 "$ICON_DIR_BASE/64x64/apps/$APP_ID.png"
  else
    # fallback: copy original into each slot
    cp "$ICON_SRC" "$ICON_DIR_BASE/512x512/apps/$APP_ID.png" || true
    cp "$ICON_SRC" "$ICON_DIR_BASE/256x256/apps/$APP_ID.png" || true
    cp "$ICON_SRC" "$ICON_DIR_BASE/128x128/apps/$APP_ID.png" || true
    cp "$ICON_SRC" "$ICON_DIR_BASE/64x64/apps/$APP_ID.png" || true
  fi
fi

cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Name=$APP_NAME
Exec=$ABS_EXECUTABLE %U
Icon=$APP_ID
Type=Application
StartupNotify=true
Categories=Utility;Productivity;
Terminal=false
EOF

chmod +x "$DESKTOP_FILE"

echo "Installed desktop file: $DESKTOP_FILE"
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$HOME/.local/share/applications" || true
fi

if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -f -t "$ICON_DIR_BASE" || true
fi

echo "Done. You should see '$APP_NAME' in your application launcher. If not, log out/in or run:"
echo "  update-desktop-database ~/.local/share/applications"
echo "  gtk-update-icon-cache -f -t $ICON_DIR_BASE"
echo "If you need a different icon, edit $DESKTOP_FILE and replace the Icon path."
