unit ZAgentChat.Runtime;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }


{ Bundled runtime discovery and process orchestration for Z-AgentChat 2.0.

  The installer ships a self-contained runtime folder next to the executable:

      runtime\python\python.exe          embeddable Python for Z-AgentHub
      runtime\Z-AgentHub\src\...         Z-AgentHub relay + hub runtime
      runtime\llama\llama-server.exe     local GGUF inference engine
      runtime\zagentchat_dl.py           model downloader helper

  This unit locates those pieces, probes the local OpenAI compatible
  endpoints and starts / stops the relay and llama-server processes through
  small launcher scripts so their output always lands in data\logs. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Process, fphttpclient, ZAgentChat.Store;

type
  TRuntimePaths = record
    ExeDir: string;
    RuntimeDir: string;
    PythonExe: string;
    HubDir: string;
    RelayScript: string;
    HubConfig: string;
    LlamaDir: string;
    LlamaExe: string;
    DlScript: string;
    LogsDir: string;
    ModelsDir: string;
    HasPython: Boolean;
    HasHub: Boolean;
    HasLlama: Boolean;
    HasDownloader: Boolean;
  end;

  TStartupStage = (ssInfo, ssLocal, ssDownload, ssGateway, ssReady, ssError);

function DetectRuntime: TRuntimePaths;
function ExecDir: string;
function DefaultModelsDir: string;
function EnsureDir(const ADir: string): Boolean;
function NormalizeBaseURL2(const AURL: string): string;
function IsLocalBaseURL(const AURL: string): Boolean;
function PortFromBaseURL(const AURL: string; ADefault: Integer): Integer;
function HttpGetText(const AURL: string; ATimeoutMs: Integer; out ABody: string): Boolean;
function ProbeGateway(const ABaseURL: string; ATimeoutMs: Integer = 2500): Boolean;
function ProbeOpenAI(const ABaseURL: string; ATimeoutMs: Integer = 2500): Boolean;
function SpawnHiddenCmd(const ACmdLine, AWorkDir: string; AEnv: TStrings; out APID: DWORD): Boolean;
procedure KillPID(APID: DWORD);
function ReadFileTail(const AFile: string; AMaxChars: Integer): string;
function PidFilePath(const AName: string): string;
function ReadPidFile(const AName: string): DWORD;
procedure WritePidFile(const AName: string; APID: DWORD);
procedure ClearPidFile(const AName: string);
procedure KillFromPidFile(const AName: string);
function StartRelayProcess(const APaths: TRuntimePaths; const ABaseURL, ABackendURL,
  ADeepSeekKey, ADeepSeekModel, AOpenAIKey, AOpenAIBase, AOpenAIModel: string;
  out APID: DWORD; out AErr: string): Boolean;
function StartLlamaProcess(const APaths: TRuntimePaths; const AModelPath, AMmprojPath, AAlias: string;
  APort, ACtx: Integer; out APID: DWORD; out AErr: string): Boolean;
function ModelAliasFromFile(const AFileName: string): string;
function FormatBytesHuman(ABytes: Int64): string;
function WriteTextFileNoBom(const AFile, AText: string): Boolean;
function ThreadTerminated(AThread: TThread): Boolean;

implementation

uses
  Math, ZAgentChat.Voice;

type
  TThreadProbe = class(TThread)
  public
    function GetTerminatedFlag: Boolean;
  end;

function TThreadProbe.GetTerminatedFlag: Boolean;
begin
  Result := Terminated;
end;

function ThreadTerminated(AThread: TThread): Boolean;
begin
  if AThread = nil then
    Exit(False);
  Result := TThreadProbe(AThread).GetTerminatedFlag;
end;

function ExecDir: string;
begin
  Result := ExcludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
end;

function EnsureDir(const ADir: string): Boolean;
begin
  Result := True;
  if (ADir = '') or DirectoryExists(ADir) then
    Exit;
  Result := ForceDirectories(ADir);
end;

function DefaultModelsDir: string;
begin
  Result := IncludeTrailingPathDelimiter(AppDataDir) + 'models';
end;

function DetectRuntime: TRuntimePaths;
var
  Cand: string;
  EnvDir, ExeDirPath: string;

  procedure TryCandidate(const ADir: string);
  begin
    if (Result.RuntimeDir <> '') or (ADir = '') then
      Exit;
    if not DirectoryExists(ADir) then
      Exit;
    Result.RuntimeDir := ExcludeTrailingPathDelimiter(ADir);
  end;

begin
  Result := Default(TRuntimePaths);
  Result.ExeDir := ExecDir;
  Result.LogsDir := IncludeTrailingPathDelimiter(AppDataDir) + 'logs';
  Result.ModelsDir := DefaultModelsDir;
  ExeDirPath := ExecDir;

  EnvDir := Trim(GetEnvironmentVariable('ZAGENTCHAT_RUNTIME'));
  if EnvDir <> '' then
    TryCandidate(EnvDir);
  TryCandidate(IncludeTrailingPathDelimiter(ExeDirPath) + 'runtime');
  TryCandidate(IncludeTrailingPathDelimiter(ExcludeTrailingPathDelimiter(ExeDirPath)) + '..' + PathDelim + 'runtime');
  TryCandidate(IncludeTrailingPathDelimiter(ExtractFileDir(ExeDirPath)) + 'runtime');

  if Result.RuntimeDir = '' then
    Exit;

  Cand := IncludeTrailingPathDelimiter(Result.RuntimeDir);
  Result.PythonExe := Cand + 'python' + PathDelim + 'python.exe';
  Result.HubDir := Cand + 'Z-AgentHub';
  Result.RelayScript := IncludeTrailingPathDelimiter(Result.HubDir) + 'src' + PathDelim + 'relay_server.py';
  Result.HubConfig := IncludeTrailingPathDelimiter(Result.HubDir) + 'z_agenthub.json';
  Result.LlamaDir := Cand + 'llama';
  Result.LlamaExe := IncludeTrailingPathDelimiter(Result.LlamaDir) + 'llama-server.exe';
  Result.DlScript := Cand + 'zagentchat_dl.py';

  Result.HasPython := FileExists(Result.PythonExe);
  Result.HasHub := Result.HasPython and FileExists(Result.RelayScript) and FileExists(Result.HubConfig);
  Result.HasLlama := FileExists(Result.LlamaExe) and FileExists(IncludeTrailingPathDelimiter(Result.LlamaDir) + 'llama.dll');
  Result.HasDownloader := Result.HasPython and FileExists(Result.DlScript);
end;

function NormalizeBaseURL2(const AURL: string): string;
begin
  Result := Trim(AURL);
  while (Length(Result) > 0) and (Result[Length(Result)] = '/') do
    SetLength(Result, Length(Result) - 1);
  if Result = '' then
    Result := DefaultBaseURL;
end;

function IsLocalBaseURL(const AURL: string): Boolean;
var
  S: string;
begin
  S := LowerCase(NormalizeBaseURL2(AURL));
  Result := (Pos('://127.0.0.1', S) > 0) or (Pos('://localhost', S) > 0) or (Pos('://[::1]', S) > 0);
end;

function PortFromBaseURL(const AURL: string; ADefault: Integer): Integer;
var
  S, HostPart, PortPart: string;
  P, Q, V: Integer;
begin
  Result := ADefault;
  S := NormalizeBaseURL2(AURL);
  P := Pos('://', S);
  if P > 0 then
    S := Copy(S, P + 3, MaxInt);
  Q := Pos('/', S);
  if Q > 0 then
    SetLength(S, Q - 1);
  HostPart := S;
  P := Pos(':', S);
  if P > 0 then
  begin
    HostPart := Copy(S, 1, P - 1);
    PortPart := Copy(S, P + 1, MaxInt);
  end
  else
    PortPart := '';
  if (HostPart = '') or (PortPart = '') then
    Exit;
  if Pos(':', HostPart) > 0 then
    Exit;
  V := StrToIntDef(PortPart, -1);
  if (V >= 1) and (V <= 65535) then
    Result := V;
end;

function HttpGetText(const AURL: string; ATimeoutMs: Integer; out ABody: string): Boolean;
var
  C: TFPHTTPClient;
begin
  ABody := '';
  Result := False;
  C := TFPHTTPClient.Create(nil);
  try
    C.ConnectTimeout := ATimeoutMs;
    C.IOTimeout := ATimeoutMs;
    C.AllowRedirect := True;
    try
      ABody := C.Get(AURL);
      Result := (C.ResponseStatusCode >= 200) and (C.ResponseStatusCode < 300);
    except
      Result := False;
      ABody := '';
    end;
  finally
    C.Free;
  end;
end;

function ProbeOpenAI(const ABaseURL: string; ATimeoutMs: Integer): Boolean;
var
  Body: string;
begin
  Result := HttpGetText(NormalizeBaseURL2(ABaseURL) + '/v1/models', ATimeoutMs, Body) and
    (Pos('"data"', Body) > 0);
end;

function ProbeGateway(const ABaseURL: string; ATimeoutMs: Integer): Boolean;
begin
  Result := ProbeOpenAI(ABaseURL, ATimeoutMs);
end;

function WriteTextFileNoBom(const AFile, AText: string): Boolean;
var
  FS: TFileStream;
  Data: RawByteString;
begin
  Result := False;
  try
    FS := TFileStream.Create(AFile, fmCreate);
    try
      Data := UTF8Encode(AText);
      if Length(Data) > 0 then
        FS.WriteBuffer(Data[1], Length(Data));
      Result := True;
    finally
      FS.Free;
    end;
  except
    Result := False;
  end;
end;

function ReadFileTail(const AFile: string; AMaxChars: Integer): string;
var
  FS: TFileStream;
  Size, StartPos, Want: Int64;
  Buf: RawByteString;
begin
  Result := '';
  if not FileExists(AFile) then
    Exit;
  try
    FS := TFileStream.Create(AFile, fmOpenRead or fmShareDenyNone);
    try
      Size := FS.Size;
      if Size <= 0 then
        Exit;
      if Size > AMaxChars then
        Want := AMaxChars
      else
        Want := Size;
      StartPos := Size - Want;
      FS.Seek(StartPos, soBeginning);
      SetLength(Buf, Want);
      FS.ReadBuffer(Buf[1], Want);
      Result := Trim(Buf);
    finally
      FS.Free;
    end;
  except
    Result := '';
  end;
end;

function BuildEnvBlock(AOverrides: TStrings): TStringList;
const
  KeepNames: array[0..10] of string = (
    'SystemRoot', 'windir', 'ComSpec', 'PATH', 'TEMP', 'TMP',
    'USERPROFILE', 'APPDATA', 'LOCALAPPDATA', 'PATHEXT', 'HOMEDRIVE');
var
  I: Integer;
  N, V: string;
begin
  Result := TStringList.Create;
  for I := Low(KeepNames) to High(KeepNames) do
  begin
    N := KeepNames[I];
    V := GetEnvironmentVariable(N);
    if V <> '' then
    begin
      if SameText(N, 'PATH') or SameText(N, 'windir') then
        Result.Add(N + '=' + V)
      else
        Result.Add(N + '=' + V);
    end;
  end;
  if AOverrides <> nil then
    for I := 0 to AOverrides.Count - 1 do
      Result.Add(AOverrides[I]);
end;

function SpawnHiddenCmd(const ACmdLine, AWorkDir: string; AEnv: TStrings; out APID: DWORD): Boolean;
var
  P: TProcess;
  EnvBlock: TStringList;
  ComSpec: string;
begin
  APID := 0;
  Result := False;
{$IFDEF MSWINDOWS}
  EnvBlock := BuildEnvBlock(AEnv);
  P := TProcess.Create(nil);
  try
    ComSpec := GetEnvironmentVariable('ComSpec');
    if ComSpec = '' then
      ComSpec := 'cmd.exe';
    P.Executable := ComSpec;
    P.Parameters.Add('/S');
    P.Parameters.Add('/C');
    P.Parameters.Add(ACmdLine);
    if AWorkDir <> '' then
      P.CurrentDirectory := AWorkDir;
    P.Options := [poNoConsole];
    P.Environment.Assign(EnvBlock);
    try
      P.Execute;
      APID := DWORD(P.ProcessID);
      Result := APID <> 0;
    except
      Result := False;
      APID := 0;
    end;
  finally
    P.Free;
    EnvBlock.Free;
  end;
{$ELSE}
  // Only the Windows build ships the bundled runtime; keep the unit buildable.
  if (AEnv <> nil) or (ACmdLine = '') or (AWorkDir = '') then ;
{$ENDIF}
end;

procedure KillPID(APID: DWORD);
var
  P: TProcess;
{$IFNDEF MSWINDOWS}
  S: string;
{$ENDIF}
begin
  if APID = 0 then
    Exit;
{$IFDEF MSWINDOWS}
  P := TProcess.Create(nil);
  try
    P.Executable := 'taskkill.exe';
    P.Parameters.Add('/F');
    P.Parameters.Add('/T');
    P.Parameters.Add('/PID');
    P.Parameters.Add(IntToStr(APID));
    P.Options := [poNoConsole, poWaitOnExit];
    try
      P.Execute;
      P.WaitOnExit;
    except
      // process may already be gone
    end;
  finally
    P.Free;
  end;
{$ELSE}
  S := 'kill -9 ' + IntToStr(APID) + ' >/dev/null 2>&1';
  ExecuteProcess('/bin/sh', ['-c', S]);
{$ENDIF}
end;

function PidFilePath(const AName: string): string;
begin
  Result := IncludeTrailingPathDelimiter(AppDataDir) + 'logs' + PathDelim + AName + '.pid';
end;

function ReadPidFile(const AName: string): DWORD;
var
  SL: TStringList;
  V: Int64;
begin
  Result := 0;
  if not FileExists(PidFilePath(AName)) then
    Exit;
  SL := TStringList.Create;
  try
    try
      SL.LoadFromFile(PidFilePath(AName));
      if SL.Count > 0 then
      begin
        V := StrToInt64Def(Trim(SL[0]), 0);
        if (V > 0) and (V <= High(DWORD)) then
          Result := DWORD(V);
      end;
    except
      Result := 0;
    end;
  finally
    SL.Free;
  end;
end;

procedure WritePidFile(const AName: string; APID: DWORD);
begin
  EnsureDir(IncludeTrailingPathDelimiter(AppDataDir) + 'logs');
  WriteTextFileNoBom(PidFilePath(AName), IntToStr(APID) + #10);
end;

procedure ClearPidFile(const AName: string);
begin
  if FileExists(PidFilePath(AName)) then
    DeleteFile(PidFilePath(AName));
end;

procedure KillFromPidFile(const AName: string);
var
  PID: DWORD;
begin
  PID := ReadPidFile(AName);
  if PID <> 0 then
    KillPID(PID);
  ClearPidFile(AName);
end;

function StartRelayProcess(const APaths: TRuntimePaths; const ABaseURL, ABackendURL,
  ADeepSeekKey, ADeepSeekModel, AOpenAIKey, AOpenAIBase, AOpenAIModel: string;
  out APID: DWORD; out AErr: string): Boolean;
var
  LogFile, CmdFile, Provs, Cmd, Port: string;
  Env: TStringList;
  P: DWORD;

  procedure AddVoiceStudioEnv(const AKind, APrefix: string);
  var
    Home, Py: string;
  begin
    if not VoiceFindStudioHome(AKind, Home) then
      Exit;
    Env.Add(APrefix + '_STUDIO_HOME=' + Home);
    Py := VoiceFindPython(Home, AKind);
    if Py <> '' then
      Env.Add(APrefix + '_PYTHON=' + Py);
  end;

begin
  Result := False;
  APID := 0;
  AErr := '';
  if not APaths.HasHub then
  begin
    AErr := '未找到内置 Z-AgentHub 运行时';
    Exit;
  end;
  EnsureDir(APaths.LogsDir);
  LogFile := IncludeTrailingPathDelimiter(APaths.LogsDir) + 'relay.log';
  CmdFile := IncludeTrailingPathDelimiter(APaths.LogsDir) + 'run_relay.cmd';
  Port := IntToStr(PortFromBaseURL(ABaseURL, 19100));

  Provs := 'local';
  if Trim(ADeepSeekKey) <> '' then
    Provs := Provs + ',deepseek';
  if Trim(AOpenAIKey) <> '' then
    Provs := Provs + ',openai';

  Cmd := '@echo off' + #13#10 +
    'chcp 65001 >nul' + #13#10 +
    'cd /d "' + APaths.HubDir + '"' + #13#10 +
    'echo [Z-AgentChat] relay start >> "' + LogFile + '"' + #13#10 +
    '"' + APaths.PythonExe + '" -X utf8 "' + APaths.RelayScript + '"' +
    ' --hub-config "' + APaths.HubConfig + '"' +
    ' --providers ' + Provs +
    ' --default-provider local' +
    ' --host 127.0.0.1 --port ' + Port +
    ' --mcp auto >> "' + LogFile + '" 2>&1' + #13#10;
  if not WriteTextFileNoBom(CmdFile, Cmd) then
  begin
    AErr := '无法写入网关启动脚本：' + CmdFile;
    Exit;
  end;

  Env := TStringList.Create;
  try
    Env.Add('PYTHONUTF8=1');
    Env.Add('PYTHONIOENCODING=utf-8');
    Env.Add('Z_AGENTHUB_BACKEND_URL=' + NormalizeBaseURL2(ABackendURL));
    if Trim(ADeepSeekKey) <> '' then
      Env.Add('DEEPSEEK_API_KEY=' + Trim(ADeepSeekKey));
    if Trim(ADeepSeekModel) <> '' then
      Env.Add('DEEPSEEK_MODEL=' + Trim(ADeepSeekModel));
    if Trim(AOpenAIKey) <> '' then
      Env.Add('OPENAI_API_KEY=' + Trim(AOpenAIKey));
    if Trim(AOpenAIBase) <> '' then
      Env.Add('OPENAI_BASE_URL=' + Trim(AOpenAIBase));
    if Trim(AOpenAIModel) <> '' then
      Env.Add('OPENAI_MODEL=' + Trim(AOpenAIModel));
    // Portable Z Speech Studio MCP wiring for the bundled gateway.
    AddVoiceStudioEnv('tts', 'ZTTS');
    AddVoiceStudioEnv('asr', 'ZASR');
    if SpawnHiddenCmd('"' + CmdFile + '"', APaths.HubDir, Env, P) then
    begin
      APID := P;
      WritePidFile('relay', P);
      Result := True;
    end
    else
      AErr := '无法启动 Z-AgentHub relay 进程';
  finally
    Env.Free;
  end;
end;

function StartLlamaProcess(const APaths: TRuntimePaths; const AModelPath, AMmprojPath, AAlias: string;
  APort, ACtx: Integer; out APID: DWORD; out AErr: string): Boolean;
var
  LogFile, CmdFile, Cmd: string;
  P: DWORD;
begin
  Result := False;
  APID := 0;
  AErr := '';
  if not APaths.HasLlama then
  begin
    AErr := '未找到内置 llama-server 推理引擎';
    Exit;
  end;
  if not FileExists(AModelPath) then
  begin
    AErr := '模型文件不存在：' + AModelPath;
    Exit;
  end;
  EnsureDir(APaths.LogsDir);
  LogFile := IncludeTrailingPathDelimiter(APaths.LogsDir) + 'llama-server.log';
  CmdFile := IncludeTrailingPathDelimiter(APaths.LogsDir) + 'run_llama.cmd';

  Cmd := '@echo off' + #13#10 +
    'chcp 65001 >nul' + #13#10 +
    'cd /d "' + APaths.LlamaDir + '"' + #13#10 +
    'echo [Z-AgentChat] llama start >> "' + LogFile + '"' + #13#10 +
    '"' + APaths.LlamaExe + '" -m "' + AModelPath + '"';
  if (AMmprojPath <> '') and FileExists(AMmprojPath) then
    Cmd := Cmd + ' --mmproj "' + AMmprojPath + '"';
  Cmd := Cmd + ' --host 127.0.0.1 --port ' + IntToStr(APort) +
    ' -c ' + IntToStr(ACtx) +
    ' --alias "' + AAlias + '"' +
    ' --jinja -np 1 >> "' + LogFile + '" 2>&1' + #13#10;
  if not WriteTextFileNoBom(CmdFile, Cmd) then
  begin
    AErr := '无法写入模型启动脚本：' + CmdFile;
    Exit;
  end;
  if SpawnHiddenCmd('"' + CmdFile + '"', APaths.LlamaDir, nil, P) then
  begin
    APID := P;
    WritePidFile('llama', P);
    Result := True;
  end
  else
    AErr := '无法启动 llama-server 进程';
end;

function ModelAliasFromFile(const AFileName: string): string;
var
  S: string;
  I: Integer;
  Ch: Char;
begin
  S := LowerCase(ExtractFileName(AFileName));
  if Copy(S, Length(S) - 4, 5) = '.gguf' then
    SetLength(S, Length(S) - 5);
  Result := '';
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if (Ch in ['a'..'z', '0'..'9', '.', '_', '-']) then
      Result := Result + Ch
    else
      Result := Result + '-';
  end;
  // collapse repeated dashes and trim edges
  while Pos('--', Result) > 0 do
    Result := StringReplace(Result, '--', '-', [rfReplaceAll]);
  while (Length(Result) > 0) and (Result[1] = '-') do
    Delete(Result, 1, 1);
  while (Length(Result) > 0) and (Result[Length(Result)] = '-') do
    SetLength(Result, Length(Result) - 1);
  if Result = '' then
    Result := 'local-model';
end;

function FormatBytesHuman(ABytes: Int64): string;
begin
  if ABytes <= 0 then
    Result := '0 MB'
  else if ABytes >= 1024 * 1024 * 1024 then
    Result := Format('%.2f GB', [ABytes / (1024.0 * 1024 * 1024)])
  else
    Result := Format('%.0f MB', [ABytes / (1024.0 * 1024)]);
end;

end.