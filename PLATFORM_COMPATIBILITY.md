# 平台兼容性

本文件只记录实际验证过的平台、验证等级与明确未覆盖的边界，不把未测平台写成可用。

## 等级说明

- 编译级（L2）：源码在目标平台真实编译通过，未运行。
- 运行级（L1）：在目标平台真实编译并实际运行通过对应功能路径。

## 已验证

### Windows x64 + Lazarus / FPC 3.2.2（LCL）

- 构建：PascalMake（`pmmake --build --mode=Release --rebuild`）全量编译通过，`failed=0 warnings=0`，产出 `bin/zagentchat.exe`（GUI 子系统）。
- 自测：`--smoke` 运行通过，`checks=53 failed=0`，退出码 0。
- 真实网关联调（本机 Z-AgentHub 中转网关）：文本流式问答返回正确、`--stream=0` 非流式返回正确、视觉模型（`qwen3-vl`）读图并识别界面内容成功、`--list-models` 列出 8 个模型并正确标记识图能力，全部退出码 0。
- 界面：`--demo-shot` 在浅色与深色主题下各生成一张 1220×820 真实客户区截图并目检通过（侧栏时间、选中态、顶栏模型按钮、气泡、Markdown 代码块、输入区与按钮均正常）。
- 图形环境：Windows GDI 单屏 100% 缩放；未测多屏与高 DPI 缩放。

### Linux x86_64 + FPC 3.2.2 / Lazarus LCL 4.2（gtk2）

- 构建：使用 `fpc -B -O2 -dLCL -dLCLgtk2` 配合 LCL 预编译单元（`lcl/units/x86_64-linux`、`lcl/units/x86_64-linux/gtk2`、`components/lazutils/lib/x86_64-linux`）整工程编译通过，产出 ELF x86-64 可执行文件。为支持 Linux，主窗体 `uses` 增加跨平台单元 `LCLType`（提供 `VK_ESCAPE`/`VK_RETURN`）。
- 自测：命令行运行 `--smoke` 通过，`checks=53 failed=0`，退出码 0；`--version` 输出 `Z-AgentChat 1.0.0`。
- 界面：在无头虚拟显示（Xvfb）下运行 `--demo-shot=... --theme=light` 成功，退出码 0，并生成 1220×820 的演示界面 PNG，目检确认侧栏、会话列表、消息气泡、Markdown 代码块与输入区均正常绘制（gtk2 字体渲染略有差异，属正常）。
- 未覆盖：真实桌面环境的人机交互（键盘输入、鼠标拖拽/点击、设置对话框保存流程）、系统托盘、多显示器与不同窗口管理器；网络联调未在 Linux 重跑（网络代码与 Windows 共用同一 `ZAgentChat.Api.pas`，仅 `ConsoleIO`/`Utf8Fix` 有平台分支）。

## 未验证

- macOS、FreeBSD、ARM / ARM64 等平台：未编译、未运行。
- Delphi：源码使用 Object Pascal 可移植写法，但界面依赖 Lazarus LCL 的 `.lfm` 窗体，本轮未用 Delphi 编译器实测。

## 平台差异实现位置

- `src/ZAgentChat.ConsoleIO.pas`：Windows 下 GUI 子系统程序没有打开标准输出，使用 `GetStdHandle` + `WriteFile` 直写 UTF-8 字节（必要时附着父控制台或打开 `CONOUT$`）；非 Windows 使用标准 `Write(StdOut/StdErr)`。
- `src/ZAgentChat.Utf8Fix.pas`：仅在 Windows 生效，为 LCL 的 UTF-8 `CompareText` 安装守卫，避免空操作数或异常路径触发无效句柄错误，异常时回退纯 Pascal 比较。
- `src/zagentchat.lpr`：非 Windows 在 `uses` 首位加入 `cthreads`（FPC UNIX 线程必须）。
- `src/ZAgentChat.Main.pas`：Windows 专属代码（GDI 截图、剪贴板快捷键等）以 `{$IFDEF MSWINDOWS}` 隔离。

## 工具链

- Windows：Lazarus / FPC 3.2.2（x86_64-win64）+ PascalMake。
- Linux：FPC 3.2.2（x86_64-linux）+ Lazarus LCL 4.2（gtk2 编译单元）+ Xvfb（仅用于无头运行验证）。