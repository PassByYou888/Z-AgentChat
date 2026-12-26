# 第三方归属与许可通知

Z-AgentChat 的**源码仓库**内容全部为作者原创：`src/` 下的全部单元与窗体文件、`pmmake.pms`、`runtime_files/`、`tools/`、`installer/`、`docs/`、`README*.md`、`llms.txt`、`PLATFORM_COMPATIBILITY.md` 与截图。源码仓库**不包含**任何第三方源码副本、二进制库或模型权重。

自 **2.1.0** 起，Windows 安装程序会把下列第三方运行时组件装配到安装目录的 `runtime/` 下，使程序安装后即可离线启动运行；这些组件不进入源码仓库，其许可归属如下。

## 一、Z-AgentChat 原创部分

- 文件范围：`src/ZAgentChat.*.pas`、`src/ZAgentChat.*.lfm`、`src/zagentchat.lpr`、`pmmake.pms`、`runtime_files/`、`tools/`、`installer/`、`docs/`、`README.md`、`README_en.md`、`llms.txt`、`THIRD_PARTY_NOTICES.md`、`PLATFORM_COMPATIBILITY.md`。
- 版权：Copyright (c) 2026 Lao Zhang (PassByYou888)。
- 许可：MIT License，全文见根目录 `LICENSE`；各 `.pas`/`.lpr` 源文件头部均带版权与许可声明。

## 二、Free Pascal Compiler（FPC）RTL / FCL 与 Lazarus LCL

- 来源：Free Pascal 3.2.2 标准发行版、Lazarus 4.x LCL。
- 使用部分：RTL（`System`、`SysUtils`、`Classes`、`Process`、`Math`、`Windows` 等）、FCL（`fphttpclient`、`fpjson`、`jsonparser` 等）、LCL（`Interfaces`、`Forms`、`Controls`、`StdCtrls`、`ExtCtrls`、`Graphics`、`Dialogs`、`Clipbrd`、`LCLType`）。
- 许可：FPC 编译器为 GPL v2+，RTL/FCL 为 LGPL v2.1+（带静态链接例外）；LCL 为 Lazarus 修改版 LGPL（带静态链接例外）。
- 修改与分发声明：未修改 FPC/LCL 源码；编译产物 `zagentchat.exe` 静态链接其运行库，符合链接例外条款。

## 三、安装包内随附的第三方运行时（仅安装包分发）

### 1. Python 3.12.7 嵌入版（Windows embeddable package）

- 来源：<https://www.python.org/downloads/windows/>（3.12.7 embeddable package，x64）。
- 用途：运行 Z-AgentHub 网关进程与模型下载脚本 `zagentchat_dl.py`。
- 许可：Python Software Foundation License Version 2（PSF License），允许再分发；组件目录内保留 `LICENSE.txt`。
- 修改声明：未修改 Python 源码或二进制。

### 2. llama.cpp（Windows CPU x64 二进制）

- 来源：GitHub `ggml-org/llama.cpp` Release tag `b13718`，资产 `llama-b13718-bin-win-cpu-x64.zip`（`llama-server.exe` 及其 DLL）。
- 用途：加载本地 GGUF 模型并提供 OpenAI 兼容推理接口。
- 许可：MIT License（Copyright (c) 2023-2024 The ggml authors）。
- 修改声明：未修改二进制。

### 3. Z-AgentHub 运行时快照

- 来源：作者本人的开源项目 <https://github.com/PassByYou888/Z-AgentHub>（`src/` 下 Python 源码与默认配置 `z_agenthub.json`）。
- 用途：内置 OpenAI 兼容中转网关、HubRuntime 与 MCP 工具循环。
- 许可：MIT License（与本项目相同作者）。

## 四、模型权重

- Z-AgentChat 不内置任何模型权重。
- 模型中心目录中的 Qwen3 系列 GGUF（Qwen3-0.6B / 1.7B / 4B / 4B-Instruct-2507 / 8B、Qwen3-VL-4B-Instruct）由用户点击下载后从 ModelScope 或 Hugging Face 获取，遵循各自模型许可（Qwen3 系列为 Apache-2.0），下载文件保存在用户本机 `data\models`，不随安装包分发。

## 五、操作系统与系统图形库

- Windows：只调用系统自带 DLL（user32、gdi32、kernel32 等），不随仓分发。
- Linux：源码保留 LCL gtk2 后端分支，依赖系统图形库（GTK2、GDK、Pango、gdk-pixbuf、GLib 等），由发行版软件源提供。

## 六、服务端与云账号

- 用户可以自行填写 DeepSeek / OpenAI 的 API Key，程序仅把配置通过环境变量传给内置网关进程，由用户与对应服务方的条款约束；与本项目的 MIT 许可无关。

## 七、原创性声明

经核对，本仓库 `src/` 下全部代码、`.lfm` 窗体、`runtime_files/`、`tools/`、`installer/`、文档与截图均由作者独立编写/制作，未复制任何来源不明或带有限制性许可的第三方代码片段；若后续发现遗漏归属，将通过仓库 Issue 与提交及时更正。
