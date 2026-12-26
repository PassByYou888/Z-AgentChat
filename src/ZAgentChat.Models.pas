unit ZAgentChat.Models;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }


{ Model catalog, local GGUF scanning, runtime model downloader and the
  background bootstrap that starts the built-in Z-AgentHub runtime.

  Downloads are executed by the bundled Python runtime helper
  (zagentchat_dl.py) so HTTPS and redirects work on every Windows install
  without shipping extra TLS libraries next to the Pascal executable. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Process, ZAgentChat.Runtime;

type
  TCatalogItem = record
    Id: string;
    Name: string;
    Alias: string;
    Repo: string;
    FileName: string;
    MmprojFile: string;
    Note: string;
    SizeMB: Integer;
    MmprojMB: Integer;
    Vision: Boolean;
    IsDefault: Boolean;
  end;
  TCatalogArray = array of TCatalogItem;

  TLocalModel = record
    Path: string;
    FileName: string;
    Alias: string;
    CatalogId: string;
    MmprojPath: string;
    SizeMB: Integer;
  end;
  TLocalModelArray = array of TLocalModel;

  TModelTextProc = procedure(const AText: string; APct: Integer) of object;
  TModelBytesProc = procedure(AReceived, ATotal: Int64) of object;
  TModelDoneProc = procedure(AOk: Boolean; const AError, AModelPath, AMmprojPath, AAlias: string) of object;
  TLlamaDoneProc = procedure(AOk: Boolean; const AError: string; APID: DWORD) of object;
  TBootstrapNotify = procedure(AStage: TStartupStage; const AText: string; APct: Integer) of object;

  TBootstrapConfig = record
    BaseURL: string;
    DeepSeekKey: string;
    DeepSeekModel: string;
    OpenAIKey: string;
    OpenAIBase: string;
    OpenAIModel: string;
    ModelsDir: string;
    SelectedModelFile: string;
    ExternalLocalURL: string;
    AutoStart: Boolean;
    AutoDownloadModel: Boolean;
    UseExternalLocal: Boolean;
    LlamaPort: Integer;
    LlamaCtx: Integer;
  end;

function Catalog: TCatalogArray;
function DefaultCatalogItem: TCatalogItem;
function CatalogIndexOfId(const AId: string): Integer;
function CatalogIndexOfFile(const AFileName: string): Integer;
function CatalogHasFile(const AItem: TCatalogItem; const ADir: string): Boolean;
function CatalogPrimaryURL(const AItem: TCatalogItem; const AIsMmproj: Boolean): string;
function CatalogFallbackURL(const AItem: TCatalogItem; const AIsMmproj: Boolean): string;
function ScanLocalModels(const ADir: string): TLocalModelArray;
function FindLocalByFile(const ADir, AFileName: string): TLocalModel;
function RunPythonDownload(const APython, AScript, APrimaryURL, AFallbackURL, AOutDir, AOutName: string;
  AExpected: Int64; AOnBytes: TModelBytesProc; ACancelThread: TThread; out AErr: string): Boolean;
function DownloadCatalogFiles(const AItem: TCatalogItem; const APaths: TRuntimePaths; const ADir: string;
  AOnProgress: TModelTextProc; ACancelThread: TThread; out AErr: string): Boolean;

type
  TProgressMapper = class
  public
    OnProgress: TModelTextProc;
    LabelPrefix: string;
    BaseBytes: Int64;
    TotalAll: Int64;
    procedure Bytes(AReceived, ATotal: Int64);
  end;

  TModelDownloader = class(TThread)
  private
    FItem: TCatalogItem;
    FPaths: TRuntimePaths;
    FDir: string;
    FOnProgress: TModelTextProc;
    FOnDone: TModelDoneProc;
    FLastText: string;
    FLastPct: Integer;
    FLastOk: Boolean;
    FLastErr, FLastModel, FLastMmproj, FLastAlias: string;
    procedure DoProgress(const AText: string; APct: Integer);
    procedure SyncProgress;
    procedure SyncDone;
  protected
    procedure Execute; override;
  public
    constructor Create(const AItem: TCatalogItem; const APaths: TRuntimePaths; const ADir: string;
      AOnProgress: TModelTextProc; AOnDone: TModelDoneProc);
  end;

  TLlamaStartThread = class(TThread)
  private
    FPaths: TRuntimePaths;
    FModelPath, FMmprojPath, FAlias, FError: string;
    FPort, FCtx: Integer;
    FOnDone: TLlamaDoneProc;
    FOk: Boolean;
    FPID: DWORD;
    procedure SyncDone;
  protected
    procedure Execute; override;
  public
    constructor Create(const APaths: TRuntimePaths; const AModelPath, AMmprojPath, AAlias: string;
      APort, ACtx: Integer; AOnDone: TLlamaDoneProc);
  end;

  TBootstrapThread = class(TThread)
  private
    FCfg: TBootstrapConfig;
    FPaths: TRuntimePaths;
    FNotify: TBootstrapNotify;
    FNotifyStage: TStartupStage;
    FNotifyText: string;
    FNotifyPct: Integer;
    procedure Notify(AStage: TStartupStage; const AText: string; APct: Integer);
    procedure SyncNotify;
    procedure DoDownloadProgress(const AText: string; APct: Integer);
  protected
    procedure Execute; override;
  public
    constructor Create(const ACfg: TBootstrapConfig; const APaths: TRuntimePaths; ANotify: TBootstrapNotify);
  end;

implementation

const
  ModelscopeResolveBase = 'https://www.modelscope.cn/models/';
  HfMirrorResolveBase = 'https://hf-mirror.com/';

function MakeItem(const AId, AName, AAlias, ARepo, AFile, AMmproj, ANote: string;
  ASizeMB, AMmprojMB: Integer; AVision, ADefault: Boolean): TCatalogItem;
begin
  Result.Id := AId;
  Result.Name := AName;
  Result.Alias := AAlias;
  Result.Repo := ARepo;
  Result.FileName := AFile;
  Result.MmprojFile := AMmproj;
  Result.Note := ANote;
  Result.SizeMB := ASizeMB;
  Result.MmprojMB := AMmprojMB;
  Result.Vision := AVision;
  Result.IsDefault := ADefault;
end;

function Catalog: TCatalogArray;
begin
  SetLength(Result, 6);
  Result[0] := MakeItem('qwen3-0.6b', 'Qwen3 0.6B（轻量·文本）', 'qwen3-0.6b',
    'Qwen/Qwen3-0.6B-GGUF', 'Qwen3-0.6B-Q8_0.gguf', '',
    '约 0.6 GB · 秒级下载与加载，适合快速入门和日常问答，首次启动默认自动下载。',
    610, 0, False, True);
  Result[1] := MakeItem('qwen3-1.7b', 'Qwen3 1.7B（均衡·文本）', 'qwen3-1.7b',
    'Qwen/Qwen3-1.7B-GGUF', 'Qwen3-1.7B-Q8_0.gguf', '',
    '约 1.7 GB · 质量与速度均衡，适合较长回答与代码解释。',
    1749, 0, False, False);
  Result[2] := MakeItem('qwen3-4b-2507', 'Qwen3 4B Instruct 2507（推荐·文本）', 'qwen3-4b-2507',
    'unsloth/Qwen3-4B-Instruct-2507-GGUF', 'Qwen3-4B-Instruct-2507-Q4_K_M.gguf', '',
    '约 2.3 GB · 非思考型指令模型，指令跟随更稳，适合智能体工具调用。',
    2382, 0, False, False);
  Result[3] := MakeItem('qwen3-4b', 'Qwen3 4B（文本·深度思考）', 'qwen3-4b',
    'Qwen/Qwen3-4B-GGUF', 'Qwen3-4B-Q4_K_M.gguf', '',
    '约 2.3 GB · 支持思考模式，复杂推理表现更好。',
    2382, 0, False, False);
  Result[4] := MakeItem('qwen3-vl-4b', 'Qwen3-VL 4B（推荐·识图）', 'qwen3-vl-4b',
    'Qwen/Qwen3-VL-4B-Instruct-GGUF', 'Qwen3VL-4B-Instruct-Q4_K_M.gguf',
    'mmproj-Qwen3VL-4B-Instruct-Q8_0.gguf',
    '约 2.4 GB + 433 MB 视觉适配 · 支持图片理解，顶部模型菜单会显示“识图”标记。',
    2382, 433, True, False);
  Result[5] := MakeItem('qwen3-8b', 'Qwen3 8B（高质量·文本）', 'qwen3-8b',
    'Qwen/Qwen3-8B-GGUF', 'Qwen3-8B-Q4_K_M.gguf', '',
    '约 4.8 GB · 质量更高，需要 8 GB 以上空闲内存或显卡。',
    4795, 0, False, False);
end;

function DefaultCatalogItem: TCatalogItem;
var
  L: TCatalogArray;
  I: Integer;
begin
  L := Catalog;
  for I := 0 to High(L) do
    if L[I].IsDefault then
      Exit(L[I]);
  Result := L[0];
end;

function CatalogIndexOfId(const AId: string): Integer;
var
  L: TCatalogArray;
  I: Integer;
begin
  Result := -1;
  L := Catalog;
  for I := 0 to High(L) do
    if L[I].Id = AId then
      Exit(I);
end;

function CatalogIndexOfFile(const AFileName: string): Integer;
var
  L: TCatalogArray;
  I: Integer;
begin
  Result := -1;
  L := Catalog;
  for I := 0 to High(L) do
    if SameText(L[I].FileName, ExtractFileName(AFileName)) then
      Exit(I);
end;

function CatalogHasFile(const AItem: TCatalogItem; const ADir: string): Boolean;
var
  Base: string;
begin
  Base := IncludeTrailingPathDelimiter(ADir);
  Result := FileExists(Base + AItem.FileName);
  if Result and (AItem.MmprojFile <> '') then
    Result := FileExists(Base + AItem.MmprojFile);
end;

function CatalogPrimaryURL(const AItem: TCatalogItem; const AIsMmproj: Boolean): string;
var
  F: string;
begin
  if AIsMmproj then
    F := AItem.MmprojFile
  else
    F := AItem.FileName;
  Result := ModelscopeResolveBase + AItem.Repo + '/resolve/master/' + F;
end;

function CatalogFallbackURL(const AItem: TCatalogItem; const AIsMmproj: Boolean): string;
var
  F: string;
begin
  if AIsMmproj then
    F := AItem.MmprojFile
  else
    F := AItem.FileName;
  Result := HfMirrorResolveBase + AItem.Repo + '/resolve/main/' + F;
end;

function ScanLocalModels(const ADir: string): TLocalModelArray;
var
  SR: TSearchRec;
  Base, Mmproj: string;
  Item: TLocalModel;
  CI, I, J: Integer;
  L: TCatalogArray;
  Tmp: TLocalModel;
  FSz: Int64;
begin
  Result := nil;
  if not DirectoryExists(ADir) then
    Exit;
  Base := IncludeTrailingPathDelimiter(ADir);
  L := Catalog;
  // find one sibling mmproj (prefer one whose name matches the model size hint)
  Mmproj := '';
  if FindFirst(Base + 'mmproj*.gguf', faAnyFile, SR) = 0 then
  begin
    repeat
      if (SR.Name <> '.') and (SR.Name <> '..') then
      begin
        Mmproj := Base + SR.Name;
        Break;
      end;
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;

  if FindFirst(Base + '*.gguf', faAnyFile, SR) = 0 then
  begin
    try
      repeat
        if (SR.Name = '.') or (SR.Name = '..') or (SR.Attr and faDirectory <> 0) then
          Continue;
        if Pos('mmproj', LowerCase(SR.Name)) = 1 then
          Continue;
        if Pos('.part', LowerCase(SR.Name)) > 0 then
          Continue;
        Item := Default(TLocalModel);
        Item.Path := Base + SR.Name;
        Item.FileName := SR.Name;
        FSz := 0;
        try
          with TFileStream.Create(Item.Path, fmOpenRead or fmShareDenyNone) do
            try
              FSz := Size;
            finally
              Free;
            end;
        except
          FSz := 0;
        end;
        Item.SizeMB := Integer(FSz div (1024 * 1024));
        Item.Alias := ModelAliasFromFile(SR.Name);
        Item.CatalogId := '';
        CI := -1;
        for I := 0 to High(L) do
          if SameText(L[I].FileName, SR.Name) then
          begin
            CI := I;
            Break;
          end;
        if CI >= 0 then
        begin
          Item.CatalogId := L[CI].Id;
          Item.Alias := L[CI].Alias;
          if (L[CI].MmprojFile <> '') and FileExists(Base + L[CI].MmprojFile) then
            Item.MmprojPath := Base + L[CI].MmprojFile
          else
            Item.MmprojPath := '';
        end
        else if Mmproj <> '' then
          Item.MmprojPath := Mmproj;
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Item;
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  end;

  // sort by display size ascending (smaller, faster models first)
  for I := 0 to High(Result) - 1 do
    for J := I + 1 to High(Result) do
      if Result[J].SizeMB < Result[I].SizeMB then
      begin
        Tmp := Result[I];
        Result[I] := Result[J];
        Result[J] := Tmp;
      end;
end;

function FindLocalByFile(const ADir, AFileName: string): TLocalModel;
var
  L: TLocalModelArray;
  I: Integer;
begin
  Result := Default(TLocalModel);
  L := ScanLocalModels(ADir);
  for I := 0 to High(L) do
    if SameText(L[I].FileName, ExtractFileName(AFileName)) then
      Exit(L[I]);
end;

function RunPythonDownload(const APython, AScript, APrimaryURL, AFallbackURL, AOutDir, AOutName: string;
  AExpected: Int64; AOnBytes: TModelBytesProc; ACancelThread: TThread; out AErr: string): Boolean;
var
  P: TProcess;
  Buf: array[0..8191] of Byte;
  N: Integer;
  Pending: RawByteString;
  DoneSeen: Boolean;
  ErrMsg: string;

  procedure HandleLine(const ALine: string);
  var
    Rest, RecvS, TotalS: string;
    P1: Integer;
    RecvV, TotalV: Int64;
  begin
    if Copy(ALine, 1, 9) = 'PROGRESS ' then
    begin
      Rest := Copy(ALine, 10, MaxInt);
      P1 := Pos(' ', Rest);
      if P1 <= 0 then
        Exit;
      RecvS := Copy(Rest, 1, P1 - 1);
      TotalS := Trim(Copy(Rest, P1 + 1, MaxInt));
      RecvV := StrToInt64Def(RecvS, -1);
      TotalV := StrToInt64Def(TotalS, 0);
      if (RecvV >= 0) and Assigned(AOnBytes) then
        AOnBytes(RecvV, TotalV);
    end
    else if Copy(ALine, 1, 5) = 'DONE ' then
      DoneSeen := True
    else if Copy(ALine, 1, 6) = 'ERROR ' then
      ErrMsg := Trim(Copy(ALine, 7, MaxInt));
  end;

  procedure DrainLines;
  var
    P1: Integer;
    Line: string;
  begin
    while True do
    begin
      P1 := Pos(#10, Pending);
      if P1 <= 0 then
        Break;
      Line := Copy(Pending, 1, P1 - 1);
      Delete(Pending, 1, P1);
      if (Length(Line) > 0) and (Line[Length(Line)] = #13) then
        SetLength(Line, Length(Line) - 1);
      if Line <> '' then
        HandleLine(Line);
    end;
  end;

begin
  Result := False;
  AErr := '';
  DoneSeen := False;
  ErrMsg := '';
  Pending := '';
  P := TProcess.Create(nil);
  try
    P.Executable := APython;
    P.Parameters.Add('-X');
    P.Parameters.Add('utf8');
    P.Parameters.Add(AScript);
    P.Parameters.Add('--out');
    P.Parameters.Add(AOutName);
    P.Parameters.Add('--expected');
    P.Parameters.Add(IntToStr(AExpected));
    P.Parameters.Add('--timeout');
    P.Parameters.Add('60');
    P.Parameters.Add('--url');
    P.Parameters.Add(APrimaryURL);
    if AFallbackURL <> '' then
    begin
      P.Parameters.Add('--url');
      P.Parameters.Add(AFallbackURL);
    end;
    if DirectoryExists(AOutDir) then
      P.CurrentDirectory := AOutDir;
    P.Options := [poUsePipes, poNoConsole, poStderrToOutPut];
    try
      P.Execute;
    except
      on E: Exception do
      begin
        AErr := '无法启动模型下载器：' + E.Message;
        Exit;
      end;
    end;
    while True do
    begin
      if ThreadTerminated(ACancelThread) then
      begin
        KillPID(DWORD(P.ProcessID));
        try
          P.WaitOnExit;
        except
        end;
        AErr := '已取消下载';
        Exit;
      end;
      N := 0;
      try
        N := P.Output.NumBytesAvailable;
      except
        N := 0;
      end;
      if N > SizeOf(Buf) then
        N := SizeOf(Buf);
      if N > 0 then
      begin
        N := P.Output.Read(Buf[0], N);
        if N > 0 then
        begin
          SetLength(Pending, Length(Pending) + N);
          Move(Buf[0], Pending[Length(Pending) - N + 1], N);
          DrainLines;
        end;
      end
      else
      begin
        if not P.Running then
        begin
          try
            if P.Output.NumBytesAvailable <= 0 then
              Break;
          except
            Break;
          end;
        end;
        Sleep(40);
      end;
    end;
    DrainLines;
    if not DoneSeen then
    begin
      if ErrMsg <> '' then
        AErr := ErrMsg
      else
        AErr := '下载进程异常退出（退出码 ' + IntToStr(P.ExitStatus) + '）';
      Exit;
    end;
    Result := True;
  finally
    P.Free;
  end;
end;

procedure TProgressMapper.Bytes(AReceived, ATotal: Int64);
var
  Overall: Int64;
  Pct: Int64;
  TotalHint: Int64;
begin
  if not Assigned(OnProgress) then
    Exit;
  Overall := BaseBytes + AReceived;
  if TotalAll <= 0 then
    Pct := 0
  else
    Pct := (Overall * 100) div TotalAll;
  if Pct > 99 then
    Pct := 99;
  if Pct < 0 then
    Pct := 0;
  if ATotal > 0 then
    TotalHint := ATotal
  else
    TotalHint := AReceived;
  OnProgress(LabelPrefix + ' · ' + FormatBytesHuman(AReceived) + ' / ' +
    FormatBytesHuman(TotalHint), Integer(Pct));
end;

function DownloadCatalogFiles(const AItem: TCatalogItem; const APaths: TRuntimePaths; const ADir: string;
  AOnProgress: TModelTextProc; ACancelThread: TThread; out AErr: string): Boolean;
var
  Base: string;
  MainPath, MmPath: string;
  MainBytes, MmBytes, TotalAll: Int64;
  Mapper: TProgressMapper;
begin
  Result := False;
  AErr := '';
  if not EnsureDir(ADir) then
  begin
    AErr := '无法创建模型目录：' + ADir;
    Exit;
  end;
  if not APaths.HasDownloader then
  begin
    AErr := '内置运行时缺少模型下载器（zagentchat_dl.py）';
    Exit;
  end;
  Base := IncludeTrailingPathDelimiter(ADir);
  MainPath := Base + AItem.FileName;
  MmPath := '';
  if AItem.MmprojFile <> '' then
    MmPath := Base + AItem.MmprojFile;
  MainBytes := Int64(AItem.SizeMB) * 1024 * 1024;
  if MainBytes <= 0 then
    MainBytes := 1;
  MmBytes := Int64(AItem.MmprojMB) * 1024 * 1024;
  TotalAll := MainBytes + MmBytes;
  Mapper := TProgressMapper.Create;
  try
    Mapper.OnProgress := AOnProgress;
    Mapper.TotalAll := TotalAll;

    if not FileExists(MainPath) then
    begin
      Mapper.LabelPrefix := '正在下载 ' + AItem.Name;
      Mapper.BaseBytes := 0;
      if Assigned(AOnProgress) then
        AOnProgress(Mapper.LabelPrefix + ' · 准备中…', 0);
      if not RunPythonDownload(APaths.PythonExe, APaths.DlScript,
        CatalogPrimaryURL(AItem, False), CatalogFallbackURL(AItem, False),
        ADir, AItem.FileName, MainBytes, @Mapper.Bytes, ACancelThread, AErr) then
        Exit;
    end;

    if (MmPath <> '') and (not FileExists(MmPath)) then
    begin
      Mapper.LabelPrefix := '正在下载视觉适配 ' + AItem.Name;
      Mapper.BaseBytes := MainBytes;
      if Assigned(AOnProgress) then
        AOnProgress(Mapper.LabelPrefix + ' · 准备中…', 85);
      if not RunPythonDownload(APaths.PythonExe, APaths.DlScript,
        CatalogPrimaryURL(AItem, True), CatalogFallbackURL(AItem, True),
        ADir, AItem.MmprojFile, MmBytes, @Mapper.Bytes, ACancelThread, AErr) then
        Exit;
    end;
  finally
    Mapper.Free;
  end;
  if Assigned(AOnProgress) then
    AOnProgress('下载完成', 100);
  Result := True;
end;

{ --------------------------------------------------------------------------- }
{ TModelDownloader                                                           }
{ --------------------------------------------------------------------------- }

constructor TModelDownloader.Create(const AItem: TCatalogItem; const APaths: TRuntimePaths;
  const ADir: string; AOnProgress: TModelTextProc; AOnDone: TModelDoneProc);
begin
  inherited Create(False);
  FreeOnTerminate := True;
  FItem := AItem;
  FPaths := APaths;
  FDir := ADir;
  FOnProgress := AOnProgress;
  FOnDone := AOnDone;
  FLastPct := 0;
end;

procedure TModelDownloader.DoProgress(const AText: string; APct: Integer);
begin
  FLastText := AText;
  FLastPct := APct;
  if not Terminated then
    Synchronize(@SyncProgress);
end;

procedure TModelDownloader.SyncProgress;
begin
  if Assigned(FOnProgress) then
    FOnProgress(FLastText, FLastPct);
end;

procedure TModelDownloader.Execute;
var
  Err, MainPath, MmPath: string;
begin
  MainPath := IncludeTrailingPathDelimiter(FDir) + FItem.FileName;
  MmPath := '';
  if FItem.MmprojFile <> '' then
    MmPath := IncludeTrailingPathDelimiter(FDir) + FItem.MmprojFile;
  FLastOk := DownloadCatalogFiles(FItem, FPaths, FDir, @DoProgress, Self, Err);
  if Terminated then
    Exit;
  if FLastOk then
  begin
    FLastErr := '';
    FLastModel := MainPath;
    FLastMmproj := MmPath;
    FLastAlias := FItem.Alias;
  end
  else
  begin
    FLastErr := Err;
    FLastModel := '';
    FLastMmproj := '';
    FLastAlias := '';
  end;
  Synchronize(@SyncDone);
end;

procedure TModelDownloader.SyncDone;
begin
  if Assigned(FOnDone) then
    FOnDone(FLastOk, FLastErr, FLastModel, FLastMmproj, FLastAlias);
end;

{ --------------------------------------------------------------------------- }
{ TLlamaStartThread                                                          }
{ --------------------------------------------------------------------------- }

constructor TLlamaStartThread.Create(const APaths: TRuntimePaths; const AModelPath, AMmprojPath,
  AAlias: string; APort, ACtx: Integer; AOnDone: TLlamaDoneProc);
begin
  inherited Create(False);
  FreeOnTerminate := True;
  FPaths := APaths;
  FModelPath := AModelPath;
  FMmprojPath := AMmprojPath;
  FAlias := AAlias;
  FPort := APort;
  FCtx := ACtx;
  FOnDone := AOnDone;
end;

procedure TLlamaStartThread.Execute;
var
  Backend, LogFile: string;
  PID: DWORD;
  Err: string;
  T0: QWord;
  Ready: Boolean;
begin
  Backend := 'http://127.0.0.1:' + IntToStr(FPort);
  FOk := False;
  FPID := 0;
  FError := '';
  if ProbeOpenAI(Backend, 1500) then
  begin
    FError := '本地推理端口 ' + IntToStr(FPort) + ' 已被占用，请关闭占用该端口的程序';
    Synchronize(@SyncDone);
    Exit;
  end;
  if not StartLlamaProcess(FPaths, FModelPath, FMmprojPath, FAlias, FPort, FCtx, PID, Err) then
  begin
    FError := Err;
    Synchronize(@SyncDone);
    Exit;
  end;
  FPID := PID;
  T0 := GetTickCount64;
  Ready := False;
  while (GetTickCount64 - T0 < 180000) and (not Terminated) do
  begin
    if ProbeOpenAI(Backend, 1500) then
    begin
      Ready := True;
      Break;
    end;
    Sleep(500);
  end;
  if Terminated then
  begin
    KillFromPidFile('llama');
    Exit;
  end;
  if not Ready then
  begin
    LogFile := IncludeTrailingPathDelimiter(FPaths.LogsDir) + 'llama-server.log';
    FError := '本地模型启动超时，请检查日志：' + ReadFileTail(LogFile, 240);
    KillFromPidFile('llama');
    FPID := 0;
    Synchronize(@SyncDone);
    Exit;
  end;
  FOk := True;
  Synchronize(@SyncDone);
end;

procedure TLlamaStartThread.SyncDone;
begin
  if Assigned(FOnDone) then
    FOnDone(FOk, FError, FPID);
end;

{ --------------------------------------------------------------------------- }
{ TBootstrapThread                                                           }
{ --------------------------------------------------------------------------- }

constructor TBootstrapThread.Create(const ACfg: TBootstrapConfig; const APaths: TRuntimePaths;
  ANotify: TBootstrapNotify);
begin
  inherited Create(False);
  FreeOnTerminate := False;
  FCfg := ACfg;
  FPaths := APaths;
  FNotify := ANotify;
  FNotifyPct := -1;
end;

procedure TBootstrapThread.Notify(AStage: TStartupStage; const AText: string; APct: Integer);
begin
  FNotifyStage := AStage;
  FNotifyText := AText;
  FNotifyPct := APct;
  Synchronize(@SyncNotify);
end;

procedure TBootstrapThread.SyncNotify;
begin
  if Assigned(FNotify) then
    FNotify(FNotifyStage, FNotifyText, FNotifyPct);
end;

procedure TBootstrapThread.DoDownloadProgress(const AText: string; APct: Integer);
begin
  if not Terminated then
    Notify(ssDownload, AText, APct);
end;

procedure TBootstrapThread.Execute;
var
  BackendBase, Err, SelectedPath, MmprojPath, Alias, RelayErr: string;
  Local: TLocalModelArray;
  I, CI: Integer;
  CI2: Integer;
  Picked: TLocalModel;
  HaveModel, CloudConfigured, Ok, Ready: Boolean;
  Item: TCatalogItem;
  T0: QWord;
  PID: DWORD;
  LogFile: string;
begin
  Alias := '';
  Notify(ssGateway, '正在检测 Z-AgentHub 运行环境…', -1);
  if ProbeGateway(FCfg.BaseURL, 2500) then
  begin
    Notify(ssReady, '已连接 Z-AgentHub 网关', 100);
    Exit;
  end;
  if Terminated then
    Exit;
  if not FCfg.AutoStart then
  begin
    Notify(ssError, '未检测到网关，请在“设置”中开启自动启动或手动启动 Z-AgentHub', 0);
    Exit;
  end;
  if not IsLocalBaseURL(FCfg.BaseURL) then
  begin
    Notify(ssError, '无法连接网关地址：' + NormalizeBaseURL2(FCfg.BaseURL), 0);
    Exit;
  end;
  if not FPaths.HasHub then
  begin
    Notify(ssError, '未找到内置 Z-AgentHub 运行时，请使用安装版或把 runtime 目录放到程序旁边', 0);
    Exit;
  end;

  CloudConfigured := (Trim(FCfg.DeepSeekKey) <> '') or (Trim(FCfg.OpenAIKey) <> '');
  BackendBase := 'http://127.0.0.1:' + IntToStr(FCfg.LlamaPort);

  // 1) bring up the local model server before relay so relay's model cache sees it
  if FCfg.UseExternalLocal then
  begin
    BackendBase := NormalizeBaseURL2(FCfg.ExternalLocalURL);
    if BackendBase = '' then
      BackendBase := 'http://127.0.0.1:1234/v1';
    if not ProbeOpenAI(BackendBase, 2000) then
      Notify(ssInfo, '外部本地模型服务未响应，将继续连接云端账号', -1);
  end
  else if FPaths.HasLlama then
  begin
    if not ProbeOpenAI(BackendBase, 1200) then
    begin
      Local := ScanLocalModels(FCfg.ModelsDir);
      Picked := Default(TLocalModel);
      HaveModel := False;
      if Trim(FCfg.SelectedModelFile) <> '' then
      begin
        for I := 0 to High(Local) do
          if SameText(Local[I].FileName, ExtractFileName(FCfg.SelectedModelFile)) then
          begin
            Picked := Local[I];
            HaveModel := True;
            Break;
          end;
      end;
      if (not HaveModel) and (Length(Local) > 0) then
      begin
        CI := CatalogIndexOfId(DefaultCatalogItem.Id);
        for I := 0 to High(Local) do
          if (Local[I].CatalogId <> '') and (CI >= 0) and (Local[I].CatalogId = DefaultCatalogItem.Id) then
          begin
            Picked := Local[I];
            HaveModel := True;
            Break;
          end;
        if not HaveModel then
        begin
          Picked := Local[0];
          HaveModel := True;
        end;
      end;
      if (not HaveModel) and FCfg.AutoDownloadModel and (not CloudConfigured) then
      begin
        Item := DefaultCatalogItem;
        Notify(ssDownload, '首次启动：正在下载默认轻量模型 ' + Item.Name + '（约 ' +
          IntToStr(Item.SizeMB) + ' MB）…', 0);
        Ok := DownloadCatalogFiles(Item, FPaths, FCfg.ModelsDir, @DoDownloadProgress, Self, Err);
        if Terminated then
          Exit;
        if Ok then
        begin
          Picked := FindLocalByFile(FCfg.ModelsDir, Item.FileName);
          HaveModel := Picked.FileName <> '';
        end
        else
          Notify(ssInfo, '默认模型下载失败：' + Copy(Err, 1, 90) + '，稍后可在“模型中心”重试', -1);
      end;
      if HaveModel then
      begin
        SelectedPath := Picked.Path;
        MmprojPath := Picked.MmprojPath;
        Alias := Picked.Alias;
        CI2 := CatalogIndexOfId(Picked.CatalogId);
        Notify(ssLocal, '正在加载本地模型 ' + Alias + '…', -1);
        if not StartLlamaProcess(FPaths, SelectedPath, MmprojPath, Alias, FCfg.LlamaPort, FCfg.LlamaCtx, PID, Err) then
          Notify(ssInfo, '本地模型启动失败：' + Copy(Err, 1, 90), -1)
        else
        begin
          T0 := GetTickCount64;
          Ready := False;
          while (GetTickCount64 - T0 < 180000) and (not Terminated) do
          begin
            if ProbeOpenAI(BackendBase, 1500) then
            begin
              Ready := True;
              Break;
            end;
            Sleep(500);
          end;
          if Terminated then
          begin
            KillFromPidFile('llama');
            Exit;
          end;
          if not Ready then
          begin
            KillFromPidFile('llama');
            LogFile := IncludeTrailingPathDelimiter(FPaths.LogsDir) + 'llama-server.log';
            Notify(ssInfo, '本地模型加载超时：' + Copy(ReadFileTail(LogFile, 160), 1, 90), -1);
          end;
          if CI2 >= 0 then ;
        end;
      end
      else if (not CloudConfigured) and (not FCfg.AutoDownloadModel) then
        Notify(ssInfo, '暂无本地模型，可在“模型中心”下载，或配置 DeepSeek/OpenAI 账号', -1);
    end;
  end;

  if Terminated then
    Exit;

  // 2) start the bundled Z-AgentHub relay gateway
  Notify(ssGateway, '正在启动 Z-AgentHub 智能体运行时…', -1);
  if not StartRelayProcess(FPaths, FCfg.BaseURL, BackendBase,
    FCfg.DeepSeekKey, FCfg.DeepSeekModel, FCfg.OpenAIKey, FCfg.OpenAIBase, FCfg.OpenAIModel,
    PID, RelayErr) then
  begin
    Notify(ssError, RelayErr, 0);
    Exit;
  end;
  T0 := GetTickCount64;
  Ready := False;
  while (GetTickCount64 - T0 < 45000) and (not Terminated) do
  begin
    if ProbeGateway(FCfg.BaseURL, 1500) then
    begin
      Ready := True;
      Break;
    end;
    Sleep(500);
  end;
  if Terminated then
  begin
    KillFromPidFile('relay');
    Exit;
  end;
  if not Ready then
  begin
    KillFromPidFile('relay');
    LogFile := IncludeTrailingPathDelimiter(FPaths.LogsDir) + 'relay.log';
    Notify(ssError, 'Z-AgentHub 运行时启动失败：' + Copy(ReadFileTail(LogFile, 220), 1, 110), 0);
    Exit;
  end;
  if Alias <> '' then
    Notify(ssReady, '运行时就绪 · 本地模型 ' + Alias, 100)
  else
    Notify(ssReady, '运行时就绪', 100);
end;

end.