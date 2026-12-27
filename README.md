# Z-AgentChat

Z-AgentChat 是一个**开箱即用的桌面 AI 对话与知识库工作台**：用 **Lazarus + Free Pascal（LCL）** 编写，安装后点开即自动启动内置的 **Z-AgentHub 智能体运行时、本地 RAG 知识库与本地模型推理服务**，不需要用户手动配置环境、命令行或模型路径；日常对话、拖入代码文件/粘贴截图、图片识别、智能体工具调用与本地知识检索都能在同一个原生窗口里完成。

- 版本：**3.4.2**（内置网关预置 zTTS/zASR 语音 MCP + Z Speech Studio 语音联动 + 本地 Studio 自动发现/拉起 + 统一 Flux Workbench 配色 + 知识库 RAG 工作区 + ZSearch Studio / 本机 zWiki-LF 自动发现联动）

## v3.4.2 更新重点

- **内置网关预置语音 MCP**：`runtime_files/z_agenthub.json` 新增可移植的 `ztts` / `zasr` stdio MCP 配置（`${ZTTS_PYTHON}` / `${ZASR_PYTHON}` 与 `${ZTTS_STUDIO_HOME}` / `${ZASR_STUDIO_HOME}` 占位符）。Chat 启动内置 Z-AgentHub 网关时自动注入已发现的 Studio 目录与 Python 解释器，即使不依赖外部 19100 网关，自启网关也能直接向模型暴露 12 个语音工具（TTS 4 + ASR 8）。
- **Z-AgentHub stdio MCP 环境变量展开**：stdio MCP 配置的 command、args、env 值与 cwd 均支持 `env:VAR`、`${VAR}`、`%VAR%` 三种占位符；占位符展开为空时返回结构化错误，cwd 为空时不再触发 Windows 路径错误。

## v3.4.1 更新重点

- **本地 Studio 自动发现与一键拉起**：输入坞开启「播报」/「听写」或设置窗点击「打开 Studio」时，如果 `http://127.0.0.1:8780` / `8781` 未运行，Z-AgentChat 会自动定位本机 zTTS-Studio / zASR-Studio 目录（环境变量 `ZTTS_STUDIO_HOME` / `ZASR_STUDIO_HOME`、同目录 `ztts\` / `zasr\`，或开发仓库的同级/上两级目录），选择带 FastAPI 依赖的 Python 解释器（环境变量 `ZTTS_PYTHON` / `ZASR_PYTHON`、Studio 内 venv 或 PATH），以隐藏窗口方式启动 `--serve --host 127.0.0.1 --port 8780/8781`，等待健康检查就绪后再继续，并给出明确状态提示；找不到本地 Studio 时提示手动启动与可设置的环境变量。
- **诊断自愈**：`--voice-test` 首次探活失败时也会自动拉起本地 Studio 并重新探活，随后继续音色列表、真实播报与听写通道测试；`--smoke` 扩展至 **128 项**（新增环境变量定位本地 Studio 目录检查）。

## v3.4 更新重点

- **Z Speech Studio 语音联动**：输入坞新增「播报」「听写」两个状态按钮，亮暗主题与输入坞统一。开启播报后，助手回复在流式生成时就按句切分送入本机 **zTTS-Studio**（`POST /api/speak`）并顺序播放，自动跳过代码块、清理 Markdown 标记；开启听写后，后台监听本机 **zASR-Studio** 的焦点投递（`GET /api/focus/deliveries`，目标默认 `agentchat`），最终纠错/润色文本自动填入输入框；全程不安装、不使用 Windows 键盘钩子。
- **语音联动设置窗**（独立 `.lfm + .pas`）：从「设置 → 语音联动…」或命令面板打开，可配置 TTS / ASR 服务地址、合成引擎（自动 / SAPI / VoxCPM2）、语速、播报音色（支持从 zTTS-Studio 刷新 SAPI 与克隆音色列表）、自动播报、启动时自动监听、焦点目标，并可检测连接或一键打开两个 Studio 页面；设置随 `settings.ini` 持久化。
- **诊断与自测**：新增 `--voice-test[=秒] [--out=log.txt]`，一次检查 zTTS / zASR 健康、音色列表、真实播报播放与听写通道捕获；`--smoke` 扩展至 **128 项**离线检查（新增流式句子切分、代码块静音、Markdown 清理、TTS 地址解析、语音设置持久化）；`--demo-shot` 支持 `--demo-voice` 截取语音设置窗。
- **细节修复**：命令面板超过 9 项时按选中项滚动显示；`Z-AgentChat.Theme` 更新为 Flux Workbench 语义色板（冷雾浅色 / 午夜深色 + 靛蓝强调色）。

## v3.3 更新重点

- **本机 zWiki-LF 自动发现与直连**：对话需要搜索时，先自动探测 `http://127.0.0.1:8790/api/health`（可用环境变量 `ZWIKI_URL` 覆盖）。Wiki 在线就以 `/api/search` 直接检索本地知识库，按页面 `slug` 拼出可点击的 `/wiki/<slug>` 链接，把命中结果作为最优先来源注入回答上下文。
- **ZSearch 与 Wiki 协同**：有 ZSearch Studio 时，Wiki 结果先入库，再由 ZSearch 补充公共搜索引擎与二次过滤；ZSearch 不可用但 Wiki 在线时，仅凭 Wiki 结果也能完成本轮回答，不报错。
- **与 ZSearch Studio 1.5 体验统一**：空窗格式、安装器样式与 Ember & Slate 主题保持一致；`ZAgentChat-Setup-3.3.0.exe` 可选安装 ZSearch 1.5 组件。
- **诊断与自测**：`--search-probe` 会在 `rationale` / `note` / `sources` 中显示 Wiki 命中情况；`--smoke` 保持 128 项离线检查全部通过。

- 语言与框架：Object Pascal（Lazarus / FPC 3.2.2，LCL）
- 界面：`.lfm` 窗体设计文件 + `.pas` 成对实现，原生控件 + 双缓冲 GDI 自绘主界面
- 后台：内置 Z-AgentHub 中转网关（OpenAI 兼容 `/v1/models`、`/v1/chat/completions`）、MCP 智能体工具循环与本地 RAG 检索（`/v1/rag/status`、`/v1/rag/search`）
- 数据：纯本地 JSON / INI，无数据库、无遥测
- 许可：MIT License（见 `LICENSE`）

## v3.2 更新重点

- **安装组件可选**：`ZAgentChat-Setup-3.3.0.exe` 提供「完整安装」（Chat + 可选 ZSearch Studio 搜索组件）、「仅 Chat」（运行时自动发现本机已安装的 ZSearch，找不到则纯文字对话）与「自定义」三种类型；ZSearch Studio 始终可以作为独立安装包单独使用。
- **自动发现与纯文字回退**：Z-AgentChat 启动及发送时自动探测 ZSearch Studio（同目录 `zsearch\app\zsearch.exe`、环境变量 `ZSEARCH_EXE`、卸载注册表等）；找到即接入联网搜索，找不到则保持完整对话体验并明确提示，不阻塞主流程。
- **与 ZSearch Studio 1.4 体验统一**：共用 Ember & Slate 视觉体系、独立品牌图标与统一风格安装程序；ZSearch 精简模型则自动拒绝 AI 检索，改用纯文本处理，不编造来源。
- **兼容保留**：继续支持「联网·自动 / 总是 / 关闭」胶囊、`--search-probe` 诊断与 `--smoke` 128 项离线检查。

## v3.1 更新重点

- **与 ZSearch Studio 双向联动**：顶栏新增「联网·自动 / 总是 / 关闭」胶囊；对话发送时由本地/DeepSeek 模型判断是否需要联网，需要时后台调用本机 ZSearch Studio 的 CLI、14 引擎插件、边搜边爬与反馈过滤链，按问题规划多条检索式并选源，再把带编号的来源上下文注入回答，卡片显示「已联网搜索 · N 条来源」徽标与 `[1][2]` 引用；点击徽标可反向打开 ZSearch Studio 并带入检索词。
- **ZSearch 联动设置**：设置对话框新增「ZSearch 联动…」入口（独立 `.lfm + .pas` 窗体），可配置联网模式、ZSearch 可执行文件路径（支持自动探测安装目录、同目录 `zsearch\app\zsearch.exe`、环境变量 `ZSEARCH_EXE` 与卸载注册表）、引擎覆盖与超时；命令面板 `Ctrl K` 新增「ZSearch 联动设置…」「打开 ZSearch Studio」。
- **开箱即用整合安装包**：`ZAgentChat-Setup-3.1.0.exe` 内置 ZSearch Studio（主程序、启动器、搜索内核、内置运行时与文档），安装后本机对话即可直接触发深度搜索；ZSearch Studio 另有独立安装包 `ZSearchStudio-Setup-1.3.0.exe`，可单装或与 Z-AgentChat 联动。v3.2.0 起该组件改为可选安装，独立安装包升级为 `ZSearchStudio-Setup-1.4.0.exe`。
- **命令行诊断与自测**：新增 `--search-probe="问题"` 实跑诊断（输出 planner、queries、engines、sources 与引用上下文）；`--smoke` 扩展至 128 项离线检查（含联网模式解析、引擎白名单、启发式触发、LLM JSON 解析与设置持久化）。

## v3.0 更新重点

- **Ember & Slate 全新界面系统**：70px 深色活动导航 Rail、272px 上下文侧栏、68px 顶栏、居中最大 900px 主内容区与 18px 圆角输入坞；浅色暖羊皮纸与深色暖黑两套主题共用同一套布局与状态语义，完整设计说明见 `docs/UI_DESIGN.md`。
- **对话体验重做**：用户墨色气泡、助手卡片（品牌头像、模型胶囊、流式提示、Markdown/代码块、知识库引用徽章、复制/重新生成）、空状态 Launchpad 与首次启动三步进度卡；消息区严格裁剪，滚动不再穿透顶栏。
- **知识库工作区（RAG）**：左侧文档管理（导入、文档列表、删除、刷新），右侧检索台（状态 pill、文档/向量/转换器三张统计磁贴、检索框、示例问题、带相关度与来源的命中卡）；支持 PDF、Word、Markdown、TXT、HTML、Excel、PPTX、JSON 等格式本地转换、切块与混合检索。
- **聊天自动引用知识库**：顶栏“知识库”开关默认打开；每次发送前通过内置 Hub 的 `/v1/rag/search` 取 TopK 片段注入当前用户消息，回答卡片显示 `已参考知识库 · 《文档标题》`；点击检索命中可复制出处。
- **命令面板（Ctrl K）**：快速新建对话、切换知识库、导入文档、打开模型中心/设置、开关智能体/知识库增强、切换主题，并可按关键词搜索历史会话。
- **独立应用图标**：新增 `assets/zagentchat.ico`（16–256 多尺寸）与 1024px 母版，已嵌入 exe 资源、窗口图标、安装器、快捷方式与卸载项。
- **一键安装包升级**：`ZAgentChat-Setup-3.1.0.exe` 内置 Python 3.12、Z-AgentHub（含 RAG 与 `rag_cli.py`）、llama.cpp 与模型下载器；默认配置启用本地 RAG，安装后自动启动网关、知识库与本地模型，无需用户配置环境。
- **保留 v2.1 全部能力**：拖放/粘贴/选择文件与图片、LingoFuse 扩展名白名单、流式对话与 Markdown、多会话管理、模型中心、DeepSeek/OpenAI 账号、离线 97 项自检。

## 开箱即用：启动后自动发生什么

1. 点开 `zagentchat.exe`，程序先检测设置的网关地址是否已有服务在运行。
2. 没有运行时，自动从安装目录下的 `runtime\` 找到内嵌 Python、Z-AgentHub 与 llama.cpp。
3. 没有本地模型时，按模型目录自动下载默认的轻量模型 **Qwen3 0.6B（约 610 MB）** 到 `data\models`；也可以在“模型中心”提前下载或改用自己的 GGUF 文件。
4. 自动启动 `llama-server`（本地推理，端口 18080）并等待就绪，再启动内置 Z-AgentHub 网关（默认端口 19100，自动注册 MCP 工具并启用本地 RAG 知识库，索引保存在 `data\rag`）。
5. 主界面显示进度卡片；就绪后直接输入即可对话，也可以切到“知识库”导入文档并在聊天时自动引用。关闭程序时会自动结束由它托管的 `llama-server` 与网关进程。

## 功能特性

- **多文件与图片附件**：拖入文件、粘贴截图、点击添加文件/图片多选；图片最多 4 张；文本/代码文件最多 8 个；不支持的类型会汇总提示，文件夹、超限文件、二进制文件会给出原因。
- **知识库与 RAG 引用**：独立知识库工作区导入文档、检索片段、复制出处与删除文档；聊天开启“知识库”后自动注入命中片段并显示引用徽章；无需外部向量库或数据库，索引 JSON 存在本机 `data/rag`。
- **命令面板**：`Ctrl K` 搜索并执行常用动作，支持会话标题即时过滤。
- **内置智能体运行时**：自动拉起 Z-AgentHub relay + HubRuntime，实测注册 28 个 MCP 工具（`web_search`、`ai_search`、`fetch_page`、`calculate`、`get_current_time`、`read_text_file`、`spawn_subagent`、`run_workflow` 等），顶栏“智能体”开关一键启用工具循环。
- **模型中心**：内置 6 个 GGUF 模型目录（Qwen3 0.6B / 1.7B / 4B / 4B-2507 / 8B，以及视觉模型 Qwen3-VL 4B），支持带进度的下载与取消、扫描本地模型、一键切换模型、删除模型、打开目录；ModelScope 主源 + hf-mirror 回退。
- **多种模型来源**：本地 GGUF（自动启动 `llama-server`）、外部本地 OpenAI 兼容服务（如 LM Studio，默认 `http://127.0.0.1:1234/v1`）、DeepSeek 账号、OpenAI 账号；内置网关只向 `/v1/models` 暴露已配置的来源。
- **图片识别**：拖入图片、`+ 图片` 或 `Ctrl+V` 贴图（最多 4 张），以 data URL 随消息发送给视觉模型（模型胶囊上带“识图”标记）。
- **流式对话与 Markdown**：SSE 增量解析，助手回复逐字上屏；支持停止生成、复制答案、重新生成、错误重试、非流式回退；标题、粗体、代码块（带语言标签与复制代码）、列表、引用、链接完整渲染。
- **多会话管理**：左侧会话列表、搜索过滤、新建、切换、悬停删除，标题自动取自首条消息或首个附件，重启后自动恢复附件与消息。
- **浅色 / 深色主题**：Ember & Slate 语义色板（浅色暖羊皮纸 / 深色暖黑 + 余烬橙）一键切换，窗口客户区全部自绘、统一配色。
- **设置对话框**：网关、API Key、默认模型、测试连接、自动化开关（自动启动 / 智能体 / 自动下载默认模型 / 使用外部本地服务）、外部服务地址、DeepSeek / OpenAI 的 Key、模型与接口地址、历史条数、超时、主题、系统提示词；保存后按需自动重启托管运行时。
- **Z Speech Studio 语音联动**：输入坞「播报」按钮开启流式按句播报（zTTS-Studio，多音色 / 克隆音色）；「听写」按钮开启 zASR-Studio 焦点通道监听并自动填入输入框；设置页提供语音联动配置窗，命令行提供 `--voice-test` 诊断。
- **命令行模式**：`--smoke`（128 项离线自测）、`--ask` 单次问答、`--list-models`、`--models`、`--download-model=<id>`、`--runtime-status`、`--voice-test`、`--demo-shot` 生成演示界面截图（支持 `--demo-empty`、`--demo-kb`、`--demo-cmd`、`--demo-voice`）。

## 附件类型白名单

参考 LingoFuse 各语言项目的真实扩展名整理，集中在 `src/ZAgentChat.Files.pas`：

- **代码文件**：`.pas .pp .dpr .lpr .lfm .dfm .fmx .py .js .ts .tsx .jsx .c .h .cpp .hpp .cc .cs .java .kt .go .rs .swift .rb .php .lua .sh .ps1 .sql .html .css .scss .vue .svelte .m .mm .dart .zig .nim .jl .r .f90 .asm .s .vhd .v .sv` 等 112 种。
- **数据文件**：`.json .jsonl .yaml .yml .xml .csv .tsv .toml .ini .cfg .log .ndjson` 等 23 种。
- **文档文件**：`.md .markdown .txt .rst .adoc .tex .org` 等 13 种。
- **配置与工程文件**：`.gitignore .gitattributes .editorconfig .env .pms .dpi .cfg .conf .properties .gradle .cmake` 与 `Makefile`、`Dockerfile`、`CMakeLists.txt`、`package.json`、`Cargo.toml` 等 34 种扩展名 + 18 个特殊文件名。
- **图片**：`.png .jpg .jpeg .gif .webp .bmp` 单独作为图片附件发送给视觉模型。

文本类文件读取前 256 KB、总大小上限 16 MB、UTF-8 严格校验（失败尝试 GBK 转码）、二进制文件拒绝、超长截断至 32,000 字符；对话框中同时提供“支持的文件”“图片”“所有文件”三种过滤器。

## 安装与使用（Windows x64）

1. 从发布页下载安装包 `ZAgentChat-Setup-3.4.2.exe`（GitHub Releases、Gitee Releases 或 zpascal.net 运营站项目页），双击按向导安装；默认安装到当前用户目录 `%LOCALAPPDATA%\Programs\Z-AgentChat`，无需管理员权限。向导可选择完整安装（含 ZSearch 搜索组件）、仅 Chat 或自定义组件。
2. 安装向导结束后取消或勾选“立即启动 Z-AgentChat”，程序会自动完成运行时与默认模型准备（首次下载约 610 MB，取决于网速；之后启动仅需数秒）。
3. 在输入框直接提问，`Enter` 发送、`Shift+Enter` 换行；拖入代码/配置文件或 `Ctrl+V` 粘贴截图，附件会显示在输入框上方；需要识图时切换到带“识图”标记的模型（如 Qwen3-VL 4B）。左侧 Rail 切到“知识库”可导入文档并检索；`Ctrl K` 打开命令面板。
4. 想用云端大模型：打开“设置”，填入 DeepSeek 或 OpenAI 的 API Key（可选模型名与接口地址），保存后自动重启网关，在顶栏模型胶囊里选择对应模型即可。

下载入口：

- GitHub Releases：<https://github.com/PassByYou888/Z-AgentChat/releases/latest>
- Gitee 发布页：<https://gitee.com/passbyyou888/z-agentchat/releases>
- 运营站项目页：<https://zpascal.net/project.html?id=z-agentchat>

## 界面截图

浅色主题（1220×820，真实客户区实拍，演示数据：图片 + `sample.py` 文件卡 + 代码块 + 知识库引用徽章）：

![Z-AgentChat 浅色主题](docs/screenshots/zagentchat_light.png)

深色主题（同一演示会话）：

![Z-AgentChat 深色主题](docs/screenshots/zagentchat_dark.png)

### 语音联动设置

![语音联动设置 · 浅色](docs/screenshots/zagentchat_voice_light.png)

![语音联动设置 · 深色](docs/screenshots/zagentchat_voice_dark.png)

空状态 Launchpad 与拖放区（`--demo-empty`）：

![Z-AgentChat 空状态](docs/screenshots/zagentchat_empty.png)

知识库工作区（`--demo-kb`）：

![Z-AgentChat 知识库工作区](docs/screenshots/zagentchat_knowledge.png)

知识库工作区深色主题：

![Z-AgentChat 知识库工作区深色](docs/screenshots/zagentchat_knowledge_dark.png)

命令面板（`--demo-cmd`）：

![Z-AgentChat 命令面板](docs/screenshots/zagentchat_command.png)

ZSearch Studio 对话联动实跑（本地模型自动判断联网 → ZSearch 多引擎检索 → 回答带「已联网搜索 · 3 条来源」徽标与编号引用）：

![Z-AgentChat 联网搜索联动](docs/screenshots/zagentchat_search_live.png)

从 ZSearch Studio 带走当前输入（`--prefill`，不自动发送）：

![Z-AgentChat prefill](docs/screenshots/zagentchat_search_prefill.png)

## 架构

```mermaid
flowchart LR
    subgraph GUI["LCL 图形层"]
        Main["ZAgentChat.Main<br/>主窗体：Rail / 侧栏 / 顶栏 / 对话与知识库 / 命令面板"]
        Settings["ZAgentChat.Settings<br/>设置对话框（.lfm + .pas）"]
        MC["ZAgentChat.ModelCenter<br/>模型中心（.lfm + .pas）"]
        Theme["ZAgentChat.Theme<br/>Ember & Slate 浅色 / 深色调色板"]
        Md["ZAgentChat.Markdown<br/>Markdown 排版测量与绘制"]
    end
    subgraph Core["核心单元"]
        Types["ZAgentChat.Types<br/>会话 / 消息 / 图片 / 附件 / Base64"]
        Files["ZAgentChat.Files<br/>LingoFuse 扩展名白名单 / 文本读取 / 过滤器"]
        Store["ZAgentChat.Store<br/>会话与设置本地读写（含 files 持久化）"]
        Api["ZAgentChat.Api<br/>网关客户端 / SSE 线程 / 附件注入"]
        RT["ZAgentChat.Runtime<br/>内置运行时探测 / 进程托管 / 端口探测"]
        Models["ZAgentChat.Models<br/>模型目录 / 下载器 / 自动引导线程"]
        Rag["ZAgentChat.Rag<br/>RAG 状态 / 检索 / 导入 / 删除与引用上下文"]
        Cli["ZAgentChat.Cli<br/>命令行：--smoke / --ask / --models / --runtime-status"]
        IO["ZAgentChat.ConsoleIO<br/>控制台输出（Windows 直写句柄）"]
        Fix["ZAgentChat.Utf8Fix<br/>UTF-8 CompareText 守卫（仅 Windows）"]
    end
    Llama["llama-server.exe<br/>本地 GGUF 推理 :18080"]
    Relay["Z-AgentHub relay_server.py<br/>OpenAI 兼容网关 + MCP 工具循环 + RAG :19100"]
    Disk[("data/settings.ini<br/>data/sessions/*.json<br/>data/models/*.gguf<br/>data/rag/*<br/>data/logs/*")]

    Main --> Types
    Main --> Files
    Main --> Store
    Main --> Api
    Main --> Theme
    Main --> Md
    Main --> Settings
    Main --> MC
    Main --> Rag
    Main --> RT
    Rag --> Relay
    Main --> Models
    Settings --> Store
    Settings --> Api
    Settings --> Theme
    MC --> Models
    MC --> RT
    Models --> RT
    Api --> Types
    Files --> Types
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
    Rag == HTTP/CLI ==> Relay
    Relay == OpenAI 兼容 ==> Llama
    Store --> Disk
```

- **界面层**只负责布局、绘制与交互：主窗体双缓冲自绘 Rail、侧栏、顶栏、消息流、输入坞、知识库检索台与命令面板，鼠标事件通过命中表（`THitTarget`）分发；会话搜索、知识库检索与命令输入是原生 `TEdit`，聊天输入是原生 `TMemo`，支持中文输入法与系统拖放；设置与模型中心是标准 `.lfm` 窗体。
- **知识库层** `ZAgentChat.Rag` 封装 RAG 状态/文档/检索/导入/删除的后台任务：状态与检索优先走网关 HTTP（`/v1/rag/status`、`/v1/rag/search`），文件转换与索引导入/删除通过内置 `rag_cli.py` 调用；检索命中拼接为带出处的上下文注入最新用户消息，并在回答上显示引用徽章。
- **附件层** `ZAgentChat.Files` 负责扩展名分类、图片分流、文本读取/转码/截断、语言识别、徽标与词法级格式化、文件对话框过滤器；`ZAgentChat.Api.BuildUserContentText` 把附件注入用户消息，总长度约 90,000 字节上限。
- **运行时层** `ZAgentChat.Runtime` 负责探测 `<exe>\runtime\`（或开发态 `bin\runtime`）、生成 `run_llama.cmd` / `run_relay.cmd` 启动脚本、记录 PID、探测端口与清理进程。
- **模型层** `ZAgentChat.Models` 维护 GGUF 目录与下载流程（内置 Python 标准库脚本 `zagentchat_dl.py`，逐行解析 `PROGRESS / DONE / ERROR` 协议），`TModelDownloader` 与 `TLlamaStartThread` 运行在后台线程，`TBootstrapThread` 串起“探测网关 → 准备本地模型 → 启动 llama-server → 启动网关”的首次自动准备流程。
- **请求 JSON** 由 `BuildChatRequestJSON` 生成：智能体模式下显式附带 `z_agenthub_mcp: true`、`z_agenthub_agent_loop: true`、`z_agenthub_max_steps`；关闭时显式 `z_agenthub_mcp: false`。

## 从源码构建（Windows）

环境要求：Windows x64、Lazarus / FPC 3.2.2（含 LCL、FCL）、可选 PascalMake（`pmmake`）。

```powershell
# 在仓库根目录执行；pmmake 生成 src/zagentchat.lpi 并调用 lazbuild 构建
pmmake pmmake.pms --build --mode=Release --rebuild
# 或直接用 lazbuild
cd src; lazbuild --bm=Release zagentchat.lpi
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
# 产物：Temp\release\ZAgentChat-Setup-3.4.2.exe
#       Temp\release\zagentchat-win64-v3.2.0-portable.zip
```

安装程序为每个当前用户安装（`PrivilegesRequired=lowest`），文件清单见 `installer\ZAgentChat.iss`。

## 命令行参数

- 不带参数：启动图形界面（自动完成首次准备）。
- `--ask="问题"`：单次问答并输出到标准输出；可附加 `--image=路径`、`--model=id`、`--out=文件`、`--stream=0`、`--timeout=秒`、`--base-url=URL`。
- `--list-models [--out=文件]`：列出网关模型及其识图能力。
- `--models`：列出内置 GGUF 模型目录（默认模型、识图标记、体积）。
- `--download-model=<id>`：把目录中的模型下载到当前数据目录 `data\models`。
- `--runtime-status`：打印内置运行时组件是否存在、模型目录与本地模型列表。
- `--smoke`：内置离线自测（128 项检查，不访问网络）。
- `--search-probe="问题" [--mode=auto|always|off] [--exe=路径] [--timeout=秒] [--context-out=文件]`：真实调用 ZSearch 联动链做诊断，打印 planner、检索式、引擎、来源与引用上下文。
- `--demo-shot=out.png --theme=light|dark [--demo-empty] [--demo-kb] [--demo-cmd]`：生成指定主题/状态的演示界面截图。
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

- `data/settings.ini`：UTF-8 键值文件。基础项：`base_url`、`api_key`、`model`、`theme`、`system_prompt`、`history_limit`、`timeout_sec`；ZSearch 联动项：`zsearch_mode`（`auto`/`always`/`off`）、`zsearch_exe`、`zsearch_engines`、`zsearch_timeout`；自动化项：`auto_start`、`agent_mode`、`auto_download_model`、`local_model_file`、`llama_port`（默认 18080）、`llama_context`（默认 8192）、`use_external_local`、`external_local_url`、`models_dir`；云端账号：`deepseek_key`、`deepseek_model`（默认 `deepseek-chat`）、`openai_key`、`openai_base`、`openai_model`（默认 `gpt-4o-mini`）。
- `data/sessions/<会话id>.json`：每条会话一个 JSON 文件，记录标题、创建/更新时间与消息数组；每条消息可带 `images` 与 `files`（`name/ext/lang/size/truncated/content`），以及 `rag_note` / `rag_context` 引用溯源信息；联网回答还带 `search_note` / `search_context` / `search_query`。
- `data/rag/`：内置 RAG 知识库的本地 JSON 索引（文档、分块、向量与元数据），与 `data/settings.ini` 中的 `rag_auto` 开关配合工作。
- `data/models/*.gguf`：本地模型文件；删除某个模型只需在“模型中心”选中后删除。
- `data/logs/`：`relay.log`、`llama-server.log`、`run_relay.cmd`、`run_llama.cmd`、`relay.pid`、`llama.pid`，排查启动问题时可查看。
- 目录跟随可执行文件；删除 `data/` 即恢复出厂状态（需同时删除已下载模型）。

## 后台：Z-AgentHub 运行时

Z-AgentChat 只依赖 OpenAI 兼容端点，任何兼容实现都可以作为后台；默认使用随安装包提供的 Z-AgentHub：

- 启动方式：`python.exe -X utf8 relay_server.py --hub-config z_agenthub.json --providers <已配置> --default-provider local --host 127.0.0.1 --port 19100 --mcp auto`。
- 模型来源通过环境变量传给网关：`Z_AGENTHUB_BACKEND_URL`（本地 llama-server）、`DEEPSEEK_API_KEY / DEEPSEEK_MODEL`、`OPENAI_API_KEY / OPENAI_BASE_URL / OPENAI_MODEL`；未填写的来源不会出现在模型列表里。
- 网关启动时会话内建立 HubRuntime 并注册 MCP 工具；请求带 `z_agenthub_mcp: true` 与 `z_agenthub_agent_loop: true` 时，智能体会先做多步工具调用，再把最终结果以 SSE 返回客户端。
- 内置 RAG：默认配置 `rag.enabled=true`、`rag.store_dir=../../data/rag`、`rag.allow_outside_workspace=true`、`rag.top_k=5`、`rag.hybrid=true`；可通过 `/v1/rag/status`、`POST /v1/rag/search` 以及 `rag_cli.py --config <配置> --json status|docs|ingest|search|delete|reindex` 使用。
- 兼容外部网关：设置里填任意 OpenAI 兼容地址（或直接保持已有 19100 网关在线），程序检测到网关已在线会直接使用，不会重复启动进程。

## 平台兼容性

- **Windows x64 + FPC 3.2.2**：v3.1 完成 Release 构建、`--smoke` 119/119 离线检查、`--search-probe` 真实本地模型规划与 ZSearch CLI 检索、GUI 实跑对话联网搜索（回答卡片带来源徽标与 `[1][2][3]` 引用）、安装包构建与静默安装实测；v3.0 已验证 97/97、6 张真实客户区截图与安装目录内置 Hub/RAG 端到端流程。v2.1/v2.0 已验证本地网关文本与视觉问答、智能体 MCP 工具调用、模型下载与卸载流程。
- **Linux x86_64**：v1.0 曾通过 FPC 直接编译与 Xvfb 下出图；**v2 新增的运行时托管与安装包流程尚未在 Linux 上实测**，仅 Windows 为受支持平台。
- 拖放/粘贴/文件对话框的自动化点击回归尚未纳入脚本，只做了编译路径与离线检查；详情见 `PLATFORM_COMPATIBILITY.md` 与 `docs/verification.md`。

## 第三方组件与授权自评清单

1. 代码归属：`src/` 下全部单元、`.lfm` 窗体、`pmmake.pms`、`runtime_files/`、`tools/`、`installer/`、文档与截图均为本项目原创，以 MIT License 发布；**源码仓库不包含任何第三方二进制或模型权重**。
2. 安装包内随附的第三方运行时（不进入源码仓库）：
   - Python 3.12.7 嵌入版（PSF License），用于运行 Z-AgentHub 与模型下载器；
   - llama.cpp `b13718` Windows CPU x64 二进制（MIT License），提供本地 GGUF 推理；
   - Z-AgentHub 运行时快照（作者本人的 Z 系 MIT 项目源码），提供网关、MCP 工具循环与本地 RAG 检索。
3. 模型权重：程序自身不内置任何模型；目录中的 Qwen3 系列 GGUF 由用户点击下载后从 ModelScope / Hugging Face 获取，遵循各自模型许可（Qwen3 系列为 Apache-2.0），下载后存放在用户本机 `data\models`。
4. 隐私与合规：对话内容只发往用户自己配置的本地或云端接口；程序无遥测、无自动上传。云端 API Key 仅保存在本机 `data\settings.ini` 并以环境变量传给内置网关进程。
5. 安装包内嵌的 ZSearch Studio（不进入源码仓库）：ZSearch Studio 主程序/启动器、搜索内核与内置运行时，均来自作者本人的 Z 系 MIT 项目；对外 Release 只发布安装程序。
6. 风险披露：模型输出可能存在错误或不当内容，不构成专业意见；作者不对因使用本工具、第三方运行时或所连接模型产生的任何直接或间接损失负责。

## 已知边界与后续

- 仅提供 Windows x64 安装程序；Linux 版本的 v2 运行时托管尚未适配验证。
- 当前内置推理使用 llama.cpp CPU 版，不支持自动选择 GPU 后端；大模型（4B 以上）在纯 CPU 上速度有限。
- 智能体工具调用的效果取决于所选模型，小参数模型（0.6B）适合演示与轻量问答，复杂任务建议使用 4B 及以上模型或云端账号。
- 暂不支持文件夹拖入（仅文件）、多窗口、系统托盘；超大图片未做压缩。
- 语音能力依赖本机另行安装的 zTTS-Studio（默认 `127.0.0.1:8780`）与 zASR-Studio（默认 `127.0.0.1:8781`）；未启动时应用保持可用并在界面提示，不阻塞文字对话。
- 安装包未做数字签名，首次运行可能出现 Windows SmartScreen 提示，选择“更多信息 → 仍要运行”即可。

## 文档索引

- `docs/architecture.md`：v3.1 模块划分、附件注入、RAG 引用流程、ZSearch 联网联动流程、自动引导流程与关键实现。
- `docs/UI_DESIGN.md`：Ember & Slate 设计系统、布局、ZSearch 联动控件、组件状态、交互与截图。
- `docs/verification.md`：v3.1、v3.0 与历史版本的实测记录与命令。
- `PLATFORM_COMPATIBILITY.md`：平台兼容性等级与边界。
- `THIRD_PARTY_NOTICES.md`：第三方组件归属与许可声明。
- `llms.txt`：给大模型阅读的精简说明。

## 依赖关系

- 构建期：Free Pascal 3.2.2（RTL、FCL：`fphttpclient`、`fpjson`、`Classes`、`SysUtils`、`Process`、`Windows`、`ShellApi`），Lazarus LCL（`Forms`、`Controls`、`Graphics`、`Dialogs`、`StdCtrls`、`ExtCtrls`、`Clipbrd`、`LCLType`、`Interfaces`），可选 PascalMake；打安装包需要 Inno Setup 7。
- 运行期（安装包自带）：`zagentchat.exe`、内嵌 Python 3.12.7、Z-AgentHub 运行时、llama.cpp `llama-server.exe`、模型下载脚本；无额外系统级依赖（Windows 10/11 x64 自带运行库即可）。
- 服务依赖：内置 Z-AgentHub 网关或任意 OpenAI 兼容端点；模型来源为本地 llama-server、外部本地服务或 DeepSeek / OpenAI 账号。

## Z 系工具体系与仓库互链

- 工具体系底座：Z-AgentHub（含 Z-AgentHub RAG 信息支持子系统）。
- 依赖 Z-AgentHub 的工具：Z-AgentHub RAG、Z-AgentChat、ZSearch Studio、zWiki-LF。
- 层级关系：Z-AgentChat 是最高层应用；其下为中间层 ZSearch Studio；底座为 Z-AgentHub（含 RAG）。
- 检索链路：Z-AgentChat 触发搜索时，把搜索请求转给 ZSearch Studio；ZSearch Studio 按当前环境决定是否检索 zWiki-LF，并同时把查询转给 Z-AgentHub RAG。
- 本仓库定位：本仓库是 Z 系工具体系中的最高层应用；触发搜索时把搜索请求转给 ZSearch Studio，由 ZSearch Studio 按环境决定是否检索 zWiki-LF，并把查询转给 Z-AgentHub RAG；依赖底座 Z-AgentHub。

### 其他 Z 系工具仓库

- Z-Studio Desktop：https://github.com/PassByYou888/Z-Studio
- Z-AgentHub（含 RAG）：https://github.com/PassByYou888/Z-AgentHub
- ZSearch Studio：https://github.com/PassByYou888/ZSearch-Studio
- Z-MediaStudio：https://github.com/PassByYou888/Z-MediaStudio
- Z.ImLang Studio：https://github.com/PassByYou888/Z-ImLang
- zCaption Studio（zCaption-LF）：https://github.com/PassByYou888/zCaption-LF
- zWiki-LF：https://github.com/PassByYou888/zWiki-LF
- zFileTunnel-LF：https://github.com/PassByYou888/zFileTunnel-LF
- Z-Snap：https://github.com/PassByYou888/Z-Snap
- zSDCPP-LF（zSDStudio）：https://github.com/PassByYou888/zSDCPP-LF
- zShell（远程执行工作室）：https://github.com/PassByYou888/zShell

## Token 用量与代码统计

- 技术体系：单进程原生桌面客户端（LCL），自绘 UI + 工作线程网络请求 + 后台线程进程托管 + 本地 JSON/INI 持久化，不引入 ORM、WebView 或额外 Pascal 库。
- 代码量：`src/` 共 20 个文件（15 个 `.pas` + 1 个 `.lpr` + 3 个 `.lfm` + 生成的 `.lpi`，另有图标 `.rc/.res`），合计约 15,935 行；最大单文件为主窗体 `ZAgentChat.Main.pas`（约 6,768 行）。配套 `runtime_files/` 2 个文件、`tools/` 3 个脚本（含图标生成）、`installer/` 1 个 Inno 脚本、`assets/` 图标源文件。
- Token 用量（假设性估算）：按源码总字符数 ÷ 3 粗估，整仓源码约 12.5 万 tokens；加上文档与截图说明，一次完整阅读约 15 万 tokens。
- AI 重生成成本（假设性估算）：若以通用云端大模型按“输入 15 万 tokens、输出 12 万 tokens”一次性重新生成同等规模代码，按每百万 tokens 输入 3 美元、输出 15 美元的假设价，单次约 2.25 美元；实际成本随模型定价、迭代轮次与调试返工量变化。人工从零重写同等功能（双缓冲自绘 UI、附件解析、SSE 客户端、Markdown 渲染、运行时托管、模型下载器、安装程序）按 6–10 个工作日估算。

## Demo 截图

以下截图由程序内置 `--demo-shot` 在真实 LCL 窗口中渲染客户区后截取，演示数据为内存构造的示例会话与演示知识库，不含真实用户内容。

浅色主题：自绘导航 Rail、上下文侧栏、会话卡片、用户气泡内图片与文件卡、助手卡片（含知识库引用徽章）、Markdown 代码块与输入坞。

![浅色主题演示](docs/screenshots/zagentchat_light.png)

深色主题：同一演示会话在深色配色下的完整界面。

![深色主题演示](docs/screenshots/zagentchat_dark.png)

空状态：Launchpad 标题、能力 ribbon、大拖放区、四张建议卡片与快捷键提示。

![空状态演示](docs/screenshots/zagentchat_empty.png)

## 关于作者 / About the author

老张（Lao Zhang），QQ：600585

GitHub：<https://github.com/PassByYou888>