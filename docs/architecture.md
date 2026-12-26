# 架构说明

## 分层

```mermaid
flowchart TB
    LPR["zagentchat.lpr<br/>入口：控制台模式优先，否则启动 GUI"]
    CLI["ZAgentChat.Cli<br/>--smoke / --ask / --list-models / --demo-shot"]
    MAIN["ZAgentChat.Main<br/>主窗体：绘制、命中表、输入框、会话操作"]
    SET["ZAgentChat.Settings<br/>设置对话框"]
    API["ZAgentChat.Api<br/>HTTP 客户端、SSE 解析、模型列表"]
    STORE["ZAgentChat.Store<br/>设置与会话 JSON 读写"]
    TYPES["ZAgentChat.Types<br/>数据模型、UTF-8、Base64、data URL"]
    THEME["ZAgentChat.Theme<br/>调色板与绘制辅助"]
    MD["ZAgentChat.Markdown<br/>行内 Markdown 解析"]
    IO["ZAgentChat.ConsoleIO"]
    FIX["ZAgentChat.Utf8Fix"]

    LPR --> CLI
    LPR --> MAIN
    LPR --> IO
    LPR --> FIX
    CLI --> API
    CLI --> STORE
    CLI --> IO
    MAIN --> API
    MAIN --> STORE
    MAIN --> THEME
    MAIN --> MD
    MAIN --> SET
    MAIN --> IO
    SET --> STORE
    SET --> API
    SET --> THEME
    API --> TYPES
    STORE --> TYPES
    MD --> TYPES
    THEME --> TYPES
```

## 关键实现

### 入口与控制台分发（`zagentchat.lpr`、`ZAgentChat.Cli`）

- 程序为 GUI 子系统可执行文件；启动后先调用 `SetMultiByteConversionCodePage(CP_UTF8)` 安装 UTF-8 比较守卫（Windows），再解析命令行。
- 含 `--smoke`、`--ask`、`--list-models`、`--demo-shot`、`--version`、`--help` 任一参数时进入控制台分支，执行完直接 `Halt`，不打开主窗口；否则调用 `Application.Initialize` 并显示主窗体。
- 控制台输出由 `ZAgentChat.ConsoleIO` 提供：Windows 下用标准句柄直写 UTF-8 字节（必要时附着父进程控制台），非 Windows 直接写 `StdOut/StdErr`。

### 数据模型（`ZAgentChat.Types`）

- `TChatImage`：MIME、文件名、data URL，可转换为 `TPicture` 预览。
- `TChatMessage`：角色（user/assistant）、文本、时间戳（ISO 8601）、图片数组、模型名。
- `TChatSession`：Id、标题、创建/更新时间、消息列表。
- 工具函数：UTF-8 字符长度/截取/缩略、Base64 编解码、`DataURLFromFile`（按扩展名识别 PNG/JPEG/GIF/BMP 并提供 Image 不支持的兜底 MIME）、`MakeSessionTitle`。

### 本地存储（`ZAgentChat.Store`）

- 路径：`<exe 目录>/data/settings.ini` 与 `data/sessions/<id>.json`。
- 设置文件为 UTF-8 `key=value`，含转义处理；会话为 `fpjson` 生成的 JSON（带缩进），加载时容错缺省字段。
- 会话列表按更新时间倒序加载；删除会话即删除对应 JSON。

### 网关客户端（`ZAgentChat.Api`）

- 地址归一：`NormalizeBaseURL` 容忍 `host:port`、`/v1`、`/v1/chat/completions` 等写法；`ChatEndpoint`/`ModelsEndpoint` 拼接最终端点。
- 请求体：`BuildChatRequestJSON` 按历史条数截取上下文，拼系统提示词，图片以 `image_url` + data URL 放入 `content` 数组；流式时 `stream: true`。
- 流式：`TChatRequest` 线程使用 `fphttpclient`，请求体通过 `RequestBody` 流传入，响应体用自定义 `TSseStream` 逐块转发；`TSseParser` 增量解析 `data:` 行，提取 `choices[0].delta.content`，经 `Synchronize` 回调主线程；`[DONE]` 或流结束触发完成回调。
- 非流式：`ChatComplete` 取出 `choices[0].message.content`，失败时用 `ExtractApiError` / `FriendlyHttpError` 生成中文可读错误。
- 模型列表：`FetchModels` 解析 `data[].id`，并识别 `vision_capable`、`vision`、架构字段中是否声明视觉能力。

### Markdown 渲染（`ZAgentChat.Markdown`）

- 解析行内 **粗体**、*斜体*、`行内代码`、[链接](url) 等片段；块级由主窗体在消息排版阶段识别：标题、代码围栏（带语言标签）、无序/有序列表、引用、分隔线，其余为正文。
- 排版阶段计算每个绘制块的位置与高度（用于滚动范围与命中检测），绘制阶段按主题调色板输出。

### 平台适配（`ConsoleIO`、`Utf8Fix`、`lpr`）

- `Utf8Fix.InstallUtf8CompareTextGuard` 在 Windows 下包装 `widestringmanager.CompareTextAnsiStringProc`：空操作数直接返回，其余调用原实现并兜底纯 Pascal 比较，规避 LCL `UTF8CompareText` 触发的无效句柄错误。
- `lpr` 在 Unix 下声明 `cthreads`；Windows 专属代码（GDI 截图、剪贴板快捷键、自绘文本度量兼容处理）以 `{$IFDEF MSWINDOWS}` 隔离。

## 配置与数据流

```mermaid
sequenceDiagram
    participant U as 用户
    participant M as 主窗体
    participant S as Store
    participant A as Api
    participant G as 网关
    U->>M: 输入文字 / 添加图片 / Enter
    M->>S: 保存当前会话 JSON
    M->>A: 构造请求并启动流式线程
    A->>G: POST /v1/chat/completions (stream)
    G-->>A: SSE data: {...}
    A-->>M: Synchronize 增量文本
    M->>M: 重排并重绘消息区
    A-->>M: 完成（含模型名）
    M->>S: 保存助手消息
```