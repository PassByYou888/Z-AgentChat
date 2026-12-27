; Z-AgentChat 安装程序脚本（Inno Setup 7）
; 用法：ISCC.exe /DStageDir=<staging目录> /DOutputDir=<输出目录> installer\ZAgentChat.iss
#ifndef StageDir
  #define StageDir "..\dist\stage"
#endif
#ifndef OutputDir
  #define OutputDir "..\dist"
#endif

#define MyAppName "Z-AgentChat"
#define MyAppVersion "3.4.2"
#define MyAppPublisher "PassByYou888"
#define MyAppURL "https://zpascal.net/project.html?id=z-agentchat"
#define MyAppExeName "zagentchat.exe"

[Setup]
AppId={{8E4D0A63-2B57-4C1E-9F6D-2A1F7C9E5B10}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL=https://github.com/PassByYou888/Z-AgentChat
AppUpdatesURL={#MyAppURL}
VersionInfoVersion={#MyAppVersion}.0
VersionInfoDescription={#MyAppName} {#MyAppVersion} 安装程序
DefaultDirName={autopf}\Z-AgentChat
DefaultGroupName=Z-AgentChat
DisableProgramGroupPage=yes
DisableDirPage=no
PrivilegesRequired=lowest
OutputDir={#OutputDir}
OutputBaseFilename=ZAgentChat-Setup-{#MyAppVersion}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
UninstallDisplayName=Z-AgentChat
UninstallDisplayIcon={app}\assets\zagentchat.ico
SetupIconFile={#StageDir}\assets\zagentchat.ico
CloseApplications=yes
SetupLogging=yes
UsePreviousAppDir=yes
UsePreviousGroup=yes
UsePreviousTasks=yes
AppComments=基于 Z-AgentHub 智能体与本地 RAG 知识库运行的桌面 AI 对话工具，内置运行时；支持 Z Speech Studio 语音联动（zTTS-Studio 流式播报 / zASR-Studio 听写）；可选安装 ZSearch Studio 独立搜索组件，未安装时自动降级为纯文字对话

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Types]
Name: "full"; Description: "完整安装（推荐）：Z-AgentChat + ZSearch Studio 搜索组件"
Name: "lite"; Description: "仅 Z-AgentChat：不内置搜索组件，自动探测外部 ZSearch 或纯文字对话"
Name: "custom"; Description: "自定义安装"; Flags: iscustom

[Components]
Name: "zsearch"; Description: "ZSearch Studio 独立搜索工具（可选，默认勾选；不勾选则聊天客户端自动探测外部安装或纯文字运行）"; Types: full; Flags: checkablealone

[Tasks]
Name: "desktopicon"; Description: "创建 Z-AgentChat 桌面快捷方式"; GroupDescription: "附加任务："; Flags: checkedonce
Name: "desktopicon_zsearch"; Description: "创建 ZSearch Studio 桌面快捷方式"; GroupDescription: "附加任务："; Components: zsearch; Flags: checkedonce

[Files]
Source: "{#StageDir}\zagentchat.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#StageDir}\assets\*"; DestDir: "{app}\assets"; Flags: ignoreversion
Source: "{#StageDir}\runtime\*"; DestDir: "{app}\runtime"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#StageDir}\zsearch\*"; DestDir: "{app}\zsearch"; Components: zsearch; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#StageDir}\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#StageDir}\README_en.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#StageDir}\THIRD_PARTY_NOTICES.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#StageDir}\LICENSE"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\Z-AgentChat"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; IconFilename: "{app}\assets\zagentchat.ico"
Name: "{group}\ZSearch Studio"; Filename: "{app}\zsearch\ZSearch Studio.exe"; WorkingDir: "{app}\zsearch"; IconFilename: "{app}\zsearch\assets\branding\zsearch-studio.ico"; Components: zsearch
Name: "{group}\ZSearch Studio 使用手册"; Filename: "{app}\zsearch\docs\USER_MANUAL_zh.pdf"; IconFilename: "{app}\zsearch\assets\branding\zsearch-studio.ico"; Components: zsearch
Name: "{group}\卸载 Z-AgentChat"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Z-AgentChat"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; IconFilename: "{app}\assets\zagentchat.ico"; Tasks: desktopicon
Name: "{autodesktop}\ZSearch Studio"; Filename: "{app}\zsearch\ZSearch Studio.exe"; WorkingDir: "{app}\zsearch"; IconFilename: "{app}\zsearch\assets\branding\zsearch-studio.ico"; Tasks: desktopicon_zsearch; Components: zsearch

[Run]
Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; Description: "立即启动 Z-AgentChat（自动启动内置网关与知识库，首次启动按需下载本地模型）"; Flags: nowait postinstall skipifsilent
Filename: "{app}\zsearch\ZSearch Studio.exe"; WorkingDir: "{app}\zsearch"; Description: "立即启动 ZSearch Studio（首次启动自选本地模型配置并自动下载）"; Components: zsearch; Flags: nowait postinstall skipifsilent unchecked

[UninstallDelete]
Type: filesandordirs; Name: "{app}\zsearch"
Type: filesandordirs; Name: "{app}\runtime\Z-AgentHub\.z_agenthub"
Type: filesandordirs; Name: "{app}\runtime\Z-AgentHub\src"
Type: dirifempty; Name: "{app}\runtime\Z-AgentHub"
Type: dirifempty; Name: "{app}\runtime\python"
Type: dirifempty; Name: "{app}\runtime\llama"
Type: dirifempty; Name: "{app}\runtime"
Type: dirifempty; Name: "{app}\data\rag\converted"
Type: dirifempty; Name: "{app}\data\rag"
Type: dirifempty; Name: "{app}\data\logs"
Type: dirifempty; Name: "{app}\data\sessions"
Type: dirifempty; Name: "{app}\data"
Type: dirifempty; Name: "{app}\assets"
Type: dirifempty; Name: "{app}"

[Code]
function InitializeSetup(): Boolean;
begin
  Result := True;
end;
