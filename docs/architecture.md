# 架构说明（v3.4）

## 分层

- **入口** `zagentchat.lpr`：CLI 分流或启动 LCL 图形程序
- **界面** `ZAgentChat.Main`：主窗体双缓冲自绘（Activity Rail、上下文侧栏、顶栏、对话消息流、知识库检索台、命令面板、输入坞）、命中表、附件流、平滑滚动、启动进度视图
- **界面** `ZAgentChat.Settings` / `ModelCenter`：设置与模型中心对话框（`.lfm` + `.pas`）
- **界面** `ZAgentChat.Theme` / `Markdown`：Ember & Slate 语义调色板、通用绘制与 Markdown 测量绘制
- **核心** `ZAgentChat.Types` / `Store`：会话/消息/图片/附件模型、设置与会话持久化（含 files）
- **核心** `ZAgentChat.Files`：LingoFuse 扩展名白名单、图片分流、文本读取/转码/截断、语言识别、徽标与对话框过滤器
- **核心** `ZAgentChat.Api`：SSE 解析、聊天线程、模型列表、请求构建、附件注入 `BuildUserContentText` 与最新用户轮的 RAG 上下文注入
- **知识库** `ZAgentChat.Rag`：RAG 状态/文档/检索/导入/删除后台任务，HTTP 与 `rag_cli.py --json` 桥接，引用上下文与引用徽章文案
- **运行时** `ZAgentChat.Runtime`：运行时探测、启动脚本、PID、端口探测、进程清理
- **运行时** `ZAgentChat.Models`：模型目录、下载器、llama 启动线程、自动引导线程
- **语音** `ZAgentChat.Voice`：zTTS-Studio 播报队列（句子切分、Markdown/代码块过滤、音频下载与顺序播放）、zASR-Studio 焦点投递轮询线程、HTTP 探测与音色列表、本地 Studio 目录发现与隐藏进程拉起（环境变量/同级目录 + 带 FastAPI 的 Python 识别）；`ZAgentChat.VoiceConfigForm`（`.lfm + .pas`）提供语音联动设置窗
- **工具** `ZAgentChat.Cli` / `ConsoleIO` / `Utf8Fix`：命令行模式（含 `--voice-test` 语音诊断）、控制台输出、UTF-8 守卫

## 运行时目录布局

```text
<安装目录>\
  zagentchat.exe
  runtime\
    python\python.exe            嵌入式 Python 3.12.7
    Z-AgentHub\src\*.py          Z-AgentHub 网关与 HubRuntime 源码
    Z-AgentHub\z_agenthub.json   内置网关默认配置
    llama\llama-server.exe       llama.cpp 本地推理引擎及 DLL
    zagentchat_dl.py             模型下载脚本（标准库 urllib）
  assets\
    zagentchat.ico               窗口图标 / 安装器 / 快捷方式图标
    zagentchat-256.png           品牌预览图
  data\
    settings.ini                 设置
    sessions\<id>.json           会话
    rag\                         本地 RAG 索引（JSON）
    models\*.gguf                本地模型
    logs\                        日志、启动脚本与 PID 文件
```

`DetectRuntime` 按 `ZAGENTCHAT_RUNTIME` 环境变量 → `<exe>\runtime` → `<exe>\..\runtime` 的顺序定位运行时；开发态直接在 `bin\runtime` 下工作。

## 自动引导流程（TBootstrapThread）

1. `AppIdleEvt` 首次触发：如果 `AutoStart` 为真，主窗体调用 `StartBootstrap` 创建后台线程。
2. 线程先 `ProbeGateway(BaseURL)`：若已存在外部网关（例如用户自己启动的 19100），直接进入 `ssReady`，不启动任何托管进程。
3. 否则准备本地模型服务：
   - 若 `UseExternalLocal` 为真且外部本地地址可达，直接使用；
   - 否则检测 `llama_port`（默认 18080）：已在运行则复用；未运行则按 `LocalModelFile` → 默认目录模型 → 首个本地模型。若无本地模型且 `AutoDownloadModel` 为真且未配置任何云端 Key，则先下载默认 `qwen3-0.6b`；
   - 生成 `run_llama.cmd` 并以隐藏 `cmd.exe /S /C` 启动 `llama-server.exe`（参数 `-m --mmproj --host 127.0.0.1 --port 18080 -c 8192 --alias <alias> --jinja -np 1`），轮询 `/v1/models` 直到就绪（最多 180 秒）。
4. 启动内置网关：生成 `run_relay.cmd`（`chcp 65001`、UTF-8、环境变量传入 `Z_AGENTHUB_BACKEND_URL`、已配置的云端 Key/模型，以及已发现的 `ZTTS_STUDIO_HOME` / `ZTTS_PYTHON` / `ZASR_STUDIO_HOME` / `ZASR_PYTHON`），执行 `python.exe -X utf8 relay_server.py --hub-config z_agenthub.json --providers <local[,deepseek][,openai]> --default-provider local --host 127.0.0.1 --port <网关端口> --mcp auto`，轮询网关就绪（最多 45 秒）。
5. 任一阶段失败会读取日志尾部并上报 `ssError`，主界面提示原因。
6. 进度通过 `Synchronize` 回调 `HandleBootstrapNotify` 更新空状态进度卡片与侧栏进度条。

## 进程托管与清理

- 启动脚本与日志写入 `data\logs\`：`run_llama.cmd`、`run_relay.cmd`、`llama-server.log`、`relay.log`。
- 启动成功写 `llama.pid` / `relay.pid`；关闭窗口时 `StopManagedRuntime` 读取 PID 并 `taskkill /F /T /PID`，随后删除 PID 文件。
- 只有程序自己托管的进程有 PID 文件；外部网关与外部本地服务不会被误杀。

## 模型目录与下载

- `Catalog` 固定 6 个项目：`qwen3-0.6b`（默认）、`qwen3-1.7b`、`qwen3-4b-2507`、`qwen3-4b`、`qwen3-vl-4b`（视觉，含 mmproj）、`qwen3-8b`。
- 下载地址：`https://www.modelscope.cn/models/<repo>/resolve/master/<file>` 为主，`https://hf-mirror.com/<repo>/resolve/main/<file>` 为回退。
- 下载由 `TModelDownloader` 后台线程调用 `RunPythonDownload`：传入 `--out`（纯 ASCII 文件名，工作目录为模型目录以支持中文路径）、`--expected`、`--url`（可重复），逐行读取 stdout 协议 `PROGRESS recv total` / `DONE path` / `ERROR msg`；取消时终止子进程。
- 用户自己的 GGUF 放入 `data\models` 后由 `ScanLocalModels` 扫描（跳过 `mmproj` 与 `.part`，自动匹配同名 mmproj）；设置中也可切到外部本地服务。

## 请求构建与智能体模式

- `BuildChatRequestJSON(Session, SystemPrompt, Model, HistoryLimit, Stream, AgentMode, MaxSteps)`：
  - 始终生成 `model`、`stream`、`messages`；
  - `AgentMode=True` 时附带 `z_agenthub_mcp: true`、`z_agenthub_agent_loop: true`、`z_agenthub_max_steps`；
  - `AgentMode=False` 时显式 `z_agenthub_mcp: false`，不附带工具循环字段。
- 网关收到带 `z_agenthub_mcp` 的请求后，在 relay 内先执行多步工具调用循环，再把最终文本以 SSE 返回客户端；客户端无感知地保持流式显示。

## 设置与模型切换联动

- 设置保存后比较运行时相关字段（网关、API Key、云端 Key/模型、外部本地地址、端口、自动化开关、模型目录）是否变化：有变化且当前网关是程序托管的，则结束托管 relay（必要时连同 llama），再调用 `StartBootstrap` 重新拉起，保证网关的模型缓存刷新。
- 模型中心点击“使用此模型”：将 `model=local/<alias>` 写入设置；关闭模型中心后主窗体若发现托管 relay 在运行则以同样方式重启引导。
- `ResolveDefaultModel` 优先选择 `local/` 前缀模型（其中优先视觉模型），保证未配置云端账号时开箱默认使用本地模型。

## 附件处理与注入（v2.1）

- **类型白名单**：`ZAgentChat.Files` 常量区维护 `CodeExts`（112）、`DataExts`（23）、`DocExts`（13）、`ConfigExts`（34）与 `SpecialNames`（18），参考 LingoFuse 各语言项目真实文件扩展名整理；图片扩展名由 `IsImageFile` 单独识别并走视觉通道。
- **读取**：`ReadChatFile` 先按 16 MB 上限拒绝过大文件，只读取前 256 KB；严格校验 UTF-8，失败时尝试 GBK 转码；检测 NUL 等二进制特征并拒绝；超过 32,000 字符时截断并标记 `Truncated`；同时返回语言名、扩展名徽标与人类可读大小。
- **界面添加路径**：表单开启 `AllowDropFiles` 并对 `MemoInput` / `EditSearch` 原生句柄调用 `DragAcceptFiles(..., True)`；`FormDropFilesEvt`、`DoAttachFiles`（Ctrl+O，多选）、`DoAttachImages` 与 `DoPasteClipboardImage`（Ctrl+V）统一汇入 `AddPathsAsAttachments`；图片最多 4 张，文本/代码最多 8 个且总字符不超过 72,000，不支持/文件夹/不存在/超限会给出 Toast 原因。
- **请求注入**：`BuildUserContentText` 把文件组织为 `[附加文件 i/n] 文件名（大小，语言）`、代码围栏（带语言标签）与 `[文件结束]`，再附“用户问题：…”，总预算约 90,000 字节；仅附件无文字也可作为有效消息发送，会话标题由 `MakeSessionTitleEx` 取首个文件名生成。
- **持久化**：`TChatMessage.Files` 保存 `TChatFile`（name/ext/lang/size/truncated/content）；`ZAgentChat.Store` 在会话 JSON 中写入/读取 `files` 数组，重启后附件与消息一并恢复。

## 界面绘制与滚动（v2.1）

- 主窗体 `FormPaintEvt` 使用离屏位图双缓冲：先绘制侧栏/顶栏/聊天区/composer，再统一注册命中表 `THitTarget`；绘制期间不直接创建窗口。
- `BuildChatLayout` 计算每条消息的 `TMsgLayout`（绝对客户区坐标，从 `TOPBAR_H + 20` 起），`FContentH` 以视口相对高度保存，滚动范围 `MaxS = FContentH - FViewH`。
- 平滑滚动通过 `TimerAnim`（33ms）将 `FScrollY` 向 `FScrollTarget` 缓动；`FStickBottom` 控制是否跟随流式底部，`FUnseenAway` 控制“回到最新”提示；支持滚轮、PageUp/PageDown/Home/End、滚动条拖动。


## 知识库与 RAG 集成（v3.0）

1. **配置**：`runtime_files/z_agenthub.json` 默认 `rag.enabled=true`、`rag.store_dir="../../data/rag"`（相对 HubDir 解析到安装目录 `data/rag`）、`rag.allow_outside_workspace=true`、`rag.top_k=5`、`rag.hybrid=true`、`rag.chunk_size=800`、`rag.chunk_overlap=120`。
2. **状态与检索**：`ZAgentChat.Rag` 的 `TRagJobThread` 支持 `rjStatus`、`rjSearch`、`rjDocs`、`rjIngest`、`rjDelete` 五种后台任务，完成后在主线程回调。状态与检索优先走网关 HTTP（`GET /v1/rag/status`、`POST /v1/rag/search`），失败时回退 `rag_cli.py --json status|search`。
3. **文档管理**：文档列表、导入、删除通过内置 Python 运行 `rag_cli.py --config z_agenthub.json --json docs|ingest|delete`；多文件导入按顺序执行并累计成功/失败摘要，跨进程写入由 `hub_rag.py` 的文件时间戳检测自动重载。
4. **检索增强对话**：`DoSend` 在 `FRagAuto` 打开、RAG 可用且提示非空时，先异步检索 TopK 命中，写入用户消息的 `RagContext` / `RagNote`，再启动助手回复；`BuildChatRequestJSON` 只对最新一条 user 消息保留 `RagContext`，历史 user 消息临时清空后构建，避免 token 膨胀；助手回复复制用户消息的引用徽章。检索命中注入为 `[知识库检索结果]` 文本块，包含标题、来源、章节与片段。
5. **后端修复**：`hub_rag.py` 的 `ingest_path` 单文件分支改为独立摘要字典，避免 `result["results"] = [result]` 造成 `rag_cli.py --json ingest` 循环引用崩溃。
6. **演示模式**：`--demo-kb` 构造 12 篇文档 / 148 分块的演示状态与 5 篇文档、3 条命中，`--demo-cmd` 打开命令面板，用于无后端时生成 UI 截图。

## 界面绘制、命令面板与裁剪（v3.0）

- 主窗体自绘顺序为背景 → `DrawRail` → 侧栏（`DrawSidebar` / `DrawKnowledgeSidebar`）→ 主区（`DrawChatArea` 或 `DrawKnowledgeArea`）→ 顶栏 `DrawTopBar` → 浮层（模型菜单、命令面板、Toast）→ 原生输入控件。
- `DrawMessages` 设置 `Canvas.Clipping := True; Canvas.ClipRect := Rct(LEFT_W, TOPBAR_H, ViewRight, FComposerTop - 8)`；`DrawThumb` 不再在内部关闭 `Canvas.Clipping`，避免消息图片滚动穿透到顶栏。
- `DrawKnowledgeArea` 绘制 hero、状态 pill、三张统计磁贴、检索卡与命中卡片；`UpdateRagEditBounds` 同步原生 `EdRagQuery` 的位置；`BuildKnowledgeSidebar` 文档列表项高 64，悬停显示删除按钮。
- `DrawCommandPalette` 绘制 620px 面板与最多 9 条结果；`RebuildCommandItems` 生成固定动作并按空格分词追加会话匹配；原生 `EdCommand` 承担输入与键盘导航。
- 知识库模式隐藏原生 `EditSearch` 与聊天输入坞，避免原生控件与知识库面板重叠；`SwitchWorkMode` 切换 Rail 选中态与页签内容。
- 图标资源：`src/zagentchat.rc` 引用 `../assets/zagentchat.ico`，`windres` 生成 `src/zagentchat.res`，`zagentchat.lpr` 通过 `{$R zagentchat.res}` 链接进 exe；运行时 `ApplyIcon` 加载 `assets/zagentchat.ico` 设置窗口图标。


## ZSearch 联网搜索联动（v3.1）

- `src/ZAgentChat.Search.pas`（纯逻辑与线程，不含 LCL 控件）：
  - `TSearchMode`（`smAuto`/`smAlways`/`smOff`）与 14 个已知引擎白名单；
  - `SearchHeuristicShouldSearch` / `SearchDefaultEngines` / `SearchHeuristicPlan` 规则兜底；
  - `PlanSearchWithLLM` 用当前模型生成 JSON `need_search/queries/engines/reason`，`ParseSearchPlanJSON` 做容错解析、去 fence、过滤未知引擎、截断条数；
  - `LocateZSearchExe` 按配置、`ZSEARCH_EXE`、安装目录、相邻仓库与卸载注册表定位；`RunZSearchCli` 调用 `zsearch.exe --cli` 并解析 `ok/error/items`；
  - `TSearchJobThread` 在后台执行规划、检索、跨检索式 URL 去重，生成带编号的引用上下文 `Outcome.Context` 与 `Note`；
  - `LaunchZSearchStudio` 通过 `ShellExecuteW` 打开 ZSearch Studio 的 `--live` 入口。
- 主窗体通过 `TryStartSearchForMsg` / `OnSearchJobDone` 把搜索接在 RAG 之后、回答生成之前；聊天请求由 `ZAgentChat.Api` 把 `SearchContext` 注入用户消息，历史消息不回注旧搜索上下文。
- 会话 JSON 持久化 `search_note/search_context/search_query`；设置 INI 持久化 `zsearch_mode/zsearch_exe/zsearch_engines/zsearch_timeout`。
