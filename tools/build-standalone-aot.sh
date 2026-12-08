#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
work=${PEN_FLUTTER_WORKSPACE:-/mnt/d/CodexWork/flutter-rk3562}
sdk=$work/sdk/flutter
dart=$sdk/bin/cache/dart-sdk/bin
engine=$work/artifacts/flutter-3.27.1-cb4b5fff73
cd "$root"
test -s build/package_config.json
"$dart/dartaotruntime" "$sdk/bin/cache/artifacts/engine/linux-x64/frontend_server_aot.dart.snapshot" \
   --sdk-root "$sdk/bin/cache/artifacts/engine/common/flutter_patched_sdk_product/" \
   --target=flutter --target-os linux --aot --tfa --no-print-incremental-dependencies \
   -Ddart.vm.product=true -Ddart.vm.profile=false -DPEN_STANDALONE=true \
   --packages build/package_config.json --output-dill build/standalone.dill lib/main.dart
"$engine/linux-x64/gen_snapshot" --snapshot_kind=app-aot-elf --strip \
   "--elf=$root/build/libpen-standalone.so" build/standalone.dill
LC_ALL=C readelf -h build/libpen-standalone.so | grep 'Machine:.*AArch64'
