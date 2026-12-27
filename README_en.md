# Z-AgentChat

Z-AgentChat is a **ready-to-use desktop AI chat and knowledge workbench** written in **Lazarus + Free Pascal (LCL)**. After installation, launching the app automatically starts a bundled **Z-AgentHub agent runtime, local RAG knowledge base and local model server** — no manual environment setup, command line, or model path configuration is needed. Everyday chat, drag-and-drop code files, pasted screenshots, image understanding, agent tool calling and local knowledge retrieval all happen in one native window.

- Version: **3.4.2** (bundled gateway voice MCP presets + Z Speech Studio voice bridge + local Studio auto-discovery and launch + Flux Workbench palette + RAG workspace + ZSearch Studio / local zWiki-LF auto-discovery)
- Language / framework: Object Pascal (Lazarus / FPC 3.2.2, LCL)
- UI: paired `.lfm` forms + `.pas` code; native controls with a double-buffered GDI custom-drawn main window
- Backend: bundled Z-AgentHub relay (OpenAI-compatible `/v1/models`, `/v1/chat/completions`), MCP agent tool loop and local RAG retrieval (`/v1/rag/status`, `/v1/rag/search`)
- Storage: local JSON / INI files only, no database, no telemetry
- License: MIT (see `LICENSE`)

## What's new in 3.4.2

- **Bundled gateway voice MCP presets**: `runtime_files/z_agenthub.json` now ships portable `ztts` / `zasr` stdio MCP entries (`${ZTTS_PYTHON}` / `${ZASR_PYTHON}` and `${ZTTS_STUDIO_HOME}` / `${ZASR_STUDIO_HOME}` placeholders). When Z-AgentChat starts its bundled Z-AgentHub gateway, it injects the discovered Studio directories and Python interpreters, so the self-started gateway exposes all 12 voice tools (4 TTS + 8 ASR) without relying on the external 19100 gateway.
- **Z-AgentHub stdio MCP environment expansion**: stdio MCP command, args, env values and cwd now expand `env:VAR`, `${VAR}` and `%VAR%` placeholders; an empty expanded command returns a structured error, and an empty cwd no longer triggers a Windows path error.

## What's new in 3.4.1

- **Local Studio auto-discovery and launch**: enabling the speaker or microphone chip, or clicking Open Studio in the voice settings dialog, now probes the configured local endpoint and, if it is down, locates zTTS-Studio / zASR-Studio on this machine (environment variables `ZTTS_STUDIO_HOME` / `ZASR_STUDIO_HOME`, sibling `ztts\` / `zasr\` folders, or repository sibling folders), picks a Python interpreter with FastAPI installed (`ZTTS_PYTHON` / `ZASR_PYTHON`, Studio venv, or PATH), launches `--serve --host 127.0.0.1 --port 8780/8781` hidden, waits for health, then continues with a clear status message. When no local Studio is found, the app explains how to start it manually or set the environment variables.
- **Self-healing diagnostics**: `--voice-test` now auto-starts a local Studio when the initial probe fails, then continues voice-list, playback and dictation capture checks; `--smoke` grows to **128** offline checks (including env-based local Studio discovery).

## What's new in 3.4

- **Z Speech Studio voice bridge**: the composer now has stateful speaker and microphone chips. With speech enabled, streamed assistant replies are split into sentences on the fly, sent to a local **zTTS-Studio** (`POST /api/speak`) and played sequentially; code fences are muted and Markdown is cleaned before speaking. With dictation enabled, Z-AgentChat watches **zASR-Studio** focus deliveries (`GET /api/focus/deliveries`, target `agentchat`) and inserts corrected final text into the input box. No Windows keyboard hooks are installed or used.
- **Voice bridge settings** (separate `.lfm + .pas` dialog): configure TTS/ASR URLs, engine, speed, voice (refresh SAPI and cloned voices from zTTS-Studio), auto-speak, auto-listen, focus target, connection checks and one-click Studio launch; persisted in `settings.ini`.
- **Diagnostics**: `--voice-test[=seconds] [--out=file]` checks both services, the voice list, real playback and focus delivery capture; `--smoke` now runs **127** offline checks; `--demo-shot --demo-voice` captures the voice settings dialog.
- **Fixes**: command palette scrolls the visible window when more than 9 entries exist; the Theme palette is refreshed to Flux Workbench (cool mist light / midnight dark with indigo accents).

## What's new in 3.2

- **Selectable installer components**: `ZAgentChat-Setup-3.2.0.exe` offers Full (Chat + optional ZSearch Studio), Lite (Chat only; auto-discovers an installed ZSearch) and Custom setups. ZSearch Studio remains a standalone product with its own installer.
- **Auto-discovery with text-only fallback**: at startup and before search, Z-AgentChat probes for ZSearch Studio (sibling `zsearch\app\zsearch.exe`, `ZSEARCH_EXE`, uninstall registry). If found it enables deep web search; if not it falls back cleanly to text chat.
- **Unified experience with ZSearch Studio 1.4**: shared Ember & Slate visual language, dedicated brand icons and matching installers; when ZSearch runs in rule-only mode, Z-AgentChat explains that AI search is unavailable instead of fabricating sources.
- **Retained capabilities**: Auto/Always/Off web-search modes, `--search-probe` diagnostics and 128 offline `--smoke` checks.

## What's new in 3.0

- **Ember & Slate UI system**: 70px dark activity rail, 272px context sidebar, 68px top bar, centered max-900px main column and an 18px rounded composer; warm-paper light theme and warm-black dark theme share one layout and state vocabulary. Full design notes live in `docs/UI_DESIGN.md`.
- **Rebuilt chat experience**: ink user bubbles, assistant cards (brand avatar, model chip, streaming hint, Markdown/code blocks, RAG citation badge, copy/regenerate), empty-state Launchpad with a three-step boot progress card; the message viewport clips strictly below the top bar.
- **Knowledge workspace (RAG)**: sidebar document management (import, list, delete, refresh) and a retrieval desk (status pill, three stat tiles for corpus/embedding/converter, search card, sample queries, hit cards with score and source). Converts and indexes PDF, Word, Markdown, TXT, HTML, Excel, PPTX, JSON locally.
- **Automatic RAG citations in chat**: the top-bar Knowledge toggle is on by default; each send fetches TopK snippets from `/v1/rag/search`, injects them into the latest user message and shows `Referenced knowledge · <title>` on the answer card. Clicking a search hit copies its source citation.
- **Command palette (Ctrl K)**: new chat, switch to knowledge, import documents, open Model Center/Settings, toggle Agent/Knowledge, switch theme, plus keyword search over session titles.
- **Dedicated app icon**: multi-size `assets/zagentchat.ico` (16–256) and a 1024px master, embedded in the exe resource, window icon, installer, shortcuts and uninstall entry.
- **One-click installer**: `ZAgentChat-Setup-3.1.0.exe` bundles Python 3.12, Z-AgentHub (including RAG and `rag_cli.py`), llama.cpp and the model downloader; local RAG is enabled by default and starts with the gateway and model server.
- **All 2.1 capabilities retained**: drag/drop/paste/select files and images, LingoFuse extension whitelist, streaming chat and Markdown, session management, Model Center, DeepSeek/OpenAI accounts and 97 offline self-test checks.

## Zero-config first launch

1. Start `zagentchat.exe`. The app first probes the configured gateway URL.
2. If no gateway is running, it locates the bundled Python, Z-AgentHub and llama.cpp under `runtime\` next to the executable.
3. If no local model exists, it automatically downloads the default lightweight **Qwen3 0.6B (~610 MB)** into `data\models`. You can also pre-download models or use your own GGUF files from the Model Center.
4. It starts `llama-server` (local inference, port 18080), waits until ready, then starts the bundled Z-AgentHub gateway (default port 19100) with MCP tools and local RAG enabled (index stored in `data\rag`).
5. A progress card is shown on the empty state; once ready, just type and chat, or open Knowledge to import documents for automatic citation in chat. On exit the app cleanly terminates the `llama-server` and gateway processes it started.

## Features

- **Multi-file and image attachments**: drag files in, paste screenshots, or use multi-select dialogs; up to 4 images and 8 text/code files; unsupported types are summarised in a toast, folders/oversized/binary files report a reason.
- **Knowledge base and RAG citations**: dedicated knowledge workspace for importing, searching, citing and deleting documents; chat injects retrieved snippets and shows a citation badge; the JSON index lives in local `data/rag`.
- **Command palette**: `Ctrl K` runs common actions and filters session titles instantly.
- **Bundled agent runtime**: launches the Z-AgentHub relay + HubRuntime automatically; verified 28 MCP tools registered (`web_search`, `ai_search`, `fetch_page`, `calculate`, `get_current_time`, `read_text_file`, `spawn_subagent`, `run_workflow`, ...). The top-bar **Agent** chip toggles the tool loop.
- **Model Center**: catalog of 6 GGUF models (Qwen3 0.6B / 1.7B / 4B / 4B-2507 / 8B and the vision model Qwen3-VL 4B), progress + cancel download, local model scanning, one-click switch, delete, open folder; ModelScope primary + hf-mirror fallback.
- **Model sources**: local GGUF via `llama-server`, external local OpenAI-compatible service (e.g. LM Studio at `http://127.0.0.1:1234/v1`), DeepSeek account, OpenAI account. Only configured providers are exposed on `/v1/models`.
- **Image input**: drag images, `+ Image` or `Ctrl+V` paste (up to 4 images), sent as data URLs to vision-capable models (marked “vision” on the model chip).
- **Streaming + Markdown**: SSE incremental parsing, stop generation, copy answer, regenerate, error retry, non-streaming fallback; headings, bold, code blocks with language labels + copy code, lists, quotes and links.
- **Sessions**: sidebar list, search filter, create / switch / hover delete, automatic titles from the first message or attachment, restored with attachments after restart.
- **Light / dark themes**: Ember & Slate semantic palette (warm paper / warm black with ember orange), one-click toggle across the custom-drawn window.
- **Settings dialog**: gateway, API key, default model, connection test, automation toggles (auto start / agent mode / auto download default model / use external local service), external local URL, DeepSeek / OpenAI keys, models and base URLs, history limit, timeout, theme, system prompt.
- **Voice bridge**: composer speaker chip streams replies to zTTS-Studio sentence by sentence; microphone chip receives zASR-Studio focus deliveries into the input box; settings dialog provides URLs, voice, engine, speed, target and connection checks.
- **CLI modes**: `--smoke` (128 offline checks), `--ask`, `--list-models`, `--models`, `--download-model=<id>`, `--runtime-status`, `--voice-test`, `--demo-shot` (with `--demo-empty`, `--demo-kb`, `--demo-cmd`, `--demo-voice`).

## Attachment whitelist

Curated from real language projects in LingoFuse, implemented in `src/ZAgentChat.Files.pas`:

- **Code**: `.pas .pp .dpr .lpr .lfm .dfm .fmx .py .js .ts .tsx .jsx .c .h .cpp .hpp .cc .cs .java .kt .go .rs .swift .rb .php .lua .sh .ps1 .sql .html .css .scss .vue .svelte .dart .zig .nim .jl .r .f90 .asm .s .vhd .v .sv` and more (112 extensions).
- **Data**: `.json .jsonl .yaml .yml .xml .csv .tsv .toml .ini .cfg .log .ndjson` and more (23 extensions).
- **Docs**: `.md .markdown .txt .rst .adoc .tex .org` and more (13 extensions).
- **Config / project**: `.gitignore .gitattributes .editorconfig .env .pms .dpi .cfg .conf .properties .gradle .cmake` plus `Makefile`, `Dockerfile`, `CMakeLists.txt`, `package.json`, `Cargo.toml`, ... (34 extensions + 18 special names).
- **Images**: `.png .jpg .jpeg .gif .webp .bmp` go through the vision model path.

Text/code files: first 256 KB read, 16 MB limit, strict UTF-8 with GBK fallback, binary files rejected, truncation at 32,000 chars. The file dialog offers “Supported files”, “Images” and “All files” filters.

## Install (Windows x64)

1. Download `ZAgentChat-Setup-3.1.0.exe` from GitHub Releases, Gitee Releases or the zpascal.net project page and run the wizard. It installs per-user to `%LOCALAPPDATA%\Programs\Z-AgentChat` (no admin rights required).
2. Keep “Launch Z-AgentChat” checked or start it from the Start menu. The first run prepares the runtime and default model automatically (about 610 MB download; later starts take seconds).
3. Type in the input box: `Enter` sends, `Shift+Enter` inserts a newline. Drag code/config files or paste screenshots with `Ctrl+V`; attachments appear above the input box. For images switch to a model marked as vision (e.g. Qwen3-VL 4B). Switch to Knowledge on the rail to import documents; press `Ctrl K` for the command palette.
4. To use cloud models, open Settings and fill in your DeepSeek or OpenAI API key (optional model / base URL), save, then pick the model from the top-bar model chip.

Links:

- GitHub Releases: <https://github.com/PassByYou888/Z-AgentChat/releases/latest>
- Gitee releases: <https://gitee.com/passbyyou888/z-agentchat/releases>
- Project page: <https://zpascal.net/project.html?id=z-agentchat>

## Screenshots

Light theme (1220×820 real client-area capture: image + `sample.py` file card + code block + RAG citation badge):

![Z-AgentChat light theme](docs/screenshots/zagentchat_light.png)

Dark theme (same demo session):

![Z-AgentChat dark theme](docs/screenshots/zagentchat_dark.png)

### Voice bridge settings

![Voice bridge settings light](docs/screenshots/zagentchat_voice_light.png)

![Voice bridge settings dark](docs/screenshots/zagentchat_voice_dark.png)

Empty-state Launchpad (`--demo-empty`):

![Z-AgentChat empty state](docs/screenshots/zagentchat_empty.png)

Knowledge workspace (`--demo-kb`):

![Z-AgentChat knowledge workspace](docs/screenshots/zagentchat_knowledge.png)

Knowledge workspace in dark theme:

![Z-AgentChat knowledge workspace dark](docs/screenshots/zagentchat_knowledge_dark.png)

Command palette (`--demo-cmd`):

![Z-AgentChat command palette](docs/screenshots/zagentchat_command.png)

## Architecture

```mermaid
flowchart LR
    GUI["LCL UI: Main / Settings / ModelCenter / Theme / Markdown"]
    Core["Core: Types / Files / Store / Api / Rag / Runtime / Models / Cli"]
    Llama["llama-server.exe :18080"]
    Relay["Z-AgentHub relay_server.py :19100 (MCP + RAG)"]
    Disk[("data: settings.ini / sessions / models / rag / logs")]
    GUI --> Core
    Core == start / stop ==> Llama
    Core == start / stop ==> Relay
    Core == HTTP SSE ==> Relay
    Relay == OpenAI-compatible ==> Llama
    Core --> Disk
```

- `ZAgentChat.Runtime` discovers `<exe>\runtime\` (or `bin\runtime` in development), writes `run_llama.cmd` / `run_relay.cmd` launchers, tracks PIDs, probes ports and kills managed processes on exit.
- `ZAgentChat.Models` keeps the GGUF catalog, runs the bundled Python downloader (`zagentchat_dl.py`, line protocol `PROGRESS / DONE / ERROR`), and implements `TModelDownloader`, `TLlamaStartThread` and `TBootstrapThread`.
- `ZAgentChat.Files` classifies extensions, reads/transcodes/truncates text files, detects languages, formats badges and builds dialog filters. `ZAgentChat.Api.BuildUserContentText` injects attachments into the user message within a ~90,000-byte budget.
- `ZAgentChat.Rag` handles RAG background jobs: status/search over gateway HTTP, document listing, conversion/ingest/delete via the bundled `rag_cli.py`, and builds the cited context injected into the latest user message.
- `BuildChatRequestJSON` sends `z_agenthub_mcp: true`, `z_agenthub_agent_loop: true`, `z_agenthub_max_steps` in agent mode, and `z_agenthub_mcp: false` otherwise.

## Build from source (Windows)

Requirements: Windows x64, Lazarus / FPC 3.2.2 (LCL, FCL), optional PascalMake (`pmmake`).

```powershell
pmmake pmmake.pms --build --mode=Release --rebuild
# or directly
cd src; lazbuild --bm=Release zagentchat.lpi
# output: bin/zagentchat.exe
```

Development runtime goes into `bin/runtime/` (not committed to the source repository): `python/` (Python 3.12.7 embeddable), `Z-AgentHub/src/` + `z_agenthub.json`, `llama/` (llama.cpp `b13718` Windows CPU x64), and `zagentchat_dl.py` from `runtime_files/`.

## Build the installer

```powershell
pwsh -File tools\stage_runtime.ps1
pwsh -File tools\build_installer.ps1 -Iscc "ISCC.exe" -PortableZip
# outputs: Temp\release\ZAgentChat-Setup-3.1.0.exe
#          Temp\release\zagentchat-win64-v3.1.0-portable.zip
```

The installer is per-user (`PrivilegesRequired=lowest`); file list lives in `installer\ZAgentChat.iss`.

## Command line

- No arguments: launch the GUI (auto bootstrap).
- `--ask="question"` with optional `--image=path`, `--model=id`, `--out=file`, `--stream=0`, `--timeout=sec`, `--base-url=URL`.
- `--list-models [--out=file]`: list gateway models and vision flags.
- `--models`: list the built-in GGUF catalog.
- `--download-model=<id>`: download a catalog model into `data\models`.
- `--runtime-status`: show bundled runtime component status and local models.
- `--smoke`: offline self test (128 checks).
- `--voice-test[=seconds] [--out=file]`: probe zTTS-Studio / zASR-Studio, list voices, play a test sentence and watch focus deliveries.
- `--search-probe="question" [--mode=auto|always|off] [--timeout=sec]`: run the real ZSearch linkage diagnostics.
- `--demo-shot=out.png --theme=light|dark [--demo-empty]`: render demo screenshot.
- `--version` / `--help`.

## Data layout

- `data/settings.ini`: `base_url`, `api_key`, `model`, `theme`, `system_prompt`, `history_limit`, `timeout_sec`, plus v2 keys `auto_start`, `agent_mode`, `auto_download_model`, `local_model_file`, `llama_port`, `llama_context`, `use_external_local`, `external_local_url`, `models_dir`, `deepseek_key`, `deepseek_model`, `openai_key`, `openai_base`, `openai_model`.
- `data/sessions/<id>.json`: one JSON file per session; messages may contain `images` and `files` (`name/ext/lang/size/truncated/content`).
- `data/models/*.gguf`: local models.
- `data/logs/`: `relay.log`, `llama-server.log`, launcher scripts and PID files.

## Platform compatibility

- **Windows x64 + FPC 3.2.2**: v3.1 verified with Release build, `--smoke` 128/128, live local-model search linkage and GUI citation badge; v2.1/v3.0 records still apply, real text and vision Q&A through a local gateway, three real client-area screenshots and installer build. v2.0 verified auto bootstrap, real local chat, agent MCP tool call, model download, clean shutdown and install/uninstall.
- **Linux x86_64**: v1.0 was compiled with FPC and captured under Xvfb; the v2 runtime supervisor and installer flow are **not yet verified on Linux**. Only Windows is supported for v2.
- Automated click regression for drag/drop, paste and file dialogs is not scripted yet; only compile paths and offline checks are covered.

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
- No folder drop (files only), voice, multi-window or tray icon yet; very large images are not compressed.
- The installer is not code-signed, so Windows SmartScreen may warn on first run.

## Documentation

- `docs/architecture.md`, `docs/UI_DESIGN.md`, `docs/verification.md`
- `PLATFORM_COMPATIBILITY.md`, `THIRD_PARTY_NOTICES.md`, `llms.txt`

## Dependencies

- Build time: Free Pascal 3.2.2 (RTL/FCL: `fphttpclient`, `fpjson`, `Process`, `Classes`, `SysUtils`, `Windows`, `ShellApi`), Lazarus LCL, optional PascalMake, Inno Setup 7 for the installer.
- Runtime (bundled by installer): `zagentchat.exe`, embedded Python 3.12.7, Z-AgentHub runtime, llama.cpp `llama-server.exe`, model downloader script. No extra system dependencies beyond Windows 10/11 x64.

## Z-Series Tool System and Repository Links

- Base of the tool system: Z-AgentHub (including the Z-AgentHub RAG information support subsystem).
- Tools that depend on Z-AgentHub: Z-AgentHub RAG, Z-AgentChat, ZSearch Studio, zWiki-LF.
- Layering: Z-AgentChat is the top-level application; below it sits ZSearch Studio in the middle; the base is Z-AgentHub (with RAG).
- Retrieval chain: when Z-AgentChat triggers a search, it forwards the request to ZSearch Studio; ZSearch Studio decides by environment whether to search zWiki-LF, and forwards the query to Z-AgentHub RAG at the same time.
- This repository: This repository is the top-level application of the Z-series tool system; when a search is triggered it forwards the request to ZSearch Studio, which decides by environment whether to search zWiki-LF and forwards the query to Z-AgentHub RAG; it depends on the Z-AgentHub base.

### Other Z-series tool repositories

- Z-Studio Desktop: https://github.com/PassByYou888/Z-Studio
- Z-AgentHub (with RAG): https://github.com/PassByYou888/Z-AgentHub
- ZSearch Studio: https://github.com/PassByYou888/ZSearch-Studio
- Z-MediaStudio: https://github.com/PassByYou888/Z-MediaStudio
- Z.ImLang Studio: https://github.com/PassByYou888/Z-ImLang
- zCaption Studio (zCaption-LF): https://github.com/PassByYou888/zCaption-LF
- zWiki-LF: https://github.com/PassByYou888/zWiki-LF
- zFileTunnel-LF: https://github.com/PassByYou888/zFileTunnel-LF
- Z-Snap: https://github.com/PassByYou888/Z-Snap
- zSDCPP-LF (zSDStudio): https://github.com/PassByYou888/zSDCPP-LF
- zShell (remote execution studio): https://github.com/PassByYou888/zShell

## Token usage and code statistics

- Source: `src/` has 19 files (14 `.pas` + 1 `.lpr` + 3 `.lfm` + generated `.lpi`), ~11,866 lines, about 374 KB; the largest file is `ZAgentChat.Main.pas` (~4,358 lines). Plus 2 files in `runtime_files/`, 2 build scripts in `tools/`, 1 Inno script in `installer/`.
- Token estimate: source code alone is roughly 125k tokens (characters ÷ 3); a full read including docs and screenshots is about 150k tokens.
- Regeneration cost estimate: assuming $3/M input and $15/M output tokens, a one-shot regeneration (150k in, 120k out) is about $2.25. A human rewrite of the same feature set (custom UI, attachment parsing, SSE client, Markdown layout, runtime supervisor, model downloader, installer) is estimated at 6–10 working days.

## Demo screenshots

Captured by the built-in `--demo-shot` from a real LCL window client area; the demo session is constructed in memory (a demo architecture image + `sample.py` file card) and contains no real user data.

Light theme:

![Light theme demo](docs/screenshots/zagentchat_light.png)

Dark theme:

![Dark theme demo](docs/screenshots/zagentchat_dark.png)

Empty state:

![Empty state demo](docs/screenshots/zagentchat_empty.png)

## About the author

Lao Zhang, QQ: 600585

GitHub: <https://github.com/PassByYou888>