#!/usr/bin/env bash
# Render every unit, hero and building of the playable races to
# web-site/img/models/<race>/<id>.webp (512 px, transparent).
#
# Rendering needs a GPU context but must never open a visible window, so this
# runs Godot inside xvfb-run and refuses to start without it. Run
# `python3 tools/export_site_data.py` again afterwards so the site picks the
# renders up instead of the icons.
#
#   tools/render_models.sh            # all races
#   SMOKE=1 tools/render_models.sh    # headless: build each model, save nothing
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
GODOT=${GODOT:-$(make -s -f Makefile --eval 'print-godot: ; @echo $(GODOT)' print-godot)}
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

[ -d web-site/data ] || python3 tools/export_site_data.py >/dev/null
python3 - "$TMP/list.txt" <<'PY'
import json, sys
species = {"red_ants": "red_ants", "yellow_ants": "yellow_ants"}
with open(sys.argv[1], "w") as out:
    for race in json.load(open("web-site/data/index.json")):
        r = json.load(open(f"web-site/data/{race['id']}.json"))
        for kind in ("units", "heroes", "buildings"):
            for x in r[kind]:
                out.write(f"{race['id']} {x['id']} {species.get(race['id'], '')}\n".rstrip() + "\n")
PY
echo "models to render: $(wc -l < "$TMP/list.txt")"

ARGS=(--path client -s "$ROOT/tools/render_models.gd" -- --list "$TMP/list.txt" --out "$TMP/png")
if [ -n "${SMOKE:-}" ]; then
  "$GODOT" --headless "${ARGS[@]}"
  exit
fi
if ! command -v xvfb-run >/dev/null; then
  echo "xvfb-run not found: install xorg-server-xvfb (Arch/Manjaro) or xvfb (Debian)." >&2
  echo "Refusing to render without it: Godot would open a visible window." >&2
  exit 1
fi
xvfb-run -a -s "-screen 0 1280x1024x24" "$GODOT" --rendering-driver opengl3 "${ARGS[@]}"

python3 - "$TMP/png" web-site/img/models <<'PY'
import os, sys
from PIL import Image
src, dst = sys.argv[1:]
total = 0
for race in sorted(os.listdir(src)):
    os.makedirs(os.path.join(dst, race), exist_ok=True)
    for name in sorted(os.listdir(os.path.join(src, race))):
        im = Image.open(os.path.join(src, race, name)).convert("RGBA")
        box = im.getbbox()
        if box:  # trim empty margin, keep it square
            im = im.crop(box)
        side = max(im.size)
        sq = Image.new("RGBA", (side, side))
        sq.paste(im, ((side - im.width) // 2, (side - im.height) // 2))
        sq = sq.resize((512, 512), Image.LANCZOS)
        out = os.path.join(dst, race, name[:-4] + ".webp")
        sq.save(out, "WEBP", quality=80, method=6)
        total += os.path.getsize(out)
print(f"renders: {total / 1e6:.1f} MB in {dst}")
PY
