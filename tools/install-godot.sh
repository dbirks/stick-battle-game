#!/usr/bin/env bash
# Install the pinned Godot editor and its web export templates (ADR-0004).
# Idempotent: re-running with everything present only re-verifies.
set -euo pipefail
VERSION=4.7.2
TAG="${VERSION}-stable"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$ROOT/.tools/godot/$VERSION"
CACHE="${GODOT_DL_CACHE:-$HOME/.cache/stick-battle-game/godot-dl}"
TPL_DIR="$HOME/.local/share/godot/export_templates/${VERSION}.stable"
BASE="https://github.com/godotengine/godot/releases/download/$TAG"
EDITOR_ZIP="Godot_v${TAG}_linux.x86_64.zip"
TPZ="Godot_v${TAG}_export_templates.tpz"
WEB_TEMPLATES=(web_nothreads_debug.zip web_nothreads_release.zip)

mkdir -p "$DEST" "$CACHE" "$TPL_DIR"
fetch() { [ -s "$CACHE/$1" ] || curl -fsSL --retry 3 -o "$CACHE/$1.part" "$BASE/$1" && { [ -s "$CACHE/$1" ] || mv "$CACHE/$1.part" "$CACHE/$1"; }; }
verify() { local want; want=$(grep " $1\$" "$CACHE/SHA512-SUMS.txt" | cut -d' ' -f1); [ -n "$want" ] || { echo "no checksum for $1" >&2; exit 1; }
  echo "$want  $CACHE/$1" | sha512sum -c --quiet - || { echo "checksum mismatch: $1" >&2; rm -f "$CACHE/$1"; exit 1; }; }

# extract ZIP DEST [MEMBER...]: no unzip dependency; members are flattened into DEST.
extract() { python3 -I - "$@" <<'PY'
import os, stat, sys, zipfile
src, dest, members = sys.argv[1], sys.argv[2], sys.argv[3:]
with zipfile.ZipFile(src) as z:
    for info in z.infolist():
        if info.is_dir() or (members and info.filename not in members):
            continue
        out = os.path.join(dest, os.path.basename(info.filename))
        with z.open(info) as r, open(out, "wb") as w:
            w.write(r.read())
        if (info.external_attr >> 16) & stat.S_IXUSR or out.endswith("x86_64"):
            os.chmod(out, 0o755)
PY
}

curl -fsSL -o "$CACHE/SHA512-SUMS.txt" "$BASE/SHA512-SUMS.txt"
if [ ! -x "$DEST/godot" ]; then
  fetch "$EDITOR_ZIP"; verify "$EDITOR_ZIP"
  extract "$CACHE/$EDITOR_ZIP" "$DEST"
  ln -sf "$DEST/Godot_v${TAG}_linux.x86_64" "$DEST/godot"
fi
missing=0; for t in "${WEB_TEMPLATES[@]}"; do [ -s "$TPL_DIR/$t" ] || missing=1; done
if [ "$missing" = 1 ]; then
  fetch "$TPZ"; verify "$TPZ"
  extract "$CACHE/$TPZ" "$TPL_DIR" templates/version.txt "${WEB_TEMPLATES[@]/#/templates/}"
fi
"$DEST/godot" --version
cat "$TPL_DIR/version.txt"; echo
ls "$TPL_DIR"
