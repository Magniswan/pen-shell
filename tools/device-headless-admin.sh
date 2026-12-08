#!/bin/sh
# Run the ARM64 headless pilot on the RK3562 without acquiring the screen.
set -eu
test "$(uname -m)" = aarch64
test "$(uname -r)" = 5.10.160
tr '\000' '\n' </proc/device-tree/compatible | grep -Fxq rockchip,rk3562-orange-v10
root=/userdisk/.pen-wayland-headless
mounted=$(mktemp -d /tmp/pen-wayland.XXXXXX)
cleanup() {
  if mountpoint -q "$mounted"; then umount "$mounted"; fi
  rmdir "$mounted"
}
trap cleanup EXIT
trap 'exit 1' INT TERM
if [ "${1:-}" = --extract ]; then
  archive=${2:?}
  mkdir "$root"
  tar -xzf "$archive" -C "$root"
  chmod 755 "$root"
else
  test -f "$root/tools/device-runtime.sh"
fi
mount --bind "$root" "$mounted"
ulimit -c 0
su -s /bin/sh nobody -c "exec sh '$mounted/tools/device-runtime.sh' headless"
