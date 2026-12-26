# Z-AgentChat

Z-AgentChat is a standalone desktop chat client for the **Z-AgentHub relay gateway**, written in **Lazarus + Free Pascal (LCL)**. It aims to be a simple, good-looking and genuinely useful everyday chat and image-understanding tool. It ships no model of its own: it talks to any OpenAI-compatible Z-AgentHub relay gateway you run or choose, and wraps multi-turn sessions, streaming replies, Markdown rendering, image input and light/dark themes into one lightweight native window.

- Language and stack: Object Pascal (Lazarus / FPC 3.2.2, LCL)
- UI: `.lfm` form design files paired with `.pas` units, native LCL controls plus a custom-painted message area
- Storage: plain local JSON files, no database, no third-party dependencies, no telemetry
- License: MIT License (see `LICENSE`)

## Features

- Session management: sidebar session list with new / switch / delete; the title is derived from the first message, timestamps show "today hh:mm / date", and everything is restored on restart.
- Streaming chat: SSE delta parsing prints assistant text incrementally; supports stop generation, copy answer and non-streaming fallback.
- Markdown rendering: headings, bold, italics, inline code, fenced code blocks with language labels, lists, quotes and links.
- Image input: pick an image with "+ Image" (PNG/JPEG/BMP/GIF and more) and send it as a data URL to a vision-capable gateway model (models flagged `vision` in `/v1/models` are marked "识图" in the model list).
- Model switching: the top-bar model chip opens the gateway model list and persists the choice; an empty choice auto-selects the first available model.
- Light / dark themes: one-click switch with a consistent palette across the whole client window.
- Settings dialog: gateway URL, optional API key, default model, system prompt, history window, timeout and theme, all stored in `data/settings.ini`.
- CLI modes: `--smoke` self-test, `--ask` one-shot question (with optional image), `--list-models`, `--demo-shot` to render the real window to a PNG, which makes automation and verification easy.
- Zero dependencies: only the FPC/Lazarus RTL, FCL (`fphttpclient`, `fpjson`) and LCL are used; no third-party source or binaries are bundled.

## Capability matrix

- Sessions and storage: one JSON file per session, UTF-8 `key=value` settings, all under `data/` next to the executable.
- Gateway API: `GET /v1/models`, `POST /v1/chat/completions` (SSE streaming / non-streaming, multimodal `image_url`).
- Interface: custom-painted sidebar, top bar and message area; native `TMemo` composer; hit-map driven clicks and hover.
- Robustness: worker thread + `Synchronize` back to the UI thread; friendly HTTP errors; 53 offline checks in `--smoke`.

## Screenshots

Light theme (1220x820, captured from the real client area):

![Z-AgentChat light theme](docs/screenshots/zagentchat_light.png)

Dark theme (same demo session):

![Z-AgentChat dark theme](docs/screenshots/zagentchat_dark.png)

## Architecture

```mermaid
flowchart LR
    subgraph GUI["LCL UI layer"]
        Main["ZAgentChat.Main<br/>Main form: sidebar / top bar / messages / composer"]
        Settings["ZAgentChat.Settings<br/>Settings dialog (.lfm + .pas)"]
        Theme["ZAgentChat.Theme<br/>Light / dark palette"]
        Md["ZAgentChat.Markdown<br/>Markdown measuring and painting"]
    end
    subgraph Core["Core units"]
        Types["ZAgentChat.Types<br/>Session / message / image / UTF-8 / Base64"]
        Store["ZAgentChat.Store<br/>Local session and settings persistence"]
        Api["ZAgentChat.Api<br/>Gateway client: SSE worker thread / model list"]
        Cli["ZAgentChat.Cli<br/>CLI: --smoke / --ask / --demo-shot"]
        IO["ZAgentChat.ConsoleIO<br/>Console output (direct handle writes on Windows)"]
        Fix["ZAgentChat.Utf8Fix<br/>UTF-8 CompareText guard (Windows only)"]
    end
    Gateway["Z-AgentHub relay gateway<br/>OpenAI-compatible /v1/models, /v1/chat/completions"]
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
    Api == HTTP/HTTPS ==> Gateway
    Store --> Disk
```

- The UI layer only handles layout, painting and interaction: `TMainForm.FormPaint` paints the sidebar, top bar, message bubbles, Markdown blocks and composer frame, while mouse events are dispatched through a hit map (`THitTarget`).
- `TChatRequest` is a worker thread using the hand-written `TSseParser` to parse `data: {...}` lines incrementally; text deltas are pushed to the main thread with `Synchronize`, and cancel simply raises a stop flag.
- `BuildChatRequestJSON` builds the payload: it trims history to `HistoryLimit` messages and embeds images as `{"type":"image_url","image_url":{"url":"data:<mime>;base64,..."}}` inside the `content` array.
- Platform differences live in exactly two units: `ZAgentChat.ConsoleIO` (console output from a GUI-subsystem binary) and `ZAgentChat.Utf8Fix` (a guard for the LCL UTF-8 `CompareText` on Windows). Everything else is portable code.

## Quick start

### Requirements

- Windows x64: Lazarus / FPC 3.2.2 (LCL and FCL included), PascalMake (`pmmake`, only for project generation and builds).
- Linux x86_64: FPC 3.2.2 + Lazarus LCL (gtk2 compiled units); build directly with `fpc`. Details in `PLATFORM_COMPATIBILITY.md`.
- Backend: a reachable Z-AgentHub relay gateway (OpenAI-compatible); the default URL is `http://127.0.0.1:19100`.

### Build on Windows

```powershell
# Run from the repository root; pmmake generates src/zagentchat.lpi and drives lazbuild
pmmake pmmake.pms --dry-run
pmmake pmmake.pms --build --mode=Release --rebuild
# Output: bin/zagentchat.exe
```

### Build on Linux (plain FPC)

```bash
fpc -B -O2 -dLCL -dLCLgtk2 \
  -Fusrc -Fu$LCL/lcl/units/x86_64-linux -Fu$LCL/lcl/units/x86_64-linux/gtk2 \
  -Fu$LCL/components/lazutils/lib/x86_64-linux \
  -FUunits -oout/zagentchat src/zagentchat.lpr
```

`$LCL` is the Lazarus source directory that contains `lcl/units` and `components/lazutils`.

### First run

1. Start `bin/zagentchat.exe`. The program creates `data/` next to the executable on first save (`data/settings.ini` and `data/sessions/<id>.json`).
2. Click "设置" (Settings) at the bottom left, confirm the gateway URL (default `http://127.0.0.1:19100`), enter an API key if your gateway requires one, optionally choose a default model and system prompt, then save.
3. In the main window, the model chip in the top bar switches models. Type in the composer: `Enter` sends, `Shift+Enter` inserts a newline.
4. For image questions click "+ 图片" (add image) on the left of the composer, pick an image and send it; switch to a model marked "识图" (vision) first.

### Command line

- No arguments: start the GUI.
- `--ask="question"`: one-shot question printed to stdout; optional `--image=path`, `--model=id`, `--out=file`, `--stream=0`, `--timeout=sec`, `--base-url=url`.
- `--list-models [--out=file]`: list gateway models and their vision capability.
- `--smoke`: built-in offline self-test (53 checks, no network).
- `--demo-shot=out.png --theme=light|dark`: render the demo window to a PNG in the chosen theme.
- `--version` / `--help`: version and usage.

Examples:

```powershell
bin\zagentchat.exe --smoke
bin\zagentchat.exe --list-models
bin\zagentchat.exe --ask="Answer in one sentence: what is 1+1?" --model=local/qwen3-4b-instruct-2507
bin\zagentchat.exe --ask="Which application is shown in this screenshot?" --image=docs\screenshots\zagentchat_light.png --model=local/qwen3-vl-4b-instruct
bin\zagentchat.exe --demo-shot=shot.png --theme=dark
```

## Data and configuration

- `data/settings.ini`: UTF-8 key-value file storing `base_url`, `api_key`, `model`, `theme`, `system_prompt`, `history_limit` and `timeout_sec`.
- `data/sessions/<id>.json`: one JSON file per session with title, creation/update time and the message array (role, text, time, image data URL, model name).
- The folder follows the executable; delete `data/` to reset to defaults.

## Backend: Z-AgentHub relay gateway

Z-AgentChat depends on two OpenAI-compatible endpoints only, so any compatible implementation works; the Z-AgentHub relay gateway is the recommended backend:

- `GET {base}/v1/models`: returns the model list; a `vision_capable` or `vision` flag in the response marks a model as vision-capable.
- `POST {base}/v1/chat/completions`: supports `stream: true` SSE as well as one-shot responses; message `content` may be a string or an array of `[{"type":"text"...},{"type":"image_url"...}]`.
- Auth: no `Authorization` header is sent by default; once an API key is set in Settings it is sent as `Authorization: Bearer <key>`.
- URL tolerance: `http://host:port`, `http://host:port/v1` and `http://host:port/v1/chat/completions` are all accepted and normalized.

## Platform compatibility

- Windows x64 + FPC 3.2.2: build, `--smoke` (53/53), real gateway streaming / non-streaming chat, vision-model image recognition, `--list-models` and light/dark screenshots all pass.
- Linux x86_64 + FPC 3.2.2 / LCL 4.2 (gtk2): full build passes; `--smoke` passes 53/53; the demo window runs under a virtual display (Xvfb) and renders a screenshot. Real desktop interaction has not been tested.
- Other platforms are unverified. See `PLATFORM_COMPATIBILITY.md` for details and uncovered boundaries.

## License and legal risk self-assessment

1. Ownership: all units under `src/`, the `.lfm` forms, `pmmake.pms`, documentation and screenshots are original work by the author, released under the MIT License. The repository contains no third-party source code, binaries or model weights.
2. Runtime dependencies: only public interfaces of the Free Pascal RTL/FCL and Lazarus LCL are used under their respective licenses (FPC runtime library under LGPL with static-linking exception; LCL under a modified LGPL). Their source and binaries are not bundled and should be installed from official channels.
3. Content compliance: the program itself uploads no user data anywhere; conversations go only to the gateway the user configures. Users are responsible for the lawful use of their gateway and models and for having the right to upload any image they send.
4. Risk disclosure: this is a general-purpose chat client. Model output may be wrong or inappropriate and is not professional advice. The author accepts no liability for direct or indirect loss arising from use of the tool or connected models. No online service, key or third-party endpoint is embedded; residual risk is limited to the user's own gateway and network environment.
5. Patents: the project uses no known patented algorithms and makes no patent non-infringement representation; where a specific protocol is implemented, the relevant standards bodies and upstream licenses govern.

## Known boundaries and next steps

- No multi-window mode, file (document) attachments, voice or local inference yet; images are sent with a single message only.
- SSE parsing follows the OpenAI format and does not cover non-standard event streams; large images are not compressed and are bounded by the gateway request size limit.
- The Linux GUI is verified to build, run headless and render; interactive desktop regression testing is still pending.
- Delphi is not build-verified (the GUI part is a Lazarus LCL project).

## Documentation index

- `docs/architecture.md`: module breakdown, data flow and key implementation notes.
- `docs/UI_DESIGN.md`: visual design, paint layers, hit map and theme colors.
- `docs/verification.md`: Windows and Linux verification record with commands.
- `PLATFORM_COMPATIBILITY.md`: platform compatibility levels and boundaries.
- `THIRD_PARTY_NOTICES.md`: third-party attribution and licenses.
- `llms.txt`: condensed description for large language models.

## Dependencies

- Build time: Free Pascal 3.2.2 (RTL and FCL: `fphttpclient`, `fpjson`, `jsonparser`, `Classes`, `SysUtils`, conditionally `BaseUnix` / `Windows`) and Lazarus LCL (`Forms`, `Controls`, `Graphics`, `Dialogs`, `StdCtrls`, `ExtCtrls`, `Clipbrd`, `LCLType`, `Interfaces`), plus optional PascalMake to generate the `.lpi` and drive `lazbuild`.
- Run time: on Windows, system DLLs (gdi32, user32, kernel32 and friends) with the statically linked FPC runtime; on Linux, the system libraries expected by LCL gtk2 (libgtk-x11-2.0, libgdk-x11-2.0, libpango, libgdk_pixbuf, libglib-2.0, etc.) and the system dynamic loader.
- Service dependency: an OpenAI-compatible Z-AgentHub relay gateway (`/v1/models`, `/v1/chat/completions`).
- No third-party Pascal source dependency and no vendored directory.

## Token usage and code statistics

- Technical profile: a single-process native desktop client (LCL) with a custom-painted UI, a worker-thread HTTP client and local JSON persistence; no ORM, WebView or script runtime.
- Code volume: 13 files under `src/` (11 `.pas`/`.lpr` plus 2 `.lfm`), 7,209 lines in total (6,949 lines of `.pas`/`.lpr` and 260 lines of `.lfm`; 6,693 non-blank lines), about 199k characters or 197 KB; 10 core units, the largest being the main form `ZAgentChat.Main.pas` (about 3,000 lines).
- Token usage (hypothetical estimate): at roughly one token per three source characters, the code base is about 66k tokens; with documentation and caption text a full read is about 80k-90k tokens.
- AI regeneration cost (hypothetical estimate): regenerating a comparable code base in one pass with a generic cloud model (80k input, 70k output tokens) at an assumed price of 3 USD per million input tokens and 15 USD per million output tokens costs about 1.3 USD; real cost varies with model pricing, iterations and debugging, and a local offline model can cut the cash cost further. A manual rewrite from scratch (custom UI, SSE client, Markdown renderer, local storage, cross-platform fixes) is estimated at 3-5 working days.

## Demo screenshots

The screenshots below are captured from the real LCL client area by the built-in `--demo-shot` flag; the demo session is constructed in memory and contains no real user content.

Light theme: custom sidebar, top-bar model chip, Markdown code blocks and composer.

![Light theme demo](docs/screenshots/zagentchat_light.png)

Dark theme: the same demo session rendered with the dark palette.

![Dark theme demo](docs/screenshots/zagentchat_dark.png)

## About the author

Lao Zhang, QQ: 600585

GitHub: <https://github.com/PassByYou888>