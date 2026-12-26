# 验证记录（v3.1.0）

## v3.1.0 验证摘要

- 版本：`bin\zagentchat.exe --version` 输出 `Z-AgentChat 3.1.0`。
- 离线自测：`bin\zagentchat.exe --smoke` 输出 `SMOKE OK checks=119 failed=0`，退出码 0（新增 22 项搜索联动检查）。
- CLI 真实探针（本地模型经网关）：`--search-probe="帮我搜索一下 Lazarus 3.2 的最新发布信息"` 返回 `ok=true skipped=false`，`planner=LLM 决策`，规划 3 条检索式，调度 bing/baidu/... 多引擎并生成带编号引用上下文。
- 闲聊探针：`--search-probe="你好，今天心情不错"` 返回 `skipped=true`，不触发联网。
- GUI 实跑：隔离目录配置本地模型 `local/qwen3-4b-instruct-2507` 后，输入搜索需求，界面显示「已联网搜索 · 3 条来源」徽标，回答正文带 `[1][2][3]` 引用；截图见 `docs/screenshots/zagentchat_search_live.png`。
- 界面演示截图：`docs/screenshots/` 下 1220×820 浅色、深色、空状态、知识库工作区、命令面板截图已按 v3.1 更新。
- 安装包：`ZAgentChat-Setup-3.1.0.exe`（55,265,803 字节，SHA-256 `C644116127CD0DB5CA5D01F8F0ACC9430DFB5335173F44DBB03DF5E4FCA672DD`）由 Inno Setup 7 构建，内置 ZSearch Studio 3.1 联动负载；在独立目录以 `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /TASKS=""` 静默试装成功，`zagentchat.exe --version` 输出 `Z-AgentChat 3.1.0`，`--smoke` 119/119 PASS，`--search-probe` 自动定位内置 `zsearch\app\zsearch.exe` 并返回 3 条来源，内置 ZSearch `--selftest` 输出 `RESULT OK`；开始菜单生成 Z-AgentChat、ZSearch Studio、使用手册与卸载入口。

---

# 验证记录（v3.0.0）

本文件记录 Z-AgentChat 3.0.0 在本地 Windows x64（FPC 3.2.2 / Lazarus LCL，PowerShell 7）上的实测结果；未自动实测的路径如实列在“未覆盖”。v2.1.0 及更早版本记录保留在下文。

## 1. 构建与自检

```powershell
cd src
lazbuild --bm=Release zagentchat.lpi
```

- 结果：退出码 0，`Linking` 成功生成 `bin\zagentchat.exe`；`pmmake.pms` 已登记 `src\ZAgentChat.Rag.pas`。
- 版本：`bin\zagentchat.exe --version` 输出 `Z-AgentChat 3.0.0`。
- 离线自测：`bin\zagentchat.exe --smoke` 输出 `SMOKE RESULT: checks=97 failed=0`，退出码 0。
- 图标资源：`src\zagentchat.rc` 引用 `../assets/zagentchat.ico`（16/24/32/48/64/128/256 多尺寸），`windres` 生成 `src\zagentchat.res` 并由 `{$R zagentchat.res}` 链接进 exe；从 exe 提取关联图标得到 32×32 折带 Z 徽标，与 `assets\zagentchat-256.png` 观感一致。
- 开发态窗口图标：`assets\zagentchat.ico` 复制到 `bin\assets\`，`ApplyIcon` 从 exe 同级 `assets` 加载。

## 2. 界面截图复检（六张 1220×820 真实客户区）

```powershell
bin\zagentchat.exe --demo-shot=Temp\shots\v3_light.png --theme=light
bin\zagentchat.exe --demo-shot=Temp\shots\v3_dark.png --theme=dark
bin\zagentchat.exe --demo-shot=Temp\shots\v3_empty.png --theme=light --demo-empty
bin\zagentchat.exe --demo-shot=Temp\shots\v3_kb.png --theme=light --demo-kb
bin\zagentchat.exe --demo-shot=Temp\shots\v3_kb_dark.png --theme=dark --demo-kb
bin\zagentchat.exe --demo-shot=Temp\shots\v3_cmd.png --theme=light --demo-cmd
```

六张均为 1220×820，已归档到 `docs/screenshots/` 并逐张目检：

- 浅色/深色对话：Rail（对话激活）、上下文侧栏（品牌、新建对话、搜索框、5 条会话、连接状态卡、主题按钮）、顶栏（标题、知识库开关、智能体开关、模型胶囊、Ctrl K）、用户气泡内图片/文件卡、助手卡片（头像、模型胶囊、`已参考知识库 · 《Z-AgentHub 网关架构说明》` 徽章、bullet、python 代码块与复制按钮）、底部操作行与输入坞。
- 空状态：`Z-AGENTHUB WORKBENCH · V3.0` eyebrow、hero 标题、5 个能力标签、大拖放区与“选择文件”按钮、2×2 建议卡与快捷键提示。
- 知识库浅色/深色：左侧导入文档按钮、格式说明、5 篇文档与删除按钮；右侧状态 pill、三张统计磁贴（12 篇 / 148 分块、远程 Embedding、MarkItDown 0.1.10）、检索卡（示例 chips、TopK 5 · 混合检索）、3 条带分数与来源的命中卡。
- 命令面板：输入提示、8 条命令（图标块、标题、副标题与 Ctrl N / Ctrl O 快捷键标签）与底部提示行。

本轮修复的界面问题：

1. `DrawThumb` 内部关闭 `Canvas.Clipping` 导致 `DrawMessages` 的外层裁剪失效，滚动时图片/附件溢出到顶栏并盖住顶栏按钮 → 移除 `DrawThumb` 的裁剪开关，消息严格裁剪在顶栏下方与输入坞上方。
2. 知识库模式仍显示原生会话搜索框，与“导入文档”按钮重叠 → 知识库模式下隐藏 `EditSearch` 与聊天输入坞。
3. `DrawKnowledgeArea` 中 `TopK` 文案被局部变量重命名误改为 `HeroTop 5` → 修正为 `TopK 5`。
4. 修复 `DrawKnowledgeArea` 中状态点颜色与分数文本共用 `Badge` 变量导致的编译冲突，以及 `UpdateRagEditBounds` / `DrawEmptyState` / `DrawKnowledgeArea` / `DrawCommandPalette` 局部变量与 `TForm.Left/Top` 属性重名问题。

## 3. 安装程序与便携包

```powershell
pwsh -File tools\build_installer.ps1 -Iscc "<ISCC.exe 路径>" -PortableZip
```

- 装配：`dist\stage` 1,582 个文件、115.1 MB（exe、`runtime\{python,llama,Z-AgentHub,zagentchat_dl.py}`、`assets\{zagentchat.ico,zagentchat-256.png}`、README / README_en / llms / THIRD_PARTY_NOTICES / LICENSE）；Inno Setup 7 编译成功（约 36.6 秒）。
- 产物：
  - `Temp\release\ZAgentChat-Setup-3.0.0.exe`：30,437,431 字节，SHA-256 `2E80BA32FC96C08DEC6ABD790731CE90E9DC7DBF36858F68378810A48F5AF758`
  - `Temp\release\zagentchat-win64-v3.0.0-portable.zip`：48,490,199 字节，SHA-256 `7B6763BD2F45133DF82EA2CD639446D0AB2551D65415B4CCCBD22642EDC4CFB9`
- 安装器图标：`SetupIconFile` 指向 `assets\zagentchat.ico`，从生成的安装程序提取关联图标为同一折带 Z 徽标；快捷方式与卸载项使用 `{app}\assets\zagentchat.ico`。
- 静默安装：复制到本机临时目录后以 `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /DIR=<临时目录> /TASKS="" /LOG=...` 执行，退出码 0；安装后 1,583 个文件、125,649,409 字节；安装目录内 `--version` 输出 `Z-AgentChat 3.0.0`，`--smoke` 输出 `checks=97 failed=0`。
- 静默卸载：`unins000.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART` 退出码 0；程序文件、`runtime\`、`assets\` 全部移除；`data\sessions\` 中由测试用户数据（smoke 生成的往返测试会话）按设计保留。

## 4. 安装目录内置 Z-AgentHub + RAG 端到端验证

在被静默安装的临时安装目录内，用安装包自带的 `runtime\python\python.exe` 与 `runtime\Z-AgentHub\src\relay_server.py` 在隔离端口 19312 启动网关（未触碰本机 19100 / 1234 服务），验证：

- `GET /v1/rag/status`：`ok=true`、`enabled=true`、`store_dir=<安装目录>\data\rag`，转换器支持 Markdown / TXT / Word / PDF / HTML / Excel / PPTX / JSON 等格式。
- `rag_cli.py --config z_agenthub.json --json ingest <测试 Markdown>`：`ok=true`、`status=ingested`、`doc_id=doc_308723f3e59c`、`count=1`。
- `rag_cli.py --json docs`：`count=1`，标题“安装包 RAG 验证文档”，converter 为 `markdown-passthrough`。
- `POST /v1/rag/search`（查询“安装包内置 RAG 支持什么？”，top_k=3）：`count=1`、`retrieval_mode=hybrid`、命中标题“安装包 RAG 验证文档”、score 0.650。
- `rag_cli.py --json delete doc_308723f3e59c`：`ok=true`、剩余文档 0、分块 0。

验证过程中发现并修复了 Z-AgentHub 上游 `hub_rag.py` 的一个缺陷：`ingest_path` 单文件分支把 `result` 自身放进 `result["results"]`，导致 `rag_cli.py --json ingest` 在 `json.dumps` 时抛出 `ValueError: Circular reference detected`（文件实际已导入，但命令以异常退出）。修复为复制摘要字典后，已同步到 Z-AgentHub 上游源码与安装包运行时快照，上述端到端验证通过。

## 5. 本次未覆盖

- 图形界面内的 RAG 工作区鼠标点击流程（点击导入、搜索按钮、删除二次确认、复制出处、聊天自动引用并发送）未做 GUI 自动化；已通过 demo 模式检查界面渲染、通过安装目录内置 Hub/RAG 检查真实后端链路；`ZAgentChat.Rag` 与主窗体的 HTTP/CLI 解析、引用注入逻辑经过编译与代码审查，但未用真实鼠标事件逐项回归。
- 拖放、Ctrl+V 粘贴、多选文件对话框、模型菜单、滚动条拖动与命令面板键盘导航未做鼠标/键盘自动化；六张静态截图覆盖初始渲染状态。
- 未在真实无 LM Studio / 无远程 Embedding 的用户机器上测量 RAG 降级模式检索质量；安装包默认 `embed_backend_url` 为空，由 Hub 的 hash/混合检索回退保证可用。
- 设置与模型中心对话框仍为 v2 风格的标准 `.lfm` 对话框，本轮未纳入 Ember & Slate 自绘范围。
- OpenAI 云端账号仍无可用 Key，未做真实云端调用；DeepSeek 云端账号历史验证见下节。
- Linux 上未验证 v3 运行时托管、RAG 与安装流程；仅 Windows x64 受支持。

---

# 历史验证记录（v2.1.0）

本文件记录 v2.1.0 在本地 Windows x64（FPC 3.2.2 / Lazarus LCL，PowerShell 7）上的实测结果；未自动实测的路径如实列在“未覆盖”。v2.0 的自动引导、模型下载、智能体工具调用与安装链路历史记录保留在下一节。

## 1. 构建

```powershell
cd src
lazbuild --bm=Release zagentchat.lpi
```

- 结果：退出码 0，`Linking` 成功生成 `bin\zagentchat.exe`；`pmmake.pms` 已加入 `src\ZAgentChat.Files.pas`。
- 版本：`bin\zagentchat.exe --version` 输出 `Z-AgentChat 2.1.0`。

## 2. 离线自测

```powershell
bin\zagentchat.exe --smoke
```

- 结果：`Z-AgentChat smoke test v2.1.0`，`SMOKE RESULT: checks=97 failed=0`，`SMOKE OK checks=97 failed=0`，退出码 0。
- v2.1 新增覆盖：9 个典型扩展名进入白名单、6 个二进制扩展名拒绝、图片扩展名分流、文件语言识别、徽标文本、文件大小格式、文件对话框过滤器包含代码与图片、读取中文文本文件、附件注入请求 JSON（含文件名 / 语言代码围栏 / 中文内容 / 用户问题）、注入后 JSON 仍合法、不支持扩展名拒绝、仅文件会话标题；会话往返额外检查 `files` 数组持久化。

## 3. 真实网关问答（文本 + 视觉 + DeepSeek 云端）

使用本机已存在的 Z-AgentHub 中转网关 `http://127.0.0.1:19100`（不启动/不杀死外部服务）：

```powershell
bin\zagentchat.exe --ask="用一句话介绍你自己" --model=local/qwen3-4b-instruct-2507 --out=Temp\ask_v21.txt
bin\zagentchat.exe --ask="这张图是什么界面？只说一句" --image=Temp\shots\light.png --model=local/qwen3-vl-4b-instruct --out=Temp\ask_vision_v21.txt
bin\zagentchat.exe --ask="用一句话介绍你自己，并说明你是什么模型。" --model=deepseek/deepseek-chat --out=Temp\ds_chat_v21.txt
bin\zagentchat.exe --ask="中国的首都是哪里？只答城市名。" --model=deepseek/deepseek-flash --stream=0 --out=Temp\ds_flash_v21.txt
```

- 文本问答：退出码 0，耗时约 1.1 秒，返回 95 字符：“你好！我是Z-AgentChat的智能助手，专注于提供准确、简洁且友好的帮助。”
- 视觉问答：退出码 0，耗时约 2.7 秒，返回 46 字符：“这是 Z-AgentChat 的对话工作台界面。”
- DeepSeek 云端（2026-12-26 补测，真实 Key 仅从私有凭据文档读入内存、未写入仓库或日志）：`--list-models` 识别 `deepseek/deepseek-chat`、`deepseek/deepseek-flash`、`deepseek/deepseek-v4-pro` 三个云模型（均 `vision=0`）；`deepseek/deepseek-chat` 流式退出码 0，返回 113 字符：“我是 Z-AgentChat 的智能助手，可以帮你解答问题和处理任务；我是 DeepSeek 最新版模型。”；`deepseek/deepseek-flash` 非流式退出码 0，返回 6 字符：“北京”。网关 `/health` 统计：验证前后 deepseek 请求数 1→2、本地请求数保持 22，确认请求实际由 DeepSeek 官方云 API 处理。
- 说明：上述验证走 CLI 的 `TChatRequest` / `BuildChatRequestJSON` 链路；GUI 内拖放/粘贴后的实际发送未做鼠标自动化，但附件注入逻辑由上方 smoke 检查覆盖。DeepSeek 官方 API 不接收图片，带图请求应继续选择本地视觉模型或 OpenAI 视觉模型。

## 4. 界面截图

```powershell
bin\zagentchat.exe --demo-shot=Temp\shots\light.png --theme=light
bin\zagentchat.exe --demo-shot=Temp\shots\dark.png --theme=dark
bin\zagentchat.exe --demo-shot=Temp\shots\empty.png --theme=light --demo-empty
```

三张均为 1220×820 真实客户区截图，已复制到 `docs\screenshots\`（`zagentchat_light.png`、`zagentchat_dark.png`、`zagentchat_empty.png`）并逐张目检：

- 浅色：侧栏品牌 / 新建对话（Ctrl+N）/ 搜索框占位“搜索会话…” / 5 条会话（选中项无删除按钮重叠）/ 连接状态卡 / 主题与设置按钮；顶栏标题与副标题、智能体胶囊、模型胶囊、月亮主题快捷键；聊天气泡完整可见（顶部留白正常），含 132×132 图片缩略图（完整显示不裁剪）、`sample.py` 文件卡、助手 Markdown 两条 bullet 与 python 代码块（语言标签 + 复制按钮）、复制/重新生成；输入区“+ 添加文件 / 图片 / Enter 提示 / 发送圆按钮”。
- 深色：同一布局在深炭 + 暖纸文字下的配色一致性；主题按钮显示太阳图标。
- 空状态：Z 徽标、`今天想聊点什么？`、虚线拖放提示卡、2×2 建议卡片、快捷键提示均正常。

本轮修复的界面问题（均在截图中复核）：

1. `BuildChatLayout` 中消息坐标与 `FContentH` 的基准不一致（原 `Y := 20` 导致首条气泡被顶栏遮挡 38px，且最大滚动值多算一个顶栏高度）→ 改为 `Y := TOPBAR_H + 20`、`FContentH := Y - TOPBAR_H + 12`。
2. 搜索框占位原用覆盖在原生 `TEdit` 上的 `TLabel`，在 Windows 上会被 EDIT 窗口遮挡 → 改用 LCL 原生 `EditSearch.TextHint`，并在占位更新时隐藏旧标签。
3. 消息图片缩略图原按 cover 裁剪 → 改为 contain 等比完整显示（`IMG_SIZE = 132`）。
4. 浅色主题月牙图标弧线方向错误显示成 “C” → 改为双圆切割的实心月牙；深色太阳图标保持射线样式。
5. 选中会话项不再永久显示删除 `×`，仅悬停或悬停删除按钮时显示，避免与时间/预览重叠。
6. 演示截图在 `--demo-shot` 模式不自动贴底，保证首条用户消息与图片完整进入画面。

## 5. 安装程序与便携包

```powershell
pwsh -File tools\build_installer.ps1 -Iscc "<ISCC.exe 路径>" -PortableZip
```

- 装配：`dist\stage` 114.9 MB；Inno Setup 7.1.1 编译成功（39.6 秒）。
- 产物：
  - `Temp\release\ZAgentChat-Setup-2.1.0.exe`：30,262,576 字节
  - `Temp\release\zagentchat-win64-v2.1.0-portable.zip`：47,957,890 字节
- 静默安装（`/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /DIR=<临时安装目录> /TASKS="" /LOG=...`）：
  - 退出码 0，日志 `Installation process succeeded`；
  - 安装后 1,581 个文件、125,283,839 字节；包含 `zagentchat.exe`、`runtime\{llama,python,Z-AgentHub,zagentchat_dl.py}`、README / THIRD_PARTY_NOTICES / LICENSE；
  - 安装目录内 `zagentchat.exe --version` 输出 `2.1.0`，`--smoke` 输出 `checks=97 failed=0`。
  - 注：在本机从网络映射盘 `R:` 用 `Start-Process` 启动安装程序会挂起，复制安装包到本机临时目录后安装正常（属于本机网络盘启动环境现象，不影响用户本地安装）。
- 静默卸载：退出码 0，注册表卸载项已移除，安装目录仅剩一个空的 `data` 目录（由 [UninstallDelete] 规则决定，随后人工清理）。

## 6. v2.0 历史验证摘要

以下为 v2.0.0 在相同环境下的实测结论（本轮未重复执行，仅作回归背景）：

- `pmmake` 全量 Release 构建通过，`--smoke` 84/84。
- 独立端口 19110 + 内置 llama 18080：程序自动完成模型发现 → 启动 `llama-server` → 启动内置 Z-AgentHub 网关，`/v1/models` 返回 `local/qwen3-0.6b`，`/v1/capabilities` 显示 `mcp.connected=true` 且注册 28 个工具。
- 本地模型真实问答与智能体 `get_current_time` 工具调用成功；模型下载器下载的 GGUF 文件 639,446,688 字节且文件头为 `GGUF`；关闭窗口后托管进程与 PID 文件清理干净。
- 安装包 2.0.0 生成、静默安装、启动引导并问答、静默卸载均通过。

## 7. 未覆盖与已知边界

- 拖放（`AllowDropFiles` + 子控件 `DragAcceptFiles`）、`Ctrl+V` 粘贴图片、多选文件对话框与附件卡片移除按钮未做 GUI 自动化点击；仅完成编译、smoke 逻辑检查与代码路径审查。
- 搜索过滤、模型菜单、重试/重新生成、主题切换、滚动条拖动与“回到最新”未做鼠标自动化；三张静态截图只覆盖初始渲染。
- DeepSeek 云端账号已用真实 Key 经 19100 网关验证流式 `deepseek/deepseek-chat` 与非流式 `deepseek/deepseek-flash` 真实调用通过；OpenAI 云端账号仍无可用 Key，未做真实云端调用。
- Linux 上未验证 v2 运行时托管、附件与安装流程；仅 Windows x64 受支持。