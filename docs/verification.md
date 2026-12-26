# 验证记录

所有结果均为本版本（v1.0.0）实测，未实测项如实列为未覆盖。

## 一、Windows x64（Lazarus / FPC 3.2.2）

- 工程预检：`pmmake pmmake.pms --dry-run` 退出码 0，`failed=0 warnings=0`。
- 发布构建：`pmmake pmmake.pms --build --mode=Release --rebuild` 退出码 0，`builds=1 buildfailed=0`，产出 GUI 子系统可执行文件 `bin/zagentchat.exe`。
- 离线自测：`bin\zagentchat.exe --smoke` 退出码 0，`checks=53 failed=0`。覆盖：UTF-8 截断/长度、Base64 往返、data URL 解析与 MIME 识别、会话保存/加载往返（含图片与模型字段）、地址归一与端点拼接、SSE 增量解析（分片、多行、`[DONE]`）、请求 JSON 构造（系统提示词、历史截断、图片数组）、错误提取、Markdown 行内解析、UTF-8 `CompareText` 守卫（含空操作数与头名称比较）。
- 真实网关联调（OpenAI 兼容 Z-AgentHub 中转网关）：
  - 文本流式：`--ask="用一句话回答：1+1等于几？" --model=local/qwen3-4b-instruct-2507` → 输出“1+1等于2。”，退出码 0。
  - 文本非流式：`--ask="你好" --stream=0` → 输出问候，退出码 0。
  - 图片识别：`--ask="这张截图里是哪个软件？用一句话说明。" --image=<浅色主题截图> --model=local/qwen3-vl-4b-instruct` → 识别出 Z-AgentChat 界面，退出码 0。
  - 模型列表：`--list-models` → 列出 8 个模型，其中 2 个视觉模型被正确标记为识图，退出码 0。
- 界面：`--demo-shot=docs\screenshots\zagentchat_light.png --theme=light` 与 `--demo-shot=docs\screenshots\zagentchat_dark.png --theme=dark` 退出码 0，生成 1220×820 PNG（约 42 KB），两张均已目检：浅/深色统一、侧栏 5 条会话带“4 条消息 · 时间”、选中态左侧强调条、顶栏模型胶囊、用户与助手气泡、Markdown 代码块、脚注、输入区（+图片、提示文字、发送按钮）均正常。

## 二、Linux x86_64（FPC 3.2.2 / LCL 4.2 gtk2）

- 构建命令：`fpc -B -O2 -dLCL -dLCLgtk2 -Fusrc -Fu<lcl units> -Fu<lcl gtk2 units> -Fu<lazutils units> -FUunits -oout/zagentchat src/zagentchat.lpr`。
- 首次构建发现 `VK_ESCAPE`/`VK_RETURN` 未定义（Windows 下由条件单元间接引入）。修复：`ZAgentChat.Main.pas` 的 `uses` 增加跨平台单元 `LCLType`，Windows 重新构建并通过；Linux 全工程编译通过，产出 ELF 64 位可执行文件。
- 运行：`--smoke` → `checks=53 failed=0`，退出码 0；`--version` → `Z-AgentChat 1.0.0`。
- 界面：无头虚拟显示下 `xvfb-run -a ./zagentchat --demo-shot=<png> --theme=light` 退出码 0，产出 1220×820 截图，目检确认布局与绘制正常（字体与 Windows 略有差异）。未做真实桌面交互测试。

## 三、验证方法说明

- GUI 进程启动与退出用重定向标准输出/错误并等待退出的方式执行，避免终端句柄残留。
- 自测 `--smoke` 不访问网络，可在无网关环境下运行。
- 真实网关联调用本机网关进程（OpenAI 兼容路径 `/v1/models`、`/v1/chat/completions`），模型为参数量较小的本地文本/视觉模型。

## 四、未覆盖边界

- 未做高 DPI / 多显示器 / 不同窗口管理器与系统主题的界面回归。
- 未做超大图片（接近网关请求上限）、超长对话（数百轮）与并发多会话压测。
- 未在 Linux 重跑真实网关联调；未验证 macOS、FreeBSD、ARM 与 Delphi。