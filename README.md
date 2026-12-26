# Z-AgentChat

Z-AgentChat 是一个基于 **Z-AgentHub 中转网关** 的独立桌面对话工具：用 **Lazarus + Free Pascal（LCL）** 编写，定位是“简单、好看、实用”的日常聊天与图片识别客户端。它不内置任何模型，只通过 OpenAI 兼容接口连接你自己部署或选择的 Z-AgentHub 中转网关，把多轮会话、流式回复、Markdown 渲染、图片理解和浅色/深色主题都装进一个轻量原生窗口里。

- 语言与框架：Object Pascal（Lazarus / FPC 3.2.2，LCL）
- 界面：`.lfm` 窗体设计文件 + `.pas` 成对实现，原生 LCL 控件 + 自绘消息区
- 数据：纯本地 JSON 文件，无数据库、无外部依赖、无遥测
- 许可：MIT License（见 `LICENSE`）

## 功能特性

- 多会话管理：左侧会话列表，新建、切换、删除，标题自动取自首条消息，时间显示为“今天 时:分 / 日期”，重启后自动恢复。
- 流式对话：SSE 增量解析，助手回复逐字上屏；支持停止生成、复制答案、非流式回退。
- Markdown 渲染：标题、粗体、斜体、行内代码、代码块（带语言标签）、列表、引用、链接，给出清晰的排版层次。
- 图片识别：在输入框“+ 图片”选择图片（PNG/JPEG/BMP/GIF 等），以 data URL 随消息发给网关的视觉模型（`/v1/models` 标注 `vision` 的模型会显示“识图”标记）。
- 模型切换：顶栏模型按钮列出网关可用模型，选择后持久保存；未指定时自动选用第一个可用模型。
- 浅色 / 深色主题：一键切换，全站统一配色；窗口客户区全部自绘，无局部反色块。
- 设置对话框：网关地址、可选 API Key、默认模型、系统提示词、历史上下文条数、超时、主题，全部落盘到 `data/settings.ini`。
- 命令行模式：`--smoke` 内置自测、`--ask` 单次问答（可带图片）、`--list-models`、`--demo-shot` 生成演示界面截图，方便脚本化与自动化验证。
- 零依赖：仅使用 FPC / Lazarus 自带的 RTL、FCL（fphttpclient、fpjson）与 LCL，不携带任何第三方源码或二进制。

## 能力矩阵

- 会话与存储：单会话单 JSON 文件；设置用 UTF-8 `key=value`；全部位于程序同级的 `data/` 目录。
- 网关 API：`GET /v1/models`、`POST /v1/chat/completions`（SSE 流式 / 非流式、多模态 `image_url`）。
- 界面：自绘侧栏、顶栏与消息区；原生 `TMemo` 输入框；命中表驱动的点击与悬停。
- 可靠性：工作线程 + `Synchronize` 回主线程；HTTP 错误给出可读提示；`--smoke` 53 项离线自测。

## 界面截图

浅色主题（1220×820，客户区实拍）：

![Z-AgentChat 浅色主题](docs/screenshots/zagentchat_light.png)

深色主题（同一演示会话）：

![Z-AgentChat 深色主题](docs/screenshots/zagentchat_dark.png)

## 架构

```mermaid
flowchart LR
    subgraph GUI["LCL 图形层"]
        Main["ZAgentChat.Main<br/>主窗体：侧栏 / 顶栏 / 消息区 / 输入框"]
        Settings["ZAgentChat.Settings<br/>设置对话框（.lfm + .pas）"]
        Theme["ZAgentChat.Theme<br/>浅色 / 深色调色板"]
        Md["ZAgentChat.Markdown<br/>Markdown 排版测量与绘制"]
    end
    subgraph Core["核心单元"]
        Types["ZAgentChat.Types<br/>会话 / 消息 / 图片 / UTF-8 / Base64"]
        Store["ZAgentChat.Store<br/>会话与设置本地读写"]
        Api["ZAgentChat.Api<br/>网关客户端：SSE 线程 / 模型列表"]
        Cli["ZAgentChat.Cli<br/>命令行：--smoke / --ask / --demo-shot"]
        IO["ZAgentChat.ConsoleIO<br/>控制台输出（Windows 直写句柄）"]
        Fix["ZAgentChat.Utf8Fix<br/>UTF-8 CompareText 守卫（仅 Windows）"]
    end
    Gateway["Z-AgentHub 中转网关<br/>OpenAI 兼容 /v1/models、/v1/chat/completions"]
    Disk[("data/sessions/*.json<br/>data/settings.ini")]

    Main --> Types
    Main --> Store
    Main --> Api
    Main --> Theme
    Main --> Md
    Main --> Settings
    Settings --> Store
    Settings --> Api
    Settings --> Theme
    Api --> Types
    Store --> Types
    Cli --> Store
    Cli --> Api
    Cli --> IO
    Main --> IO
    Api == HTTPS/HTTP ==> Gateway
    Store --> Disk
```

- 界面层只负责布局、绘制与交互：`TMainForm.FormPaint` 统一自绘侧栏、顶栏、消息气泡、Markdown 区块与输入框外框，鼠标事件通过命中表（`THitTarget`）分发。
- `TChatRequest` 是工作线程，内部用自研的 `TSseParser` 增量解析 `data: {...}`，文字增量经 `Synchronize` 回到主线程刷新；取消时置位终止标志。
- 请求 JSON 由 `BuildChatRequestJSON` 生成：按 `HistoryLimit` 截取最近若干条消息，图片以 `{"type":"image_url","image_url":{"url":"data:<mime>;base64,..."}}` 放入 `content` 数组。
- 平台差异集中在两处：`ZAgentChat.ConsoleIO`（GUI 子系统下的标准输出）与 `ZAgentChat.Utf8Fix`（Windows 下 LCL 的 UTF-8 `CompareText` 守卫），其余单元均为可移植写法。

## 快速开始

### 环境要求

- Windows x64：Lazarus / FPC 3.2.2（含 LCL、FCL），PascalMake（`pmmake`，仅用于生成工程与构建）。
- Linux x86_64：FPC 3.2.2 + Lazarus LCL（gtk2 编译单元），可直接用 `fpc` 编译，详见 `PLATFORM_COMPATIBILITY.md`。
- 后台：一个可访问的 Z-AgentHub 中转网关（OpenAI 兼容），默认地址为 `http://127.0.0.1:19100`。

### 构建（Windows）

```powershell
# 在仓库根目录执行；pmmake 生成 src/zagentchat.lpi 并调用 lazbuild 构建
pmmake pmmake.pms --dry-run
pmmake pmmake.pms --build --mode=Release --rebuild
# 产物：bin/zagentchat.exe
```

### 构建（Linux，使用 FPC 直接编译）

```bash
fpc -B -O2 -dLCL -dLCLgtk2 \
  -Fusrc -Fu$LCL/lcl/units/x86_64-linux -Fu$LCL/lcl/units/x86_64-linux/gtk2 \
  -Fu$LCL/components/lazutils/lib/x86_64-linux \
  -FUunits -oout/zagentchat src/zagentchat.lpr
```

其中 `$LCL` 为 Lazarus 安装源目录（含 `lcl/units`、`components/lazutils`）。

### 首次使用

1. 启动 `bin/zagentchat.exe`，程序会在同级目录创建 `data/`（首次保存设置或会话时写入 `data/settings.ini` 与 `data/sessions/<id>.json`）。
2. 点击左下角“设置”，确认网关地址（默认 `http://127.0.0.1:19100`），如网关开启了鉴权则填写 API Key，可选默认模型与系统提示词，点击“保存”。
3. 回到主界面，顶栏模型按钮可切换模型；在底部输入框输入文字，`Enter` 发送、`Shift+Enter` 换行。
4. 需要识图时点击输入框左侧“+ 图片”，选图后缩略图会显示在输入区上方，发送即可；建议先切换到带“识图”标记的视觉模型。

### 命令行参数

- 不带参数：启动图形界面。
- `--ask="问题"`：单次问答并输出到标准输出；可附加 `--image=路径`、`--model=id`、`--out=文件`、`--stream=0`、`--timeout=秒`、`--base-url=URL`。
- `--list-models [--out=文件]`：列出网关模型及其识图能力。
- `--smoke`：内置离线自测（53 项检查，不访问网络）。
- `--demo-shot=out.png --theme=light|dark`：生成指定主题的演示界面截图。
- `--version` / `--help`：显示版本与用法。

命令行示例：

```powershell
bin\zagentchat.exe --smoke
bin\zagentchat.exe --list-models
bin\zagentchat.exe --ask="用一句话回答：1+1等于几？" --model=local/qwen3-4b-instruct-2507
bin\zagentchat.exe --ask="这张截图里是哪个软件？" --image=docs\screenshots\zagentchat_light.png --model=local/qwen3-vl-4b-instruct
bin\zagentchat.exe --demo-shot=shot.png --theme=dark
```

## 数据与配置

- `data/settings.ini`：UTF-8 键值文件，保存 `base_url`、`api_key`、`model`、`theme`、`system_prompt`、`history_limit`、`timeout_sec`。
- `data/sessions/<会话id>.json`：每条会话一个 JSON 文件，记录标题、创建/更新时间与消息数组（角色、文本、时间、图片 data URL、模型名）。
- 目录跟随可执行文件，删除 `data/` 即恢复出厂状态。

## 后台：Z-AgentHub 中转网关

Z-AgentChat 只依赖两个 OpenAI 兼容端点，任何兼容实现都可以作为后台，推荐使用 Z-AgentHub 的中转网关：

- `GET {base}/v1/models`：返回模型列表，响应中的 `vision_capable` 或 `vision` 字段会被识别为“识图”能力。
- `POST {base}/v1/chat/completions`：支持 `stream: true` 的 SSE 与一次性响应；消息 `content` 可为字符串或 `[{"type":"text"...},{"type":"image_url"...}]` 数组。
- 鉴权：默认不发送 `Authorization`；在设置里填写 API Key 后以 `Authorization: Bearer <key>` 发送。
- 网关地址容错：填 `http://host:port`、`http://host:port/v1` 或 `http://host:port/v1/chat/completions` 均可自动归一。

## 平台兼容性

- Windows x64 + FPC 3.2.2：构建、`--smoke`（53/53）、真实网关文本流式/非流式、视觉模型图片识别、`--list-models`、浅/深主题截图全部通过。
- Linux x86_64 + FPC 3.2.2 / LCL 4.2（gtk2）：完整编译通过；`--smoke` 53/53；在虚拟显示（Xvfb）下实际运行演示界面并产出截图。未做真实桌面交互与系统托盘等测试。
- 其余平台未验证。详情与未覆盖边界见 `PLATFORM_COMPATIBILITY.md`。

## 授权与法律风险自评清单

1. 代码归属：`src/` 下全部单元、`.lfm` 窗体、`pmmake.pms`、文档与截图均为本项目原创，版权归作者所有，以 MIT License 发布；仓库不包含任何第三方源码、二进制或模型权重。
2. 运行依赖：仅使用 Free Pascal RTL/FCL 与 Lazarus LCL 的公开接口，遵循其各自许可（FPC 运行时库为 LGPL 及静态链接例外，LCL 为 LGPL 修改版）；本仓库不随附它们的源码或二进制，使用者需自行按官方渠道安装。
3. 内容合规：程序本身不产生、不存储任何用户数据到远端；对话内容仅发送到用户自己配置的网关，使用方需自行确保所接入模型与网关的合法合规使用，以及对上传图片的授权。
4. 风险披露：本工具为通用聊天客户端，模型输出可能存在错误或不当内容，不构成专业意见；作者不对因使用本工具或所连接模型产生的任何直接或间接损失负责。仓库未内置任何在线服务、密钥或第三方接口，残余风险限于使用者自行配置的网关与网络环境。
5. 无专利声明：本项目未使用任何已知专利算法，不声明对第三方专利的豁免；如涉及特定协议实现，请以对应标准组织与上游许可为准。

## 已知边界与后续

- 暂不支持多窗口、附件（文件）上传、语音与本地模型推理；图片仅随单条消息发送。
- 流式解析按 OpenAI SSE 实现，未覆盖非标准事件流；超大图片未做压缩，受网关请求体上限约束。
- Linux 图形界面已验证“能编译、能无头运行、能出图”，尚未做真实桌面环境的人机交互回归。
- Delphi 未编译验证（界面部分为 Lazarus LCL 工程）。

## 文档索引

- `docs/architecture.md`：模块划分、数据流与关键实现。
- `docs/UI_DESIGN.md`：界面设计、绘制分层、命中表与主题色。
- `docs/verification.md`：Windows / Linux 验证记录与命令。
- `PLATFORM_COMPATIBILITY.md`：平台兼容性等级与边界。
- `THIRD_PARTY_NOTICES.md`：第三方归属与许可声明。
- `llms.txt`：给大模型阅读的精简说明。

## 依赖关系

- 构建期：Free Pascal 3.2.2（RTL、FCL：`fphttpclient`、`fpjson`、`jsonparser`、`Classes`、`SysUtils`、`BaseUnix`/`Windows` 条件单元），Lazarus LCL（`Forms`、`Controls`、`Graphics`、`Dialogs`、`StdCtrls`、`ExtCtrls`、`Clipbrd`、`LCLType`、`Interfaces`），可选的 PascalMake（生成 `.lpi` 与调度 `lazbuild`）。
- 运行期：Windows 下为系统 DLL（gdi32、user32、kernel32 等）与静态链接的 FPC 运行库；Linux 下依赖 LCL gtk2 对应的系统库（libgtk-x11-2.0、libgdk-x11-2.0、libpango、libgdk_pixbuf、libglib-2.0 等）及系统动态链接器。
- 服务依赖：一个 OpenAI 兼容的 Z-AgentHub 中转网关（`/v1/models`、`/v1/chat/completions`）。
- 无第三方 Pascal 源码依赖，无 vendored 目录。

## Token 用量与代码统计

- 技术体系：单进程原生桌面客户端（LCL），自绘 UI + 工作线程网络请求 + 本地 JSON 持久化；不引入 ORM、WebView 或脚本运行时。
- 代码量：`src/` 共 13 个文件（11 个 `.pas`/`.lpr` + 2 个 `.lfm`），合计 7,209 行（其中 `.pas`/`.lpr` 6,949 行，`.lfm` 260 行；非空行 6,693 行），约 19.9 万字符、约 197 KB；核心单元 10 个，最大单文件为主窗体 `ZAgentChat.Main.pas`（约 3,000 行）。
- Token 用量（假设性估算）：按代码文件总字符数 ÷ 3 粗估，整仓源码约 6.6 万 tokens；加上文档与截图说明，一次完整阅读约 8 万–9 万 tokens。
- AI 重生成成本（假设性估算）：若以通用云端大模型按“输入 8 万 tokens、输出 7 万 tokens”一次性重新生成同等规模代码，按每百万 tokens 输入 3 美元、输出 15 美元的假设价，单次约 1.3 美元；实际成本随模型定价、迭代轮次与调试返工量变化，本机离线模型辅助则可显著降低现金成本。人工从零重写同等功能（自绘 UI、SSE 客户端、Markdown 渲染、本地存储、跨平台修正）按 3–5 个工作日估算。

## Demo 截图

以下截图由程序内置 `--demo-shot` 在真实 LCL 窗口中渲染客户区后截取，演示数据为内存构造的示例会话，不含真实用户内容。

浅色主题：自绘侧栏、顶栏模型按钮、Markdown 代码块与输入区。

![浅色主题演示](docs/screenshots/zagentchat_light.png)

深色主题：同一演示会话在深色配色下的完整界面。

![深色主题演示](docs/screenshots/zagentchat_dark.png)

## 关于作者 / About the author

老张（Lao Zhang），QQ：600585

GitHub：<https://github.com/PassByYou888>