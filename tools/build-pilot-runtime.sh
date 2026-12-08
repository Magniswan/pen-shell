#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
debs=${1:-$root/../downloads/pilot-arm64}
archive=${2:-$root/dist/pen-shell-device-pilot.tar.gz}
test -s "$debs/inventory.tsv"
test -x "$root/dist/home/bin/pen-wayland"
stage=$(mktemp -d)
trap 'rm -r -- "$stage"' EXIT
mkdir -p "$stage/runtime" "$stage/apps" "$stage/tools"
tab=$(printf '\t')
while IFS="$tab" read -r package version sha file; do
  printf '%s  %s\n' "$sha" "$debs/$file" | sha256sum --status -c -
  dpkg-deb -x "$debs/$file" "$stage/runtime"
done <"$debs/inventory.tsv"
cp "$debs/inventory.tsv" "$stage/debian-inventory.tsv"
cp -r "$root/dist/licenses" "$stage/licenses"
for app in home notes dictionary; do cp -r "$root/dist/$app" "$stage/apps/$app"; done
cp "$root/tools/session.py" "$root/tools/test-session.py" "$root/tools/sway.conf" \
   "$root/tools/device-runtime.sh" "$stage/tools/"
python3 - "$stage" <<'PY'
from pathlib import Path
import hashlib
import os
import sys

prefix = Path(sys.argv[1]) / "apps"
seen = {}
for file in sorted(prefix.glob("*/*/**/*")):
    if not file.is_file():
        continue
    key = (file.stat().st_size, hashlib.sha256(file.read_bytes()).digest())
    if key in seen:
        file.unlink()
        os.link(seen[key], file)
    else:
        seen[key] = file
PY
tar -czf "$archive" -C "$stage" .
printf 'Built %s\n' "$archive"

