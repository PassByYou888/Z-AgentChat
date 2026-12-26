unit ZAgentChat.SearchConfigForm;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }

{ ZSearch Studio bridge settings dialog. Standard LCL controls arranged in
  ZAgentChat.SearchConfigForm.lfm. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls,
  ZAgentChat.Types, ZAgentChat.Store, ZAgentChat.Theme, ZAgentChat.Search;

type
  TSearchConfigForm = class(TForm)
    LblTitle: TLabel;
    LblSub: TLabel;
    LblMode: TLabel;
    CbMode: TComboBox;
    LblModeHint: TLabel;
    LblExe: TLabel;
    EdExe: TEdit;
    BtnDetect: TButton;
    LblExeHint: TLabel;
    LblEngines: TLabel;
    EdEngines: TEdit;
    LblEnginesHint: TLabel;
    LblTimeout: TLabel;
    EdTimeout: TEdit;
    LblTimeoutHint: TLabel;
    BtnOpen: TButton;
    LblStatus: TLabel;
    BtnCancel: TButton;
    BtnSave: TButton;
    procedure FormCreate(Sender: TObject);
    procedure BtnDetectClick(Sender: TObject);
    procedure BtnOpenClick(Sender: TObject);
    procedure BtnCancelClick(Sender: TObject);
    procedure BtnSaveClick(Sender: TObject);
  private
    FTheme: TThemeKind;
    FSource: TAppSettings;
    FDetected: string;
    procedure ApplyTheme;
    procedure ShowStatus(const AText: string; AIsError: Boolean);
    procedure UpdateDetectedLabel(const APath: string);
  public
    procedure LoadFromConfig(ASettings: TAppSettings; ATheme: TThemeKind);
    procedure SaveToConfig;
  end;

implementation

{$R *.lfm}

procedure TSearchConfigForm.FormCreate(Sender: TObject);
begin
  CbMode.Items.Clear;
  CbMode.Items.Add('自动判断（推荐）');
  CbMode.Items.Add('总是联网');
  CbMode.Items.Add('关闭联网');
  CbMode.ItemIndex := 0;
  BtnSave.Default := True;
  BtnCancel.Cancel := True;
end;

procedure TSearchConfigForm.ApplyTheme;
var
  P: TPalette;

  procedure StyleEdit(E: TEdit);
  begin
    E.Color := P.Card;
    E.Font.Color := P.Text;
  end;

begin
  P := GetThemePalette(FTheme);
  Self.Color := P.Bg;
  LblTitle.Font.Color := P.Text;
  LblSub.Font.Color := P.TextSub;
  LblMode.Font.Color := P.Text;
  LblModeHint.Font.Color := P.TextSub;
  LblExe.Font.Color := P.Text;
  LblExeHint.Font.Color := P.TextSub;
  LblEngines.Font.Color := P.Text;
  LblEnginesHint.Font.Color := P.TextSub;
  LblTimeout.Font.Color := P.Text;
  LblTimeoutHint.Font.Color := P.TextSub;
  StyleEdit(EdExe);
  StyleEdit(EdEngines);
  StyleEdit(EdTimeout);
  CbMode.Color := P.Card;
  CbMode.Font.Color := P.Text;
end;

procedure TSearchConfigForm.ShowStatus(const AText: string; AIsError: Boolean);
var
  P: TPalette;
begin
  P := GetThemePalette(FTheme);
  LblStatus.Caption := AText;
  if AIsError then
    LblStatus.Font.Color := P.Err
  else
    LblStatus.Font.Color := P.Ok;
end;

procedure TSearchConfigForm.UpdateDetectedLabel(const APath: string);
begin
  if APath <> '' then
    ShowStatus('已检测到：' + APath, False)
  else
    ShowStatus('未找到 ZSearch Studio，请安装或手动指定 app\zsearch.exe 路径', True);
end;

procedure TSearchConfigForm.LoadFromConfig(ASettings: TAppSettings; ATheme: TThemeKind);
var
  M: TSearchMode;
  Found: string;
begin
  FSource := ASettings;
  FTheme := ATheme;
  M := SearchModeFromStr(ASettings.SearchMode);
  case M of
    smAlways: CbMode.ItemIndex := 1;
    smOff: CbMode.ItemIndex := 2;
  else
    CbMode.ItemIndex := 0;
  end;
  EdExe.Text := ASettings.SearchExe;
  EdEngines.Text := ASettings.SearchEngines;
  EdTimeout.Text := IntToStr(ASettings.SearchTimeoutSec);
  FDetected := LocateZSearchExe(EdExe.Text);
  if (FDetected <> '') and (Trim(EdExe.Text) = '') then
    Found := FDetected
  else
    Found := FDetected;
  LblStatus.Caption := '';
  ApplyTheme;
  if Found <> '' then
    ShowStatus('已检测到：' + Found, False);
end;

procedure TSearchConfigForm.SaveToConfig;
var
  N: Integer;
begin
  if FSource = nil then Exit;
  case CbMode.ItemIndex of
    1: FSource.SearchMode := 'always';
    2: FSource.SearchMode := 'off';
  else
    FSource.SearchMode := 'auto';
  end;
  FSource.SearchExe := Trim(EdExe.Text);
  FSource.SearchEngines := Trim(EdEngines.Text);
  N := StrToIntDef(Trim(EdTimeout.Text), 60);
  if N < 15 then N := 15;
  if N > 300 then N := 300;
  FSource.SearchTimeoutSec := N;
end;

procedure TSearchConfigForm.BtnDetectClick(Sender: TObject);
begin
  FDetected := LocateZSearchExe(EdExe.Text);
  UpdateDetectedLabel(FDetected);
end;

procedure TSearchConfigForm.BtnOpenClick(Sender: TObject);
var
  Path: string;
begin
  Path := Trim(EdExe.Text);
  if Path <> '' then
  begin
    if FileExists(Path) then
    begin
      // keep configured full path; launch as-is
    end
    else
      Path := '';
  end;
  if Path = '' then
    Path := LocateZSearchExe('');
  if Path = '' then
  begin
    ShowStatus('没有找到 ZSearch Studio，请先运行自动检测或填写正确路径。', True);
    Exit;
  end;
  if LaunchZSearchStudio(Path, '') then
    ShowStatus('已打开 ZSearch Studio。', False)
  else
    ShowStatus('无法启动 ZSearch Studio，请检查路径权限。', True);
end;

procedure TSearchConfigForm.BtnCancelClick(Sender: TObject);
begin
  Close;
end;

procedure TSearchConfigForm.BtnSaveClick(Sender: TObject);
var
  N: Integer;
begin
  N := StrToIntDef(Trim(EdTimeout.Text), 60);
  if (N < 15) or (N > 300) then
  begin
    ShowStatus('超时时间请填写 15 到 300 秒之间的整数。', True);
    EdTimeout.SetFocus;
    Exit;
  end;
  SaveToConfig;
  ModalResult := mrOk;
  Close;
end;

end.