#!/usr/bin/env bash
set -euo pipefail

# Re-signs Greyscale's bundled Apple Shortcuts with --mode anyone so any user
# can install them without a "Shortcut from an unknown source" warning.
#
# Workflow:
#   1. In Shortcuts.app, create the two shortcuts:
#        - "Greyscale On"  with the action "Set Color Filters" (or "Turn On Color Filters")
#        - "Greyscale Off" with the action "Set Color Filters" (or "Turn Off Color Filters")
#   2. Right-click each and Share → Save as File.
#   3. Save them next to this script as:
#        Greyscale/Resources/Greyscale On.unsigned.shortcut
#        Greyscale/Resources/Greyscale Off.unsigned.shortcut
#   4. Run this script. It produces:
#        Greyscale/Resources/Greyscale On.shortcut
#        Greyscale/Resources/Greyscale Off.shortcut
#      which are bundled into the app.

RES_DIR="Greyscale/Resources"

shopt -s nullglob
inputs=("$RES_DIR"/*.unsigned.shortcut)

if [[ ${#inputs[@]} -eq 0 ]]; then
  echo "No *.unsigned.shortcut files found in $RES_DIR."
  echo "Export the shortcuts from Shortcuts.app first (Share → Save as File),"
  echo "name them \"Greyscale On.unsigned.shortcut\" and \"Greyscale Off.unsigned.shortcut\","
  echo "and drop them in $RES_DIR/."
  exit 1
fi

for input in "${inputs[@]}"; do
  base="$(basename "$input" .unsigned.shortcut)"
  output="$RES_DIR/$base.shortcut"
  echo "==> Signing: $input -> $output"
  /usr/bin/shortcuts sign --mode anyone -i "$input" -o "$output"
done

echo "==> Done. Regenerate the Xcode project to pick up new resources:"
echo "    xcodegen generate"
