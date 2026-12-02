#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
out=$root/build/sway
mkdir -p "$out"
for package in "$root"/../downloads/sway/*.deb; do
  dpkg-deb -x "$package" "$out"
done
for item in libevdev2 libinput-bin libinput10 libmtdev1t64 libwacom-common libwacom9 libxcb-icccm4 libxcb-render-util0 libxcb-xinput0; do
  package=$(find /var/cache/apt/archives -maxdepth 1 -name "${item}_*.deb" -print | sort | tail -1)
  if [ -n "$package" ]; then dpkg-deb -x "$package" "$out"; fi
done
LD_LIBRARY_PATH="$out/usr/lib/x86_64-linux-gnu" ldd "$out/usr/bin/sway" | grep 'not found' && exit 1
echo "Sway test tools: $out"
