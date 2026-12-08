#!/usr/bin/env python3
import hashlib
import json
from pathlib import Path
import shutil

root = Path(__file__).resolve().parents[1]
source = root.parent / "rk3562-gpu-flutter" / "amr"
baseline = root / "build/device-baseline"
project = root / "build/falcon-pilot"
project.mkdir(parents=True, exist_ok=True)
shutil.copytree(source / "src", project / "src", dirs_exist_ok=True)
shutil.copy2(source / "icon.png", project)
(package := json.loads((source / "package.json").read_text(encoding="utf-8"))).update({
    "name": "词典笔桌面试用", "version": "0.1.0", "appid": "8001779591038451",
    "description": "Flutter desktop prototype and floating Chinese keyboard",
})
(project / "package.json").write_text(json.dumps(package, ensure_ascii=False, indent=2), encoding="utf-8")
page = project / "src/pages/index/index.vue"
page_text = page.read_text(encoding="utf-8").replace("Flutter Material 3", "词典笔桌面").replace(
    "Flutter 官方 Material 3 Demo", "桌面与悬浮中文键盘")
page.write_text(page_text, encoding="utf-8")
library = project / "libs"
library.mkdir(exist_ok=True)
shutil.copy2(baseline / "libjsapi_browser.so", library)

runtime = project / "assets/wpe-runtime"
runtime.mkdir(parents=True, exist_ok=True)
for item in ("flutter", "gpu", "libexec", "runtime"):
    shutil.copytree(baseline / "wpe-runtime" / item, runtime / item, dirs_exist_ok=True)
shutil.copy2(baseline / "wpe-runtime/run.sh", runtime)
shutil.copy2(root / "build/libpen-standalone.so", runtime / "flutter/lib/libapp.so")
assets = runtime / "flutter/data/flutter_assets"
(assets / "assets").mkdir(exist_ok=True)
shutil.copy2(root / "build/pinyin.tsv", assets / "assets")
shutil.copy2(root.parent / "downloads/NotoSansCJKsc-Regular.otf", assets / "fonts")
font_file = assets / "FontManifest.json"
fonts = [entry for entry in json.loads(font_file.read_text(encoding="utf-8")) if entry["family"] != "NotoPen"]
fonts.append({"family": "NotoPen", "fonts": [{"asset": "fonts/NotoSansCJKsc-Regular.otf"}]})
font_file.write_text(json.dumps(fonts), encoding="utf-8")
shutil.copytree(root / "dist/licenses", runtime / "licenses", dirs_exist_ok=True)
manifest = json.loads((baseline / "wpe-runtime/flutter-runtime-manifest.json").read_text(encoding="utf-8"))
manifest["appid"] = package["appid"]
manifest["version"] = package["version"]
manifest["files"] = {
    path.relative_to(runtime).as_posix(): hashlib.sha256(path.read_bytes()).hexdigest()
    for path in sorted(runtime.rglob("*"))
    if path.is_file() and path.name != "flutter-runtime-manifest.json"
}
(runtime / "flutter-runtime-manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")

