#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
work=${PEN_FLUTTER_WORKSPACE:-/mnt/d/CodexWork/flutter-rk3562}
font=${PEN_FONT:-$root/../downloads/NotoSansCJKsc-Regular.otf}
sdk=$work/sdk/flutter
engine=$work/artifacts/flutter-3.27.1-cb4b5fff73
embedder=$work/source/flutter-embedded-linux
sample=$embedder/examples/flutter-wayland-client
toolchain=$work/tools/aarch64--glibc--stable-2018.11-1/bin
dart=$sdk/bin/cache/dart-sdk/bin
mkdir -p "$root/build" "$root/dist"
cd "$root"
python3 - "$root" "$sdk" "$work/pub-cache/hosted/pub.dev" <<'PY'
from pathlib import Path
import json
import sys
root, sdk, pub = map(Path, sys.argv[1:])
packages = [
    ("pen_shell", root, "3.5"),
    ("flutter", sdk / "packages/flutter", "3.3"),
    ("sky_engine", sdk / "bin/cache/pkg/sky_engine", "3.2"),
    ("characters", pub / "characters-1.3.0", None),
    ("collection", pub / "collection-1.19.0", None),
    ("material_color_utilities", pub / "material_color_utilities-0.11.1", None),
    ("meta", pub / "meta-1.15.0", None),
    ("vector_math", pub / "vector_math-2.1.4", None),
]
entries = []
for name, path, language in packages:
    if not (path / "lib").is_dir():
        raise FileNotFoundError(path)
    entry = {"name": name, "rootUri": path.as_uri() + "/", "packageUri": "lib/"}
    if language:
        entry["languageVersion"] = language
    entries.append(entry)
(root / "build/package_config.json").write_text(json.dumps({"configVersion": 2, "packages": entries}))
PY
python3 tools/lexicon.py ../rime-pinyin-simp/pinyin_simp.dict.yaml build/pinyin.tsv
"$dart/dart" tools/test_lexicon.dart build/pinyin.tsv

wrapper=$engine/cpp_client_wrapper
"$toolchain/aarch64-buildroot-linux-gnu-g++" -std=c++17 -O2 \
  -DFLUTTER_TARGET_BACKEND_WAYLAND \
  -I"$sample" -I"$engine" -I"$engine/cpp_client_wrapper/include" \
  "$sample/main.cc" "$sample/flutter_window.cc" "$sample/flutter/generated_plugin_registrant.cc" \
  "$wrapper/core_implementations.cc" "$wrapper/flutter_engine.cc" "$wrapper/flutter_view_controller.cc" -L"$engine" \
  -Wl,--allow-shlib-undefined '-Wl,-rpath,$ORIGIN/../lib' \
  -lflutter_elinux_wayland -lflutter_engine -pthread -o build/pen-wayland

if [ "$#" -eq 0 ]; then set -- home notes dictionary; fi
for app do
  case "$app" in home|notes|dictionary) ;; *) exit 2 ;; esac
  bundle=$root/dist/$app
  assets=$bundle/data/flutter_assets
  mkdir -p "$bundle/bin" "$bundle/lib" "$assets/assets" "$assets/fonts"
  cp build/pen-wayland "$bundle/bin"
  cp "$engine/libflutter_engine.so" "$engine/libflutter_elinux_wayland.so" "$bundle/lib/"
  cp "$engine/icu/icudtl.dat" "$bundle/data/"
  cp "$font" "$assets/fonts/NotoSansCJKsc-Regular.otf"
  cp "$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf" "$assets/fonts/"
  if [ "$app" != home ]; then cp build/pinyin.tsv "$assets/assets/"; fi
  printf '\015\000' >"$assets/AssetManifest.bin"
  printf '{}\n' >"$assets/AssetManifest.json"
  printf '%s\n' '[{"family":"NotoPen","fonts":[{"asset":"fonts/NotoSansCJKsc-Regular.otf"}]},{"family":"MaterialIcons","fonts":[{"asset":"fonts/MaterialIcons-Regular.otf"}]}]' >"$assets/FontManifest.json"
  "$dart/dartaotruntime" "$sdk/bin/cache/artifacts/engine/linux-x64/frontend_server_aot.dart.snapshot" \
    --sdk-root "$sdk/bin/cache/artifacts/engine/common/flutter_patched_sdk_product/" \
    --target=flutter --target-os linux --aot --tfa --no-print-incremental-dependencies \
    -Ddart.vm.product=true -Ddart.vm.profile=false "-DPEN_APP=$app" \
    --packages build/package_config.json --output-dill "build/$app.dill" lib/main.dart
  "$engine/linux-x64/gen_snapshot" --snapshot_kind=app-aot-elf --strip \
    "--elf=$bundle/lib/libapp.so" "build/$app.dill"
  LC_ALL=C readelf -h "$bundle/lib/libapp.so" | grep 'Machine:.*AArch64'
done

mkdir -p dist/licenses
cp ../rime-pinyin-simp/LICENSE dist/licenses/rime-pinyin-simp-LICENSE
cp ../rime-pinyin-simp/AUTHORS dist/licenses/rime-pinyin-simp-AUTHORS
cp ../downloads/noto-cjk-LICENSE dist/licenses/noto-cjk-LICENSE
cp "$sdk/LICENSE" dist/licenses/flutter-LICENSE
cp "$embedder/LICENSE" dist/licenses/sony-embedder-LICENSE
echo "Built ARM64 Wayland bundles: $root/dist"
