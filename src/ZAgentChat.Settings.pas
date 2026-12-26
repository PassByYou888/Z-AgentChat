unit ZAgentChat.Settings;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }


{ Settings dialog: gateway address, optional API key, default model, system
  prompt, history window, timeout and UI theme. Standard LCL controls arranged
  in ZAgentChat.Settings.lfm. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls,
  ZAgentChat.Types, ZAgentChat.Store, ZAgentChat.Api, ZAgentChat.Theme;

type
  TSettingsForm = class(TForm)
    LblTitle: TLabel;
    LblBaseURL: TLabel;
    EdBaseURL: TEdit;
    LblBaseHint: TLabel;
    LblApiKey: TLabel;
    EdApiKey: TEdit;
    LblModel: TLabel;
    CbModel: TComboBox;
    BtnTest: TButton;
    LblSystem: TLabel;
    MemoSystem: TMemo;
    LblHistory: TLabel;
    EdHistory: TEdit;
    LblTimeout: TLabel;
    EdTimeout: TEdit;
    LblTheme: TLabel;
    CbTheme: TComboBox;
    LblStatus: TLabel;
    BtnReset: TButton;
    BtnCancel: TButton;
    BtnSave: TButton;
    procedure FormCreate(Sender: TObject);
    procedure BtnTestClick(Sender: TObject);
    procedure BtnResetClick(Sender: TObject);
    procedure BtnCancelClick(Sender: TObject);
    procedure BtnSaveClick(Sender: TObject);
  private
    FTheme: TThemeKind;
    FModels: TModelInfoArray;
    procedure ApplyTheme;
    procedure FillModels(const ASelect: string);
    procedure ShowStatus(const AText: string; AKind: TThemeKind; AIsError: Boolean);
  public
    procedure LoadFromSettings(ASettings: TAppSettings; const AModels: TModelInfoArray; ATheme: TThemeKind);
    procedure SaveToSettings(ASettings: TAppSettings);
  end;

implementation

{$R *.lfm}

const
  AutoModelLabel = '（自动选择网关可用模型）';

procedure TSettingsForm.FormCreate(Sender: TObject);
begin
  CbTheme.Items.Clear;
  CbTheme.Items.Add('浅色');
  CbTheme.Items.Add('深色');
  CbTheme.ItemIndex := 0;
  BtnSave.Default := True;
  BtnCancel.Cancel := True;
end;

procedure TSettingsForm.FillModels(const ASelect: string);
var
  I: Integer;
  Found: Boolean;
begin
  CbModel.Items.Clear;
  CbModel.Items.Add(AutoModelLabel);
  for I := 0 to High(FModels) do
  begin
    if FModels[I].Vision then
      CbModel.Items.Add(FModels[I].Id + '   · 识图')
    else
      CbModel.Items.Add(FModels[I].Id);
  end;
  Found := False;
  if ASelect <> '' then
    for I := 1 to CbModel.Items.Count - 1 do
      if (CbModel.Items[I] = ASelect) or (Copy(CbModel.Items[I], 1, Length(ASelect) + 1) = ASelect + ' ') then
      begin
        CbModel.ItemIndex := I;
        Found := True;
        Break;
      end;
  if Found then
  begin
    // keep the raw id in Text so Save can read it back unchanged
    CbModel.Text := ASelect;
  end
  else if ASelect = '' then
    CbModel.ItemIndex := 0
  else
    CbModel.Text := ASelect;
end;

function ModelIdFromCombo(const AText: string): string;
var
  P: Integer;
begin
  Result := Trim(AText);
  if Result = AutoModelLabel then
    Exit('');
  P := Pos('   · ', Result);
  if P > 0 then
    Result := Copy(Result, 1, P - 1);
end;

procedure TSettingsForm.ApplyTheme;
var
  P: TPalette;
begin
  P := GetThemePalette(FTheme);
  Self.Color := P.Bg;
  LblTitle.Font.Color := P.Text;
  LblBaseURL.Font.Color := P.Text;
  LblApiKey.Font.Color := P.Text;
  LblModel.Font.Color := P.Text;
  LblSystem.Font.Color := P.Text;
  LblHistory.Font.Color := P.Text;
  LblTimeout.Font.Color := P.Text;
  LblTheme.Font.Color := P.Text;
  LblBaseHint.Font.Color := P.TextSub;
  EdBaseURL.Color := P.Card;
  EdBaseURL.Font.Color := P.Text;
  EdApiKey.Color := P.Card;
  EdApiKey.Font.Color := P.Text;
  CbModel.Color := P.Card;
  CbModel.Font.Color := P.Text;
  MemoSystem.Color := P.Card;
  MemoSystem.Font.Color := P.Text;
  EdHistory.Color := P.Card;
  EdHistory.Font.Color := P.Text;
  EdTimeout.Color := P.Card;
  EdTimeout.Font.Color := P.Text;
  CbTheme.Color := P.Card;
  CbTheme.Font.Color := P.Text;
end;

procedure TSettingsForm.ShowStatus(const AText: string; AKind: TThemeKind; AIsError: Boolean);
var
  P: TPalette;
begin
  P := GetThemePalette(AKind);
  LblStatus.Caption := AText;
  if AIsError then
    LblStatus.Font.Color := P.Err
  else
    LblStatus.Font.Color := P.Ok;
end;

procedure TSettingsForm.LoadFromSettings(ASettings: TAppSettings; const AModels: TModelInfoArray; ATheme: TThemeKind);
begin
  FTheme := ATheme;
  FModels := AModels;
  EdBaseURL.Text := ASettings.BaseURL;
  EdApiKey.Text := ASettings.ApiKey;
  FillModels(ASettings.Model);
  MemoSystem.Lines.Text := ASettings.SystemPrompt;
  EdHistory.Text := IntToStr(ASettings.HistoryLimit);
  EdTimeout.Text := IntToStr(ASettings.TimeoutSec);
  if ASettings.Theme = 'dark' then
    CbTheme.ItemIndex := 1
  else
    CbTheme.ItemIndex := 0;
  LblStatus.Caption := '';
  ApplyTheme;
end;

procedure TSettingsForm.SaveToSettings(ASettings: TAppSettings);
var
  N: Integer;
begin
  ASettings.BaseURL := NormalizeBaseURL(EdBaseURL.Text);
  ASettings.ApiKey := Trim(EdApiKey.Text);
  ASettings.Model := ModelIdFromCombo(CbModel.Text);
  ASettings.SystemPrompt := MemoSystem.Lines.Text;
  N := StrToIntDef(Trim(EdHistory.Text), -1);
  if (N < 0) or (N > 200) then
    N := 12;
  ASettings.HistoryLimit := N;
  N := StrToIntDef(Trim(EdTimeout.Text), -1);
  if (N < 5) or (N > 3600) then
    N := 180;
  ASettings.TimeoutSec := N;
  if CbTheme.ItemIndex = 1 then
    ASettings.Theme := 'dark'
  else
    ASettings.Theme := 'light';
end;

procedure TSettingsForm.BtnTestClick(Sender: TObject);
var
  Models: TModelInfoArray;
  Err, KeepText: string;
  BaseURL, Key: string;
  Ok: Boolean;
begin
  BaseURL := NormalizeBaseURL(EdBaseURL.Text);
  Key := Trim(EdApiKey.Text);
  LblStatus.Caption := '正在连接 ' + BaseURL + ' …';
  LblStatus.Font.Color := GetThemePalette(FTheme).TextSub;
  LblStatus.Repaint;
  Screen.Cursor := crHourGlass;
  try
    Ok := FetchModels(BaseURL, Key, Models, Err);
  finally
    Screen.Cursor := crDefault;
  end;
  if Ok then
  begin
    FModels := Models;
    KeepText := CbModel.Text;
    FillModels(ModelIdFromCombo(KeepText));
    ShowStatus('连接成功：网关可用模型 ' + IntToStr(Length(Models)) + ' 个', FTheme, False);
  end
  else
    ShowStatus('连接失败：' + Err, FTheme, True);
end;

procedure TSettingsForm.BtnResetClick(Sender: TObject);
var
  D: TAppSettings;
begin
  D := TAppSettings.Create;
  try
    EdBaseURL.Text := D.BaseURL;
    EdApiKey.Text := D.ApiKey;
    MemoSystem.Lines.Text := D.SystemPrompt;
    EdHistory.Text := IntToStr(D.HistoryLimit);
    EdTimeout.Text := IntToStr(D.TimeoutSec);
    FillModels('');
    if FTheme = tkDark then
      CbTheme.ItemIndex := 1
    else
      CbTheme.ItemIndex := 0;
    LblStatus.Caption := '已恢复默认值，点击“保存并应用”生效';
    LblStatus.Font.Color := GetThemePalette(FTheme).TextSub;
  finally
    D.Free;
  end;
end;

procedure TSettingsForm.BtnCancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TSettingsForm.BtnSaveClick(Sender: TObject);
begin
  if Trim(EdBaseURL.Text) = '' then
  begin
    ShowStatus('网关地址不能为空', FTheme, True);
    EdBaseURL.SetFocus;
    Exit;
  end;
  ModalResult := mrOk;
end;

end.