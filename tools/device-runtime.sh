#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
sandbox=$root/runtime
export PATH=$sandbox/usr/bin:/usr/bin:/bin:/usr/sbin:/sbin
export LD_LIBRARY_PATH=$sandbox/usr/lib/aarch64-linux-gnu:$sandbox/lib/aarch64-linux-gnu
export PYTHONHOME=$sandbox/usr
export XKB_CONFIG_ROOT=$sandbox/usr/share/X11/xkb
export LIBGL_DRIVERS_PATH=$sandbox/usr/lib/aarch64-linux-gnu/dri
export __EGL_VENDOR_LIBRARY_FILENAMES=$sandbox/usr/share/glvnd/egl_vendor.d/50_mesa.json
export LP_NUM_THREADS=2
export PEN_MIN_AVAILABLE_KIB=75000
case "${1:-headless}" in
  headless)
    exec "$sandbox/usr/bin/python3.11" "$root/tools/test-session.py" "$root/apps"
    ;;
  drm)
    export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:?}
    unset WAYLAND_DISPLAY SWAYSOCK DISPLAY
    export WLR_BACKENDS=drm,libinput WLR_RENDERER=pixman
    export WLR_DRM_DEVICES=/dev/dri/card0 LIBSEAT_BACKEND=seatd
    export LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe
    sway -c "$root/tools/sway.conf" &
    compositor=$!
    session=
    cleanup() {
      if [ -n "$session" ]; then kill "$session" 2>/dev/null || :; wait "$session" 2>/dev/null || :; fi
      kill "$compositor" 2>/dev/null || :
      wait "$compositor" 2>/dev/null || :
    }
    trap cleanup EXIT
    trap 'exit 0' INT TERM
    attempts=0
    while [ "$attempts" -lt 50 ]; do
      for ipc in "$XDG_RUNTIME_DIR"/sway-ipc.*.sock; do
        [ ! -S "$ipc" ] || export SWAYSOCK=$ipc
      done
      for socket in "$XDG_RUNTIME_DIR"/wayland-*; do
        [ ! -S "$socket" ] || export WAYLAND_DISPLAY=${socket##*/}
      done
      if [ -n "${SWAYSOCK:-}" ] && [ -n "${WAYLAND_DISPLAY:-}" ]; then break; fi
      kill -0 "$compositor" 2>/dev/null || exit 1
      attempts=$((attempts + 1))
      sleep .1
    done
    [ -n "${SWAYSOCK:-}" ] && [ -n "${WAYLAND_DISPLAY:-}" ] || exit 1
    "$sandbox/usr/bin/python3.11" "$root/tools/session.py" "$root/apps" &
    session=$!
    wait "$session"
    ;;
  *) echo 'Usage: device-runtime.sh headless|drm' >&2; exit 2 ;;
esac
