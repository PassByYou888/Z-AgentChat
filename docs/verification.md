# 验证记录（v2.0.0）

所有结果均为本版本在本地 Windows x64（CPU 环境，FPC 3.2.2 / Lazarus LCL，PowerShell 7）上的实测；命令中的路径均为相对仓库根目录。未实测项如实列为未覆盖。测试使用独立网关端口 19110 / 19120 与内置 llama 端口 18080，未触碰本机已有的 19100 与 1234 端口服务。

## 1. 构建

```powershell
pmmake pmmake.pms --build --mode=Release --rebuild
```

结果：`build ok (lpi, mode Release): ZAgentChat`，`projects=1 ... failed=0 warnings=0`，`builds=1 buildfailed=0`；产出 `bin/zagentchat.exe`。

## 2. 离线自测与命令行

```powershell
bin\zagentchat.exe --version
bin\zagentchat.exe --smoke
bin\zagentchat.exe --runtime-status
bin\zagentchat.exe --models
```

- `--version`：`Z-AgentChat 2.0.0`。
- `--smoke`：`SMOKE RESULT: checks=84 failed=0`，退出码 0。v2 新增检查覆盖：自动化默认值（AutoStart/AgentMode/AutoDownloadModel 为真、LlamaPort=18080、LlamaContext=8192、云端默认模型）、v2 设置字段往返（布尔、端口、DeepSeek/OpenAI Key、外部本地地址、模型目录）、智能体请求 JSON（`z_agenthub_mcp` / `z_agenthub_agent_loop` / `z_agenthub_max_steps` 开与关两组）、模型目录（6 项、默认 qwen3-0.6b、视觉模型查找、ModelScope/HF 镜像 URL）、本地/远程地址判断与端口解析、运行时目录探测。
- `--runtime-status`：`runtime dir : <仓库>/bin/runtime`，python / z_agenthub / llama / downloader 均为 yes，本地模型 0 个（下载前）。
- `--models`：列出 6 个目录模型，标注默认与体积。

## 3. 模型下载器实测

```powershell
bin\zagentchat.exe --download-model=qwen3-0.6b
```

- 结果：退出码 0；`bin\data\models\Qwen3-0.6B-Q8_0.gguf` 大小 639,446,688 字节，文件头为 `GGUF`，无残留 `.part` 文件。

## 4. 自动引导与真实对话实测

测试前置：`bin\data\settings.ini` 仅写入 `base_url=http://127.0.0.1:19110`，使用已下载的本地模型，不登录任何云账号。

- 启动图形进程约 20 秒后：
  - 进程：`zagentchat.exe`、`llama-server.exe`（由程序拉起）存活；
  - `data\logs\` 生成 `run_llama.cmd`、`run_relay.cmd`、`llama.pid`、`relay.pid`、`llama-server.log`、`relay.log`；
  - `GET http://127.0.0.1:19110/v1/models` 返回 `local/qwen3-0.6b`（`configured=true`、`tools=true`、`mcp=true`、`vision_capable=false`）。
- `GET http://127.0.0.1:19110/v1/capabilities`：`mcp.connected=true`，注册工具 28 个（ai_search、calculate、cancel_orchestration_task、emit_hub_event、fetch_page、get_current_time、get_orchestration_task、get_plan、list_directory、list_hub_triggers、list_orchestration_tasks、list_subagents、list_workflows、memory_add、memory_search、read_text_file、resume_orchestration_task、run_due_triggers、run_workflow、search_feedback、search_history、search_plugins、search_text、site_search、spawn_subagent、update_plan、web_search、write_text_file）。
- 文本问答：`--ask="用一句话回答：1+1等于几？" --model=local/qwen3-0.6b --base-url=http://127.0.0.1:19110`，退出码 0，返回真实模型回答。
- 智能体工具调用：向 `http://127.0.0.1:19110/v1/chat/completions` POST `model=local/qwen3-0.6b, stream=false, z_agenthub_mcp=true, z_agenthub_agent_loop=true, z_agenthub_max_steps=4`，提问“请调用工具查询当前时间，然后告诉我现在几点。”：
  - 返回体 `choices[0].message.content` 为“当前中国标准时间是2026年12月26日15:48:48。”，`reasoning_content` 显示模型先调用 `get_current_time` 再回答；`z_agenthub.provider=local`。
- 关闭清理：对图形进程调用 `CloseMainWindow` 后，`zagentchat.exe` 退出，程序托管的 `llama-server.exe` 与 Z-AgentHub 网关进程同时结束，`relay.pid` / `llama.pid` 被清除；本机原有的 LM Studio 服务进程不受影响。

## 5. 界面截图

```powershell
cmd /c "bin\zagentchat.exe --demo-shot=docs\screenshots\zagentchat_light.png --theme=light & bin\zagentchat.exe --demo-shot=docs\screenshots\zagentchat_dark.png --theme=dark"
```

- 两张截图均为 1220×820 真实客户区，目检确认：顶栏“智能体”高亮胶囊与模型胶囊、侧栏“模型中心 · 1 个本地模型”入口、底部连接状态与模式文字、消息 Markdown 代码块、输入区均正常，浅色/深色配色统一。

## 6. 安装程序

```powershell
pwsh -File tools\build_installer.ps1 -Iscc "ISCC.exe" -PortableZip
```

- 装配体积：`dist\stage` 含 exe（约 3.1 MB）+ runtime（python 40.5 MB、llama 69.5 MB、Z-AgentHub 约 2 MB）+ 文档。
- 产出：单文件安装程序 `ZAgentChat-Setup-2.0.0.exe`（30,244,536 字节，约 28.8 MB）；便携包 `zagentchat-win64-v2.0.0-portable.zip`（47,848,249 字节，约 45.6 MB）。
- 静默安装验证：`/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /DIR=<测试目录> /TASKS=""`，Inno 日志 `Installation process succeeded`；安装目录共 119.4 MB，`zagentchat.exe`、`runtime\python\python.exe`、`runtime\llama\llama-server.exe`、`runtime\Z-AgentHub\src\relay_server.py`、`runtime\Z-AgentHub\z_agenthub.json`、`runtime\zagentchat_dl.py`、README、LICENSE、THIRD_PARTY_NOTICES 全部存在；开始菜单快捷方式与卸载程序 `unins000.exe` 生成成功。
- 安装版自动引导验证：将已下载的 Qwen3 0.6B 放入安装目录 `data\models`、设置 `base_url=http://127.0.0.1:19130` 后启动安装目录内的 `zagentchat.exe`，约 22 秒内自动拉起 `llama-server`（18080）与内置网关（19130）；`/v1/models` 返回 `local/qwen3-0.6b`，`/v1/capabilities` 返回 `mcp.connected=true`、28 个工具；`--ask="只回答两个字：你好"` 由安装版返回“你好”，退出码 0。
- 清理与卸载：正常关闭安装版窗口后 `zagentchat.exe` 退出且 18080 / 19130 端口释放；静默卸载退出码 0，安装目录与开始菜单项均已移除，本机其它服务不受影响。

## 7. 未覆盖项

- DeepSeek / OpenAI 真实云端调用（本机测试环境未提供可用 Key；设置往返、环境变量传递已通过离线检查与代码路径核对）。
- 模型中心取消下载、Qwen3-VL 4B 视觉模型双文件下载与真实读图。
- 设置与模型中心对话框的自动化 UI 点击脚本。
- Linux v2 编译与运行、多屏与高 DPI 缩放。