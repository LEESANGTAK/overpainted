#!/bin/sh
# Renders every mockup and the comparison sheets.  GODOT=<godot console exe> sh run.sh
D="$(cd "$(dirname "$0")" && (pwd -W 2>/dev/null || pwd))"
"$GODOT" --headless --path "$D/../../godot" --script "$D/render.gd" -- "$D"
for b in kinds p-order p-turn p-redshare; do
  "$GODOT" --headless --path "$D/../../godot" --script "$D/sheet.gd" -- "$D" $b &
done
wait
