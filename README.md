# 词典笔移动桌面原型

Pen Shell 是独立的 Flutter/Wayland 桌面原型，包含主屏、便签、词条和悬浮拼音键盘。Denial 桌面的 Falcon 安装器由另一个项目维护。[Denial 词典笔移植](https://github.com/Magniswan/denial-port) · [设备进度](https://github.com/Magniswan/denial-port/blob/main/DEVICE_STATUS.md)

## 原型包含的功能

- 主屏、返回、最近任务与底部导航区。便签和词条示例分别运行在独立 Flutter 进程中。
  切换时通过 Wayland 合成器切换前台窗口，保留已运行应用的进程。
- 便签和词条共用应用内中文拼音键盘。输入拼音时编辑框显示正在组合的内容，
  候选栏同步更新。点候选字会替换光标处的组合文本。支持退格、中英切换、数字标点和空格。
- 键盘默认悬浮，拖动顶部把手可以移位。面板可以停靠到底部或收起。它随当前 Flutter 应用绘制，
  暂无跨任意 Wayland 应用的输入法协议接入。
- 中文候选使用离线词库，支持完整拼音和前缀匹配。目前没有用户词频学习或完整 Rime 引擎。
  词条应用用少量本地示例词验证输入。

## Denial 兼容性

已解包和静态检查官方 v0.6.9 ARM64 Debian 二进制。该版 `deniald` 引用
`GLIBC_2.39`，设备资料记录的是 glibc 2.36，两者的动态链接 ABI 不兼容。
ARM64 应用原型使用现有 3.27.1 ARM64 Flutter Release 引擎，并且改用 Wayland 后端。
合成器、Mali GPU、触控、显示占用和退出恢复仍需上笔验证。

## 在 WSL 构建和验证

从仓库根目录运行以下命令。`PEN_FLUTTER_WORKSPACE` 指向包含 `sdk/flutter/`、`source/flutter-embedded-linux/`、`artifacts/` 和 `tools/` 的工具链根目录。准备同版本的 Sony eLinux ARM64 与 x64 引擎，并在同级 `../downloads/` 放置 Noto CJK 字体和许可证、
`elinux-x64-release.zip` 以及两个 Denial 官方 ARM64 Debian 包。
`../rime-pinyin-simp/` 固定在 `0c6861ef7420ee780270ca6d993d18d4101049d0`。
Sony Wayland 示例检出为 `61b90d507d68b1db2ec891bf06537def68fc3ab8`。

```sh
sh tools/audit-denial.sh
sh tools/build.sh
sh tools/build-host.sh
sh tools/run-host-test.sh
```

`dist/` 包含 ARM64 的主屏、便签、词条三个 Wayland bundle。
`build/host/` 使用同一批 Dart 中间产物生成 x64 主机验证版本。
主机集成测试需要 Sway，可以用 `tools/unpack-test-sway.sh` 解包到工作区。
测试创建独立的无头合成器，核对窗口焦点、进程复用，以及两个 AOT 进程内的拼音组合和候选上屏。
这些产物是 Wayland 客户端 bundle，词典笔启动、应用安装和回到原系统的流程仍需设备集成。

## 第三方材料

Denial 使用 GPL-3.0-or-later。Flutter、Sony embedder、简化字拼音词库与 Noto CJK
保留各自许可证，构建会把许可证复制到 `dist/licenses/`。
`pinyin.tsv` 由 `rime-pinyin-simp` Apache-2.0 词库生成，保留其署名与历史。
原型包的设备运行依赖包括 Wayland、EGL 和 xkbcommon 系统库。

| 使用的材料 | 原作者、基线与许可 |
| --- | --- |
| Flutter / Linux embedder | Flutter 3.27.1、引擎 `cb4b5fff73`、Sony 示例 `61b90d5`，BSD-3-Clause。构建从 Sony 示例编译 Wayland runner。[Flutter](https://github.com/flutter/flutter/tree/3.27.1) · [Sony flutter-embedded-linux](https://github.com/sony/flutter-embedded-linux/tree/61b90d507d68b1db2ec891bf06537def68fc3ab8) |
| 离线拼音和 CJK 字体 | Gong Chen 与 Rime 社区保留 Android Pinyin IME 的数据来源，Apache-2.0。Noto CJK 使用 SIL OFL 1.1。[Rime 词典](https://github.com/rime/rime-pinyin-simp/tree/0c6861ef7420ee780270ca6d993d18d4101049d0) · [Noto CJK](https://github.com/notofonts/noto-cjk) |
| 兼容性对照与 Falcon 试验 | Denial 由 Doctor Logix 与贡献者开发。试验脚本复用 RK3562 项目中的 Falcon 启动器，后者保留 ls-jl 的 MIT 声明。[Denial v0.6.9](https://github.com/denialwm/denial/tree/v0.6.9) · [RK3562 GPU/Flutter](https://github.com/Magniswan/rk3562-gpu-flutter) · [WPE4YDPv2](https://github.com/ls-jl/WPE4YDPv2) |

本项目原创代码与文档采用 GPL-3.0-or-later。依赖与素材沿用各自许可。[许可证全文](LICENSE) · [贡献指南](CONTRIBUTING.md)
