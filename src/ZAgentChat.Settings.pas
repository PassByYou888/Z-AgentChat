unit ZAgentChat.Settings;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }


{ Settings dialog: gateway address, automation switches, DeepSeek / OpenAI
  account keys, local model service, system prompt, history window, timeout
  and UI theme. Standard LCL controls arranged in ZAgentChat.Settings.lfm. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls,
  ZAgentChat.Types, ZAgentChat.Store, ZAgentChat.Api, ZAgentChat.Theme,
  ZAgentChat.SearchConfigForm, ZAgentChat.VoiceConfigForm;

type
  TSettingsForm = class(TForm)
    LblTitle: TLabel;
    LblBaseURL: TLabel;
    EdBaseURL: TEdit;
    LblBaseHint: TLabel;
    LblApiKey: TLabel;
    EdApiKey: TEdit;
    BtnTest: TButton;
    LblModel: TLabel;
    CbModel: TComboBox;
    LblSectionAuto: TLabel;
    ChkAutoStart: TCheckBox;
    ChkAutoDownload: TCheckBox;
    ChkAgentMode: TCheckBox;
    ChkUseExternal: TCheckBox;
    LblExtURL: TLabel;
    EdExtURL: TEdit;
    LblSectionAccount: TLabel;
    LblDSKey: TLabel;
    EdDeepSeekKey: TEdit;
    LblDSModel: TLabel;
    EdDeepSeekModel: TEdit;
    LblOAKey: TLabel;
    EdOpenAIKey: TEdit;
    LblOABase: TLabel;
    EdOpenAIBase: TEdit;
    LblOAModel: TLabel;
    EdOpenAIModel: TEdit;
    LblSectionBehavior: TLabel;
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
    BtnZSearch: TButton;
    BtnVoice: TButton;
    BtnCancel: TButton;
    BtnSave: TButton;
    procedure FormCreate(Sender: TObject);
    procedure BtnTestClick(Sender: TObject);
    procedure BtnResetClick(Sender: TObject);
    procedure BtnZSearchClick(Sender: TObject);
    procedure BtnVoiceClick(Sender: TObject);
    procedure BtnCancelClick(Sender: TObject);
    procedure BtnSaveClick(Sender: TObject);
  private
    FTheme: TThemeKind;
    FModels: TModelInfoArray;
    FSourceSettings: TAppSettings;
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
    CbModel.Text := ASelect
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

  procedure StyleEdit(E: TEdit);
  begin
    E.Color := P.Card;
    E.Font.Color := P.Text;
  end;

  procedure StyleCombo(C: TComboBox);
  begin
    C.Color := P.Card;
    C.Font.Color := P.Text;
  end;

  procedure StyleCheck(C: TCheckBox);
  begin
    C.Font.Color := P.Text;
  end;

begin
  P := GetThemePalette(FTheme);
  Self.Color := P.Bg;
  LblTitle.Font.Color := P.Text;
  LblBaseURL.Font.Color := P.Text;
  LblApiKey.Font.Color := P.Text;
  LblModel.Font.Color := P.Text;
  LblSectionAuto.Font.Color := P.Text;
  LblSectionAccount.Font.Color := P.Text;
  LblSectionBehavior.Font.Color := P.Text;
  LblExtURL.Font.Color := P.Text;
  LblDSKey.Font.Color := P.Text;
  LblDSModel.Font.Color := P.Text;
  LblOAKey.Font.Color := P.Text;
  LblOABase.Font.Color := P.Text;
  LblOAModel.Font.Color := P.Text;
  LblSystem.Font.Color := P.Text;
  LblHistory.Font.Color := P.Text;
  LblTimeout.Font.Color := P.Text;
  LblTheme.Font.Color := P.Text;
  LblBaseHint.Font.Color := P.TextSub;
  StyleEdit(EdBaseURL);
  StyleEdit(EdApiKey);
  StyleEdit(EdExtURL);
  StyleEdit(EdDeepSeekKey);
  StyleEdit(EdDeepSeekModel);
  StyleEdit(EdOpenAIKey);
  StyleEdit(EdOpenAIBase);
  StyleEdit(EdOpenAIModel);
  StyleEdit(EdHistory);
  StyleEdit(EdTimeout);
  StyleCombo(CbModel);
  StyleCombo(CbTheme);
  MemoSystem.Color := P.Card;
  MemoSystem.Font.Color := P.Text;
  StyleCheck(ChkAutoStart);
  StyleCheck(ChkAutoDownload);
  StyleCheck(ChkAgentMode);
  StyleCheck(ChkUseExternal);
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
  FSourceSettings := ASettings;
  FModels := AModels;
  EdBaseURL.Text := ASettings.BaseURL;
  EdApiKey.Text := ASettings.ApiKey;
  FillModels(ASettings.Model);
  ChkAutoStart.Checked := ASettings.AutoStart;
  ChkAutoDownload.Checked := ASettings.AutoDownloadModel;
  ChkAgentMode.Checked := ASettings.AgentMode;
  ChkUseExternal.Checked := ASettings.UseExternalLocal;
  EdExtURL.Text := ASettings.ExternalLocalURL;
  EdDeepSeekKey.Text := ASettings.DeepSeekKey;
  EdDeepSeekModel.Text := ASettings.DeepSeekModel;
  EdOpenAIKey.Text := ASettings.OpenAIKey;
  EdOpenAIBase.Text := ASettings.OpenAIBase;
  EdOpenAIModel.Text := ASettings.OpenAIModel;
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
  ASettings.AutoStart := ChkAutoStart.Checked;
  ASettings.AutoDownloadModel := ChkAutoDownload.Checked;
  ASettings.AgentMode := ChkAgentMode.Checked;
  ASettings.UseExternalLocal := ChkUseExternal.Checked;
  if Trim(EdExtURL.Text) <> '' then
    ASettings.ExternalLocalURL := NormalizeBaseURL(EdExtURL.Text)
  else
    ASettings.ExternalLocalURL := 'http://127.0.0.1:1234/v1';
  ASettings.DeepSeekKey := Trim(EdDeepSeekKey.Text);
  if Trim(EdDeepSeekModel.Text) <> '' then
    ASettings.DeepSeekModel := Trim(EdDeepSeekModel.Text)
  else
    ASettings.DeepSeekModel := 'deepseek-chat';
  ASettings.OpenAIKey := Trim(EdOpenAIKey.Text);
  ASettings.OpenAIBase := Trim(EdOpenAIBase.Text);
  if Trim(EdOpenAIModel.Text) <> '' then
    ASettings.OpenAIModel := Trim(EdOpenAIModel.Text)
  else
    ASettings.OpenAIModel := 'gpt-4o-mini';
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
    ChkAutoStart.Checked := D.AutoStart;
    ChkAutoDownload.Checked := D.AutoDownloadModel;
    ChkAgentMode.Checked := D.AgentMode;
    ChkUseExternal.Checked := D.UseExternalLocal;
    EdExtURL.Text := D.ExternalLocalURL;
    EdDeepSeekKey.Text := '';
    EdDeepSeekModel.Text := D.DeepSeekModel;
    EdOpenAIKey.Text := '';
    EdOpenAIBase.Text := '';
    EdOpenAIModel.Text := D.OpenAIModel;
    MemoSystem.Lines.Text := D.SystemPrompt;
    EdHistory.Text := IntToStr(D.HistoryLimit);
    EdTimeout.Text := IntToStr(D.TimeoutSec);
    FillModels('');
    if FTheme = tkDark then
      CbTheme.ItemIndex := 1
    else
      CbTheme.ItemIndex := 0;
    LblStatus.Caption := '已恢复默认值（API Key 已清空），点击“保存并应用”生效';
    LblStatus.Font.Color := GetThemePalette(FTheme).TextSub;
  finally
    D.Free;
  end;
end;

procedure TSettingsForm.BtnZSearchClick(Sender: TObject);
var
  Dlg: TSearchConfigForm;
begin
  if FSourceSettings = nil then Exit;
  Dlg := TSearchConfigForm.Create(Self);
  try
    Dlg.LoadFromConfig(FSourceSettings, FTheme);
    if Dlg.ShowModal = mrOk then
      ShowStatus('ZSearch 联动设置已更新，点击“保存并应用”写入配置', FTheme, False);
  finally
    Dlg.Free;
  end;
end;

procedure TSettingsForm.BtnVoiceClick(Sender: TObject);
var
  Dlg: TVoiceConfigForm;
begin
  if FSourceSettings = nil then Exit;
  Dlg := TVoiceConfigForm.Create(Self);
  try
    Dlg.LoadFromConfig(FSourceSettings, FTheme);
    if Dlg.ShowModal = mrOk then
      ShowStatus('语音联动设置已更新，点击“保存并应用”写入配置', FTheme, False);
  finally
    Dlg.Free;
  end;
end;

procedure TSettingsForm.BtnCancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TSettingsForm.BtnSaveClick(Sender: TObject);
var
  BaseURL: string;
begin
  BaseURL := Trim(EdBaseURL.Text);
  if BaseURL = '' then
  begin
    ShowStatus('网关地址不能为空', FTheme, True);
    EdBaseURL.SetFocus;
    Exit;
  end;
  if ChkUseExternal.Checked and (Trim(EdExtURL.Text) = '') then
  begin
    ShowStatus('已勾选外部本地模型服务，请填写服务地址', FTheme, True);
    EdExtURL.SetFocus;
    Exit;
  end;
  ModalResult := mrOk;
end;

end.