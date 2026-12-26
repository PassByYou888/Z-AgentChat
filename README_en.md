# Z-AgentChat

Z-AgentChat is a **ready-to-use desktop AI chat tool** written in **Lazarus + Free Pascal (LCL)**. After installation, launching the app automatically starts a bundled **Z-AgentHub agent runtime** and a local model server — no manual environment setup, command line, or model path configuration is needed. Everyday chat, image understanding, and agent tool calling all happen in one native window.

- Version: **2.0.0** (automated runtime + model center + Windows installer)
- Language / framework: Object Pascal (Lazarus / FPC 3.2.2, LCL)
- UI: paired `.lfm` form files + `.pas` code, native LCL controls with a custom-drawn chat area
- Backend: bundled Z-AgentHub relay (OpenAI-compatible `/v1/models`, `/v1/chat/completions`) with an MCP agent tool loop
- Storage: local JSON / INI files only, no database, no telemetry
- License: MIT (see `LICENSE`)

## Zero-config first launch

1. Start `zagentchat.exe`. The app first probes the configured gateway URL.
2. If no gateway is running, it locates the bundled Python, Z-AgentHub and llama.cpp under `runtime\` next to the executable.
3. If no local model exists, it automatically downloads the default lightweight **Qwen3 0.6B (~610 MB)** into `data\models`. You can also pre-download models or use your own GGUF files from the Model Center.
4. It starts `llama-server` (local inference, port 18080), waits until ready, then starts the bundled Z-AgentHub gateway (default port 19100) with MCP tools registered.
5. A progress card is shown on the empty state; once ready, just type and chat. On exit the app cleanly terminates the `llama-server` and gateway processes it started.

## Features

- **Bundled agent runtime**: launches the Z-AgentHub relay + HubRuntime automatically; verified 28 MCP tools registered (`web_search`, `ai_search`, `fetch_page`, `calculate`, `get_current_time`, `read_text_file`, `spawn_subagent`, `run_workflow`, ...). The top-bar **Agent** chip toggles the tool loop.
- **Model Center**: catalog of 6 GGUF models (Qwen3 0.6B / 1.7B / 4B / 4B-2507 / 8B and the vision model Qwen3-VL 4B), progress + cancel download, local model scanning, one-click switch, delete, open folder; ModelScope primary + hf-mirror fallback.
- **Model sources**: local GGUF via `llama-server`, external local OpenAI-compatible service (e.g. LM Studio at `http://127.0.0.1:1234/v1`), DeepSeek account, OpenAI account. Only configured providers are exposed on `/v1/models`.
- **Image input**: `+ Image` button or Ctrl+V paste (up to 4 images), sent as data URLs to vision-capable models (marked on the model chip).
- **Streaming + Markdown**: SSE incremental parsing, stop generation, copy answer, non-streaming fallback; headings, bold, code blocks with language labels, lists, quotes and links.
- **Sessions**: sidebar list with create / switch / delete, automatic titles, persisted across restarts.
- **Light / dark themes**: one-click toggle, fully unified palette across the custom-drawn window.
- **Settings dialog**: gateway, API key, default model, connection test, automation toggles (auto start / agent mode / auto download default model / use external local service), external local URL, DeepSeek / OpenAI keys, models and base URLs, history limit, timeout, theme, system prompt. Saving restarts managed runtime processes when needed.
- **CLI modes**: `--smoke` (84 offline checks), `--ask`, `--list-models`, `--models`, `--download-model=<id>`, `--runtime-status`, `--demo-shot`.

## Install (Windows x64)

1. Download `ZAgentChat-Setup-2.0.0.exe` from GitHub Releases or the zpascal.net project page and run the wizard. It installs per-user to `%LOCALAPPDATA%\Programs\Z-AgentChat` (no admin rights required).
2. Keep "Launch Z-AgentChat" checked or start it from the Start menu. The first run prepares the runtime and default model automatically (about 610 MB download; later starts take seconds).
3. Type in the input box: `Enter` sends, `Shift+Enter` inserts a newline. For images click `+ Image` and switch to a model marked as vision (e.g. Qwen3-VL 4B).
4. To use cloud models, open Settings and fill in your DeepSeek or OpenAI API key (optional model / base URL), save, then pick the model from the top-bar model chip.

Links:

- GitHub Releases: <https://github.com/PassByYou888/Z-AgentChat/releases/latest>
- Gitee releases: <https://gitee.com/passbyyou888/z-agentchat/releases>
- Project page: <https://zpascal.net/z-agentchat.html>

## Screenshots

Light theme (1220×820, real client-area capture with demo data):

![Z-AgentChat light theme](docs/screenshots/zagentchat_light.png)

Dark theme (same demo session):

![Z-AgentChat dark theme](docs/screenshots/zagentchat_dark.png)

## Architecture

```mermaid
flowchart LR
    GUI["LCL UI: Main / Settings / ModelCenter / Theme / Markdown"]
    Core["Core: Types / Store / Api / Runtime / Models / Cli"]
    Llama["llama-server.exe :18080"]
    Relay["Z-AgentHub relay_server.py :19100"]
    Disk[("data: settings.ini / sessions / models / logs")]
    GUI --> Core
    Core == start / stop ==> Llama
    Core == start / stop ==> Relay
    Core == HTTP SSE ==> Relay
    Relay == OpenAI-compatible ==> Llama
    Core --> Disk
```

- `ZAgentChat.Runtime` discovers `<exe>\runtime\` (or `bin\runtime` in development), writes `run_llama.cmd` / `run_relay.cmd` launchers, tracks PIDs, probes ports and kills managed processes on exit.
- `ZAgentChat.Models` keeps the GGUF catalog, runs the bundled Python downloader (`zagentchat_dl.py`, line protocol `PROGRESS / DONE / ERROR`), and implements `TModelDownloader`, `TLlamaStartThread` and `TBootstrapThread`.
- `BuildChatRequestJSON` sends `z_agenthub_mcp: true`, `z_agenthub_agent_loop: true`, `z_agenthub_max_steps` in agent mode, and `z_agenthub_mcp: false` otherwise.

## Build from source (Windows)

Requirements: Windows x64, Lazarus / FPC 3.2.2 (LCL, FCL), optional PascalMake (`pmmake`).

```powershell
pmmake pmmake.pms --build --mode=Release --rebuild
# output: bin/zagentchat.exe
```

Development runtime goes into `bin/runtime/` (not committed to the source repository): `python/` (Python 3.12.7 embeddable), `Z-AgentHub/src/` + `z_agenthub.json`, `llama/` (llama.cpp `b13718` Windows CPU x64), and `zagentchat_dl.py` from `runtime_files/`.

## Build the installer

```powershell
pwsh -File tools\stage_runtime.ps1
pwsh -File tools\build_installer.ps1 -Iscc "ISCC.exe" -PortableZip
# outputs: Temp\release\ZAgentChat-Setup-2.0.0.exe
#          Temp\release\zagentchat-win64-v2.0.0-portable.zip
```

The installer is per-user (`PrivilegesRequired=lowest`); file list lives in `installer\ZAgentChat.iss`.

## Command line

- No arguments: launch the GUI (auto bootstrap).
- `--ask="question"` with optional `--image=path`, `--model=id`, `--out=file`, `--stream=0`, `--timeout=sec`, `--base-url=URL`.
- `--list-models [--out=file]`: list gateway models and vision flags.
- `--models`: list the built-in GGUF catalog.
- `--download-model=<id>`: download a catalog model into `data\models`.
- `--runtime-status`: show bundled runtime component status and local models.
- `--smoke`: offline self test (84 checks).
- `--demo-shot=out.png --theme=light|dark`: render demo screenshot.
- `--version` / `--help`.

## Data layout

- `data/settings.ini`: `base_url`, `api_key`, `model`, `theme`, `system_prompt`, `history_limit`, `timeout_sec`, plus v2 keys `auto_start`, `agent_mode`, `auto_download_model`, `local_model_file`, `llama_port`, `llama_context`, `use_external_local`, `external_local_url`, `models_dir`, `deepseek_key`, `deepseek_model`, `openai_key`, `openai_base`, `openai_model`.
- `data/sessions/<id>.json`: one JSON file per session.
- `data/models/*.gguf`: local models.
- `data/logs/`: `relay.log`, `llama-server.log`, launcher scripts and PID files.

## Platform compatibility

- **Windows x64 + FPC 3.2.2**: fully verified for v2.0 — auto bootstrap with bundled llama-server and Z-AgentHub relay, real local chat, agent MCP tool call, model download, clean shutdown, and installer build/install flow; `--smoke` 84/84.
- **Linux x86_64**: v1.0 was compiled with FPC and captured under Xvfb; the v2.0 runtime supervisor and installer flow are **not yet verified on Linux**. Only Windows is supported for v2.0.

## Third-party components and license notes

1. All code under `src/`, `.lfm` forms, `pmmake.pms`, `runtime_files/`, `tools/`, `installer/`, docs and screenshots are original and released under MIT. The source repository contains no third-party binaries or model weights.
2. Third-party runtime components bundled **in the installer only** (not in the source repository): Python 3.12.7 embeddable (PSF License), llama.cpp `b13718` Windows CPU x64 binaries (MIT), and the Z-AgentHub runtime snapshot (the author's own MIT Z-series project).
3. Model weights are not bundled; catalog GGUF models (Qwen3 series, Apache-2.0) are downloaded on demand from ModelScope / Hugging Face into the user's `data\models`.
4. Privacy: conversations only go to the endpoint configured by the user; no telemetry. Cloud API keys stay in local `data\settings.ini` and are passed to the bundled gateway process via environment variables.
5. Output of language models may be inaccurate; nothing here is professional advice.

## Known limits

- Windows x64 installer only; v2 runtime supervision on Linux is untested.
- The bundled inference uses the llama.cpp CPU build; no automatic GPU backend selection. Models above 4B are slow on CPU only.
- Agent tool use depends on the model; 0.6B is for demos and light Q&A, use 4B+ or a cloud account for complex tasks.
- No voice, file attachments, multi-window or tray icon yet; very large images are not compressed.
- The installer is not code-signed, so Windows SmartScreen may warn on first run.

## Documentation

- `docs/architecture.md`, `docs/UI_DESIGN.md`, `docs/verification.md`
- `PLATFORM_COMPATIBILITY.md`, `THIRD_PARTY_NOTICES.md`, `llms.txt`

## Dependencies

- Build time: Free Pascal 3.2.2 (RTL/FCL: `fphttpclient`, `fpjson`, `Process`, `Classes`, `SysUtils`, `Windows`), Lazarus LCL, optional PascalMake, Inno Setup 7 for the installer.
- Runtime (bundled by installer): `zagentchat.exe`, embedded Python 3.12.7, Z-AgentHub runtime, llama.cpp `llama-server.exe`, model downloader script. No extra system dependencies beyond Windows 10/11 x64.

## Token usage and code statistics

- Source: `src/` has 17 files (13 `.pas` + 1 `.lpr` + 3 `.lfm`), 9,762 lines, about 298k characters / 291 KB; the largest file is `ZAgentChat.Main.pas` (~3,175 lines). Plus 2 files in `runtime_files/`, 2 build scripts in `tools/`, 1 Inno script in `installer/`.
- Token estimate: source code alone is roughly 100k tokens (characters ÷ 3); a full read including docs and screenshots is about 120k tokens.
- Regeneration cost estimate: assuming $3/M input and $15/M output tokens, a one-shot regeneration (120k in, 100k out) is about $1.9. A human rewrite of the same feature set (custom UI, SSE client, Markdown layout, runtime supervisor, model downloader, installer) is estimated at 5–8 working days.

## Demo screenshots

Captured by the built-in `--demo-shot` from a real LCL window client area; the demo session is constructed in memory and contains no real user data.

Light theme:

![Light theme demo](docs/screenshots/zagentchat_light.png)

Dark theme:

![Dark theme demo](docs/screenshots/zagentchat_dark.png)

## About the author

Lao Zhang, QQ: 600585

GitHub: <https://github.com/PassByYou888>