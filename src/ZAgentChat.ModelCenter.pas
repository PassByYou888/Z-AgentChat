unit ZAgentChat.ModelCenter;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }


{ Model center dialog: browse the built-in GGUF catalog (ModelScope primary,
  HF mirror fallback), download models at runtime with progress, scan the
  local models folder for user supplied GGUF files and start / switch the
  bundled llama-server engine. Standard LCL controls live in
  ZAgentChat.ModelCenter.lfm. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  ComCtrls, ZAgentChat.Models, ZAgentChat.Runtime, ZAgentChat.Store,
  ZAgentChat.Theme, ZAgentChat.Types;

type
  TModelCenterForm = class(TForm)
    LblTitle: TLabel;
    LblSub: TLabel;
    LblCatalog: TLabel;
    LbCatalog: TListBox;
    LblDetail: TLabel;
    BtnDownload: TButton;
    BtnCancelDl: TButton;
    Progress: TProgressBar;
    LblProgress: TLabel;
    LblLocal: TLabel;
    BtnOpenDir: TButton;
    BtnRefresh: TButton;
    LbLocal: TListBox;
    LblRuntime: TLabel;
    BtnUse: TButton;
    BtnDelete: TButton;
    BtnClose: TButton;
    Timer1: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure BtnDownloadClick(Sender: TObject);
    procedure BtnCancelDlClick(Sender: TObject);
    procedure BtnUseClick(Sender: TObject);
    procedure BtnDeleteClick(Sender: TObject);
    procedure BtnOpenDirClick(Sender: TObject);
    procedure BtnRefreshClick(Sender: TObject);
    procedure BtnCloseClick(Sender: TObject);
    procedure LbCatalogClick(Sender: TObject);
    procedure LbLocalClick(Sender: TObject);
    procedure Timer1Timer(Sender: TObject);
  private
    FSettings: TAppSettings;
    FTheme: TThemeKind;
    FPaths: TRuntimePaths;
    FCatalog: TCatalogArray;
    FLocal: TLocalModelArray;
    FDownloader: TModelDownloader;
    FStarter: TLlamaStartThread;
    FBusy: Boolean;
    FChanged: Boolean;
    FTicks: Integer;
    FOpModelPath, FOpMmprojPath, FOpAlias, FOpCatalogId: string;
    procedure ApplyTheme;
    procedure FillCatalog(const ASelectId: string);
    procedure FillLocal(const ASelectFile: string);
    procedure UpdateDetail;
    procedure UpdateButtons;
    procedure UpdateRuntimeStatus;
    procedure OnDownloadProgress(const AText: string; APct: Integer);
    procedure OnDownloadDone(AOk: Boolean; const AError, AModelPath, AMmprojPath, AAlias: string);
    procedure OnLlamaDone(AOk: Boolean; const AError: string; APID: DWORD);
    function SelectedCatalogIndex: Integer;
    procedure StartModel(const AModelPath, AMmprojPath, AAlias, ACatalogId: string);
  public
    procedure Init(ASettings: TAppSettings; ATheme: TThemeKind);
    property Changed: Boolean read FChanged;
  end;

implementation

{$R *.lfm}

function SizeText(AMB: Integer): string;
begin
  if AMB >= 1024 then
    Result := Format('%.1f GB', [AMB / 1024.0])
  else
    Result := IntToStr(AMB) + ' MB';
end;

procedure TModelCenterForm.FormCreate(Sender: TObject);
begin
  FSettings := nil;
  FTheme := tkLight;
  FChanged := False;
  FBusy := False;
  FTicks := 0;
  FDownloader := nil;
  FStarter := nil;
  Progress.Position := 0;
  BtnClose.Default := True;
end;

procedure TModelCenterForm.Init(ASettings: TAppSettings; ATheme: TThemeKind);
begin
  FSettings := ASettings;
  FTheme := ATheme;
  FPaths := DetectRuntime;
  FCatalog := Catalog;
  ApplyTheme;
  FillCatalog(FSettings.LocalModelFile);
  FillLocal(FSettings.LocalModelFile);
  UpdateDetail;
  UpdateButtons;
  UpdateRuntimeStatus;
  Timer1.Enabled := True;
end;

procedure TModelCenterForm.ApplyTheme;
var
  P: TPalette;
  I: Integer;
  B: TButton;
begin
  P := GetThemePalette(FTheme);
  Self.Color := P.Bg;
  LblTitle.Font.Color := P.Text;
  LblSub.Font.Color := P.TextSub;
  LblCatalog.Font.Color := P.Text;
  LblLocal.Font.Color := P.Text;
  LblDetail.Font.Color := P.TextSub;
  LblRuntime.Font.Color := P.TextSub;
  LblProgress.Font.Color := P.TextSub;
  LbCatalog.Color := P.Card;
  LbCatalog.Font.Color := P.Text;
  LbLocal.Color := P.Card;
  LbLocal.Font.Color := P.Text;
  // theme the flat buttons through the palette
  for I := 0 to ComponentCount - 1 do
    if Components[I] is TButton then
    begin
      B := TButton(Components[I]);
      B.Font.Color := P.Text;
    end;
  BtnDownload.Font.Style := [fsBold];
end;

procedure TModelCenterForm.FillCatalog(const ASelectId: string);
var
  I, Sel: Integer;
  Installed: Boolean;
  Line: string;
begin
  LbCatalog.Items.BeginUpdate;
  try
    LbCatalog.Items.Clear;
    Sel := -1;
    for I := 0 to High(FCatalog) do
    begin
      Installed := CatalogHasFile(FCatalog[I], FPaths.ModelsDir);
      Line := FCatalog[I].Name + '  ·  ' + SizeText(FCatalog[I].SizeMB);
      if FCatalog[I].MmprojFile <> '' then
        Line := Line + ' + ' + SizeText(FCatalog[I].MmprojMB);
      if Installed then
        Line := Line + '  ·  已安装'
      else
        Line := Line + '  ·  未安装';
      LbCatalog.Items.Add(Line);
      if (ASelectId <> '') and (FCatalog[I].Id = ASelectId) then
        Sel := I;
    end;
    if (Sel < 0) and (LbCatalog.Items.Count > 0) then
      Sel := 0;
    LbCatalog.ItemIndex := Sel;
  finally
    LbCatalog.Items.EndUpdate;
  end;
end;

procedure TModelCenterForm.FillLocal(const ASelectFile: string);
var
  I, Sel: Integer;
  Line: string;
begin
  FLocal := ScanLocalModels(FPaths.ModelsDir);
  LbLocal.Items.BeginUpdate;
  try
    LbLocal.Items.Clear;
    Sel := -1;
    for I := 0 to High(FLocal) do
    begin
      Line := FLocal[I].FileName + '  ·  ' + SizeText(FLocal[I].SizeMB);
      if FLocal[I].Alias <> '' then
        Line := Line + '  ·  ' + FLocal[I].Alias;
      if FLocal[I].MmprojPath <> '' then
        Line := Line + '  ·  含视觉适配';
      LbLocal.Items.Add(Line);
      if (ASelectFile <> '') and SameText(FLocal[I].FileName, ExtractFileName(ASelectFile)) then
        Sel := I;
    end;
    if (Sel < 0) and (LbLocal.Items.Count > 0) then
      Sel := 0;
    LbLocal.ItemIndex := Sel;
  finally
    LbLocal.Items.EndUpdate;
  end;
end;

function TModelCenterForm.SelectedCatalogIndex: Integer;
begin
  Result := LbCatalog.ItemIndex;
  if (Result < 0) or (Result >= Length(FCatalog)) then
    Result := -1;
end;

procedure TModelCenterForm.UpdateDetail;
var
  Idx: Integer;
  Line: string;
begin
  Idx := SelectedCatalogIndex;
  if Idx < 0 then
  begin
    LblDetail.Caption := '选择一个模型查看说明';
    Exit;
  end;
  Line := FCatalog[Idx].Note;
  if CatalogHasFile(FCatalog[Idx], FPaths.ModelsDir) then
    Line := Line + '  当前状态：已下载，可直接点击“下载并使用”切换。'
  else
    Line := Line + '  当前状态：未下载，点击“下载并使用”将自动下载并启动。';
  LblDetail.Caption := Line;
end;

procedure TModelCenterForm.UpdateButtons;
var
  HasCat, HasLoc: Boolean;
begin
  HasCat := SelectedCatalogIndex >= 0;
  HasLoc := (LbLocal.ItemIndex >= 0) and (LbLocal.ItemIndex < Length(FLocal));
  BtnDownload.Enabled := (not FBusy) and HasCat;
  BtnUse.Enabled := (not FBusy) and HasLoc;
  BtnDelete.Enabled := (not FBusy) and HasLoc;
  BtnRefresh.Enabled := not FBusy;
  BtnOpenDir.Enabled := not FBusy;
  BtnCancelDl.Enabled := FBusy and (FDownloader <> nil);
end;

procedure TModelCenterForm.UpdateRuntimeStatus;
var
  Backend, Txt, Alias: string;
begin
  if FSettings = nil then
    Exit;
  if FSettings.UseExternalLocal then
  begin
    Backend := FSettings.ExternalLocalURL;
    if ProbeOpenAI(Backend, 700) then
      LblRuntime.Caption := '本地推理服务：使用外部服务 ' + NormalizeBaseURL2(Backend) + '（运行中）'
    else
      LblRuntime.Caption := '本地推理服务：使用外部服务 ' + NormalizeBaseURL2(Backend) + '（未响应）';
    Exit;
  end;
  Backend := 'http://127.0.0.1:' + IntToStr(FSettings.LlamaPort);
  if ProbeOpenAI(Backend + '/v1', 700) then
  begin
    Alias := FSettings.LocalModelFile;
    Txt := '';
    if Assigned(LblRuntime) then ;
    if (Alias <> '') then
    begin
      Alias := ModelAliasFromFile(Alias);
      Txt := ' · ' + Alias;
    end;
    LblRuntime.Caption := '本地推理服务：运行中' + Txt + ' · ' + Backend + '（内置 llama.cpp）';
  end
  else
    LblRuntime.Caption := '本地推理服务：未启动 · 点击“下载并使用”或“使用此模型”一键启动';
end;

procedure TModelCenterForm.LbCatalogClick(Sender: TObject);
begin
  UpdateDetail;
  UpdateButtons;
end;

procedure TModelCenterForm.LbLocalClick(Sender: TObject);
begin
  UpdateButtons;
end;

procedure TModelCenterForm.Timer1Timer(Sender: TObject);
begin
  Inc(FTicks);
  if (FTicks mod 4) = 0 then
    UpdateRuntimeStatus;
end;

procedure TModelCenterForm.BtnDownloadClick(Sender: TObject);
var
  Idx: Integer;
  Item: TCatalogItem;
  Base: string;
begin
  if FBusy then
    Exit;
  Idx := SelectedCatalogIndex;
  if Idx < 0 then
    Exit;
  Item := FCatalog[Idx];
  Base := IncludeTrailingPathDelimiter(FPaths.ModelsDir);
  if CatalogHasFile(Item, FPaths.ModelsDir) then
  begin
    StartModel(Base + Item.FileName, Base + Item.MmprojFile, Item.Alias, Item.Id);
    Exit;
  end;
  if not FPaths.HasDownloader then
  begin
    LblProgress.Caption := '缺少内置下载器，请使用安装版';
    Exit;
  end;
  FBusy := True;
  Progress.Position := 0;
  LblProgress.Caption := '准备下载 ' + Item.Name + ' …';
  FOpCatalogId := Item.Id;
  FDownloader := TModelDownloader.Create(Item, FPaths, FPaths.ModelsDir,
    @OnDownloadProgress, @OnDownloadDone);
  UpdateButtons;
  UpdateDetail;
end;

procedure TModelCenterForm.OnDownloadProgress(const AText: string; APct: Integer);
begin
  if not FBusy then
    Exit;
  if APct < 0 then
    APct := 0;
  if APct > 100 then
    APct := 100;
  Progress.Position := APct;
  LblProgress.Caption := AText;
end;

procedure TModelCenterForm.OnDownloadDone(AOk: Boolean; const AError, AModelPath, AMmprojPath, AAlias: string);
begin
  FDownloader := nil;
  if not AOk then
  begin
    FBusy := False;
    Progress.Position := 0;
    LblProgress.Caption := '下载失败：' + Copy(AError, 1, 70);
    FillCatalog(FOpCatalogId);
    UpdateButtons;
    UpdateDetail;
    Exit;
  end;
  Progress.Position := 100;
  FillCatalog(FOpCatalogId);
  UpdateDetail;
  // keep FBusy true while switching to the starting phase
  StartModel(AModelPath, AMmprojPath, AAlias, FOpCatalogId);
end;

procedure TModelCenterForm.StartModel(const AModelPath, AMmprojPath, AAlias, ACatalogId: string);
begin
  if FBusy and (FStarter = nil) and (FDownloader = nil) then
    FBusy := False;
  if FBusy then
    Exit;
  if not FileExists(AModelPath) then
  begin
    LblProgress.Caption := '模型文件不存在';
    Exit;
  end;
  // switching to the built-in engine: leave external local service mode
  if FSettings.UseExternalLocal then
  begin
    FSettings.UseExternalLocal := False;
    FSettings.Save(SettingsFile);
    FChanged := True;
  end;
  if not FPaths.HasLlama then
  begin
    LblProgress.Caption := '缺少内置 llama-server，请使用安装版';
    Exit;
  end;
  KillFromPidFile('llama');
  Sleep(200);
  FBusy := True;
  FOpModelPath := AModelPath;
  FOpMmprojPath := AMmprojPath;
  FOpAlias := AAlias;
  FOpCatalogId := ACatalogId;
  Progress.Position := 0;
  LblProgress.Caption := '正在加载本地模型 ' + AAlias + '（首次加载需要几秒）…';
  FStarter := TLlamaStartThread.Create(FPaths, AModelPath, AMmprojPath, AAlias,
    FSettings.LlamaPort, FSettings.LlamaContext, @OnLlamaDone);
  UpdateButtons;
end;

procedure TModelCenterForm.OnLlamaDone(AOk: Boolean; const AError: string; APID: DWORD);
begin
  FStarter := nil;
  FBusy := False;
  if AOk then
  begin
    Progress.Position := 100;
    FSettings.LocalModelFile := ExtractFileName(FOpModelPath);
    FSettings.Model := 'local/' + FOpAlias;
    FSettings.Save(SettingsFile);
    FChanged := True;
    LblProgress.Caption := '已启动：' + FOpAlias;
    FillCatalog(FOpCatalogId);
    FillLocal(FSettings.LocalModelFile);
    UpdateDetail;
  end
  else
  begin
    Progress.Position := 0;
    LblProgress.Caption := '启动失败：' + Copy(AError, 1, 70);
  end;
  UpdateButtons;
  UpdateRuntimeStatus;
end;

procedure TModelCenterForm.BtnCancelDlClick(Sender: TObject);
begin
  if FDownloader <> nil then
  begin
    FDownloader.Terminate;
    LblProgress.Caption := '正在取消下载…';
  end;
end;

procedure TModelCenterForm.BtnUseClick(Sender: TObject);
var
  Idx: Integer;
  M: TLocalModel;
begin
  if FBusy then
    Exit;
  Idx := LbLocal.ItemIndex;
  if (Idx < 0) or (Idx >= Length(FLocal)) then
    Exit;
  M := FLocal[Idx];
  StartModel(M.Path, M.MmprojPath, M.Alias, M.CatalogId);
end;

procedure TModelCenterForm.BtnDeleteClick(Sender: TObject);
var
  Idx: Integer;
  M: TLocalModel;
  RunningMatch: Boolean;
begin
  if FBusy then
    Exit;
  Idx := LbLocal.ItemIndex;
  if (Idx < 0) or (Idx >= Length(FLocal)) then
    Exit;
  M := FLocal[Idx];
  if MessageDlg('确定删除本地模型文件吗？' + #10 + M.FileName + #10 + '删除后需要重新下载才能使用。',
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  RunningMatch := SameText(ExtractFileName(FSettings.LocalModelFile), M.FileName);
  if RunningMatch then
  begin
    KillFromPidFile('llama');
    FSettings.LocalModelFile := '';
    FChanged := True;
  end;
  if FileExists(M.Path) then
    DeleteFile(M.Path);
  if (M.MmprojPath <> '') and FileExists(M.MmprojPath) then
    DeleteFile(M.MmprojPath);
  LblProgress.Caption := '已删除：' + M.FileName;
  FillLocal(FSettings.LocalModelFile);
  FillCatalog(FSettings.LocalModelFile);
  UpdateDetail;
  UpdateButtons;
  UpdateRuntimeStatus;
end;

procedure TModelCenterForm.BtnOpenDirClick(Sender: TObject);
begin
  EnsureDir(FPaths.ModelsDir);
  {$IFDEF MSWINDOWS}
  ExecuteProcess('explorer.exe', [FPaths.ModelsDir]);
  {$ENDIF}
end;

procedure TModelCenterForm.BtnRefreshClick(Sender: TObject);
var
  CatSel: string;
begin
  if SelectedCatalogIndex >= 0 then
    CatSel := FCatalog[SelectedCatalogIndex].Id
  else
    CatSel := '';
  FillCatalog(CatSel);
  FillLocal(FSettings.LocalModelFile);
  UpdateDetail;
  UpdateButtons;
  UpdateRuntimeStatus;
  LblProgress.Caption := '列表已刷新';
end;

procedure TModelCenterForm.BtnCloseClick(Sender: TObject);
begin
  if FBusy then
  begin
    LblProgress.Caption := '任务进行中，请等待完成或先取消下载';
    Exit;
  end;
  Close;
end;

procedure TModelCenterForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if FBusy then
  begin
    CanClose := False;
    LblProgress.Caption := '任务进行中，请等待完成或先取消下载';
    Exit;
  end;
  Timer1.Enabled := False;
  CanClose := True;
end;

end.