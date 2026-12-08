# 参与 Pen Shell

这个仓库接收主屏、示例应用、拼音输入和 Wayland 会话原型的改动。Denial 安装器、机型 profile 和应用目录的改动提交到[集成仓库](https://github.com/Magniswan/denial-port)。

一个 PR 处理一个问题。标题用 `类型(范围): 改动`，例如 `fix(ime): 修复候选词点击位置`。写明预期与实际行为、复现步骤、影响的屏幕方向或设备；引入外部代码、词库和素材时，给出原作者、原仓库、版本、许可证及改动。沿用上游的署名和许可文件。

词库改动可先用 `python3 tools/lexicon.py ../rime-pinyin-simp/pinyin_simp.dict.yaml /tmp/pen-shell-pinyin.tsv` 生成词表。会话改动可在已准备的 Linux 环境运行 `sh tools/run-host-test.sh`；记录无头环境或真机的实际结果和待复测项。完整依赖与构建顺序见 [README](README.md)。

公开设备结果时提供板型、内核和应用版本即可。SN、ADB 序列号、MAC/BSSID、用户账号、原始诊断和截图中的个人信息须在提交前移除。
