#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
work=${PEN_FLUTTER_WORKSPACE:-/mnt/d/CodexWork/flutter-rk3562}
engine=$work/artifacts/flutter-3.27.1-cb4b5fff73
sample=$work/source/flutter-embedded-linux/examples/flutter-wayland-client
wrapper=$engine/cpp_client_wrapper
host=$root/build/engine-x64
mkdir -p "$host"
python3 -m zipfile -e "$root/../downloads/elinux-x64-release.zip" "$host"
chmod +x "$host/linux-x64/gen_snapshot"
g++ -std=c++17 -O2 -DFLUTTER_TARGET_BACKEND_WAYLAND \
  -I"$sample" -I"$engine" -I"$wrapper/include" \
  "$sample/main.cc" "$sample/flutter_window.cc" "$sample/flutter/generated_plugin_registrant.cc" \
  "$wrapper/core_implementations.cc" "$wrapper/flutter_engine.cc" "$wrapper/flutter_view_controller.cc" \
  -L"$host" -Wl,--allow-shlib-undefined '-Wl,-rpath,$ORIGIN/../lib' \
  -lflutter_elinux_wayland -lflutter_engine -pthread -o "$root/build/pen-wayland-host"
for app in home notes dictionary; do
  test -s "$root/build/$app.dill"
  test -s "$root/dist/$app/lib/libapp.so"
  destination=$root/build/host/$app
  mkdir -p "$destination/bin" "$destination/lib"
  cp -r "$root/dist/$app/data" "$destination/"
  cp "$host/libflutter_engine.so" "$host/libflutter_elinux_wayland.so" "$destination/lib/"
  cp "$root/build/pen-wayland-host" "$destination/bin/pen-wayland"
  "$host/linux-x64/gen_snapshot" --snapshot_kind=app-aot-elf --strip \
    "--elf=$destination/lib/libapp.so" "$root/build/$app.dill"
done
