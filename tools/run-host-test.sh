#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
if [ -x "$root/build/sway/usr/bin/sway" ]; then
  export PATH="$root/build/sway/usr/bin:$PATH"
  export LD_LIBRARY_PATH="$root/build/sway/usr/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
if [ "$(id -u)" -eq 0 ]; then
  exec runuser -u nobody -- env "PATH=$PATH" "LD_LIBRARY_PATH=${LD_LIBRARY_PATH:-}" \
    python3 "$root/tools/test-session.py" "$root/build/host"
fi
exec python3 "$root/tools/test-session.py" "$root/build/host"
