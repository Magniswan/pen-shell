#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
version=0.6.9-1
out=$root/build/denial
mkdir -p "$out"
for name in denial denial-flutter-engine; do
  package=$root/../downloads/${name}_${version}_arm64.deb
  echo "== $name =="
  sha256sum "$package"
  dpkg-deb -f "$package" Package Version Architecture Depends
  dpkg-deb -x "$package" "$out"
done

for file in "$(find "$out" -type f -name deniald -print -quit)" \
            "$(find "$out" -type f -name libflutter_engine.so -print -quit)"; do
  if [ -z "$file" ]; then continue; fi
  echo "== ${file##*/} =="
  readelf -W -h "$file" | grep -E 'Class:|Machine:'
  readelf -W -d "$file" | grep NEEDED
  printf 'Highest glibc requirement: '
  readelf -W -V "$file" | grep -oE 'GLIBC_[0-9.]+' | sort -Vu | tail -1
done
