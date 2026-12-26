# 第三方归属与许可通知

Z-AgentChat 的仓库内容全部为作者原创：`src/` 下的全部单元与窗体文件、`pmmake.pms`、`docs/`、`README*.md`、`llms.txt`、`PLATFORM_COMPATIBILITY.md` 与截图。仓库**不包含**任何第三方源码副本、二进制库或模型权重。本文件说明运行时/构建时所依赖的第三方组件的许可归属与边界。

## 一、Z-AgentChat 原创部分

- 文件范围：`src/ZAgentChat.*.pas`、`src/ZAgentChat.*.lfm`、`src/zagentchat.lpr`、`pmmake.pms`、`docs/`、`README.md`、`README_en.md`、`llms.txt`、`THIRD_PARTY_NOTICES.md`、`PLATFORM_COMPATIBILITY.md`。
- 版权：Copyright (c) 2026 Lao Zhang (PassByYou888)。
- 许可：MIT License，全文见根目录 `LICENSE`；各 `.pas`/`.lpr` 源文件头部均带版权与许可声明。

## 二、Free Pascal Compiler（FPC）RTL 与 FCL

- 来源：Free Pascal 3.2.2 标准发行版，未随仓分发。
- 使用部分：RTL（`System`、`SysUtils`、`Classes`、`Math`、`BaseUnix`/`Windows` 条件单元等）、FCL（`fphttpclient`、`fpjson`、`jsonparser`、`httpdefs` 等）。
- 许可：编译器为 GPL v2+；运行时库（RTL）与 Free Component Library 为 LGPL v2.1+（带静态链接例外条款），允许在闭源或 MIT 许可的程序中链接使用。
- 修改声明：未修改 FPC 源码；未随仓分发 FPC 的源码或二进制。

## 三、Lazarus LCL

- 来源：Lazarus 4.x（当前验证版本 4.2）的 LCL 组件库，未随仓分发；Windows 侧通过 Lazarus 3.x/4.x 自带 LCL 编译单元链接。
- 使用部分：`Interfaces`、`Forms`、`Controls`、`StdCtrls`、`ExtCtrls`、`Graphics`、`Dialogs`、`Clipbrd`、`LCLType`。
- 许可：LCL 采用 Lazarus 修改版 LGPL（LGPL with static-linking exception），允许在自有许可的程序中链接使用。
- 修改声明：未修改 LCL 源码；未随仓分发 LCL 的源码或二进制。

## 四、操作系统与系统图形库

- Windows：只调用系统自带 DLL（user32、gdi32、kernel32 等），不随仓分发。
- Linux：通过 LCL gtk2 后端依赖系统图形库（GTK2、GDK、Pango、gdk-pixbuf、GLib 等），由发行版软件源提供，不随仓分发。

## 五、服务端与模型

- Z-AgentChat 不内置任何模型、推理引擎或在线服务，只通过 HTTP 连接使用者自行配置的 OpenAI 兼容 Z-AgentHub 中转网关。
- 所连接网关、模型及其输出内容受对应服务方的许可与条款约束，与本仓库的 MIT 许可无关。

## 六、无第三方代码声明

经核对，本仓库 `src/` 下全部代码、`.lfm` 窗体、文档与截图均由作者独立编写/制作，未复制任何来源不明或带有限制性许可的第三方代码片段；若后续发现遗漏归属，将通过仓库 Issue 与提交及时更正。