# 平台兼容性

本文件只记录实际验证过的平台、验证等级与明确未覆盖的边界，不把未测平台写成可用。

## 等级说明

- 编译级（L2）：源码在目标平台真实编译通过，未运行。
- 运行级（L1）：在目标平台真实编译并实际运行通过对应功能路径。

## 已验证（v3.0.0）

### Windows x64 + Lazarus / FPC 3.2.2（LCL）

- 构建：`lazbuild --bm=Release zagentchat.lpi` 通过并产出 `bin\zagentchat.exe`；`--version` 输出 `Z-AgentChat 3.0.0`。
- 自测：`--smoke` 输出 `checks=97 failed=0`。
- 界面：`--demo-shot` 生成 6 张 1220×820 真实客户区截图（浅色、深色、空状态、知识库浅色、知识库深色、命令面板）并逐张目检；修复消息区裁剪失效、知识库模式原生搜索框重叠与 `TopK` 文案错字。
- 图标：`assets\zagentchat.ico` 已嵌入 exe 资源、窗口加载、Inno Setup 安装器、开始菜单/桌面快捷方式与卸载项；从 exe 与安装程序提取的关联图标均为折带 Z 徽标。
- 安装程序：Inno Setup 7 生成 `ZAgentChat-Setup-3.0.0.exe`（30,437,431 字节，SHA-256 `2E80BA32FC96C08DEC6ABD790731CE90E9DC7DBF36858F68378810A48F5AF758`）与便携包 `zagentchat-win64-v3.0.0-portable.zip`（48,490,199 字节，SHA-256 `7B6763BD2F45133DF82EA2CD639446D0AB2551D65415B4CCCBD22642EDC4CFB9`）；静默安装后 1,583 文件 / 125,649,409 字节，安装目录内 `--version` 为 3.0.0、`--smoke` 97/97；静默卸载退出码 0，程序与运行时文件清除，仅保留用户数据目录 `data\sessions`。
- 内置 RAG：在安装目录内用自带 Python 3.12.7 与 Z-AgentHub 源码于隔离端口 19312 启动网关，`/v1/rag/status` 启用且索引目录为 `<安装目录>\data\rag`，`rag_cli.py --json ingest/docs/search/delete` 与 `POST /v1/rag/search` 混合检索全链路通过；发现并修复 `hub_rag.py` 单文件导入 JSON 循环引用缺陷（同步上游源码与运行时快照）。
- 未做 GUI 鼠标自动化：知识库工作区点击导入/检索/删除/复制出处、聊天自动引用发送、拖放/粘贴/文件对话框、模型菜单、滚动条拖动与命令面板键盘导航仅完成编译、demo 渲染截图、后端链路验证与代码路径审查。DeepSeek 云端账号历史实测通过；OpenAI 仍无可用 Key。

## 历史已验证（v2.1.0）

### Windows x64 + Lazarus / FPC 3.2.2（LCL）

- 构建：`lazbuild --bm=Release zagentchat.lpi` 通过并产出 `bin/zagentchat.exe`；`--version` 输出 `Z-AgentChat 2.1.0`。
- 自测：`--smoke` 输出 `checks=97 failed=0`（新增白名单、二进制拒绝、图片分流、语言识别、附件注入请求 JSON、JSON 合法性、不支持扩展名拒绝、仅文件标题与 `files` 会话往返等 13 项）。
- 真实网关问答：通过本机已有 19100 网关，`--ask` 文本模型 `local/qwen3-4b-instruct-2507` 约 1.1 秒返回 95 字符；`--image` 视觉模型 `local/qwen3-vl-4b-instruct` 约 2.7 秒返回 46 字符并正确识别桌面界面。
- 界面：`--demo-shot` 生成浅色、深色、空状态三张 1220×820 真实客户区截图并逐张目检；修复首条消息坐标偏移、搜索框占位被原生 EDIT 遮挡、缩略图裁剪、月牙图标与选中项删除按钮重叠等问题。
- 安装程序：Inno Setup 7.1.1 生成 `ZAgentChat-Setup-2.1.0.exe`（30,262,576 字节）与便携包 `zagentchat-win64-v2.1.0-portable.zip`（47,957,890 字节）；静默安装（1,581 文件 / 125,283,839 字节）后安装目录内 `--version` 为 2.1.0、`--smoke` 97/97；静默卸载退出码 0、注册表卸载项移除、仅余空 `data` 目录。
- 未在图形界面自动化点击验证：拖放、Ctrl+V 粘贴、多选文件对话框、搜索过滤、模型菜单、滚动条拖动与“回到最新”、附件实际随 GUI 发送（附件注入由 smoke 覆盖）。DeepSeek 云端账号已用真实 Key 经 19100 网关完成 Z-AgentChat 真实调用验证（`deepseek/deepseek-chat` 流式与 `deepseek/deepseek-flash` 非流式）；OpenAI 云端账号仍无可用 Key。

以下为 v2.0.0 历史验证记录：
## 已验证（v2.0.0）

### Windows x64 + Lazarus / FPC 3.2.2（LCL）

- 构建：`pmmake pmmake.pms --build --mode=Release --rebuild` 全量编译通过，`failed=0 warnings=0`，产出 `bin/zagentchat.exe`。
- 自测：`--smoke` 通过，`checks=84 failed=0`，退出码 0（v2 新增设置默认值、自动化布尔/端口/密钥往返、智能体请求 JSON 字段、模型目录与 URL、运行时探测等检查）。
- 命令行：`--version` 输出 `Z-AgentChat 2.0.0`；`--runtime-status` 正确识别内置 python / Z-AgentHub / llama / 下载器；`--models` 列出 6 个目录模型并标注默认与识图；`--download-model=qwen3-0.6b` 下载得到 639,446,688 字节合法 GGUF 文件（文件头 `GGUF`）。
- 自动引导实测（独立测试端口 19110 + 默认 llama 端口 18080，未触碰本机已有 19100 / 1234 服务）：
  - 仅写入 `base_url=http://127.0.0.1:19110` 启动图形程序，约 20 秒内自动完成：本地模型发现 → 生成 `run_llama.cmd` / `run_relay.cmd` → 启动 `llama-server`（18080）→ 启动内置 Z-AgentHub 网关（19110）。
  - `GET /v1/models` 返回 `local/qwen3-0.6b`，`configured=true`，`capabilities.tools=true`、`mcp=true`。
  - `GET /v1/capabilities` 返回 `mcp.connected=true`，注册 28 个工具（ai_search、calculate、fetch_page、get_current_time、web_search、memory_add、spawn_subagent、run_workflow 等）。
  - 文本对话：`--ask="用一句话回答：1+1等于几？" --model=local/qwen3-0.6b --base-url=http://127.0.0.1:19110` 返回真实回答。
  - 智能体模式：携带 `z_agenthub_mcp=true`、`z_agenthub_agent_loop=true`、`z_agenthub_max_steps=4` 提问“请调用工具查询当前时间”，模型实际调用 `get_current_time` 工具并回答“当前中国标准时间是2026年12月26日15:48:48”，返回体含 `z_agenthub.provider=local`。
  - 进程清理：正常关闭窗口后，由程序托管的 `llama-server` 与 Z-AgentHub 网关进程均被结束、`relay.pid` / `llama.pid` 清除；本机外部已有服务未被误杀。
- 界面：`--demo-shot` 在浅色与深色主题下各生成一张 1220×820 真实客户区截图，目检确认新增“智能体”开关胶囊、模型胶囊、侧栏“模型中心”入口与本地模型计数、底部状态区显示正常。
- 安装程序：`tools/stage_runtime.ps1` + `tools/build_installer.ps1` + `installer/ZAgentChat.iss` 使用 Inno Setup 7 生成单文件安装程序 `ZAgentChat-Setup-2.0.0.exe`（30,244,536 字节）与便携包 `zagentchat-win64-v2.0.0-portable.zip`（47,848,249 字节）；实测静默安装（安装后 119.4 MB，组件与快捷方式齐全）、从安装目录启动完成自动引导并真实问答、正常关闭释放端口、静默卸载清理干净（见 `docs/verification.md`）。
- 图形环境：Windows GDI 单屏 100% 缩放；未测多屏与高 DPI 缩放。

### 未在 v2 验证的路径

- DeepSeek / OpenAI 云端账号：设置项、settings.ini 往返与网关环境变量传递逻辑已实现并通过离线检查；2026-12-26 补测用真实 DeepSeek Key 通过本机 19100 网关完成 Z-AgentChat CLI 真实云端调用（流式 `deepseek/deepseek-chat` 与非流式 `deepseek/deepseek-flash` 均成功，网关统计 deepseek 请求成功、local 请求数不变）。OpenAI 云端账号仍无可用 Key，未做真实云端计费调用。
- 模型中心下载“取消”按钮、视觉模型 Qwen3-VL 4B 的下载与真实读图（v1 曾用外部视觉模型验证识图链路；v2 启动器传入 `--mmproj` 的双文件下载流程未做完整真实下载验证）。
- 设置对话框 / 模型中心对话框的真实鼠标点击自动化（仅人工目检编译与代码路径，未做 UI 自动化脚本）。

### Linux x86_64 + FPC 3.2.2 / Lazarus LCL 4.2（gtk2）

- v1.0.0：已通过整工程编译、`--smoke` 53 项与 Xvfb 无头演示出图。
- v2.0.0：新增的 `ZAgentChat.Runtime.pas`（进程托管、cmd 启动脚本、PID 清理）与安装包流程**尚未在 Linux 上重新编译与实测**；v2 仅支持 Windows。

## 未验证

- macOS、FreeBSD、ARM / ARM64 等平台：未编译、未运行。
- Delphi：源码使用 Object Pascal 可移植写法，但界面依赖 Lazarus LCL 的 `.lfm` 窗体，本轮未用 Delphi 编译器实测。

## 平台差异实现位置

- `src/ZAgentChat.ConsoleIO.pas`：Windows 下 GUI 子系统程序使用 `GetStdHandle` + `WriteFile` 直写 UTF-8 字节；非 Windows 使用标准 `Write(StdOut/StdErr)`。
- `src/ZAgentChat.Utf8Fix.pas`：仅在 Windows 生效，为 LCL 的 UTF-8 `CompareText` 安装守卫。
- `src/ZAgentChat.Runtime.pas`：进程启动/结束走 Windows `cmd.exe /S /C` 与 `taskkill`；非 Windows 分支为占位实现，未在 v2 验证。
- `src/zagentchat.lpr`：非 Windows 在 `uses` 首位加入 `cthreads`。

## 工具链

- Windows：Lazarus / FPC 3.2.2（x86_64-win64）+ PascalMake + Inno Setup 7.1.1。
- 运行时组件：Python 3.12.7 嵌入版（x64）、llama.cpp `b13718` win-cpu-x64、Z-AgentHub 运行时快照。
