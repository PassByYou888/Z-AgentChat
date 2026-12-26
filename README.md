# Z-AgentChat

Z-AgentChat 是一个**开箱即用的桌面 AI 对话工具**：用 **Lazarus + Free Pascal（LCL）** 编写，安装后点开即自动启动内置的 **Z-AgentHub 智能体运行时**与本地模型推理服务，不需要用户手动配置环境、命令行或模型路径；日常聊天、图片识别、智能体工具调用都能直接在同一个原生窗口里完成。

- 版本：**2.0.0**（自动化运行时 + 模型中心 + Windows 安装程序）
- 语言与框架：Object Pascal（Lazarus / FPC 3.2.2，LCL）
- 界面：`.lfm` 窗体设计文件 + `.pas` 成对实现，原生 LCL 控件 + 自绘消息区
- 后台：内置 Z-AgentHub 中转网关（OpenAI 兼容 `/v1/models`、`/v1/chat/completions`）与 MCP 智能体工具循环
- 数据：纯本地 JSON / INI，无数据库、无遥测
- 许可：MIT License（见 `LICENSE`）

## 开箱即用：启动后自动发生什么

1. 点开 `zagentchat.exe`，程序先检测设置的网关地址是否已有服务在运行。
2. 没有运行时，自动从安装目录下的 `runtime\` 找到内嵌 Python、Z-AgentHub 与 llama.cpp。
3. 没有本地模型时，按模型目录自动下载默认的轻量模型 **Qwen3 0.6B（约 610 MB）** 到 `data\models`；也可以在“模型中心”提前下载或改用自己的 GGUF 文件。
4. 自动启动 `llama-server`（本地推理，端口 18080）并等待就绪，再启动内置 Z-AgentHub 网关（默认端口 19100，自动注册 MCP 工具）。
5. 主界面显示进度卡片；就绪后直接输入即可对话，无需再做任何配置。关闭程序时会自动结束由它托管的 `llama-server` 与网关进程。

## 功能特性

- **内置智能体运行时**：自动拉起 Z-AgentHub relay + HubRuntime，实测注册 28 个 MCP 工具（`web_search`、`ai_search`、`fetch_page`、`calculate`、`get_current_time`、`read_text_file`、`spawn_subagent`、`run_workflow` 等），顶栏“智能体”开关一键启用工具循环。
- **模型中心**：内置 6 个 GGUF 模型目录（Qwen3 0.6B / 1.7B / 4B / 4B-2507 / 8B，以及视觉模型 Qwen3-VL 4B），支持带进度的下载与取消、扫描本地模型、一键切换模型、删除模型、打开目录；ModelScope 主源 + hf-mirror 回退。
- **多种模型来源**：本地 GGUF（自动启动 `llama-server`）、外部本地 OpenAI 兼容服务（如 LM Studio，默认 `http://127.0.0.1:1234/v1`）、DeepSeek 账号、OpenAI 账号；内置网关只向 `/v1/models` 暴露已配置的来源。
- **图片识别**：在输入框“+ 图片”或 Ctrl+V 贴图（最多 4 张），以 data URL 随消息发送给视觉模型（模型胶囊上带“识图”标记）。
- **流式对话与 Markdown**：SSE 增量解析，助手回复逐字上屏；支持停止生成、复制答案、非流式回退；标题、粗体、代码块（带语言标签）、列表、引用、链接完整渲染。
- **多会话管理**：左侧会话列表，新建、切换、删除，标题自动取自首条消息，重启后自动恢复。
- **浅色 / 深色主题**：一键切换，窗口客户区全部自绘、全站统一配色。
- **设置对话框**：网关、API Key、默认模型、测试连接、自动化开关（自动启动 / 智能体 / 自动下载默认模型 / 使用外部本地服务）、外部服务地址、DeepSeek / OpenAI 的 Key、模型与接口地址、历史条数、超时、主题、系统提示词；保存后按需自动重启托管运行时。
- **命令行模式**：`--smoke`（84 项离线自测）、`--ask` 单次问答、`--list-models`、`--models`、`--download-model=<id>`、`--runtime-status`、`--demo-shot` 生成演示界面截图。

## 安装与使用（Windows x64）

1. 从发布页下载安装包 `ZAgentChat-Setup-2.0.0.exe`（GitHub Releases 或 zpascal.net 运营站项目页），双击按向导安装；默认安装到当前用户目录 `%LOCALAPPDATA%\Programs\Z-AgentChat`，无需管理员权限。
2. 安装向导结束后取消或勾选“立即启动 Z-AgentChat”，程序会自动完成运行时与默认模型准备（首次下载约 610 MB，取决于网速；之后启动仅需数秒）。
3. 在输入框直接提问，`Enter` 发送、`Shift+Enter` 换行；需要识图时点击“+ 图片”并切换到带“识图”标记的模型（如 Qwen3-VL 4B）。
4. 想用云端大模型：打开“设置”，填入 DeepSeek 或 OpenAI 的 API Key（可选模型名与接口地址），保存后自动重启网关，在顶栏模型胶囊里选择对应模型即可。

下载入口：

- GitHub Releases：<https://github.com/PassByYou888/Z-AgentChat/releases/latest>
- Gitee 发布页：<https://gitee.com/passbyyou888/z-agentchat/releases>
- 运营站项目页：<https://zpascal.net/z-agentchat.html>

## 界面截图

浅色主题（1220×820，真实客户区实拍，演示数据）：

![Z-AgentChat 浅色主题](docs/screenshots/zagentchat_light.png)

深色主题（同一演示会话）：

![Z-AgentChat 深色主题](docs/screenshots/zagentchat_dark.png)

## 架构

```mermaid
flowchart LR
    subgraph GUI["LCL 图形层"]
        Main["ZAgentChat.Main<br/>主窗体：侧栏 / 顶栏 / 消息区 / 输入框"]
        Settings["ZAgentChat.Settings<br/>设置对话框（.lfm + .pas）"]
        MC["ZAgentChat.ModelCenter<br/>模型中心（.lfm + .pas）"]
        Theme["ZAgentChat.Theme<br/>浅色 / 深色调色板"]
        Md["ZAgentChat.Markdown<br/>Markdown 排版测量与绘制"]
    end
    subgraph Core["核心单元"]
        Types["ZAgentChat.Types<br/>会话 / 消息 / 图片 / UTF-8 / Base64"]
        Store["ZAgentChat.Store<br/>会话与设置本地读写"]
        Api["ZAgentChat.Api<br/>网关客户端：SSE 线程 / 模型列表"]
        RT["ZAgentChat.Runtime<br/>内置运行时探测 / 进程托管 / 端口探测"]
        Models["ZAgentChat.Models<br/>模型目录 / 下载器 / 自动引导线程"]
        Cli["ZAgentChat.Cli<br/>命令行：--smoke / --ask / --models / --runtime-status"]
        IO["ZAgentChat.ConsoleIO<br/>控制台输出（Windows 直写句柄）"]
        Fix["ZAgentChat.Utf8Fix<br/>UTF-8 CompareText 守卫（仅 Windows）"]
    end
    Llama["llama-server.exe<br/>本地 GGUF 推理 :18080"]
    Relay["Z-AgentHub relay_server.py<br/>OpenAI 兼容网关 + MCP 工具循环 :19100"]
    Disk[("data/settings.ini<br/>data/sessions/*.json<br/>data/models/*.gguf<br/>data/logs/*")]

    Main --> Types
    Main --> Store
    Main --> Api
    Main --> Theme
    Main --> Md
    Main --> Settings
    Main --> MC
    Main --> RT
    Main --> Models
    Settings --> Store
    Settings --> Api
    Settings --> Theme
    MC --> Models
    MC --> RT
    Models --> RT
    Api --> Types
    Store --> Types
    Cli --> Store
    Cli --> Api
    Cli --> Models
    Cli --> IO
    Main --> IO
    Models == python.exe zagentchat_dl.py ==> Disk
    RT == 启动 / 结束 ==> Llama
    RT == 启动 / 结束 ==> Relay
    Api == HTTP SSE ==> Relay
    Relay == OpenAI 兼容 ==> Llama
    Store --> Disk
```

- **界面层**只负责布局、绘制与交互：主窗体自绘侧栏、顶栏、消息气泡与输入框外框，鼠标事件通过命中表（`THitTarget`）分发；设置与模型中心是标准 `.lfm` 窗体。
- **运行时层** `ZAgentChat.Runtime` 负责探测 `<exe>\runtime\`（或开发态 `bin\runtime`）、生成 `run_llama.cmd` / `run_relay.cmd` 启动脚本、记录 PID、探测端口与清理进程。
- **模型层** `ZAgentChat.Models` 维护 GGUF 目录与下载流程（内置 Python 标准库脚本 `zagentchat_dl.py`，逐行解析 `PROGRESS / DONE / ERROR` 协议），`TModelDownloader` 与 `TLlamaStartThread` 运行在后台线程，`TBootstrapThread` 串起“探测网关 → 准备本地模型 → 启动 llama-server → 启动网关”的首次自动准备流程。
- **请求 JSON** 由 `BuildChatRequestJSON` 生成：智能体模式下显式附带 `z_agenthub_mcp: true`、`z_agenthub_agent_loop: true`、`z_agenthub_max_steps`；关闭时显式 `z_agenthub_mcp: false`。

## 从源码构建（Windows）

环境要求：Windows x64、Lazarus / FPC 3.2.2（含 LCL、FCL）、可选 PascalMake（`pmmake`）。

```powershell
# 在仓库根目录执行；pmmake 生成 src/zagentchat.lpi 并调用 lazbuild 构建
pmmake pmmake.pms --build --mode=Release --rebuild
# 产物：bin/zagentchat.exe
```

开发态运行时放在 `bin/runtime/`（不随源码仓库分发）：

- `runtime/python/`：Python 3.12.7 嵌入版
- `runtime/Z-AgentHub/src/` + `z_agenthub.json`：Z-AgentHub 运行时快照（使用仓库 `runtime_files/z_agenthub.json`）
- `runtime/llama/`：llama.cpp `b13718` Windows CPU x64 二进制
- `runtime/zagentchat_dl.py`：来自仓库 `runtime_files/zagentchat_dl.py`

## 制作安装程序

```powershell
# 1. 装配暂存目录 dist\stage（exe + 内置运行时 + 文档）
pwsh -File tools\stage_runtime.ps1
# 2. 调用 Inno Setup 7 生成单文件安装程序到 Temp\release，同时可选生成便携 zip
pwsh -File tools\build_installer.ps1 -Iscc "ISCC.exe" -PortableZip
# 产物：Temp\release\ZAgentChat-Setup-2.0.0.exe
#       Temp\release\zagentchat-win64-v2.0.0-portable.zip
```

安装程序为每个当前用户安装（`PrivilegesRequired=lowest`），文件清单见 `installer\ZAgentChat.iss`。

## 命令行参数

- 不带参数：启动图形界面（自动完成首次准备）。
- `--ask="问题"`：单次问答并输出到标准输出；可附加 `--image=路径`、`--model=id`、`--out=文件`、`--stream=0`、`--timeout=秒`、`--base-url=URL`。
- `--list-models [--out=文件]`：列出网关模型及其识图能力。
- `--models`：列出内置 GGUF 模型目录（默认模型、识图标记、体积）。
- `--download-model=<id>`：把目录中的模型下载到当前数据目录 `data\models`。
- `--runtime-status`：打印内置运行时组件是否存在、模型目录与本地模型列表。
- `--smoke`：内置离线自测（84 项检查，不访问网络）。
- `--demo-shot=out.png --theme=light|dark`：生成指定主题的演示界面截图。
- `--version` / `--help`：显示版本与用法。

```powershell
bin\zagentchat.exe --smoke
bin\zagentchat.exe --runtime-status
bin\zagentchat.exe --models
bin\zagentchat.exe --download-model=qwen3-0.6b
bin\zagentchat.exe --ask="用一句话回答：1+1等于几？"
bin\zagentchat.exe --demo-shot=shot.png --theme=dark
```

## 数据与配置

- `data/settings.ini`：UTF-8 键值文件。基础项：`base_url`、`api_key`、`model`、`theme`、`system_prompt`、`history_limit`、`timeout_sec`；自动化项：`auto_start`、`agent_mode`、`auto_download_model`、`local_model_file`、`llama_port`（默认 18080）、`llama_context`（默认 8192）、`use_external_local`、`external_local_url`、`models_dir`；云端账号：`deepseek_key`、`deepseek_model`（默认 `deepseek-chat`）、`openai_key`、`openai_base`、`openai_model`（默认 `gpt-4o-mini`）。
- `data/sessions/<会话id>.json`：每条会话一个 JSON 文件，记录标题、创建/更新时间与消息数组。
- `data/models/*.gguf`：本地模型文件；删除某个模型只需在“模型中心”选中后删除。
- `data/logs/`：`relay.log`、`llama-server.log`、`run_relay.cmd`、`run_llama.cmd`、`relay.pid`、`llama.pid`，排查启动问题时可查看。
- 目录跟随可执行文件；删除 `data/` 即恢复出厂状态（需同时删除已下载模型）。

## 后台：Z-AgentHub 运行时

Z-AgentChat 只依赖 OpenAI 兼容端点，任何兼容实现都可以作为后台；默认使用随安装包提供的 Z-AgentHub：

- 启动方式：`python.exe -X utf8 relay_server.py --hub-config z_agenthub.json --providers <已配置> --default-provider local --host 127.0.0.1 --port 19100 --mcp auto`。
- 模型来源通过环境变量传给网关：`Z_AGENTHUB_BACKEND_URL`（本地 llama-server）、`DEEPSEEK_API_KEY / DEEPSEEK_MODEL`、`OPENAI_API_KEY / OPENAI_BASE_URL / OPENAI_MODEL`；未填写的来源不会出现在模型列表里。
- 网关启动时会话内建立 HubRuntime 并注册 MCP 工具；请求带 `z_agenthub_mcp: true` 与 `z_agenthub_agent_loop: true` 时，智能体会先做多步工具调用，再把最终结果以 SSE 返回客户端。
- 兼容外部网关：设置里填任意 OpenAI 兼容地址（或直接保持已有 19100 网关在线），程序检测到网关已在线会直接使用，不会重复启动进程。

## 平台兼容性

- **Windows x64 + FPC 3.2.2**：v2.0 完整验证。自动引导（内置 llama-server + 内置 Z-AgentHub 网关）、本地模型真实对话、智能体 MCP 工具调用、模型下载、窗口关闭清理、安装程序均在本机实测通过；`--smoke` 84/84 通过。
- **Linux x86_64**：v1.0 曾通过 FPC 直接编译与 Xvfb 下出图；**v2.0 新增的运行时托管与安装包流程尚未在 Linux 上实测**，仅 Windows 为受支持平台。
- 未做真实桌面人机交互自动化回归与 Linux 桌面测试，详情见 `PLATFORM_COMPATIBILITY.md`。

## 第三方组件与授权自评清单

1. 代码归属：`src/` 下全部单元、`.lfm` 窗体、`pmmake.pms`、`runtime_files/`、`tools/`、`installer/`、文档与截图均为本项目原创，以 MIT License 发布；**源码仓库不包含任何第三方二进制或模型权重**。
2. 安装包内随附的第三方运行时（不进入源码仓库）：
   - Python 3.12.7 嵌入版（PSF License），用于运行 Z-AgentHub 与模型下载器；
   - llama.cpp `b13718` Windows CPU x64 二进制（MIT License），提供本地 GGUF 推理；
   - Z-AgentHub 运行时快照（作者本人的 Z 系 MIT 项目源码），提供网关与 MCP 工具循环。
3. 模型权重：程序自身不内置任何模型；目录中的 Qwen3 系列 GGUF 由用户点击下载后从 ModelScope / Hugging Face 获取，遵循各自模型许可（Qwen3 系列为 Apache-2.0），下载后存放在用户本机 `data\models`。
4. 隐私与合规：对话内容只发往用户自己配置的本地或云端接口；程序无遥测、无自动上传。云端 API Key 仅保存在本机 `data\settings.ini` 并以环境变量传给内置网关进程。
5. 风险披露：模型输出可能存在错误或不当内容，不构成专业意见；作者不对因使用本工具、第三方运行时或所连接模型产生的任何直接或间接损失负责。

## 已知边界与后续

- 仅提供 Windows x64 安装程序；Linux 版本的 v2 运行时托管尚未适配验证。
- 当前内置推理使用 llama.cpp CPU 版，不支持自动选择 GPU 后端；大模型（4B 以上）在纯 CPU 上速度有限。
- 智能体工具调用的效果取决于所选模型，小参数模型（0.6B）适合演示与轻量问答，复杂任务建议使用 4B 及以上模型或云端账号。
- 暂不支持语音、文件附件上传、多窗口、系统托盘；超大图片未做压缩。
- 安装包未做数字签名，首次运行可能出现 Windows SmartScreen 提示，选择“更多信息 → 仍要运行”即可。

## 文档索引

- `docs/architecture.md`：v2 模块划分、自动引导流程与关键实现。
- `docs/UI_DESIGN.md`：界面设计、绘制分层、命中表与主题色。
- `docs/verification.md`：Windows 实测记录与命令。
- `PLATFORM_COMPATIBILITY.md`：平台兼容性等级与边界。
- `THIRD_PARTY_NOTICES.md`：第三方组件归属与许可声明。
- `llms.txt`：给大模型阅读的精简说明。

## 依赖关系

- 构建期：Free Pascal 3.2.2（RTL、FCL：`fphttpclient`、`fpjson`、`Classes`、`SysUtils`、`Process`、`Windows`），Lazarus LCL（`Forms`、`Controls`、`Graphics`、`Dialogs`、`StdCtrls`、`ExtCtrls`、`Clipbrd`、`LCLType`、`Interfaces`），可选 PascalMake；打安装包需要 Inno Setup 7。
- 运行期（安装包自带）：`zagentchat.exe`、内嵌 Python 3.12.7、Z-AgentHub 运行时、llama.cpp `llama-server.exe`、模型下载脚本；无额外系统级依赖（Windows 10/11 x64 自带运行库即可）。
- 服务依赖：内置 Z-AgentHub 网关或任意 OpenAI 兼容端点；模型来源为本地 llama-server、外部本地服务或 DeepSeek / OpenAI 账号。

## Token 用量与代码统计

- 技术体系：单进程原生桌面客户端（LCL），自绘 UI + 工作线程网络请求 + 后台线程进程托管 + 本地 JSON/INI 持久化，不引入 ORM、WebView 或额外 Pascal 库。
- 代码量：`src/` 共 17 个文件（13 个 `.pas` + 1 个 `.lpr` + 3 个 `.lfm`），合计 9,762 行，约 29.8 万字符、约 291 KB；最大单文件为主窗体 `ZAgentChat.Main.pas`（约 3,175 行）。配套 `runtime_files/` 2 个文件（下载脚本 3.4 KB、网关配置 7.8 KB），`tools/` 2 个构建脚本，`installer/` 1 个 Inno 脚本。
- Token 用量（假设性估算）：按源码总字符数 ÷ 3 粗估，整仓源码约 10 万 tokens；加上文档与截图说明，一次完整阅读约 12 万 tokens。
- AI 重生成成本（假设性估算）：若以通用云端大模型按“输入 12 万 tokens、输出 10 万 tokens”一次性重新生成同等规模代码，按每百万 tokens 输入 3 美元、输出 15 美元的假设价，单次约 1.9 美元；实际成本随模型定价、迭代轮次与调试返工量变化。人工从零重写同等功能（自绘 UI、SSE 客户端、Markdown 渲染、运行时托管、模型下载器、安装程序）按 5–8 个工作日估算。

## Demo 截图

以下截图由程序内置 `--demo-shot` 在真实 LCL 窗口中渲染客户区后截取，演示数据为内存构造的示例会话，不含真实用户内容。

浅色主题：自绘侧栏、“智能体”开关胶囊、模型胶囊、Markdown 代码块、模型中心入口与输入区。

![浅色主题演示](docs/screenshots/zagentchat_light.png)

深色主题：同一演示会话在深色配色下的完整界面。

![深色主题演示](docs/screenshots/zagentchat_dark.png)

## 关于作者 / About the author

老张（Lao Zhang），QQ：600585

GitHub：<https://github.com/PassByYou888>