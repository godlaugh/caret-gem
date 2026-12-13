# ShiftIMECheck

用 Karabiner-Elements 单按左或右 Shift，在 macOS 的 ABC 和搜狗拼音之间切换。按住 Shift 配合字母仍可输入大写。工具独立运行，无需启动 CaretGem。

## 安装

先在 macOS 中启用 ABC 和搜狗拼音，安装 Karabiner-Elements 和 Xcode 命令行工具。从仓库根目录执行以下命令。

```sh
cd tools/ShiftIMECheck
make install
```

安装会编译源码，校验规则并检查可用输入源。它将工具装到 `~/.local/bin/switch-ime`，将规则放入 `~/.config/karabiner/assets/complex_modifications/shift-ime-check.json`。若任一目标已存在，安装会停止。它不会改写你的 `karabiner.json`。

在 Karabiner-Elements 的 **Complex Modifications** 中启用 **ShiftIMECheck**。如果已有单按 Shift 切换规则，先禁用旧规则。若只想切系统输入源，可同时关闭搜狗内部的 Shift 中英文切换。使用 CaretGem 时，选择「识别方式 → 按系统输入源」。

只想编译时运行 `make`。只做检查时运行 `make check`，该命令不会切换输入源或启动诊断程序。

## 工作方式

- `shift-direct.json` 将单按时限设为 400 毫秒。通用规则没有特定应用或触控板的例外条件。已有复杂组合键的用户可以保留自己的条件，只替换左右 Shift 的 `to_if_alone` 动作。
- `Toggle.swift` 读取系统当前输入源，调用 `TISSelectInputSource` 直接选中另一项。它不会模拟快捷键，不会改变搜狗内部的中英文状态，也不会在后台驻留。
- 目标标识为 `com.apple.keylayout.ABC` 和 `com.sogou.inputmethod.sogou.pinyin`。当前输入源不属于这两项时不做切换。不同版本的输入法标识可能不同。

安装后用 `~/.local/bin/switch-ime --check` 查看当前切换方向。要手动切换一次，运行 `~/.local/bin/switch-ime --toggle`。若要停用，先在 Karabiner-Elements 禁用该规则，再移除上面列出的两个安装文件。

## 可选诊断

`make probe` 只编译诊断工具。需要排查时运行 `.build/probe 30`，在普通输入框中单按 Shift 几次，查看终端中按键时长、Ctrl + Shift + 空格组合及输入源变化。程序最多运行 60 秒，按 Control + C 可提前退出。

`Probe.swift` 仅匹配 Karabiner DriverKit VirtualHIDKeyboard 1.8.0，其他驱动版本可能找不到设备。它只订阅 Shift、Control 和空格相关事件，不读取输入文本。macOS 可能要求输入监控权限。日常切换不需要运行它。
