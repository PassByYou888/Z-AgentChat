unit ZAgentChat.VoiceConfigForm;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }

{ Voice bridge settings dialog (zTTS-Studio + zASR-Studio). Standard LCL
  controls arranged in ZAgentChat.VoiceConfigForm.lfm. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, Windows,
  ZAgentChat.Types, ZAgentChat.Store, ZAgentChat.Theme, ZAgentChat.Voice;

type
  TVoiceConfigForm = class(TForm)
    LblTitle: TLabel;
    LblSub: TLabel;
    LblTtsTitle: TLabel;
    LblTtsURL: TLabel;
    EdTtsURL: TEdit;
    BtnTtsOpen: TButton;
    BtnTtsProbe: TButton;
    LblVoice: TLabel;
    CbVoice: TComboBox;
    BtnRefreshVoices: TButton;
    LblEngine: TLabel;
    CbEngine: TComboBox;
    LblSpeed: TLabel;
    EdSpeed: TEdit;
    ChkTtsAuto: TCheckBox;
    LblAsrTitle: TLabel;
    LblAsrURL: TLabel;
    EdAsrURL: TEdit;
    BtnAsrOpen: TButton;
    BtnAsrProbe: TButton;
    LblTarget: TLabel;
    EdAsrTarget: TEdit;
    ChkAsrAuto: TCheckBox;
    LblAsrHint: TLabel;
    LblStatus: TLabel;
    BtnCancel: TButton;
    BtnSave: TButton;
    procedure FormCreate(Sender: TObject);
    procedure BtnRefreshVoicesClick(Sender: TObject);
    procedure BtnTtsProbeClick(Sender: TObject);
    procedure BtnAsrProbeClick(Sender: TObject);
    procedure BtnTtsOpenClick(Sender: TObject);
    procedure BtnAsrOpenClick(Sender: TObject);
    procedure BtnCancelClick(Sender: TObject);
    procedure BtnSaveClick(Sender: TObject);
  private
    FTheme: TThemeKind;
    FSource: TAppSettings;
    procedure ApplyTheme;
    procedure ShowStatus(const AText: string; AIsError: Boolean);
    procedure AddVoiceItem(const AId, ADisplay: string);
    procedure EnsureVoice(const AId: string);
  public
    procedure LoadFromConfig(ASettings: TAppSettings; ATheme: TThemeKind);
    procedure SaveToConfig;
    procedure SaveShot(const APath: string);
  end;

implementation

{$R *.lfm}

const
  BuiltinVoices: array[0..4] of array[0..1] of string = (
    ('sapi:microsoft_huihui_desktop', 'Microsoft Huihui Desktop · 普通话音色'),
    ('sapi:microsoft_kangkang', 'Microsoft Kangkang · 普通话男声'),
    ('sapi:microsoft_yaoyao', 'Microsoft Yaoyao · 普通话女声'),
    ('sapi:microsoft_huihui', 'Microsoft Huihui · 普通话女声'),
    ('sapi:microsoft_zira_desktop', 'Microsoft Zira Desktop · English')
  );

function HasScheme(const AURL: string): Boolean;
begin
  Result := Pos('://', AURL) > 0;
end;

procedure TVoiceConfigForm.AddVoiceItem(const AId, ADisplay: string);
begin
  if Trim(AId) = '' then
    Exit;
  CbVoice.Items.Add(ADisplay + '  [' + AId + ']');
end;

procedure TVoiceConfigForm.EnsureVoice(const AId: string);
var
  I: Integer;
  Found: Boolean;
begin
  Found := False;
  for I := 0 to CbVoice.Items.Count - 1 do
    if Pos('[' + AId + ']', CbVoice.Items[I]) > 0 then
    begin
      CbVoice.ItemIndex := I;
      Found := True;
      Break;
    end;
  if not Found then
  begin
    if Trim(AId) <> '' then
    begin
      CbVoice.Items.Add(AId + '  [' + AId + ']');
      CbVoice.ItemIndex := CbVoice.Items.Count - 1;
    end
    else if CbVoice.Items.Count > 0 then
      CbVoice.ItemIndex := 0;
  end;
end;

function SelectedVoiceId(const AText: string): string;
var
  P: Integer;
begin
  Result := Trim(AText);
  P := Pos('[', Result);
  if (P > 0) and (Result[Length(Result)] = ']') then
    Result := Copy(Result, P + 1, Length(Result) - P - 1)
  else
  begin
    P := Pos('  [', Result);
    if P > 0 then
      Result := Copy(Result, 1, P - 1);
  end;
  Result := Trim(Result);
  if Result = '' then
    Result := 'sapi:microsoft_kangkang';
end;

procedure TVoiceConfigForm.FormCreate(Sender: TObject);
begin
  CbEngine.Items.Clear;
  CbEngine.Items.Add('自动（按音色类型）');
  CbEngine.Items.Add('Windows SAPI');
  CbEngine.Items.Add('VoxCPM2');
  CbEngine.ItemIndex := 0;
  BtnSave.Default := True;
  BtnCancel.Cancel := True;
end;

procedure TVoiceConfigForm.ApplyTheme;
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
  LblTtsTitle.Font.Color := P.Text;
  LblAsrTitle.Font.Color := P.Text;
  LblTtsURL.Font.Color := P.Text;
  LblVoice.Font.Color := P.Text;
  LblEngine.Font.Color := P.Text;
  LblSpeed.Font.Color := P.Text;
  LblAsrURL.Font.Color := P.Text;
  LblTarget.Font.Color := P.Text;
  LblAsrHint.Font.Color := P.TextSub;
  LblStatus.Font.Color := P.TextSub;
  StyleEdit(EdTtsURL);
  StyleEdit(EdSpeed);
  StyleEdit(EdAsrURL);
  StyleEdit(EdAsrTarget);
  CbVoice.Color := P.Card;
  CbVoice.Font.Color := P.Text;
  CbEngine.Color := P.Card;
  CbEngine.Font.Color := P.Text;
  ChkTtsAuto.Font.Color := P.Text;
  ChkAsrAuto.Font.Color := P.Text;
end;

procedure TVoiceConfigForm.ShowStatus(const AText: string; AIsError: Boolean);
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

procedure TVoiceConfigForm.LoadFromConfig(ASettings: TAppSettings; ATheme: TThemeKind);
var
  I: Integer;
begin
  FSource := ASettings;
  FTheme := ATheme;
  EdTtsURL.Text := ASettings.TtsURL;
  EdAsrURL.Text := ASettings.AsrURL;
  EdAsrTarget.Text := ASettings.AsrTarget;
  EdSpeed.Text := StringReplace(FormatFloat('0.###', ASettings.TtsSpeed), ',', '.', [rfReplaceAll]);
  ChkTtsAuto.Checked := ASettings.TtsAutoSpeak;
  ChkAsrAuto.Checked := ASettings.AsrAutoListen;
  if ASettings.TtsEngine = 'sapi' then
    CbEngine.ItemIndex := 1
  else if ASettings.TtsEngine = 'voxcpm2' then
    CbEngine.ItemIndex := 2
  else
    CbEngine.ItemIndex := 0;
  CbVoice.Items.Clear;
  for I := Low(BuiltinVoices) to High(BuiltinVoices) do
    AddVoiceItem(BuiltinVoices[I][0], BuiltinVoices[I][1]);
  EnsureVoice(ASettings.TtsVoice);
  LblStatus.Caption := '';
  ApplyTheme;
end;

procedure TVoiceConfigForm.SaveToConfig;
var
  N: Integer;
  D: Double;
  U: string;
begin
  if FSource = nil then
    Exit;
  U := Trim(EdTtsURL.Text);
  if (U <> '') and (not HasScheme(U)) then
    U := 'http://' + U;
  FSource.TtsURL := VoiceNormalizeBase(U);
  if FSource.TtsURL = '' then
    FSource.TtsURL := 'http://127.0.0.1:8780';
  U := Trim(EdAsrURL.Text);
  if (U <> '') and (not HasScheme(U)) then
    U := 'http://' + U;
  FSource.AsrURL := VoiceNormalizeBase(U);
  if FSource.AsrURL = '' then
    FSource.AsrURL := 'http://127.0.0.1:8781';
  FSource.TtsVoice := SelectedVoiceId(CbVoice.Text);
  case CbEngine.ItemIndex of
    1: FSource.TtsEngine := 'sapi';
    2: FSource.TtsEngine := 'voxcpm2';
  else
    FSource.TtsEngine := 'auto';
  end;
  try
    D := StrToFloat(Trim(EdSpeed.Text), DefaultFormatSettings);
  except
    D := 1.05;
  end;
  if D < 0.5 then D := 0.5;
  if D > 2.0 then D := 2.0;
  FSource.TtsSpeed := D;
  FSource.TtsAutoSpeak := ChkTtsAuto.Checked;
  FSource.AsrTarget := Trim(EdAsrTarget.Text);
  if FSource.AsrTarget = '' then
    FSource.AsrTarget := 'agentchat';
  FSource.AsrAutoListen := ChkAsrAuto.Checked;
  N := 0;
  if N > 0 then ;
end;

procedure TVoiceConfigForm.BtnRefreshVoicesClick(Sender: TObject);
var
  Voices: TVoiceInfoArray;
  Err, Cur: string;
  I: Integer;
begin
  Cur := SelectedVoiceId(CbVoice.Text);
  ShowStatus('正在读取 zTTS-Studio 音色列表…', False);
  Application.ProcessMessages;
  if VoiceGetVoices(EdTtsURL.Text, Voices, Err) then
  begin
    CbVoice.Items.Clear;
    for I := Low(Voices) to High(Voices) do
    begin
      if Voices[I].Name <> '' then
        AddVoiceItem(Voices[I].Id, Voices[I].Name + ' · ' + Voices[I].Provider)
      else
        AddVoiceItem(Voices[I].Id, Voices[I].Id);
    end;
    if Length(Voices) = 0 then
    begin
      for I := Low(BuiltinVoices) to High(BuiltinVoices) do
        AddVoiceItem(BuiltinVoices[I][0], BuiltinVoices[I][1]);
    end;
    EnsureVoice(Cur);
    ShowStatus('已读取 ' + IntToStr(Length(Voices)) + ' 个音色（包含已克隆音色）', False);
  end
  else
    ShowStatus('读取音色失败：' + Err + '。将在保存时保留当前音色 ID。', True);
end;

procedure TVoiceConfigForm.BtnTtsProbeClick(Sender: TObject);
var
  Err: string;
begin
  if VoiceProbe(EdTtsURL.Text, Err) then
    ShowStatus('zTTS-Studio 连接正常：' + VoiceNormalizeBase(EdTtsURL.Text), False)
  else
    ShowStatus('zTTS-Studio 未连接：' + Err, True);
end;

procedure TVoiceConfigForm.BtnAsrProbeClick(Sender: TObject);
var
  Err: string;
begin
  if VoiceProbe(EdAsrURL.Text, Err) then
    ShowStatus('zASR-Studio 连接正常：' + VoiceNormalizeBase(EdAsrURL.Text), False)
  else
    ShowStatus('zASR-Studio 未连接：' + Err, True);
end;

procedure TVoiceConfigForm.BtnTtsOpenClick(Sender: TObject);
var
  Err: string;
  Launched: Boolean;
begin
  if not VoiceProbe(EdTtsURL.Text, Err) then
  begin
    ShowStatus('本地 zTTS-Studio 未运行，正在尝试启动并等待就绪…', False);
    Application.ProcessMessages;
    if not VoiceEnsureStudioRunning(EdTtsURL.Text, 'tts', 30000, Launched, Err) then
    begin
      ShowStatus('无法启动 zTTS-Studio：' + Err + '。请手动启动 Studio（可设置 ZTTS_STUDIO_HOME）。', True);
      Exit;
    end;
    if Launched then
      ShowStatus('已自动启动本地 zTTS-Studio：' + VoiceNormalizeBase(EdTtsURL.Text), False)
    else
      ShowStatus('zTTS-Studio 已连接：' + VoiceNormalizeBase(EdTtsURL.Text), False);
    Application.ProcessMessages;
  end;
  if not VoiceOpenURL(VoiceNormalizeBase(EdTtsURL.Text)) then
    ShowStatus('Studio 已就绪，但无法打开浏览器，请手动访问 TTS 服务地址', True);
end;

procedure TVoiceConfigForm.BtnAsrOpenClick(Sender: TObject);
var
  Err: string;
  Launched: Boolean;
begin
  if not VoiceProbe(EdAsrURL.Text, Err) then
  begin
    ShowStatus('本地 zASR-Studio 未运行，正在尝试启动并等待就绪…', False);
    Application.ProcessMessages;
    if not VoiceEnsureStudioRunning(EdAsrURL.Text, 'asr', 30000, Launched, Err) then
    begin
      ShowStatus('无法启动 zASR-Studio：' + Err + '。请手动启动 Studio（可设置 ZASR_STUDIO_HOME）。', True);
      Exit;
    end;
    if Launched then
      ShowStatus('已自动启动本地 zASR-Studio：' + VoiceNormalizeBase(EdAsrURL.Text), False)
    else
      ShowStatus('zASR-Studio 已连接：' + VoiceNormalizeBase(EdAsrURL.Text), False);
    Application.ProcessMessages;
  end;
  if not VoiceOpenURL(VoiceNormalizeBase(EdAsrURL.Text)) then
    ShowStatus('Studio 已就绪，但无法打开浏览器，请手动访问 ASR 服务地址', True);
end;

procedure TVoiceConfigForm.BtnCancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TVoiceConfigForm.BtnSaveClick(Sender: TObject);
begin
  if Trim(EdTtsURL.Text) = '' then
  begin
    ShowStatus('请填写 zTTS-Studio 服务地址', True);
    EdTtsURL.SetFocus;
    Exit;
  end;
  if Trim(EdAsrURL.Text) = '' then
  begin
    ShowStatus('请填写 zASR-Studio 服务地址', True);
    EdAsrURL.SetFocus;
    Exit;
  end;
  SaveToConfig;
  ModalResult := mrOk;
end;


procedure TVoiceConfigForm.SaveShot(const APath: string);
var
  R: Windows.TRect;
  P: Windows.TPoint;
  W, H: Integer;
  Bmp: Graphics.TBitmap;
  DC: HDC;
  Png: TPortableNetworkGraphic;
begin
  Windows.SetWindowPos(Handle, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_SHOWWINDOW);
  Windows.SetForegroundWindow(Handle);
  Sleep(180);
  Application.ProcessMessages;
  if not Windows.GetClientRect(Handle, R) then
    Exit;
  W := R.Right - R.Left;
  H := R.Bottom - R.Top;
  if (W <= 0) or (H <= 0) then
    Exit;
  P.X := 0;
  P.Y := 0;
  if not Windows.ClientToScreen(Handle, P) then
    Exit;
  Bmp := Graphics.TBitmap.Create;
  try
    Bmp.SetSize(W, H);
    Bmp.Canvas.Brush.Color := clBlack;
    Bmp.Canvas.FillRect(0, 0, W, H);
    DC := GetDC(0);
    try
      BitBlt(Bmp.Canvas.Handle, 0, 0, W, H, DC, P.X, P.Y, SRCCOPY);
    finally
      ReleaseDC(0, DC);
    end;
    Png := TPortableNetworkGraphic.Create;
    try
      Png.Assign(Bmp);
      Png.SaveToFile(APath);
    finally
      Png.Free;
    end;
  finally
    Bmp.Free;
    Windows.SetWindowPos(Handle, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_SHOWWINDOW);
  end;
end;

end.
