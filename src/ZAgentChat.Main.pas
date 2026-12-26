unit ZAgentChat.Main;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }


{ Main window of Z-AgentChat.
  UI production follows the Z-Studio 2.10 LCL standard: the .lfm form file owns
  the control skeleton (native TMemo composer, dialogs, timers, placeholder
  label); the form paints its own theme (light/dark) in FormPaint from a hit
  table rebuilt on every paint, and routes clicks through that table. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, Graphics, Dialogs, ExtCtrls,
  StdCtrls, Clipbrd, LCLType,
  ZAgentChat.Types, ZAgentChat.Store, ZAgentChat.Api, ZAgentChat.Theme,
  ZAgentChat.Markdown, ZAgentChat.Settings, ZAgentChat.Models,
  ZAgentChat.Runtime, ZAgentChat.ModelCenter;

type
  TConnState = (csUnknown, csOnline, csOffline);

  THitKind = (hkNone, hkNewChat, hkSession, hkSessionDelete, hkTheme, hkSettings,
    hkModelChip, hkModelItem, hkSend, hkStop, hkAttach, hkRemoveAttach,
    hkSuggestion, hkScrollTrack, hkCopyAnswer, hkModelCenter, hkAgentChip);

  THitTarget = record
    Kind: THitKind;
    R: TRect;
    Index: Integer;
  end;

  TRunRows = array of TRunArray;
  TIntArray = array of Integer;

  { TDrawItem - one painted element inside a message block (content coordinates) }
  TDrawItem = record
    Kind: Integer;        // see IK_* constants
    X, Y, W, H: Integer;
    Runs: TRunArray;      // text rows, or wrapped code lines for code blocks
    Text: string;
    Lang: string;
    ImgIndex: Integer;
  end;

  TMsgLayout = record
    Msg: TChatMessage;
    MsgIndex: Integer;
    Role: TChatRole;
    Top: Integer;
    Height: Integer;
    Bubble: TRect;
    IsError: Boolean;
    Items: array of TDrawItem;
  end;

  TAgentChatForm = class(TForm)
    MemoInput: TMemo;
    LblPlaceholder: TLabel;
    OpenDialogImage: TOpenDialog;
    TimerAnim: TTimer;
    TimerToast: TTimer;
    TimerConnect: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure MemoInputChange(Sender: TObject);
    procedure MemoInputEnter(Sender: TObject);
    procedure MemoInputExit(Sender: TObject);
    procedure MemoInputKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure LblPlaceholderClick(Sender: TObject);
    procedure TimerAnimTimer(Sender: TObject);
    procedure TimerToastTimer(Sender: TObject);
    procedure TimerConnectTimer(Sender: TObject);
  private
    { window events wired in code (same as the Z-AgentHub desktop console) }
    procedure FormPaintEvt(Sender: TObject);
    procedure FormResizeEvt(Sender: TObject);
    procedure FormMouseDownEvt(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure FormMouseMoveEvt(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure FormMouseUpEvt(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure FormMouseWheelEvt(Sender: TObject; Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
    procedure AppIdleEvt(Sender: TObject; var Done: Boolean);

  private
    { data / state }
    FInitialized: Boolean;
    FShowEntered: Boolean;
    FSettings: TAppSettings;
    FSessions: TList;
    FCurrent: TChatSession;
    FTheme: TThemeKind;
    FPal: TPalette;
    FModels: TModelInfoArray;
    FModelsLoaded: Boolean;
    FModel: string;
    FConnState: TConnState;
    FAttachments: TList;
    FStreaming: Boolean;
    FStreamMsg: TChatMessage;
    FRequest: TChatRequest;
    FAnimTick: Integer;
    FModelMenuOpen: Boolean;
    FToastText: string;
    FHoverKind: THitKind;
    FHoverIndex: Integer;
    FHoverMsg: Integer;
    FHitList: array of THitTarget;
    FHitCount: Integer;
    FMsgLayouts: array of TMsgLayout;
    FContentH, FViewH, FScrollY: Integer;
    FStickBottom: Boolean;
    FDragScroll: Boolean;
    FDragOffset: Integer;
    FLastClickY: Integer;
    FThumbRect: TRect;
    FSessionScroll: Integer;
    FComposerTop, FComposerH: Integer;
    FComposerCard: TRect;
    FAttachRowRect: TRect;
    FMemoRect: TRect;
    FSendBtnRect: TRect;
    FAttachBtnRect: TRect;
    FBtnRowTop: Integer;
    FModelChipRect: TRect;
    FThemeBtnRect: TRect;
    FSettingsBtnRect: TRect;
    FTopThemeBtnRect: TRect;
    FNewChatRect: TRect;
    FInputLines: Integer;
    FNeedChatLayout: Boolean;
    FMemoFocused: Boolean;
    FShotPath: string;
    FDemoMode: Boolean;
    FShotDone: Boolean;
    FNeedInitialRefresh: Boolean;
    { automation / runtime state }
    FBootThread: TBootstrapThread;
    FBootRunning: Boolean;
    FBootFailed: Boolean;
    FBootStage: TStartupStage;
    FBootText: string;
    FBootPct: Integer;
    FModelCenterRect: TRect;
    FAgentChipRect: TRect;
    FLocalCount: Integer;
    FLocalAlias: string;

    { hit table }
    procedure ClearHits;
    procedure AddHit(AKind: THitKind; const AR: TRect; AIndex: Integer);
    function HitAt(X, Y: Integer): Integer;
    procedure HandleHit(const H: THitTarget);
    function IsHover(AKind: THitKind; AIndex: Integer): Boolean;

    { layout }
    procedure UpdateComposerLayout;
    function ComposerTextWidth: Integer;
    function MemoVisualLines: Integer;
    procedure ClampScroll;
    procedure BuildChatLayout;
    function WrapMessageText(const AText: string; AMaxW: Integer; APoints: Double;
      AMarkdown: Boolean; out ARows: TRunRows; out ARowWs: TIntArray): Integer;
    function WrapRuns(ACanvas: TCanvas; const ARuns: TRunArray; AMaxW: Integer; APoints: Double;
      out ARows: TRunRows; out ARowWs: TIntArray): Integer;
    function LayoutMessage(AMsg: TChatMessage; AMsgIndex, ATop, AViewLeft, AViewRight, AViewW: Integer): TMsgLayout;
    procedure WrapCode(const ACode: string; AMaxW: Integer; out ALines: TRunArray; out AMaxW2: Integer);

    { painting }
    procedure PaintAll;
    procedure DrawSidebar(W, H: Integer);
    procedure DrawTopBar(W, H: Integer);
    procedure DrawChatArea(W, H: Integer);
    procedure DrawEmptyState(CX, CY: Integer);
    procedure DrawMessages(ViewLeft, ViewRight, ViewTop, ViewBottom: Integer);
    procedure DrawComposer(W, H: Integer);
    procedure DrawModelMenu(W, H: Integer);
    procedure DrawToast(W, H: Integer);
    procedure DrawRunRow(const ARuns: TRunArray; X, Y: Integer; APoints: Double;
      AColor, ACodeColor, ACodeBg: TColor);
    procedure DrawThumb(const APic: TPicture; const AR: TRect; ARadius: Integer; ABg: TColor);

    { actions }
    procedure DoNewChat;
    procedure DoSelectSession(AIndex: Integer);
    procedure DoDeleteSession(AIndex: Integer);
    procedure DoToggleTheme;
    procedure ApplyThemeToControls;
    procedure DoOpenSettings;
    procedure DoOpenModelCenter;
    procedure StartBootstrap;
    procedure HandleBootstrapNotify(AStage: TStartupStage; const AText: string; APct: Integer);
    procedure StopManagedRuntime;
    procedure RefreshLocalCount;
    procedure DoSelectModel(AIndex: Integer);
    procedure DoAttachImages;
    procedure DoPasteClipboardImage;
    procedure RemoveAttachment(AIndex: Integer);
    procedure ClearAttachments;
    procedure DoSuggestion(AIndex: Integer);
    procedure DoSend;
    procedure DoStop;
    procedure CopyAnswer(AMsgIndex: Integer);
    procedure RefreshModels(AShowToast: Boolean);
    function ResolveDefaultModel: string;
    function ModelIndexById(const AId: string): Integer;
    function HasVision(const AId: string): Boolean;
    procedure SetModel(const AId: string);
    procedure HandleRequestDelta(const ADelta: string);
    procedure HandleRequestDone(const AFullText, AError: string; ACancelled: Boolean);
    procedure ShowToast(const AText: string);
    procedure UpdatePlaceholder;
    procedure SwitchTheme(AKind: TThemeKind);
    procedure BuildDemoData;
    function MakeDemoImage: TChatImage;
    procedure CaptureClient(const APath: string);
  public
    { used by smoke / tests to inspect the current model choice }
    property CurrentModel: string read FModel;
  end;

var
  AgentChatForm: TAgentChatForm;

implementation

{$IFDEF MSWINDOWS}
uses Windows;
{$ENDIF}

{$R *.lfm}

const
  SIDEBAR_W = 288;
  TOPBAR_H = 64;
  SCROLLBAR_W = 14;
  PADX = 14;
  PADY = 10;
  IMG_SIZE = 96;
  IMG_GAP = 6;
  LINE_H = 22;
  CODE_LINE_H = 19;
  MEMO_LINE_H = 21;
  MSG_GAP = 18;

  IK_TEXT = 0;
  IK_CODE = 1;
  IK_IMAGE = 2;
  IK_META = 3;
  IK_THINK = 4;

function InRect(X, Y: Integer; const R: TRect): Boolean;
begin
  Result := (X >= R.Left) and (X < R.Right) and (Y >= R.Top) and (Y < R.Bottom);
end;

function Rct(L, T, R, B: Integer): TRect;
begin
  Result.Left := L;
  Result.Top := T;
  Result.Right := R;
  Result.Bottom := B;
end;

function GatewayHost(const AURL: string): string;
var
  S: string;
  P: Integer;
begin
  S := NormalizeBaseURL(AURL);
  P := Pos('://', S);
  if P > 0 then
    S := Copy(S, P + 3, MaxInt);
  if S = '' then
    S := '127.0.0.1:19100';
  Result := S;
end;

function ShortSessionTime(const AIso: string): string;
var
  Today: string;
begin
  // ISO text is "yyyy-mm-ddThh:nn:ss"; parse by fixed positions so the
  // result never depends on locale date/time separators.
  Result := '';
  if Length(AIso) < 16 then
    Exit;
  Today := FormatDateTime('yyyy-mm-dd', Now);
  if Copy(AIso, 1, 10) = Today then
    Result := Copy(AIso, 12, 5)
  else
    Result := Copy(AIso, 6, 5);
end;

function PickColor(ACond: Boolean; ATrue, AFalse: TColor): TColor;
begin
  if ACond then
    Result := ATrue
  else
    Result := AFalse;
end;

function HasParamValue(const AName, AValue: string): Boolean;
var
  I: Integer;
  P: string;
begin
  Result := False;
  for I := 1 to ParamCount do
  begin
    P := ParamStr(I);
    if (P = AName + '=' + AValue) or ((P = AName) and (I < ParamCount) and (ParamStr(I + 1) = AValue)) then
      Exit(True);
  end;
end;

function ExtractDemoShotPath: string;
var
  I: Integer;
  P: string;
begin
  Result := '';
  for I := 1 to ParamCount do
  begin
    P := ParamStr(I);
    if Copy(P, 1, 12) = '--demo-shot=' then
      Exit(Copy(P, 13, MaxInt));
    if Copy(P, 1, 7) = '--shot=' then
      Exit(Copy(P, 8, MaxInt));
  end;
end;

{ --------------------------------------------------------------------------- }
{ Form lifecycle                                                              }
{ --------------------------------------------------------------------------- }

procedure TAgentChatForm.FormCreate(Sender: TObject);
begin
  Randomize;
  OnPaint := @FormPaintEvt;
  OnResize := @FormResizeEvt;
  OnMouseDown := @FormMouseDownEvt;
  OnMouseMove := @FormMouseMoveEvt;
  OnMouseUp := @FormMouseUpEvt;
  OnMouseWheel := @FormMouseWheelEvt;

  FSettings := TAppSettings.Create;
  FSettings.Load(SettingsFile);
  FSessions := TList.Create;
  FAttachments := TList.Create;
  FConnState := csUnknown;
  FHoverKind := hkNone;
  FHoverIndex := -1;
  FHoverMsg := -1;
  FStickBottom := True;
  FNeedChatLayout := True;

  if FSettings.Theme = 'dark' then
    FTheme := tkDark
  else
    FTheme := tkLight;
  FPal := GetThemePalette(FTheme);

  // command line switches that only matter for screenshots / demos
  FShotPath := ExtractDemoShotPath;
  FDemoMode := FShotPath <> '';
  if FDemoMode then
  begin
    if HasParamValue('--theme', 'dark') then
      FTheme := tkDark
    else if HasParamValue('--theme', 'light') then
      FTheme := tkLight;
    FPal := GetThemePalette(FTheme);
  end;

  EnsureDataDirs;
  LoadAllSessions(FSessions);
  if FDemoMode then
    BuildDemoData
  else if FSessions.Count > 0 then
    FCurrent := TChatSession(FSessions[0])
  else
    FCurrent := nil;

  FModel := Trim(FSettings.Model);
  FBootRunning := False;
  FBootFailed := False;
  FBootPct := -1;
  FBootText := '';
  FLocalCount := 0;
  FLocalAlias := '';
  if FDemoMode then
  begin
    FConnState := csOnline;
    FModelsLoaded := False;
    FModel := 'local/qwen3-vl-4b-instruct';
    FLocalCount := 1;
    FLocalAlias := 'qwen3-vl-4b';
  end;

  MemoInput.Font.Name := UiFontName;
  MemoInput.Font.Height := FontPx(10.5);
  MemoInput.Font.Color := FPal.Text;
  MemoInput.Color := FPal.Card;
  MemoInput.WantTabs := False;
  LblPlaceholder.Font.Name := UiFontName;
  LblPlaceholder.Font.Height := FontPx(10.5);
  LblPlaceholder.Color := FPal.Card;
  LblPlaceholder.Font.Color := FPal.TextFaint;
  MemoInput.SendToBack;

  FInitialized := True;
  UpdateComposerLayout;
  UpdatePlaceholder;
end;

procedure TAgentChatForm.FormDestroy(Sender: TObject);
var
  I: Integer;
begin
  TimerAnim.Enabled := False;
  TimerToast.Enabled := False;
  TimerConnect.Enabled := False;
  if FBootThread <> nil then
  begin
    FBootThread.Terminate;
    FBootThread.WaitFor;
    FreeAndNil(FBootThread);
  end;
  ClearAttachments;
  FAttachments.Free;
  if FSessions <> nil then
  begin
    for I := 0 to FSessions.Count - 1 do
      TChatSession(FSessions[I]).Free;
    FSessions.Free;
  end;
  FSettings.Free;
end;

procedure TAgentChatForm.FormShow(Sender: TObject);
begin
  if FShowEntered then
    Exit;
  FShowEntered := True;
  UpdateComposerLayout;
  UpdatePlaceholder;
  TimerConnect.Enabled := True;
  FNeedInitialRefresh := True;
  Application.OnIdle := @AppIdleEvt;
end;

procedure TAgentChatForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
var
  T0: QWord;
begin
  if FStreaming and (FRequest <> nil) then
  begin
    FRequest.RequestCancel;
    T0 := GetTickCount64;
    while FStreaming and (GetTickCount64 - T0 < 1500) do
    begin
      CheckSynchronize(20);
      Sleep(5);
    end;
  end;
  if FBootThread <> nil then
  begin
    FBootThread.Terminate;
    T0 := GetTickCount64;
    while FBootRunning and (FBootThread <> nil) and (GetTickCount64 - T0 < 2500) do
    begin
      CheckSynchronize(20);
      Sleep(10);
    end;
  end;
  StopManagedRuntime;
  CanClose := True;
end;

procedure TAgentChatForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    if FModelMenuOpen then
    begin
      FModelMenuOpen := False;
      Invalidate;
      Key := 0;
    end
    else if FStreaming then
    begin
      DoStop;
      Key := 0;
    end;
  end
  else if (Key = Ord('N')) and (ssCtrl in Shift) then
  begin
    DoNewChat;
    Key := 0;
  end;
end;

procedure TAgentChatForm.AppIdleEvt(Sender: TObject; var Done: Boolean);
begin
  if FNeedInitialRefresh then
  begin
    FNeedInitialRefresh := False;
    if not FDemoMode then
    begin
      if FSettings.AutoStart then
        StartBootstrap
      else
        RefreshModels(False);
      Invalidate;
      Exit;
    end;
  end;
  if (FShotPath <> '') and not FShotDone then
  begin
    FShotDone := True;
    Application.OnIdle := nil;
    Application.ProcessMessages;
    Update;
    Sleep(100);
    Application.ProcessMessages;
    Update;
    CaptureClient(FShotPath);
    Close;
    Exit;
  end;
  Application.OnIdle := nil;
end;

{ --------------------------------------------------------------------------- }
{ Memo / composer events                                                      }
{ --------------------------------------------------------------------------- }

procedure TAgentChatForm.MemoInputChange(Sender: TObject);
begin
  if not FInitialized then
    Exit;
  UpdatePlaceholder;
  UpdateComposerLayout;
  FNeedChatLayout := True;
  Invalidate;
end;

procedure TAgentChatForm.MemoInputEnter(Sender: TObject);
begin
  FMemoFocused := True;
  UpdatePlaceholder;
end;

procedure TAgentChatForm.MemoInputExit(Sender: TObject);
begin
  FMemoFocused := False;
  UpdatePlaceholder;
end;

procedure TAgentChatForm.LblPlaceholderClick(Sender: TObject);
begin
  MemoInput.SetFocus;
end;

procedure TAgentChatForm.MemoInputKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    if (not (ssShift in Shift)) and (not (ssCtrl in Shift)) then
    begin
      Key := 0;
      DoSend;
    end;
  end
  else if (Key = Ord('V')) and (ssCtrl in Shift) and (not (ssShift in Shift)) then
  begin
    if Clipboard.HasFormat(CF_Picture) and not Clipboard.HasFormat(CF_Text) then
    begin
      Key := 0;
      DoPasteClipboardImage;
    end;
  end;
end;

procedure TAgentChatForm.TimerAnimTimer(Sender: TObject);
begin
  Inc(FAnimTick);
  if FStreaming then
    Invalidate;
end;

procedure TAgentChatForm.TimerToastTimer(Sender: TObject);
begin
  TimerToast.Enabled := False;
  FToastText := '';
  Invalidate;
end;

procedure TAgentChatForm.TimerConnectTimer(Sender: TObject);
begin
  if FStreaming or (not FShowEntered) or FDemoMode or FBootRunning then
    Exit;
  RefreshModels(False);
end;

{ --------------------------------------------------------------------------- }
{ Theme / palette helpers                                                     }
{ --------------------------------------------------------------------------- }

procedure TAgentChatForm.ApplyThemeToControls;
begin
  FPal := GetThemePalette(FTheme);
  MemoInput.Font.Name := UiFontName;
  MemoInput.Font.Height := FontPx(10.5);
  MemoInput.Font.Color := FPal.Text;
  MemoInput.Color := FPal.Card;
  LblPlaceholder.Font.Name := UiFontName;
  LblPlaceholder.Font.Height := FontPx(10.5);
  LblPlaceholder.Color := FPal.Card;
  LblPlaceholder.Font.Color := FPal.TextFaint;
end;

procedure TAgentChatForm.SwitchTheme(AKind: TThemeKind);
begin
  FTheme := AKind;
  if FTheme = tkDark then
    FSettings.Theme := 'dark'
  else
    FSettings.Theme := 'light';
  ApplyThemeToControls;
  FSettings.Save(SettingsFile);
  Invalidate;
end;

procedure TAgentChatForm.DoToggleTheme;
begin
  if FTheme = tkDark then
    SwitchTheme(tkLight)
  else
    SwitchTheme(tkDark);
end;

{ --------------------------------------------------------------------------- }
{ Toast                                                                       }
{ --------------------------------------------------------------------------- }

procedure TAgentChatForm.ShowToast(const AText: string);
begin
  FToastText := AText;
  TimerToast.Enabled := False;
  TimerToast.Enabled := True;
  Invalidate;
end;

{ --------------------------------------------------------------------------- }
{ Placeholder                                                                 }
{ --------------------------------------------------------------------------- }

procedure TAgentChatForm.UpdatePlaceholder;
begin
  LblPlaceholder.Visible := (MemoInput.Text = '') and (not FMemoFocused);
  if LblPlaceholder.Visible then
  begin
    LblPlaceholder.Color := FPal.Card;
    LblPlaceholder.Font.Color := FPal.TextFaint;
  end;
end;

{ --------------------------------------------------------------------------- }
{ Layout: composer + chat                                                     }
{ --------------------------------------------------------------------------- }

function TAgentChatForm.ComposerTextWidth: Integer;
begin
  Result := Max(200, ClientWidth - (SIDEBAR_W + 22) * 2 - 34);
end;

function TAgentChatForm.MemoVisualLines: Integer;
var
  Rows: TRunRows;
  Ws: TIntArray;
  N: Integer;
begin
  if Trim(MemoInput.Text) = '' then
    Exit(1);
  N := WrapMessageText(MemoInput.Text, ComposerTextWidth - 8, 10.5, False, Rows, Ws);
  if N < 1 then
    N := 1;
  if N > 6 then
    N := 6;
  Result := N;
end;

procedure TAgentChatForm.UpdateComposerLayout;
var
  W, H, CardH, AttachRowH, MemoH, MemoTop, MemoLeft, MemoW: Integer;
begin
  W := ClientWidth;
  H := ClientHeight;
  if (W <= 0) or (H <= 0) then
    Exit;
  FInputLines := MemoVisualLines;
  AttachRowH := 0;
  if FAttachments.Count > 0 then
    AttachRowH := 80;
  MemoH := FInputLines * MEMO_LINE_H + 10;
  CardH := 10 + AttachRowH + MemoH + 50 + 8;
  FComposerTop := H - 14 - CardH;
  FComposerCard := Rct(SIDEBAR_W + 22, FComposerTop, W - 22, FComposerTop + CardH);
  FAttachRowRect := Rct(FComposerCard.Left + 16, FComposerCard.Top + 8,
    FComposerCard.Right - 16, FComposerCard.Top + 8 + AttachRowH);
  MemoLeft := FComposerCard.Left + 16;
  MemoW := FComposerCard.Right - 16 - MemoLeft;
  MemoTop := FComposerCard.Top + 10 + AttachRowH;
  FMemoRect := Rct(MemoLeft, MemoTop, MemoLeft + MemoW, MemoTop + MemoH);
  MemoInput.SetBounds(MemoLeft, MemoTop, MemoW, MemoH);
  LblPlaceholder.SetBounds(MemoLeft + 2, MemoTop + 2, MemoW - 4, 22);
  FBtnRowTop := MemoTop + MemoH + 4;
  FSendBtnRect := Rct(FComposerCard.Right - 16 - 40, FBtnRowTop, FComposerCard.Right - 16, FBtnRowTop + 40);
  FAttachBtnRect := Rct(FComposerCard.Left + 16, FBtnRowTop + 4, FComposerCard.Left + 16 + 96, FBtnRowTop + 36);
  FComposerH := H - FComposerTop + 2;
end;

procedure TAgentChatForm.ClampScroll;
var
  MaxS: Integer;
begin
  MaxS := FContentH - FViewH;
  if MaxS < 0 then
    MaxS := 0;
  if FScrollY > MaxS then
    FScrollY := MaxS;
  if FScrollY < 0 then
    FScrollY := 0;
end;

procedure TAgentChatForm.BuildChatLayout;
var
  I, K, ViewLeft, ViewRight, ViewW, ViewBottom, Y: Integer;
  Msg: TChatMessage;
  ML: TMsgLayout;
begin
  ViewLeft := SIDEBAR_W;
  ViewRight := ClientWidth - SCROLLBAR_W;
  ViewW := ViewRight - ViewLeft;
  ViewBottom := ClientHeight - FComposerH + 2;
  FViewH := ViewBottom - TOPBAR_H;
  if FViewH < 40 then
    FViewH := 40;
  SetLength(FMsgLayouts, 0);
  Y := 16;
  if FCurrent <> nil then
  begin
    for I := 0 to FCurrent.MessageCount - 1 do
    begin
      Msg := FCurrent.Messages[I];
      ML := LayoutMessage(Msg, I, Y, ViewLeft, ViewRight, ViewW);
      K := Length(FMsgLayouts);
      SetLength(FMsgLayouts, K + 1);
      FMsgLayouts[K] := ML;
      Y := ML.Top + ML.Height + MSG_GAP;
    end;
  end;
  FContentH := Y + 6;
  if FContentH < FViewH then
    FContentH := FViewH;
  if FStickBottom then
    FScrollY := FContentH - FViewH;
  ClampScroll;
end;

function TAgentChatForm.WrapRuns(ACanvas: TCanvas; const ARuns: TRunArray; AMaxW: Integer;
  APoints: Double; out ARows: TRunRows; out ARowWs: TIntArray): Integer;
var
  Rows: TRunRows;
  RowWs: TIntArray;
  Cur: TRunArray;
  CurW: Integer;

  procedure AddPiece(const AText: string; ABold, ACode: Boolean);
  var
    K: Integer;
  begin
    if AText = '' then
      Exit;
    K := Length(Cur);
    if (K > 0) and (Cur[K - 1].Bold = ABold) and (Cur[K - 1].Code = ACode) then
      Cur[K - 1].Text := Cur[K - 1].Text + AText
    else
    begin
      SetLength(Cur, K + 1);
      Cur[K].Text := AText;
      Cur[K].Bold := ABold;
      Cur[K].Code := ACode;
    end;
  end;

  procedure PushRow;
  var
    K, J: Integer;
  begin
    // trim trailing spaces of the row
    while Length(Cur) > 0 do
    begin
      J := High(Cur);
      while (Length(Cur[J].Text) > 0) and (Cur[J].Text[Length(Cur[J].Text)] = ' ') do
        SetLength(Cur[J].Text, Length(Cur[J].Text) - 1);
      if Cur[J].Text = '' then
        SetLength(Cur, J)
      else
        Break;
    end;
    K := Length(Rows);
    SetLength(Rows, K + 1);
    SetLength(RowWs, K + 1);
    Rows[K] := Cur;
    RowWs[K] := CurW;
    SetLength(Cur, 0);
    CurW := 0;
  end;

var
  R, I, N, L, SP: Integer;
  Ch, Piece, Prefix: string;
  ChW, PieceW: Integer;
  CurBold, CurCode: Boolean;
  SaveColor: TColor;
begin
  SetLength(Rows, 0);
  SetLength(RowWs, 0);
  SetLength(Cur, 0);
  CurW := 0;
  SaveColor := ACanvas.Font.Color;
  try
    for R := 0 to High(ARuns) do
    begin
      CurBold := ARuns[R].Bold;
      CurCode := ARuns[R].Code;
      if CurCode then
        SetCanvasFont(ACanvas, APoints - 0.5, False, True, SaveColor)
      else
        SetCanvasFont(ACanvas, APoints, CurBold, False, SaveColor);
      Piece := '';
      PieceW := 0;
      I := 1;
      N := Length(ARuns[R].Text);
      while I <= N do
      begin
        Ch := Utf8NextChar(ARuns[R].Text, I);
        ChW := ACanvas.TextWidth(Ch);
        if (CurW + PieceW + ChW > AMaxW) and ((CurW > 0) or (Piece <> '')) then
        begin
          // try a word boundary break for latin text
          if (Ord(Ch[1]) < $80) and (Ch <> ' ') and (Piece <> '') then
          begin
            SP := 0;
            for L := Length(Piece) downto 1 do
              if Piece[L] = ' ' then
              begin
                SP := L;
                Break;
              end;
            if SP > 1 then
            begin
              Prefix := Copy(Piece, 1, SP - 1);
              AddPiece(Prefix, CurBold, CurCode);
              CurW := CurW + ACanvas.TextWidth(Prefix);
              PushRow;
              Piece := Copy(Piece, SP + 1, MaxInt) + Ch;
              PieceW := ACanvas.TextWidth(Piece);
              Continue;
            end;
          end;
          AddPiece(Piece, CurBold, CurCode);
          CurW := CurW + PieceW;
          PushRow;
          Piece := Ch;
          PieceW := ChW;
        end
        else
        begin
          Piece := Piece + Ch;
          PieceW := PieceW + ChW;
        end;
      end;
      if Piece <> '' then
      begin
        AddPiece(Piece, CurBold, CurCode);
        CurW := CurW + PieceW;
      end;
    end;
  finally
    ACanvas.Font.Color := SaveColor;
  end;
  if Length(Cur) > 0 then
    PushRow;
  ARows := Rows;
  ARowWs := RowWs;
  Result := Length(Rows);
end;

function TAgentChatForm.WrapMessageText(const AText: string; AMaxW: Integer; APoints: Double;
  AMarkdown: Boolean; out ARows: TRunRows; out ARowWs: TIntArray): Integer;
var
  Lines: TStringList;
  I, J, Cnt, RowN: Integer;
  Line: string;
  Runs: TRunArray;
  R: TRunRows;
  RW: TIntArray;
  Norm: string;
begin
  SetLength(ARows, 0);
  SetLength(ARowWs, 0);
  if AText = '' then
    Exit(0);
  Lines := TStringList.Create;
  try
    Norm := StringReplace(AText, #13#10, #10, [rfReplaceAll]);
    Norm := StringReplace(Norm, #13, #10, [rfReplaceAll]);
    Lines.Text := Norm;
    Cnt := 0;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Lines[I];
      // drop trailing blank spacer rows
      if (Trim(Line) = '') and (I = Lines.Count - 1) then
        Continue;
      if Trim(Line) = '' then
      begin
        SetLength(ARows, Cnt + 1);
        SetLength(ARowWs, Cnt + 1);
        SetLength(ARows[Cnt], 0);
        ARowWs[Cnt] := -1; // spacer marker
        Inc(Cnt);
        Continue;
      end;
      if AMarkdown then
        Runs := ParseInlineRuns(Line)
      else
      begin
        SetLength(Runs, 1);
        Runs[0].Text := Line;
        Runs[0].Bold := False;
        Runs[0].Code := False;
      end;
      RowN := WrapRuns(Canvas, Runs, AMaxW, APoints, R, RW);
      for J := 0 to RowN - 1 do
      begin
        SetLength(ARows, Cnt + 1);
        SetLength(ARowWs, Cnt + 1);
        ARows[Cnt] := R[J];
        ARowWs[Cnt] := RW[J];
        Inc(Cnt);
      end;
    end;
  finally
    Lines.Free;
  end;
  Result := Cnt;
end;

procedure TAgentChatForm.WrapCode(const ACode: string; AMaxW: Integer; out ALines: TRunArray; out AMaxW2: Integer);
var
  Lines: TStringList;
  I, J, N, W, K: Integer;
  Src, Line, Cur, Ch: string;
  ChW: Integer;
  Norm: string;
  SaveColor: TColor;
begin
  SetLength(ALines, 0);
  AMaxW2 := 0;
  SaveColor := Canvas.Font.Color;
  try
    SetCanvasFont(Canvas, 9.5, False, True, SaveColor);
    Lines := TStringList.Create;
    try
      Norm := StringReplace(ACode, #13#10, #10, [rfReplaceAll]);
      Norm := StringReplace(Norm, #13, #10, [rfReplaceAll]);
      Lines.Text := Norm;
      for I := 0 to Lines.Count - 1 do
      begin
        Src := StringReplace(Lines[I], #9, '  ', [rfReplaceAll]);
        if Src = '' then
        begin
          K := Length(ALines);
          SetLength(ALines, K + 1);
          ALines[K].Text := '';
          ALines[K].Bold := False;
          ALines[K].Code := True;
          Continue;
        end;
        Cur := '';
        W := 0;
        N := Length(Src);
        J := 1;
        while J <= N do
        begin
          Ch := Utf8NextChar(Src, J);
          ChW := Canvas.TextWidth(Ch);
          if (W + ChW > AMaxW) and (Cur <> '') then
          begin
            K := Length(ALines);
            SetLength(ALines, K + 1);
            ALines[K].Text := Cur;
            ALines[K].Bold := False;
            ALines[K].Code := True;
            if W > AMaxW2 then
              AMaxW2 := W;
            Cur := '';
            W := 0;
          end;
          Cur := Cur + Ch;
          W := W + ChW;
        end;
        K := Length(ALines);
        SetLength(ALines, K + 1);
        ALines[K].Text := Cur;
        ALines[K].Bold := False;
        ALines[K].Code := True;
        if W > AMaxW2 then
          AMaxW2 := W;
      end;
    finally
      Lines.Free;
    end;
  finally
    Canvas.Font.Color := SaveColor;
  end;
end;

function TAgentChatForm.LayoutMessage(AMsg: TChatMessage; AMsgIndex, ATop, AViewLeft, AViewRight, AViewW: Integer): TMsgLayout;
var
  P: TPalette;
  I, J, K, CY, ImgCount, ImgCols, ImgRows, ImgRowW, MaxRight: Integer;
  MaxBubbleW, InnerMaxW, InnerW, NeededW, BubbleW, BubbleH, BubbleLeft, BubbleTop, BubbleRight: Integer;
  Rows: TRunRows;
  RowWs: TIntArray;
  RowN: Integer;
  Blocks: TBlockArray;
  B: TBlock;
  Runs, CodeLines: TRunArray;
  CodeMaxW, TextW, MetaW, TW: Integer;
  Cur: TDrawItem;
  TL: TChatMessage;
  L: Integer;

  procedure AddItem(const AItem: TDrawItem);
  var
    N: Integer;
  begin
    N := Length(Result.Items);
    SetLength(Result.Items, N + 1);
    Result.Items[N] := AItem;
  end;

  function NewItem(AKind, X, Y, W, H: Integer): TDrawItem;
  begin
    Result.Kind := AKind;
    Result.X := X;
    Result.Y := Y;
    Result.W := W;
    Result.H := H;
    Result.ImgIndex := -1;
    Result.Text := '';
    Result.Lang := '';
  end;

  function AddRowItem(AX, AY, AW, AH: Integer; const ARuns: TRunArray): TDrawItem;
  begin
    Result := NewItem(IK_TEXT, AX, AY, AW, AH);
    Result.Runs := ARuns;
  end;

begin
  P := FPal;
  Result := Default(TMsgLayout);
  Result.Msg := AMsg;
  Result.MsgIndex := AMsgIndex;
  Result.Role := AMsg.Role;
  Result.Top := ATop;
  Result.Height := 0;
  Result.IsError := AMsg.IsError;
  Result.Bubble := Rct(0, 0, 0, 0);
  Result.Items := nil;

  MaxRight := AViewRight - 24;
  TW := TextWidthOf(Canvas, '国', 10.5, False);

  if AMsg.Role = crUser then
  begin
    // right aligned bubble: time caption, images, text
    MaxBubbleW := Round(AViewW * 0.62);
    if MaxBubbleW > 640 then
      MaxBubbleW := 640;
    if MaxBubbleW < 220 then
      MaxBubbleW := Max(160, AViewW - 80);
    InnerMaxW := MaxBubbleW - 2 * PADX;

    ImgCount := AMsg.ImageCount;
    ImgCols := ImgCount;
    if ImgCols > 3 then
      ImgCols := 3;
    ImgRows := 0;
    ImgRowW := 0;
    if ImgCount > 0 then
    begin
      ImgRows := (ImgCount + 2) div 3;
      ImgRowW := ImgCols * IMG_SIZE + (ImgCols - 1) * IMG_GAP;
    end;

    // text rows
    RowN := 0;
    if AMsg.Text <> '' then
    begin
      Rows := nil;
      RowWs := nil;
      RowN := WrapMessageText(AMsg.Text, InnerMaxW, 10.5, True, Rows, RowWs);
    end
    else
    begin
      SetLength(Rows, 0);
      SetLength(RowWs, 0);
    end;

    NeededW := 0;
    for I := 0 to RowN - 1 do
    begin
      if RowWs[I] > NeededW then
        NeededW := RowWs[I];
    end;
    if ImgRowW > NeededW then
      NeededW := ImgRowW;

    BubbleW := NeededW + 2 * PADX;
    if BubbleW < 64 then
      BubbleW := 64;
    if BubbleW > MaxBubbleW then
      BubbleW := MaxBubbleW;

    BubbleH := PADY;
    if ImgRows > 0 then
      Inc(BubbleH, ImgRows * IMG_SIZE + (ImgRows - 1) * IMG_GAP);
    if (ImgRows > 0) and (RowN > 0) then
      Inc(BubbleH, 8);
    for I := 0 to RowN - 1 do
    begin
      if RowWs[I] < 0 then
        Inc(BubbleH, 8)
      else
        Inc(BubbleH, LINE_H);
    end;
    if RowN > 0 then
      Inc(BubbleH, 4);
    Inc(BubbleH, PADY);

    BubbleRight := MaxRight;
    BubbleLeft := BubbleRight - BubbleW;
    BubbleTop := ATop + 18;

    // time caption (right aligned above bubble)
    Cur := NewItem(IK_META, 0, ATop + 1, 80, 16);
    Cur.Text := AMsg.TimeText;
    AddItem(Cur);

    Result.Bubble := Rct(BubbleLeft, BubbleTop, BubbleRight, BubbleTop + BubbleH);
    Result.Top := ATop;
    Result.Height := BubbleTop + BubbleH - ATop;

    CY := BubbleTop + PADY;
    // images
    for I := 0 to ImgCount - 1 do
    begin
      Cur := NewItem(IK_IMAGE, BubbleLeft + PADX + (I mod 3) * (IMG_SIZE + IMG_GAP),
        CY + (I div 3) * (IMG_SIZE + IMG_GAP), IMG_SIZE, IMG_SIZE);
      Cur.ImgIndex := I;
      AddItem(Cur);
    end;
    if ImgRows > 0 then
      Inc(CY, ImgRows * IMG_SIZE + (ImgRows - 1) * IMG_GAP);
    if (ImgRows > 0) and (RowN > 0) then
      Inc(CY, 8);
    // text rows
    for I := 0 to RowN - 1 do
    begin
      if RowWs[I] < 0 then
        Inc(CY, 8)
      else
      begin
        Cur := AddRowItem(BubbleLeft + PADX, CY, RowWs[I], LINE_H, Rows[I]);
        AddItem(Cur);
        Inc(CY, LINE_H);
      end;
    end;
    Exit;
  end;

  // ----- assistant / error message -----------------------------------------
  BubbleLeft := AViewLeft + 24 + 30 + 12;
  MaxBubbleW := MaxRight - BubbleLeft;
  if MaxBubbleW > 760 then
    MaxBubbleW := 760;
  if MaxBubbleW < 200 then
    MaxBubbleW := 200;
  InnerMaxW := MaxBubbleW - 2 * PADX;

  // thinking placeholder
  TL := FStreamMsg;
  if FStreaming and (TL <> nil) and (TL = AMsg) and (Trim(AMsg.Text) = '') then
  begin
    Result.Bubble := Rct(BubbleLeft, ATop, BubbleLeft + 132, ATop + 42);
    Result.Top := ATop;
    Result.Height := 42;
    Cur := NewItem(IK_THINK, BubbleLeft + 16, ATop + 10, 100, 22);
    AddItem(Cur);
    Exit;
  end;

  if AMsg.IsError then
  begin
    // plain text in error bubble
    Rows := nil;
    RowWs := nil;
    if AMsg.Text <> '' then
      RowN := WrapMessageText(AMsg.Text, InnerMaxW, 10.5, False, Rows, RowWs)
    else
      RowN := 0;
    NeededW := 0;
    for I := 0 to RowN - 1 do
      if RowWs[I] > NeededW then
        NeededW := RowWs[I];
    BubbleW := NeededW + 2 * PADX + 22;
    if BubbleW < 160 then
      BubbleW := 160;
    if BubbleW > MaxBubbleW then
      BubbleW := MaxBubbleW;
    BubbleH := 2 * PADY;
    for I := 0 to RowN - 1 do
      if RowWs[I] >= 0 then
        Inc(BubbleH, LINE_H)
      else
        Inc(BubbleH, 8);
    Result.Bubble := Rct(BubbleLeft, ATop, BubbleLeft + BubbleW, ATop + BubbleH);
    Result.Top := ATop;
    // icon
    Cur := NewItem(IK_META, BubbleLeft + 12, ATop + PADY + 3, 18, 18);
    Cur.Text := '!';
    AddItem(Cur);
    CY := ATop + PADY;
    for I := 0 to RowN - 1 do
    begin
      if RowWs[I] < 0 then
        Inc(CY, 8)
      else
      begin
        Cur := AddRowItem(BubbleLeft + PADX + 22, CY, RowWs[I], LINE_H, Rows[I]);
        AddItem(Cur);
        Inc(CY, LINE_H);
      end;
    end;
    // meta line
    Cur := NewItem(IK_META, BubbleLeft + 2, ATop + BubbleH + 6, 260, 16);
    Cur.Text := '请求未完成 · ' + AMsg.TimeText;
    AddItem(Cur);
    Result.Height := BubbleH + 6 + 18;
    Exit;
  end;

  // normal assistant answer: markdown blocks
  Blocks := ParseMarkdown(AMsg.Text);
  NeededW := 0;
  for I := 0 to High(Blocks) do
  begin
    B := Blocks[I];
    case B.Kind of
      bkCode:
      begin
        WrapCode(B.Text, InnerMaxW - 28, CodeLines, CodeMaxW);
        L := CodeMaxW + 24;
        if L > InnerMaxW then
          L := InnerMaxW;
        if L > NeededW then
          NeededW := L;
      end;
      bkHeading:
      begin
        Runs := ParseInlineRuns(B.Text);
        for J := 0 to High(Runs) do
          Runs[J].Bold := True;
        RowN := WrapRuns(Canvas, Runs, InnerMaxW, 10.5, Rows, RowWs);
        for J := 0 to RowN - 1 do
          if RowWs[J] > NeededW then
            NeededW := RowWs[J];
      end;
      bkBullet:
      begin
        Runs := ParseInlineRuns(B.Text);
        SetLength(Runs, Length(Runs) + 1);
        for J := High(Runs) downto 1 do
          Runs[J] := Runs[J - 1];
        Runs[0].Text := '• ';
        Runs[0].Bold := True;
        Runs[0].Code := False;
        RowN := WrapRuns(Canvas, Runs, InnerMaxW, 10.5, Rows, RowWs);
        for J := 0 to RowN - 1 do
          if RowWs[J] > NeededW then
            NeededW := RowWs[J];
      end;
    else
      begin
        Runs := ParseInlineRuns(B.Text);
        RowN := WrapRuns(Canvas, Runs, InnerMaxW, 10.5, Rows, RowWs);
        for J := 0 to RowN - 1 do
          if RowWs[J] > NeededW then
            NeededW := RowWs[J];
      end;
    end;
  end;

  BubbleW := NeededW + 2 * PADX;
  if BubbleW < 140 then
    BubbleW := 140;
  if BubbleW > MaxBubbleW then
    BubbleW := MaxBubbleW;
  InnerW := BubbleW - 2 * PADX;

  // second pass with the final inner width
  CY := ATop + PADY;
  for I := 0 to High(Blocks) do
  begin
    B := Blocks[I];
    if I > 0 then
      Inc(CY, 6);
    case B.Kind of
      bkCode:
      begin
        WrapCode(B.Text, InnerW - 28, CodeLines, CodeMaxW);
        Cur := NewItem(IK_CODE, BubbleLeft + PADX, CY, InnerW, 0);
        Cur.Runs := CodeLines;
        Cur.Lang := B.Lang;
        Cur.H := 10 + (Length(CodeLines) * CODE_LINE_H) + 10;
        if B.Lang <> '' then
          Inc(Cur.H, 18);
        AddItem(Cur);
        Inc(CY, Cur.H);
      end;
      bkHeading:
      begin
        Runs := ParseInlineRuns(B.Text);
        for J := 0 to High(Runs) do
          Runs[J].Bold := True;
        RowN := WrapRuns(Canvas, Runs, InnerW, 11, Rows, RowWs);
        for J := 0 to RowN - 1 do
        begin
          if RowWs[J] < 0 then
            Inc(CY, 8)
          else
          begin
            Cur := AddRowItem(BubbleLeft + PADX, CY, RowWs[J], 24, Rows[J]);
            AddItem(Cur);
            Inc(CY, 24);
          end;
        end;
      end;
      bkBullet:
      begin
        Runs := ParseInlineRuns(B.Text);
        SetLength(Runs, Length(Runs) + 1);
        for J := High(Runs) downto 1 do
          Runs[J] := Runs[J - 1];
        Runs[0].Text := '• ';
        Runs[0].Bold := True;
        Runs[0].Code := False;
        RowN := WrapRuns(Canvas, Runs, InnerW, 10.5, Rows, RowWs);
        for J := 0 to RowN - 1 do
        begin
          if RowWs[J] < 0 then
            Inc(CY, 8)
          else
          begin
            Cur := AddRowItem(BubbleLeft + PADX, CY, RowWs[J], LINE_H, Rows[J]);
            AddItem(Cur);
            Inc(CY, LINE_H);
          end;
        end;
      end;
    else
      begin
        Runs := ParseInlineRuns(B.Text);
        RowN := WrapRuns(Canvas, Runs, InnerW, 10.5, Rows, RowWs);
        for J := 0 to RowN - 1 do
        begin
          if RowWs[J] < 0 then
            Inc(CY, 8)
          else
          begin
            Cur := AddRowItem(BubbleLeft + PADX, CY, RowWs[J], LINE_H, Rows[J]);
            AddItem(Cur);
            Inc(CY, LINE_H);
          end;
        end;
      end;
    end;
  end;
  Inc(CY, PADY);
  BubbleH := CY - ATop;
  if BubbleH < 40 then
    BubbleH := 40;
  Result.Bubble := Rct(BubbleLeft, ATop, BubbleLeft + BubbleW, ATop + BubbleH);
  Result.Top := ATop;

  // meta line under the bubble
  if AMsg.Model <> '' then
    Cur := NewItem(IK_META, BubbleLeft + 2, ATop + BubbleH + 6, 360, 16)
  else
    Cur := NewItem(IK_META, BubbleLeft + 2, ATop + BubbleH + 6, 120, 16);
  if AMsg.Model <> '' then
    Cur.Text := AMsg.Model + '  ·  ' + AMsg.TimeText
  else
    Cur.Text := AMsg.TimeText;
  AddItem(Cur);
  Result.Height := BubbleH + 6 + 18;
end;

{ --------------------------------------------------------------------------- }
{ Hit table                                                                   }
{ --------------------------------------------------------------------------- }

procedure TAgentChatForm.ClearHits;
begin
  FHitCount := 0;
  SetLength(FHitList, 0);
end;

procedure TAgentChatForm.AddHit(AKind: THitKind; const AR: TRect; AIndex: Integer);
begin
  if FHitCount >= Length(FHitList) then
    SetLength(FHitList, FHitCount + 24);
  FHitList[FHitCount].Kind := AKind;
  FHitList[FHitCount].R := AR;
  FHitList[FHitCount].Index := AIndex;
  Inc(FHitCount);
end;

function TAgentChatForm.HitAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  for I := FHitCount - 1 downto 0 do
    if InRect(X, Y, FHitList[I].R) then
      Exit(I);
  Result := -1;
end;

function TAgentChatForm.IsHover(AKind: THitKind; AIndex: Integer): Boolean;
begin
  Result := (FHoverKind = AKind) and (FHoverIndex = AIndex);
end;

{ --------------------------------------------------------------------------- }
{ Window events                                                               }
{ --------------------------------------------------------------------------- }

procedure TAgentChatForm.FormPaintEvt(Sender: TObject);
begin
  PaintAll;
end;

procedure TAgentChatForm.FormResizeEvt(Sender: TObject);
begin
  if not FInitialized then
    Exit;
  UpdateComposerLayout;
  FNeedChatLayout := True;
  Invalidate;
end;

procedure TAgentChatForm.FormMouseDownEvt(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  K: Integer;
begin
  if Button = mbLeft then
    Exit;
  FLastClickY := Y;
  if (FContentH > FViewH) and InRect(X, Y, FThumbRect) then
  begin
    FDragScroll := True;
    FDragOffset := Y - FThumbRect.Top;
    Exit;
  end;
  K := HitAt(X, Y);
  if K >= 0 then
  begin
    if FModelMenuOpen and (FHitList[K].Kind <> hkModelItem) and (FHitList[K].Kind <> hkModelChip) then
      FModelMenuOpen := False;
    HandleHit(FHitList[K]);
  end
  else if FModelMenuOpen then
  begin
    FModelMenuOpen := False;
    Invalidate;
  end;
end;

procedure TAgentChatForm.FormMouseMoveEvt(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  K, I, OldMsg: Integer;
  NK: THitKind;
  NI: Integer;
  CursorNew: TCursor;
  TrackTop, TrackH, ThumbH: Integer;
begin
  if FDragScroll and (FContentH > FViewH) then
  begin
    TrackTop := TOPBAR_H + 6;
    TrackH := (ClientHeight - FComposerH + 2) - TOPBAR_H - 12;
    ThumbH := Max(40, Round(TrackH * FViewH / FContentH));
    if TrackH - ThumbH > 0 then
      FScrollY := Round((Y - FDragOffset - TrackTop) * (FContentH - FViewH) / (TrackH - ThumbH));
    ClampScroll;
    FStickBottom := FScrollY >= FContentH - FViewH - 2;
    Invalidate;
    Exit;
  end;

  NK := hkNone;
  NI := -1;
  K := HitAt(X, Y);
  if K >= 0 then
  begin
    case FHitList[K].Kind of
      hkNewChat, hkTheme, hkSettings, hkModelChip, hkModelItem, hkSend, hkStop,
      hkAttach, hkRemoveAttach, hkSuggestion, hkCopyAnswer:
      begin
        NK := FHitList[K].Kind;
        NI := FHitList[K].Index;
      end;
      hkSession, hkSessionDelete:
      begin
        NK := hkSession;
        NI := FHitList[K].Index;
      end;
      hkScrollTrack:
      begin
        NK := hkScrollTrack;
        NI := -1;
      end;
    end;
  end;

  OldMsg := FHoverMsg;
  FHoverMsg := -1;
  if (NK = hkNone) and (Y > TOPBAR_H) and (Y < ClientHeight - FComposerH + 2) then
    for I := 0 to High(FMsgLayouts) do
      if (FMsgLayouts[I].Role = crAssistant) and not FMsgLayouts[I].IsError and
        (FMsgLayouts[I].Bubble.Top - FScrollY <= Y) and (FMsgLayouts[I].Bubble.Bottom - FScrollY >= Y) then
      begin
        if not (FStreaming and (FMsgLayouts[I].Msg = FStreamMsg)) then
          FHoverMsg := FMsgLayouts[I].MsgIndex;
        Break;
      end;

  if (NK <> FHoverKind) or (NI <> FHoverIndex) then
  begin
    FHoverKind := NK;
    FHoverIndex := NI;
    Invalidate;
  end
  else if OldMsg <> FHoverMsg then
    Invalidate;

  if NK in [hkNewChat, hkSession, hkSessionDelete, hkTheme, hkSettings, hkModelChip,
    hkModelItem, hkSend, hkStop, hkAttach, hkRemoveAttach, hkSuggestion, hkCopyAnswer] then
    CursorNew := crHandPoint
  else
    CursorNew := crDefault;
  if Self.Cursor <> CursorNew then
    Self.Cursor := CursorNew;
end;

procedure TAgentChatForm.FormMouseUpEvt(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if Button = mbLeft then
    FDragScroll := False;
end;

procedure TAgentChatForm.FormMouseWheelEvt(Sender: TObject; Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint; var Handled: Boolean);
var
  Steps, MaxS: Integer;
begin
  Steps := WheelDelta div 120;
  if Steps = 0 then
  begin
    if WheelDelta > 0 then
      Steps := 1
    else if WheelDelta < 0 then
      Steps := -1;
  end;
  if MousePos.X < SIDEBAR_W then
  begin
    MaxS := FSessions.Count * 64 - (ClientHeight - 156 - 126);
    if MaxS < 0 then
      MaxS := 0;
    FSessionScroll := FSessionScroll - Steps * 64;
    if FSessionScroll < 0 then
      FSessionScroll := 0;
    if FSessionScroll > MaxS then
      FSessionScroll := MaxS;
    Invalidate;
    Handled := True;
    Exit;
  end;
  if FContentH <= FViewH then
    Exit;
  FScrollY := FScrollY - Steps * 72;
  ClampScroll;
  FStickBottom := FScrollY >= FContentH - FViewH - 2;
  Invalidate;
  Handled := True;
end;

{ --------------------------------------------------------------------------- }
{ Hit handling                                                                }
{ --------------------------------------------------------------------------- }

procedure TAgentChatForm.HandleHit(const H: THitTarget);
begin
  case H.Kind of
    hkNewChat: DoNewChat;
    hkSession: DoSelectSession(H.Index);
    hkSessionDelete: DoDeleteSession(H.Index);
    hkTheme: DoToggleTheme;
    hkSettings: DoOpenSettings;
    hkModelCenter: DoOpenModelCenter;
    hkAgentChip:
      begin
        FSettings.AgentMode := not FSettings.AgentMode;
        FSettings.Save(SettingsFile);
        if FSettings.AgentMode then
          ShowToast('已开启智能体模式：Z-AgentHub 自动调用搜索、计算等工具')
        else
          ShowToast('已关闭智能体模式：纯对话，不调用工具');
      end;
    hkModelChip:
      begin
        FModelMenuOpen := not FModelMenuOpen;
        if FModelMenuOpen and (not FModelsLoaded) and (FConnState <> csOnline) then
          RefreshModels(False);
        Invalidate;
      end;
    hkModelItem:
      begin
        FModelMenuOpen := False;
        if H.Index < 0 then
          RefreshModels(True)
        else
          DoSelectModel(H.Index);
        Invalidate;
      end;
    hkSend: DoSend;
    hkStop: DoStop;
    hkAttach: DoAttachImages;
    hkRemoveAttach: RemoveAttachment(H.Index);
    hkSuggestion: DoSuggestion(H.Index);
    hkCopyAnswer: CopyAnswer(H.Index);
    hkScrollTrack:
      begin
        if FContentH > FViewH then
        begin
          if FLastClickY < FThumbRect.Top then
            FScrollY := FScrollY - (FViewH - 80)
          else
            FScrollY := FScrollY + (FViewH - 80);
          ClampScroll;
          FStickBottom := FScrollY >= FContentH - FViewH - 2;
          Invalidate;
        end;
      end;
  end;
end;

{ --------------------------------------------------------------------------- }
{ Painting                                                                    }
{ --------------------------------------------------------------------------- }

procedure TAgentChatForm.PaintAll;
var
  W, H: Integer;
begin
  if not FInitialized then
    Exit;
  W := ClientWidth;
  H := ClientHeight;
  if (W <= 0) or (H <= 0) then
    Exit;
  FPal := GetThemePalette(FTheme);
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := FPal.Bg;
  Canvas.FillRect(0, 0, W, H);
  ClearHits;
  if FNeedChatLayout then
  begin
    FNeedChatLayout := False;
    BuildChatLayout;
  end;
  DrawSidebar(W, H);
  DrawTopBar(W, H);
  DrawChatArea(W, H);
  DrawComposer(W, H);
  if FModelMenuOpen then
    DrawModelMenu(W, H);
  DrawToast(W, H);
end;

procedure TAgentChatForm.DrawSidebar(W, H: Integer);
var
  P: TPalette;
  I, ItemY, ItemH, VisTop, VisBottom, MaxScroll: Integer;
  S: TChatSession;
  R, DR: TRect;
  Selected, Hov: Boolean;
  Txt, Sub: string;
  BtnW: Integer;
  StateTxt: string;
  DotC: TColor;
  CX: Integer;
begin
  P := FPal;
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := P.Sidebar;
  Canvas.FillRect(0, 0, SIDEBAR_W, H);
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;
  Canvas.Pen.Color := P.SidebarBorder;
  Canvas.MoveTo(SIDEBAR_W - 1, 0);
  Canvas.LineTo(SIDEBAR_W - 1, H);

  // brand block
  FillRoundRect(Canvas, 20, 20, 40, 40, 12, P.Accent);
  DrawTextAt(Canvas, 20 + (40 - TextWidthOf(Canvas, 'Z', 15, True)) div 2, 20 + 5, 'Z', P.AccentText, 15, True);
  DrawTextAt(Canvas, 72, 17, 'Z-AgentChat', P.Text, 13, True);
  DrawTextAt(Canvas, 72, 41, 'Z-AgentHub 对话工作台', P.TextSub, 8.5);

  // new chat button
  FNewChatRect := Rct(16, 78, 16 + SIDEBAR_W - 32, 78 + 42);
  if IsHover(hkNewChat, -1) then
    FillRoundRect(Canvas, FNewChatRect.Left, FNewChatRect.Top, FNewChatRect.Right - FNewChatRect.Left,
      FNewChatRect.Bottom - FNewChatRect.Top, 11, P.AccentHover)
  else
    FillRoundRect(Canvas, FNewChatRect.Left, FNewChatRect.Top, FNewChatRect.Right - FNewChatRect.Left,
      FNewChatRect.Bottom - FNewChatRect.Top, 11, P.Accent);
  // plus glyph drawn with two strokes
  CX := FNewChatRect.Left + 30;
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 2;
  Canvas.Pen.Color := P.AccentText;
  Canvas.MoveTo(CX - 6, FNewChatRect.Top + 21);
  Canvas.LineTo(CX + 7, FNewChatRect.Top + 21);
  Canvas.MoveTo(CX, FNewChatRect.Top + 15);
  Canvas.LineTo(CX, FNewChatRect.Top + 28);
  Canvas.Pen.Style := psClear;
  DrawTextAt(Canvas, FNewChatRect.Left + 48, FNewChatRect.Top + 11, '新建对话', P.AccentText, 10.5, True);
  AddHit(hkNewChat, FNewChatRect, -1);

  // section header
  DrawTextAt(Canvas, 22, 138, '最近会话', P.TextFaint, 8.5, True);
  Sub := IntToStr(FSessions.Count) + ' 个';
  DrawTextAt(Canvas, SIDEBAR_W - 22 - TextWidthOf(Canvas, Sub, 8.5, False), 138, Sub, P.TextFaint, 8.5);

  // session list
  VisTop := 162;
  VisBottom := H - 170;
  ItemH := 62;
  MaxScroll := FSessions.Count * ItemH - (VisBottom - VisTop);
  if MaxScroll < 0 then
    MaxScroll := 0;
  if FSessionScroll > MaxScroll then
    FSessionScroll := MaxScroll;
  if FSessionScroll < 0 then
    FSessionScroll := 0;

  Canvas.Clipping := True;
  Canvas.ClipRect := Rct(0, VisTop, SIDEBAR_W - 1, VisBottom);
  ItemY := VisTop - FSessionScroll;
  for I := 0 to FSessions.Count - 1 do
  begin
    S := TChatSession(FSessions[I]);
    R := Rct(12, ItemY, SIDEBAR_W - 12, ItemY + ItemH - 6);
    if ItemY + ItemH >= VisTop then
    begin
      Selected := S = FCurrent;
      Hov := IsHover(hkSession, I);
      if Selected then
        FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 10, P.SelItem)
      else if Hov then
        FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 10, P.HoverItem);
      if Selected then
      begin
        FillRoundRect(Canvas, R.Left, R.Top + 12, 3, R.Bottom - R.Top - 24, 2, P.Accent);
      end;
      Txt := EllipsizeToWidth(Canvas, S.Title, R.Right - R.Left - 30 - 40, 10, Selected);
      DrawTextAt(Canvas, R.Left + 16, R.Top + 9, Txt, P.Text, 10, Selected);
      Sub := IntToStr(S.MessageCount) + ' 条消息 · ' + ShortSessionTime(S.UpdatedAt);
      DrawTextAt(Canvas, R.Left + 16, R.Top + 31, Sub, P.TextSub, 8.5);
      // delete button
      DR := Rct(R.Right - 32, R.Top + (R.Bottom - R.Top - 24) div 2, R.Right - 8, R.Top + (R.Bottom - R.Top - 24) div 2 + 24);
      if Hov or Selected or IsHover(hkSessionDelete, I) then
      begin
        if IsHover(hkSessionDelete, I) then
          FillRoundRect(Canvas, DR.Left, DR.Top, 24, 24, 8, P.Err);
        DrawTextAt(Canvas, DR.Left + 6, DR.Top + 2, '×', PickColor(IsHover(hkSessionDelete, I), clWhite, P.TextFaint), 11, False);
        AddHit(hkSessionDelete, DR, I);
      end;
      AddHit(hkSession, Rct(R.Left, R.Top, R.Right - (Ord(Hov or Selected) * 26), R.Bottom), I);
    end;
    Inc(ItemY, ItemH);
  end;
  Canvas.Clipping := False;
  if FSessionScroll < MaxScroll then
    DrawTextAt(Canvas, SIDEBAR_W div 2 - 10, VisBottom - 4, '⌄', P.TextFaint, 9, False);
  if FSessions.Count = 0 then
  begin
    DrawTextAt(Canvas, 34, VisTop + 18, '还没有会话，点上方“新建对话”开始', P.TextFaint, 9);
  end;

  // runtime / connection state
  if FBootRunning and (not FDemoMode) then
  begin
    StateTxt := FBootText;
    if Length(StateTxt) > 21 then
      StateTxt := Copy(StateTxt, 1, 20) + '…';
    DotC := P.Warn;
  end
  else
  begin
    case FConnState of
      csOnline: begin StateTxt := '已连接 Z-AgentHub 网关'; DotC := P.Ok; end;
      csOffline: begin StateTxt := '未连接网关'; DotC := P.Err; end;
    else
      begin StateTxt := '正在检测网关…'; DotC := P.Warn; end;
    end;
  end;
  FillCircle(Canvas, 22, H - 152, 8, DotC);
  DrawTextAt(Canvas, 38, H - 156, StateTxt, P.Text, 9.5);
  if FBootRunning and (not FDemoMode) then
  begin
    if FBootPct >= 0 then
      Sub := '自动准备运行环境 · ' + IntToStr(FBootPct) + '%'
    else
      Sub := '正在自动准备运行环境…';
    DrawTextAt(Canvas, 22, H - 134, Sub, P.TextFaint, 8.5);
    // slim progress bar
    FillRoundRect(Canvas, 22, H - 114, SIDEBAR_W - 44, 4, 2, MixColor(P.Sidebar, P.Text, 0.10));
    if FBootPct > 0 then
      FillRoundRect(Canvas, 22, H - 114, Max(4, (SIDEBAR_W - 44) * FBootPct div 100), 4, 2, P.Accent);
  end
  else
  begin
    Sub := GatewayHost(FSettings.BaseURL);
    if FSettings.AgentMode then
      Sub := Sub + ' · 智能体';
    if Length(Sub) > 30 then
      Sub := Copy(Sub, 1, 28) + '…';
    DrawTextAt(Canvas, 22, H - 134, Sub, P.TextFaint, 8.5);
  end;

  // model center button
  FModelCenterRect := Rct(16, H - 104, SIDEBAR_W - 16, H - 62);
  if IsHover(hkModelCenter, -1) then
    FillRoundRect(Canvas, FModelCenterRect.Left, FModelCenterRect.Top,
      FModelCenterRect.Right - FModelCenterRect.Left, 42, 10, P.AccentSoft)
  else
    FillRoundRect(Canvas, FModelCenterRect.Left, FModelCenterRect.Top,
      FModelCenterRect.Right - FModelCenterRect.Left, 42, 10, P.Card);
  StrokeRoundRect(Canvas, FModelCenterRect.Left, FModelCenterRect.Top,
    FModelCenterRect.Right - FModelCenterRect.Left, 42, 10,
    PickColor(IsHover(hkModelCenter, -1), P.Accent, P.CardBorder));
  FillCircle(Canvas, FModelCenterRect.Left + 16, FModelCenterRect.Top + 17, 8, P.Accent);
  DrawTextAt(Canvas, FModelCenterRect.Left + 32, FModelCenterRect.Top + 11, '模型中心', P.Text, 9.5, True);
  if FLocalCount > 0 then
    Sub := IntToStr(FLocalCount) + ' 个本地模型'
  else
    Sub := '下载本地模型';
  DrawTextAt(Canvas, FModelCenterRect.Right - 12 - TextWidthOf(Canvas, Sub, 8.5, False),
    FModelCenterRect.Top + 14, Sub, P.Accent, 8.5);
  AddHit(hkModelCenter, FModelCenterRect, -1);

  // bottom buttons: theme + settings
  BtnW := (SIDEBAR_W - 32 - 8) div 2;
  FThemeBtnRect := Rct(16, H - 58, 16 + BtnW, H - 20);
  FillRoundRect(Canvas, FThemeBtnRect.Left, FThemeBtnRect.Top, BtnW, 38, 10,
    PickColor(IsHover(hkTheme, -1), P.AccentSoft, P.Card));
  StrokeRoundRect(Canvas, FThemeBtnRect.Left, FThemeBtnRect.Top, BtnW, 38, 10, P.CardBorder);
  if FTheme = tkDark then
    Txt := '深色模式'
  else
    Txt := '浅色模式';
  DrawTextAt(Canvas, FThemeBtnRect.Left + (BtnW - TextWidthOf(Canvas, Txt, 9.5, False)) div 2,
    FThemeBtnRect.Top + 10, Txt, P.Text, 9.5, False);
  AddHit(hkTheme, FThemeBtnRect, -1);

  FSettingsBtnRect := Rct(16 + BtnW + 8, H - 58, 16 + BtnW + 8 + BtnW, H - 20);
  FillRoundRect(Canvas, FSettingsBtnRect.Left, FSettingsBtnRect.Top, BtnW, 38, 10,
    PickColor(IsHover(hkSettings, -1), P.AccentSoft, P.Card));
  StrokeRoundRect(Canvas, FSettingsBtnRect.Left, FSettingsBtnRect.Top, BtnW, 38, 10, P.CardBorder);
  Txt := '设置';
  DrawTextAt(Canvas, FSettingsBtnRect.Left + (BtnW - TextWidthOf(Canvas, Txt, 9.5, False)) div 2,
    FSettingsBtnRect.Top + 10, Txt, P.Text, 9.5, False);
  AddHit(hkSettings, FSettingsBtnRect, -1);
end;

procedure TAgentChatForm.DrawTopBar(W, H: Integer);
var
  P: TPalette;
  Title, Sub, ModelTxt: string;
  MaxTitleW: Integer;
  Vis: Boolean;
  Txt: string;
begin
  P := FPal;
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := P.Bg;
  Canvas.FillRect(SIDEBAR_W, 0, W, TOPBAR_H);
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;
  Canvas.Pen.Color := P.SidebarBorder;
  Canvas.MoveTo(SIDEBAR_W, TOPBAR_H - 1);
  Canvas.LineTo(W, TOPBAR_H - 1);
  Canvas.Pen.Style := psClear;

  if FCurrent <> nil then
    Title := FCurrent.Title
  else
    Title := '新对话';
  if FModel = '' then
    ModelTxt := '未选择模型'
  else
    ModelTxt := FModel;
  Vis := HasVision(FModel);
  if FConnState = csOffline then
    Sub := '网关未连接 · 请在“设置”中检查中转网关地址'
  else
  begin
    Sub := ModelTxt + ' · ' + GatewayHost(FSettings.BaseURL);
    if Vis then
      Sub := Sub + ' · 支持识图';
    if FSettings.AgentMode then
      Sub := Sub + ' · 智能体模式';
  end;

  // right side buttons
  FTopThemeBtnRect := Rct(W - 24 - 36, 14, W - 24, 50);
  FillRoundRect(Canvas, FTopThemeBtnRect.Left, FTopThemeBtnRect.Top, 36, 36, 12,
    PickColor(IsHover(hkTheme, -2), P.AccentSoft, P.Card));
  StrokeRoundRect(Canvas, FTopThemeBtnRect.Left, FTopThemeBtnRect.Top, 36, 36, 12, P.CardBorder);
  if FTheme = tkDark then
    DrawTextAt(Canvas, FTopThemeBtnRect.Left + (36 - TextWidthOf(Canvas, '浅', 10, True)) div 2,
      FTopThemeBtnRect.Top + 8, '浅', P.Accent, 10, True)
  else
    DrawTextAt(Canvas, FTopThemeBtnRect.Left + (36 - TextWidthOf(Canvas, '深', 10, True)) div 2,
      FTopThemeBtnRect.Top + 8, '深', P.Accent, 10, True);
  AddHit(hkTheme, FTopThemeBtnRect, -2);

  FModelChipRect := Rct(FTopThemeBtnRect.Left - 10 - 250, 14, FTopThemeBtnRect.Left - 10, 50);
  FillRoundRect(Canvas, FModelChipRect.Left, FModelChipRect.Top, 250, 36, 12,
    PickColor(FModelMenuOpen, P.AccentSoft, PickColor(IsHover(hkModelChip, -1), P.CardHover, P.Card)));
  StrokeRoundRect(Canvas, FModelChipRect.Left, FModelChipRect.Top, 250, 36, 12,
    PickColor(FModelMenuOpen, P.Accent, P.CardBorder));
  if Vis then
    FillCircle(Canvas, FModelChipRect.Left + 12, FModelChipRect.Top + 14, 8, P.Accent)
  else
    FillCircle(Canvas, FModelChipRect.Left + 12, FModelChipRect.Top + 14, 8, P.TextFaint);
  Txt := EllipsizeToWidth(Canvas, ModelTxt, 184, 9.5, False);
  DrawTextAt(Canvas, FModelChipRect.Left + 26, FModelChipRect.Top + 9, Txt, P.Text, 9.5);
  DrawTextAt(Canvas, FModelChipRect.Right - 24, FModelChipRect.Top + 12, '▼', P.TextSub, 7, False);
  AddHit(hkModelChip, FModelChipRect, -1);

  // agent mode toggle chip
  FAgentChipRect := Rct(FModelChipRect.Left - 10 - 88, 14, FModelChipRect.Left - 10, 50);
  FillRoundRect(Canvas, FAgentChipRect.Left, FAgentChipRect.Top, 88, 36, 12,
    PickColor(FSettings.AgentMode, P.AccentSoft,
      PickColor(IsHover(hkAgentChip, -1), P.CardHover, P.Card)));
  StrokeRoundRect(Canvas, FAgentChipRect.Left, FAgentChipRect.Top, 88, 36, 12,
    PickColor(FSettings.AgentMode, P.Accent, P.CardBorder));
  FillCircle(Canvas, FAgentChipRect.Left + 13, FAgentChipRect.Top + 14, 8,
    PickColor(FSettings.AgentMode, P.Accent, P.TextFaint));
  DrawTextAt(Canvas, FAgentChipRect.Left + 26, FAgentChipRect.Top + 9, '智能体',
    PickColor(FSettings.AgentMode, P.Accent, P.TextSub), 9.5, FSettings.AgentMode);
  AddHit(hkAgentChip, FAgentChipRect, -1);

  // title + subtitle
  MaxTitleW := FAgentChipRect.Left - 16 - (SIDEBAR_W + 24);
  if MaxTitleW < 140 then
    MaxTitleW := 140;
  DrawTextAt(Canvas, SIDEBAR_W + 24, 10, EllipsizeToWidth(Canvas, Title, MaxTitleW, 12, True), P.Text, 12, True);
  DrawTextAt(Canvas, SIDEBAR_W + 24, 36, EllipsizeToWidth(Canvas, Sub, MaxTitleW, 8.5, False), P.TextSub, 8.5);
end;

procedure TAgentChatForm.DrawThumb(const APic: TPicture; const AR: TRect; ARadius: Integer; ABg: TColor);
var
  W, H: Integer;
  VW, VH: Integer;
  Src, Dst: TRect;
  Scale: Double;
  TW, TH: Integer;
begin
  W := AR.Right - AR.Left;
  H := AR.Bottom - AR.Top;
  FillRoundRect(Canvas, AR.Left, AR.Top, W, H, ARadius, ABg);
  if (APic = nil) or (APic.Graphic = nil) or (APic.Width <= 0) or (APic.Height <= 0) then
  begin
    DrawTextAt(Canvas, AR.Left + (W - TextWidthOf(Canvas, '图片', 9, False)) div 2, AR.Top + (H - 16) div 2,
      '图片', FPal.TextFaint, 9);
    Exit;
  end;
  VW := APic.Width;
  VH := APic.Height;
  if W / VW > H / VH then
    Scale := W / VW
  else
    Scale := H / VH;
  TW := Round(VW * Scale);
  TH := Round(VH * Scale);
  // source rect keeping aspect ratio (cover)
  Src.Left := 0;
  Src.Top := 0;
  Src.Right := VW;
  Src.Bottom := VH;
  Dst.Left := AR.Left + (W - TW) div 2;
  Dst.Top := AR.Top + (H - TH) div 2;
  Dst.Right := Dst.Left + TW;
  Dst.Bottom := Dst.Top + TH;
  Canvas.Clipping := True;
  Canvas.ClipRect := AR;
  Canvas.StretchDraw(Dst, APic.Graphic);
  Canvas.Clipping := False;
end;

procedure TAgentChatForm.DrawRunRow(const ARuns: TRunArray; X, Y: Integer; APoints: Double;
  AColor, ACodeColor, ACodeBg: TColor);
var
  I, CX, W: Integer;
  R: TRun;
begin
  CX := X;
  for I := 0 to High(ARuns) do
  begin
    R := ARuns[I];
    if R.Text = '' then
      Continue;
    if R.Code then
    begin
      SetCanvasFont(Canvas, APoints - 0.5, False, True, ACodeColor);
      W := Canvas.TextWidth(R.Text);
      FillRoundRect(Canvas, CX - 3, Y + 2, W + 6, Round(APoints * 96 / 72) + 7, 4, ACodeBg);
      Canvas.Brush.Style := bsClear;
      SetCanvasFont(Canvas, APoints - 0.5, False, True, ACodeColor);
      Canvas.TextOut(CX, Y + 3, R.Text);
      Inc(CX, W);
    end
    else
    begin
      SetCanvasFont(Canvas, APoints, R.Bold, False, AColor);
      Canvas.Brush.Style := bsClear;
      Canvas.TextOut(CX, Y, R.Text);
      Inc(CX, Canvas.TextWidth(R.Text));
    end;
  end;
end;

procedure TAgentChatForm.DrawEmptyState(CX, CY: Integer);
const
  ChipLabels: array[0..3] of string = ('解释一段代码', '上传图片并识别', '写一段正则表达式', '打开模型中心');
var
  P: TPalette;
  I, W, TW, TotalW, X, Y: Integer;
  R: TRect;
  Txt: string;
begin
  P := FPal;
  // logo
  FillRoundRect(Canvas, CX - 36, CY - 110, 72, 72, 20, P.Accent);
  DrawTextAt(Canvas, CX - TextWidthOf(Canvas, 'Z', 28, True) div 2, CY - 104, 'Z', P.AccentText, 28, True);

  // first-run automatic bootstrap view
  if FBootRunning and (not FDemoMode) then
  begin
    Txt := '正在准备你的对话环境…';
    DrawTextAt(Canvas, CX - TextWidthOf(Canvas, Txt, 17, True) div 2, CY - 8, Txt, P.Text, 17, True);
    Txt := FBootText;
    DrawTextAt(Canvas, CX - TextWidthOf(Canvas, Txt, 10, False) div 2, CY + 32, Txt, P.TextSub, 10);
    if FBootPct >= 0 then
    begin
      FillRoundRect(Canvas, CX - 160, CY + 66, 320, 8, 4, MixColor(P.Bg, P.Text, 0.10));
      if FBootPct > 0 then
        FillRoundRect(Canvas, CX - 160, CY + 66, Max(8, 320 * FBootPct div 100), 8, 4, P.Accent);
      Txt := IntToStr(FBootPct) + '%';
      DrawTextAt(Canvas, CX - TextWidthOf(Canvas, Txt, 9, True) div 2, CY + 82, Txt, P.TextSub, 9, True);
    end;
    Txt := '自动启动 Z-AgentHub 智能体运行时并准备本地模型，无需配置，稍候即可直接对话';
    DrawTextAt(Canvas, CX - TextWidthOf(Canvas, Txt, 9, False) div 2, CY + 114, Txt, P.TextFaint, 9);
    Exit;
  end;

  Txt := '有什么可以帮你？';
  DrawTextAt(Canvas, CX - TextWidthOf(Canvas, Txt, 17, True) div 2, CY, Txt, P.Text, 17, True);
  Txt := '基于 Z-AgentHub 智能体框架 · 本地模型开箱即用 · 支持 DeepSeek / OpenAI 账号';
  DrawTextAt(Canvas, CX - TextWidthOf(Canvas, Txt, 10, False) div 2, CY + 38, Txt, P.TextSub, 10);

  // suggestion chips
  TotalW := 0;
  for I := 0 to 3 do
    TotalW := TotalW + TextWidthOf(Canvas, ChipLabels[I], 10, False) + 40;
  TotalW := TotalW + 3 * 12;
  X := CX - TotalW div 2;
  Y := CY + 82;
  for I := 0 to 3 do
  begin
    TW := TextWidthOf(Canvas, ChipLabels[I], 10, False) + 40;
    R := Rct(X, Y, X + TW, Y + 40);
    if IsHover(hkSuggestion, I) then
    begin
      FillRoundRect(Canvas, R.Left, R.Top, TW, 40, 20, P.AccentSoft);
      StrokeRoundRect(Canvas, R.Left, R.Top, TW, 40, 20, P.Accent);
    end
    else
    begin
      FillRoundRect(Canvas, R.Left, R.Top, TW, 40, 20, P.ChipBg);
      StrokeRoundRect(Canvas, R.Left, R.Top, TW, 40, 20, P.ChipBorder);
    end;
    DrawTextAt(Canvas, R.Left + 20, R.Top + 10, ChipLabels[I], P.Text, 10);
    AddHit(hkSuggestion, R, I);
    X := X + TW + 12;
  end;

  if FBootFailed and (not FDemoMode) then
  begin
    Txt := '自动准备未完成：' + Copy(FBootText, 1, 40);
    DrawTextAt(Canvas, CX - TextWidthOf(Canvas, Txt, 9, False) div 2, Y + 62, Txt, P.Err, 9);
  end
  else if FConnState = csOffline then
  begin
    Txt := '未检测到网关：启动时会自动拉起内置 Z-AgentHub 运行时，也可在“设置”中检查地址';
    DrawTextAt(Canvas, CX - TextWidthOf(Canvas, Txt, 9, False) div 2, Y + 62, Txt, P.TextFaint, 9);
  end
  else
  begin
    Txt := 'Enter 发送，Shift+Enter 换行；支持 Ctrl+V 粘贴截图，智能体模式会自动调用工具';
    DrawTextAt(Canvas, CX - TextWidthOf(Canvas, Txt, 9, False) div 2, Y + 62, Txt, P.TextFaint, 9);
  end;
end;

procedure TAgentChatForm.DrawMessages(ViewLeft, ViewRight, ViewTop, ViewBottom: Integer);
var
  MI, II, I: Integer;
  ML: TMsgLayout;
  It: TDrawItem;
  P: TPalette;
  X, Y, CurX, CurY, LastEndX, LastEndY: Integer;
  Pic: TPicture;
  CursorX, CursorY: Integer;
  HasCursor: Boolean;
  TmpRight: Integer;
  RctCopy: TRect;

  function DY(AY: Integer): Integer;
  begin
    Result := AY - FScrollY;
  end;

begin
  P := FPal;
  for MI := 0 to High(FMsgLayouts) do
  begin
    ML := FMsgLayouts[MI];
    // cull: whole message out of view
    if (DY(ML.Top + ML.Height) < ViewTop - 20) or (DY(ML.Top) > ViewBottom + 20) then
      Continue;

    if ML.Role = crAssistant then
    begin
      // avatar
      FillCircle(Canvas, ViewLeft + 24, DY(ML.Bubble.Top) + 1, 30, P.AvatarBg);
      DrawTextAt(Canvas, ViewLeft + 24 + 15 - TextWidthOf(Canvas, 'Z', 11, True) div 2,
        DY(ML.Bubble.Top) + 5, 'Z', P.AccentText, 11, True);
      // bubble
      if ML.IsError then
      begin
        FillRoundRect(Canvas, ML.Bubble.Left, DY(ML.Bubble.Top), ML.Bubble.Right - ML.Bubble.Left,
          ML.Bubble.Bottom - ML.Bubble.Top, 14, P.BotBubble);
        StrokeRoundRect(Canvas, ML.Bubble.Left, DY(ML.Bubble.Top), ML.Bubble.Right - ML.Bubble.Left,
          ML.Bubble.Bottom - ML.Bubble.Top, 14, P.Err);
      end
      else
      begin
        FillRoundRect(Canvas, ML.Bubble.Left, DY(ML.Bubble.Top), ML.Bubble.Right - ML.Bubble.Left,
          ML.Bubble.Bottom - ML.Bubble.Top, 14, P.BotBubble);
        StrokeRoundRect(Canvas, ML.Bubble.Left, DY(ML.Bubble.Top), ML.Bubble.Right - ML.Bubble.Left,
          ML.Bubble.Bottom - ML.Bubble.Top, 14, P.BotBorder);
      end;
    end
    else
    begin
      FillRoundRect(Canvas, ML.Bubble.Left, DY(ML.Bubble.Top), ML.Bubble.Right - ML.Bubble.Left,
        ML.Bubble.Bottom - ML.Bubble.Top, 16, P.UserBubble);
    end;

    HasCursor := False;
    CursorX := 0;
    CursorY := 0;
    LastEndX := 0;
    LastEndY := 0;

    for II := 0 to High(ML.Items) do
    begin
      It := ML.Items[II];
      case It.Kind of
        IK_TEXT:
        begin
          Y := DY(It.Y);
          if (Y + It.H < ViewTop) or (Y > ViewBottom) then
            Continue;
          if ML.Role = crUser then
          begin
            DrawRunRow(It.Runs, It.X, Y, 10.5, P.UserText, P.UserText, MixColor(P.UserBubble, clWhite, 0.18));
            LastEndX := It.X + It.W;
            LastEndY := Y;
          end
          else
          begin
            if ML.IsError then
              DrawRunRow(It.Runs, It.X, Y, 10.5, P.Err, P.Err, P.CodeBg)
            else
              DrawRunRow(It.Runs, It.X, Y, 10.5, P.Text, P.CodeText, P.InlineCodeBg);
            LastEndX := It.X + It.W;
            LastEndY := Y;
          end;
          HasCursor := True;
        end;
        IK_CODE:
        begin
          Y := DY(It.Y);
          if (Y + It.H < ViewTop) or (Y > ViewBottom) then
            Continue;
          FillRoundRect(Canvas, It.X, Y, It.W, It.H, 10, P.CodeBg);
          StrokeRoundRect(Canvas, It.X, Y, It.W, It.H, 10, P.CodeBorder);
          CurY := Y + 10;
          if It.Lang <> '' then
          begin
            DrawTextAt(Canvas, It.X + It.W - 12 - TextWidthOf(Canvas, It.Lang, 8, False), Y + 7, It.Lang, P.TextFaint, 8);
            Inc(CurY, 18);
          end;
          CurX := It.X + 14;
          for I := 0 to High(It.Runs) do
          begin
            SetCanvasFont(Canvas, 9.5, False, True, P.CodeText);
            Canvas.Brush.Style := bsClear;
            if It.Runs[I].Text <> '' then
              Canvas.TextOut(CurX, CurY, It.Runs[I].Text);
            Inc(CurY, CODE_LINE_H);
          end;
          LastEndX := It.X + It.W - 6;
          LastEndY := Y + It.H - CODE_LINE_H - 2;
          HasCursor := True;
        end;
        IK_IMAGE:
        begin
          Y := DY(It.Y);
          if (Y + It.H < ViewTop) or (Y > ViewBottom) then
            Continue;
          Pic := nil;
          if It.ImgIndex < ML.Msg.ImageCount then
            Pic := ML.Msg.Images[It.ImgIndex].Picture;
          DrawThumb(Pic, Rct(It.X, Y, It.X + It.W, Y + It.H), 10,
            PickColor(ML.Role = crUser, MixColor(P.UserBubble, clWhite, 0.12), P.ThumbBg));
        end;
        IK_META:
        begin
          Y := DY(It.Y);
          if (Y + It.H < ViewTop) or (Y > ViewBottom) then
            Continue;
          if It.W = 18 then
          begin
            // error icon
            FillCircle(Canvas, It.X, Y, 18, P.Err);
            DrawTextAt(Canvas, It.X + 6, Y + 0, '!', clWhite, 10, True);
          end
          else if ML.Role = crUser then
          begin
            TmpRight := ML.Bubble.Right;
            DrawTextAt(Canvas, TmpRight - TextWidthOf(Canvas, It.Text, 8.5, False), Y, It.Text, P.TextFaint, 8.5);
          end
          else
            DrawTextAt(Canvas, It.X, Y, It.Text, P.TextFaint, 8.5);
        end;
        IK_THINK:
        begin
          Y := DY(It.Y);
          // animated three dots
          for I := 0 to 2 do
          begin
            if (FAnimTick mod 3) = I then
              FillCircle(Canvas, It.X + I * 14, Y + 4, 8, P.Accent)
            else
              FillCircle(Canvas, It.X + I * 14, Y + 4, 8, MixColor(P.BotBubble, P.Accent, 0.35));
          end;
        end;
      end;
    end;

    // streaming cursor
    if HasCursor and FStreaming and (ML.Msg = FStreamMsg) then
    begin
      if (FAnimTick mod 2) = 0 then
      begin
        CursorX := LastEndX + 3;
        CursorY := LastEndY + 3;
        FillRoundRect(Canvas, CursorX, CursorY, 3, 16, 1, P.Accent);
      end;
    end;

    // hover copy button on assistant answers
    if (ML.Role = crAssistant) and (not ML.IsError) and (FHoverMsg = ML.MsgIndex) and
      (not (FStreaming and (ML.Msg = FStreamMsg))) then
    begin
      RctCopy := Rct(ML.Bubble.Right - 52, DY(ML.Bubble.Top) - 10, ML.Bubble.Right - 4, DY(ML.Bubble.Top) + 12);
      FillRoundRect(Canvas, RctCopy.Left, RctCopy.Top, 48, 22, 8, P.Card);
      StrokeRoundRect(Canvas, RctCopy.Left, RctCopy.Top, 48, 22, 8, P.CardBorder);
      DrawTextAt(Canvas, RctCopy.Left + 10, RctCopy.Top + 3, '复制', P.TextSub, 8);
      AddHit(hkCopyAnswer, RctCopy, ML.MsgIndex);
    end;
  end;
end;

procedure TAgentChatForm.DrawChatArea(W, H: Integer);
var
  ViewLeft, ViewRight, ViewTop, ViewBottom, ViewW, ViewH: Integer;
  TrackX, TrackTop, TrackH, ThumbH, ThumbY, MaxS: Integer;
  P: TPalette;
begin
  P := FPal;
  ViewLeft := SIDEBAR_W;
  ViewRight := W - SCROLLBAR_W;
  ViewTop := TOPBAR_H;
  ViewBottom := H - FComposerH + 2;
  ViewW := ViewRight - ViewLeft;
  ViewH := ViewBottom - ViewTop;
  FThumbRect := Rct(0, 0, 0, 0);

  Canvas.Clipping := True;
  Canvas.ClipRect := Rct(ViewLeft, ViewTop, W, ViewBottom);

  if (FCurrent = nil) or (FCurrent.MessageCount = 0) then
    DrawEmptyState(ViewLeft + ViewW div 2, ViewTop + ViewH div 2 - 30)
  else
    DrawMessages(ViewLeft, ViewRight, ViewTop, ViewBottom);
  Canvas.Clipping := False;

  // scrollbar
  if FContentH > FViewH + 1 then
  begin
    TrackX := W - 12;
    TrackTop := TOPBAR_H + 6;
    TrackH := ViewBottom - TOPBAR_H - 12;
    if TrackH < 20 then
      TrackH := 20;
    ThumbH := Max(40, Round(TrackH * FViewH / FContentH));
    if ThumbH > TrackH then
      ThumbH := TrackH;
    MaxS := FContentH - FViewH;
    ThumbY := TrackTop;
    if MaxS > 0 then
      ThumbY := TrackTop + Round((TrackH - ThumbH) * FScrollY / MaxS);
    FillRoundRect(Canvas, TrackX, TrackTop, 6, TrackH, 3, P.ScrollTrack);
    FillRoundRect(Canvas, TrackX, ThumbY, 6, ThumbH, 3, P.ScrollThumb);
    FThumbRect := Rct(TrackX, ThumbY, TrackX + 6, ThumbY + ThumbH);
    AddHit(hkScrollTrack, Rct(TrackX - 4, TrackTop, TrackX + 10, TrackTop + TrackH), 0);
  end;
end;

procedure TAgentChatForm.DrawComposer(W, H: Integer);
var
  P: TPalette;
  X, Y, I, TW: Integer;
  R, BR: TRect;
  IsFocused: Boolean;
  Txt: string;
  Pic: TPicture;
  HoverSend: Boolean;
  CanSend: Boolean;
begin
  P := FPal;
  // card
  IsFocused := FMemoFocused;
  FillRoundRect(Canvas, FComposerCard.Left, FComposerCard.Top, FComposerCard.Right - FComposerCard.Left,
    FComposerCard.Bottom - FComposerCard.Top, 16, P.Card);
  StrokeRoundRect(Canvas, FComposerCard.Left, FComposerCard.Top, FComposerCard.Right - FComposerCard.Left,
    FComposerCard.Bottom - FComposerCard.Top, 16, PickColor(IsFocused, P.Accent, P.CardBorder));

  // attachments row
  if FAttachments.Count > 0 then
  begin
    for I := 0 to FAttachments.Count - 1 do
    begin
      X := FComposerCard.Left + 16 + I * (66 + 8);
      Y := FAttachments.Count * 0 + FComposerCard.Top + 10;
      R := Rct(X, Y, X + 66, Y + 66);
      Pic := TChatImage(FAttachments[I]).Picture;
      DrawThumb(Pic, R, 10, P.ThumbBg);
      StrokeRoundRect(Canvas, R.Left, R.Top, 66, 66, 10, P.CardBorder);
      BR := Rct(R.Right - 20, R.Top - 6, R.Right + 2, R.Top + 16);
      if IsHover(hkRemoveAttach, I) then
        FillCircle(Canvas, BR.Left, BR.Top, 22, P.Err)
      else
        FillCircle(Canvas, BR.Left, BR.Top, 22, P.Text);
      DrawTextAt(Canvas, BR.Left + 6, BR.Top + 1, '×', P.Card, 10, True);
      AddHit(hkRemoveAttach, Rct(BR.Left - 4, BR.Top - 4, BR.Left + 26, BR.Top + 26), I);
    end;
  end;

  // attach button
  if IsHover(hkAttach, -1) then
    FillRoundRect(Canvas, FAttachBtnRect.Left, FAttachBtnRect.Top, FAttachBtnRect.Right - FAttachBtnRect.Left,
      FAttachBtnRect.Bottom - FAttachBtnRect.Top, 10, P.AccentSoft)
  else
    FillRoundRect(Canvas, FAttachBtnRect.Left, FAttachBtnRect.Top, FAttachBtnRect.Right - FAttachBtnRect.Left,
      FAttachBtnRect.Bottom - FAttachBtnRect.Top, 10, MixColor(P.Card, P.AccentSoft, 0.55));
  Txt := '＋ 图片';
  DrawTextAt(Canvas, FAttachBtnRect.Left + (FAttachBtnRect.Right - FAttachBtnRect.Left - TextWidthOf(Canvas, Txt, 9.5, False)) div 2,
    FAttachBtnRect.Top + 7, Txt, P.Accent, 9.5, False);
  AddHit(hkAttach, FAttachBtnRect, -1);

  // hint text
  Txt := 'Enter 发送 · Shift+Enter 换行';
  DrawTextAt(Canvas, FAttachBtnRect.Right + 14, FAttachBtnRect.Top + 8, Txt, P.TextFaint, 8.5);

  // send / stop button
  CanSend := (Trim(MemoInput.Text) <> '') or (FAttachments.Count > 0);
  if FStreaming then
  begin
    FillRoundRect(Canvas, FSendBtnRect.Left, FSendBtnRect.Top, 40, 40, 20,
      PickColor(IsHover(hkStop, -1), P.Err, MixColor(P.Err, P.Card, 0.12)));
    // stop square
    FillRoundRect(Canvas, FSendBtnRect.Left + 13, FSendBtnRect.Top + 13, 14, 14, 3, clWhite);
    AddHit(hkStop, FSendBtnRect, -1);
  end
  else
  begin
    HoverSend := IsHover(hkSend, -1);
    if CanSend then
      FillRoundRect(Canvas, FSendBtnRect.Left, FSendBtnRect.Top, 40, 40, 20,
        PickColor(HoverSend, P.AccentHover, P.Accent))
    else
      FillRoundRect(Canvas, FSendBtnRect.Left, FSendBtnRect.Top, 40, 40, 20, MixColor(P.Card, P.Text, 0.14));
    // arrow up glyph
    Canvas.Pen.Style := psSolid;
    Canvas.Pen.Width := 2;
    if CanSend then
      Canvas.Pen.Color := clWhite
    else
      Canvas.Pen.Color := P.TextFaint;
    X := FSendBtnRect.Left + 20;
    Y := FSendBtnRect.Top + 12;
    Canvas.MoveTo(X, Y + 16);
    Canvas.LineTo(X, Y + 2);
    Canvas.MoveTo(X - 6, Y + 8);
    Canvas.LineTo(X, Y + 2);
    Canvas.LineTo(X + 6, Y + 8);
    Canvas.Pen.Style := psClear;
    AddHit(hkSend, FSendBtnRect, -1);
  end;
end;

procedure TAgentChatForm.DrawModelMenu(W, H: Integer);
var
  P: TPalette;
  MenuW, RowH, I, RowCount, MX, MY, MH, MaxRows: Integer;
  R: TRect;
  Txt: string;
  M: TModelInfo;
  Sel: Boolean;
begin
  P := FPal;
  MenuW := 316;
  RowH := 40;
  MX := FModelChipRect.Right - MenuW;
  if MX < SIDEBAR_W + 8 then
    MX := SIDEBAR_W + 8;
  MY := FModelChipRect.Bottom + 8;
  RowCount := Length(FModels);
  if RowCount = 0 then
    RowCount := 1;
  MaxRows := 8;
  if RowCount > MaxRows then
    RowCount := MaxRows;
  MH := RowCount * RowH + 16;
  // panel
  FillRoundRect(Canvas, MX, MY, MenuW, MH, 12, P.Card);
  StrokeRoundRect(Canvas, MX, MY, MenuW, MH, 12, P.CardBorder);

  if Length(FModels) = 0 then
  begin
    R := Rct(MX + 6, MY + 8, MX + MenuW - 6, MY + 8 + RowH);
    if IsHover(hkModelItem, -1) then
      FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Top + RowH - R.Top, 8, P.HoverItem);
    Txt := '重新检测网关连接';
    DrawTextAt(Canvas, R.Left + 12, R.Top + 10, Txt, P.Text, 9.5);
    AddHit(hkModelItem, R, -1);
    Exit;
  end;

  for I := 0 to RowCount - 1 do
  begin
    M := FModels[I];
    R := Rct(MX + 6, MY + 8 + I * RowH, MX + MenuW - 6, MY + 8 + I * RowH + RowH);
    Sel := M.Id = FModel;
    if IsHover(hkModelItem, I) or Sel then
      FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top - 2, 8, P.HoverItem);
    if Sel then
      FillCircle(Canvas, R.Left + 10, R.Top + (RowH - 2 - 8) div 2, 8, P.Accent);
    // badge
    if M.Vision then
    begin
      Txt := '识图';
      FillRoundRect(Canvas, R.Right - 52, R.Top + 9, 40, 20, 6, P.AccentSoft);
      DrawTextAt(Canvas, R.Right - 52 + (40 - TextWidthOf(Canvas, Txt, 8, False)) div 2, R.Top + 12, Txt, P.Accent, 8, True);
    end
    else
    begin
      Txt := '文本';
      FillRoundRect(Canvas, R.Right - 52, R.Top + 9, 40, 20, 6, MixColor(P.Card, P.Text, 0.08));
      DrawTextAt(Canvas, R.Right - 52 + (40 - TextWidthOf(Canvas, Txt, 8, False)) div 2, R.Top + 12, Txt, P.TextSub, 8);
    end;
    Txt := EllipsizeToWidth(Canvas, M.Id, MenuW - 12 - 24 - 62, 9.5, Sel);
    DrawTextAt(Canvas, R.Left + 20, R.Top + 10, Txt, P.Text, 9.5, Sel);
    AddHit(hkModelItem, R, I);
  end;
end;

procedure TAgentChatForm.DrawToast(W, H: Integer);
var
  TW, TX, TY: Integer;
  R: TRect;
  P: TPalette;
begin
  if FToastText = '' then
    Exit;
  P := FPal;
  TW := TextWidthOf(Canvas, FToastText, 9.5, False) + 36;
  TX := SIDEBAR_W + (W - SIDEBAR_W - SCROLLBAR_W - TW) div 2;
  TY := H - FComposerH - 46;
  R := Rct(TX, TY, TX + TW, TY + 36);
  FillRoundRect(Canvas, R.Left, R.Top, TW, 36, 18, MixColor(P.Text, P.Bg, 0.08));
  DrawTextAt(Canvas, R.Left + 18, R.Top + 9, FToastText, P.Bg, 9.5);
end;

{ --------------------------------------------------------------------------- }
{ Actions                                                                     }
{ --------------------------------------------------------------------------- }

procedure TAgentChatForm.ClearAttachments;
var
  I: Integer;
begin
  for I := 0 to FAttachments.Count - 1 do
    TChatImage(FAttachments[I]).Free;
  FAttachments.Clear;
end;

procedure TAgentChatForm.RemoveAttachment(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FAttachments.Count) then
    Exit;
  TChatImage(FAttachments[AIndex]).Free;
  FAttachments.Delete(AIndex);
  UpdateComposerLayout;
  Invalidate;
end;

procedure TAgentChatForm.DoAttachImages;
var
  I: Integer;
  Img: TChatImage;
  Err: string;
begin
  if FStreaming then
    Exit;
  OpenDialogImage.FileName := '';
  if not OpenDialogImage.Execute then
    Exit;
  Err := '';
  for I := 0 to OpenDialogImage.Files.Count - 1 do
  begin
    if FAttachments.Count >= 4 then
    begin
      Err := '最多附加 4 张图片';
      Break;
    end;
    try
      Img := ImageFromFile(OpenDialogImage.Files[I]);
      FAttachments.Add(Img);
    except
      on E: Exception do
        Err := E.Message;
    end;
  end;
  UpdateComposerLayout;
  Invalidate;
  if Err <> '' then
    ShowToast(Err);
end;

procedure TAgentChatForm.DoPasteClipboardImage;
var
  Pic: TPicture;
  Img: TChatImage;
begin
  if FStreaming then
    Exit;
  if FAttachments.Count >= 4 then
  begin
    ShowToast('最多附加 4 张图片');
    Exit;
  end;
  Pic := TPicture.Create;
  try
    try
      Pic.LoadFromClipboardFormat(CF_Picture);
      if (Pic.Graphic = nil) or Pic.Graphic.Empty then
        Exit;
      Img := ImageFromBitmap(Pic.Bitmap, '粘贴图片.png');
      FAttachments.Add(Img);
      UpdateComposerLayout;
      Invalidate;
      ShowToast('已从剪贴板添加图片');
    except
      on E: Exception do
        ShowToast('剪贴板图片读取失败：' + E.Message);
    end;
  finally
    Pic.Free;
  end;
end;

procedure TAgentChatForm.DoSuggestion(AIndex: Integer);
begin
  case AIndex of
    0:
      begin
        MemoInput.Text := '请解释一下这段代码的作用，并指出可以改进的地方：' + #10;
        MemoInput.SelStart := Length(MemoInput.Text);
        MemoInput.SetFocus;
        UpdatePlaceholder;
        UpdateComposerLayout;
        Invalidate;
      end;
    1: DoAttachImages;
    2:
      begin
        MemoInput.Text := '请帮我写一个正则表达式，需求如下：';
        MemoInput.SelStart := Length(MemoInput.Text);
        MemoInput.SetFocus;
        UpdatePlaceholder;
        UpdateComposerLayout;
        Invalidate;
      end;
    3: DoOpenModelCenter;
  end;
end;

procedure TAgentChatForm.DoNewChat;
begin
  if FStreaming then
  begin
    ShowToast('正在生成回答，请先停止或等待完成');
    Exit;
  end;
  FCurrent := nil;
  FSessionScroll := 0;
  ClearAttachments;
  MemoInput.Clear;
  FModelMenuOpen := False;
  FStickBottom := True;
  FNeedChatLayout := True;
  UpdatePlaceholder;
  UpdateComposerLayout;
  Invalidate;
  MemoInput.SetFocus;
end;

procedure TAgentChatForm.DoSelectSession(AIndex: Integer);
begin
  if FStreaming then
  begin
    ShowToast('正在生成回答，请先停止或等待完成');
    Exit;
  end;
  if (AIndex < 0) or (AIndex >= FSessions.Count) then
    Exit;
  FCurrent := TChatSession(FSessions[AIndex]);
  ClearAttachments;
  FModelMenuOpen := False;
  FStickBottom := True;
  FNeedChatLayout := True;
  UpdatePlaceholder;
  UpdateComposerLayout;
  Invalidate;
end;

procedure TAgentChatForm.DoDeleteSession(AIndex: Integer);
var
  S: TChatSession;
begin
  if FStreaming then
  begin
    ShowToast('正在生成回答，请先停止或等待完成');
    Exit;
  end;
  if (AIndex < 0) or (AIndex >= FSessions.Count) then
    Exit;
  S := TChatSession(FSessions[AIndex]);
  DeleteSessionFile(S.Id);
  if FCurrent = S then
  begin
    FCurrent := nil;
    FNeedChatLayout := True;
  end;
  FSessions.Delete(AIndex);
  S.Free;
  if (FCurrent = nil) and (FSessions.Count > 0) and (AIndex = 0) then
  begin
    FCurrent := TChatSession(FSessions[0]);
    FNeedChatLayout := True;
  end;
  ShowToast('会话已删除');
  Invalidate;
end;

procedure TAgentChatForm.RefreshLocalCount;
var
  L: TLocalModelArray;
  Dir: string;
begin
  Dir := Trim(FSettings.ModelsDir);
  if Dir = '' then
    Dir := DefaultModelsDir;
  L := ScanLocalModels(Dir);
  FLocalCount := Length(L);
  if Trim(FSettings.LocalModelFile) <> '' then
    FLocalAlias := ModelAliasFromFile(FSettings.LocalModelFile)
  else if Length(L) > 0 then
    FLocalAlias := L[0].Alias
  else
    FLocalAlias := '';
end;

procedure TAgentChatForm.StopManagedRuntime;
begin
  KillFromPidFile('relay');
  KillFromPidFile('llama');
  FBootRunning := False;
end;

procedure TAgentChatForm.HandleBootstrapNotify(AStage: TStartupStage; const AText: string; APct: Integer);
begin
  FBootStage := AStage;
  FBootText := AText;
  FBootPct := APct;
  case AStage of
    ssReady:
      begin
        FBootRunning := False;
        FBootFailed := False;
        FBootPct := 100;
        RefreshLocalCount;
        RefreshModels(False);
        FNeedChatLayout := True;
      end;
    ssError:
      begin
        FBootRunning := False;
        FBootFailed := True;
        FConnState := csOffline;
        ShowToast('自动准备未完成：' + Copy(AText, 1, 44));
      end;
  end;
  Invalidate;
end;

procedure TAgentChatForm.StartBootstrap;
var
  Cfg: TBootstrapConfig;
  Paths: TRuntimePaths;
begin
  if FDemoMode or FBootRunning then
    Exit;
  if FBootThread <> nil then
    FreeAndNil(FBootThread);
  Cfg := Default(TBootstrapConfig);
  Cfg.BaseURL := FSettings.BaseURL;
  Cfg.DeepSeekKey := FSettings.DeepSeekKey;
  Cfg.DeepSeekModel := FSettings.DeepSeekModel;
  Cfg.OpenAIKey := FSettings.OpenAIKey;
  Cfg.OpenAIBase := FSettings.OpenAIBase;
  Cfg.OpenAIModel := FSettings.OpenAIModel;
  Cfg.ModelsDir := Trim(FSettings.ModelsDir);
  if Cfg.ModelsDir = '' then
    Cfg.ModelsDir := DefaultModelsDir;
  Cfg.SelectedModelFile := FSettings.LocalModelFile;
  Cfg.ExternalLocalURL := FSettings.ExternalLocalURL;
  Cfg.AutoStart := FSettings.AutoStart;
  Cfg.AutoDownloadModel := FSettings.AutoDownloadModel;
  Cfg.UseExternalLocal := FSettings.UseExternalLocal;
  Cfg.LlamaPort := FSettings.LlamaPort;
  Cfg.LlamaCtx := FSettings.LlamaContext;
  Paths := DetectRuntime;
  FBootRunning := True;
  FBootFailed := False;
  FBootStage := ssGateway;
  FBootText := '正在检测 Z-AgentHub 运行环境…';
  FBootPct := -1;
  FBootThread := TBootstrapThread.Create(Cfg, Paths, @HandleBootstrapNotify);
  Invalidate;
end;

procedure TAgentChatForm.DoOpenModelCenter;
var
  Dlg: TModelCenterForm;
  ManagedRelay: Boolean;
begin
  if FStreaming then
  begin
    ShowToast('正在生成回答，请先停止或等待完成');
    Exit;
  end;
  if FBootRunning then
  begin
    ShowToast('正在自动准备运行环境，请稍候…');
    Exit;
  end;
  Dlg := TModelCenterForm.Create(nil);
  try
    Dlg.Init(FSettings, FTheme);
    Dlg.ShowModal;
    RefreshLocalCount;
    if Dlg.Changed then
    begin
      FSettings.Save(SettingsFile);
      if Trim(FSettings.Model) <> '' then
        FModel := Trim(FSettings.Model);
      ManagedRelay := ReadPidFile('relay') <> 0;
      if ManagedRelay and FSettings.AutoStart and IsLocalBaseURL(FSettings.BaseURL) then
      begin
        KillFromPidFile('relay');
        Sleep(300);
        StartBootstrap;
      end
      else
        RefreshModels(True);
      ShowToast('模型设置已更新');
    end
    else
      Invalidate;
  finally
    Dlg.Free;
  end;
end;

procedure TAgentChatForm.DoOpenSettings;
var
  Dlg: TSettingsForm;
  OldTheme: TThemeKind;
  OldRuntime, NewRuntime: string;
  RuntimeChanged, ModelChanged: Boolean;
begin
  if FStreaming then
  begin
    ShowToast('正在生成回答，请先停止或等待完成');
    Exit;
  end;
  OldTheme := FTheme;
  OldRuntime := FSettings.BaseURL + '|' + FSettings.ApiKey + '|' +
    FSettings.DeepSeekKey + '|' + FSettings.DeepSeekModel + '|' +
    FSettings.OpenAIKey + '|' + FSettings.OpenAIBase + '|' + FSettings.OpenAIModel + '|' +
    FSettings.ExternalLocalURL + '|' + IntToStr(FSettings.LlamaPort) + '|' +
    IntToStr(Ord(FSettings.AutoStart)) + IntToStr(Ord(FSettings.AutoDownloadModel)) +
    IntToStr(Ord(FSettings.UseExternalLocal)) + '|' + FSettings.ModelsDir;
  Dlg := TSettingsForm.Create(nil);
  try
    Dlg.LoadFromSettings(FSettings, FModels, FTheme);
    if Dlg.ShowModal = mrOk then
    begin
      Dlg.SaveToSettings(FSettings);
      FSettings.Save(SettingsFile);
      if FSettings.Theme = 'dark' then
        FTheme := tkDark
      else
        FTheme := tkLight;
      if FTheme <> OldTheme then
        ApplyThemeToControls;
      NewRuntime := FSettings.BaseURL + '|' + FSettings.ApiKey + '|' +
        FSettings.DeepSeekKey + '|' + FSettings.DeepSeekModel + '|' +
        FSettings.OpenAIKey + '|' + FSettings.OpenAIBase + '|' + FSettings.OpenAIModel + '|' +
        FSettings.ExternalLocalURL + '|' + IntToStr(FSettings.LlamaPort) + '|' +
        IntToStr(Ord(FSettings.AutoStart)) + IntToStr(Ord(FSettings.AutoDownloadModel)) +
        IntToStr(Ord(FSettings.UseExternalLocal)) + '|' + FSettings.ModelsDir;
      RuntimeChanged := NewRuntime <> OldRuntime;
      ModelChanged := Trim(FSettings.Model) <> '';
      if ModelChanged then
        FModel := Trim(FSettings.Model);
      RefreshLocalCount;
      if RuntimeChanged and (not FDemoMode) then
      begin
        if ReadPidFile('relay') <> 0 then
          KillFromPidFile('relay');
        if FSettings.UseExternalLocal or (not FSettings.AutoStart) then
          KillFromPidFile('llama');
        if FSettings.AutoStart and IsLocalBaseURL(FSettings.BaseURL) then
        begin
          Sleep(300);
          StartBootstrap;
        end
        else
          RefreshModels(True);
      end
      else
        RefreshModels(True);
      ShowToast('设置已保存');
    end;
  finally
    Dlg.Free;
  end;
  Invalidate;
end;

function TAgentChatForm.ModelIndexById(const AId: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FModels) do
    if FModels[I].Id = AId then
      Exit(I);
  Result := -1;
end;

function TAgentChatForm.HasVision(const AId: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(FModels) do
    if FModels[I].Id = AId then
      Exit(FModels[I].Vision);
end;

function TAgentChatForm.ResolveDefaultModel: string;
var
  I: Integer;
begin
  Result := '';
  if (FModel <> '') and (Length(FModels) = 0) then
    Exit(FModel);
  if (FModel <> '') and (ModelIndexById(FModel) >= 0) then
    Exit(FModel);
  // prefer built-in local models so the app works out of the box without cloud keys
  for I := 0 to High(FModels) do
    if (Pos('local/', FModels[I].Id) = 1) and FModels[I].Vision then
      Exit(FModels[I].Id);
  for I := 0 to High(FModels) do
    if Pos('local/', FModels[I].Id) = 1 then
      Exit(FModels[I].Id);
  // otherwise a vision capable model so image questions work out of the box
  for I := 0 to High(FModels) do
    if FModels[I].Vision then
      Exit(FModels[I].Id);
  if Length(FModels) > 0 then
    Result := FModels[0].Id;
end;

procedure TAgentChatForm.RefreshModels(AShowToast: Boolean);
var
  Models: TModelInfoArray;
  Err: string;
  Ok: Boolean;
begin
  FConnState := csUnknown;
  Ok := FetchModels(FSettings.BaseURL, FSettings.ApiKey, Models, Err);
  if Ok then
  begin
    FModels := Models;
    FModelsLoaded := True;
    FConnState := csOnline;
    FModel := ResolveDefaultModel;
  end
  else
  begin
    FConnState := csOffline;
    if AShowToast then
      ShowToast('网关连接失败：' + Copy(Err, 1, 46));
  end;
  FNeedChatLayout := True;
  Invalidate;
end;

procedure TAgentChatForm.SetModel(const AId: string);
begin
  FModel := AId;
  FSettings.Model := AId;
  FSettings.Save(SettingsFile);
  FNeedChatLayout := True;
  Invalidate;
end;

procedure TAgentChatForm.DoSelectModel(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= Length(FModels)) then
    Exit;
  SetModel(FModels[AIndex].Id);
  if FModels[AIndex].Vision then
    ShowToast('已切换模型：' + FModels[AIndex].Id + '（支持识图）')
  else
    ShowToast('已切换模型：' + FModels[AIndex].Id + '（纯文本）');
end;

procedure TAgentChatForm.DoSend;
var
  Prompt: string;
  S: TChatSession;
  Msg: TChatMessage;
  I: Integer;
  Body: string;
begin
  if FStreaming then
    Exit;
  if FBootRunning then
  begin
    ShowToast('正在自动准备运行环境，请稍候再发送');
    Exit;
  end;
  Prompt := Trim(MemoInput.Text);
  if (Prompt = '') and (FAttachments.Count = 0) then
    Exit;
  if FConnState = csOffline then
  begin
    if (not FDemoMode) and FSettings.AutoStart and IsLocalBaseURL(FSettings.BaseURL) and (not FBootFailed) then
    begin
      ShowToast('正在自动启动 Z-AgentHub 运行时，请稍候再发送');
      StartBootstrap;
    end
    else
      ShowToast('网关未连接，请在“设置”中检查网关地址或开启自动启动');
    Exit;
  end;
  if FModel = '' then
  begin
    RefreshModels(False);
    if FModel = '' then
    begin
      ShowToast('没有可用模型，请检查网关或设置');
      Exit;
    end;
  end;
  if (FAttachments.Count > 0) and (Length(FModels) > 0) and (not HasVision(FModel)) then
  begin
    ShowToast('当前模型不支持识图，请在顶部切换到带“识图”标记的模型');
    Exit;
  end;

  if FCurrent = nil then
  begin
    S := TChatSession.Create;
    FSessions.Insert(0, S);
    FCurrent := S;
    FSessionScroll := 0;
  end;
  Msg := FCurrent.AddMessage(crUser);
  Msg.Text := Prompt;
  for I := 0 to FAttachments.Count - 1 do
    Msg.AddImage(TChatImage(FAttachments[I]));
  FAttachments.Clear;
  if (FCurrent.Title = '新对话') or (FCurrent.MessageCount = 1) then
    FCurrent.Title := MakeSessionTitle(Prompt, Msg.ImageCount > 0);
  SaveSession(FCurrent);

  // assistant placeholder
  FStreamMsg := FCurrent.AddMessage(crAssistant);
  FStreamMsg.Model := FModel;
  FStreaming := True;
  FModelMenuOpen := False;
  MemoInput.Clear;
  UpdatePlaceholder;
  UpdateComposerLayout;
  FStickBottom := True;
  FNeedChatLayout := True;
  FAnimTick := 0;
  TimerAnim.Enabled := True;

  Body := BuildChatRequestJSON(FCurrent, FSettings.SystemPrompt, FModel, FSettings.HistoryLimit,
    True, FSettings.AgentMode, 8);
  FRequest := TChatRequest.Create(ChatEndpoint(FSettings.BaseURL), FSettings.ApiKey, Body,
    FSettings.TimeoutSec, @HandleRequestDelta, @HandleRequestDone);
  FRequest.Start;
  Invalidate;
end;

procedure TAgentChatForm.DoStop;
begin
  if (not FStreaming) or (FRequest = nil) then
    Exit;
  FRequest.RequestCancel;
  ShowToast('正在停止生成…');
end;

procedure TAgentChatForm.HandleRequestDelta(const ADelta: string);
begin
  if not FStreaming then
    Exit;
  if FStreamMsg <> nil then
  begin
    FStreamMsg.Text := FStreamMsg.Text + ADelta;
    FNeedChatLayout := True;
    Invalidate;
  end;
end;

procedure TAgentChatForm.HandleRequestDone(const AFullText, AError: string; ACancelled: Boolean);
begin
  FStreaming := False;
  FRequest := nil;
  TimerAnim.Enabled := False;
  if FStreamMsg <> nil then
  begin
    if ACancelled then
    begin
      if Trim(AFullText) = '' then
        FStreamMsg.Text := '（已停止生成）'
      else
        FStreamMsg.Text := AFullText + #10 + #10 + '（已停止生成）';
    end
    else if AError <> '' then
    begin
      FStreamMsg.IsError := True;
      if Trim(AFullText) <> '' then
        FStreamMsg.Text := AFullText
      else
        FStreamMsg.Text := AError;
    end
    else
      FStreamMsg.Text := AFullText;
    if FStreamMsg.Text = '' then
      FStreamMsg.Text := '（模型返回了空内容）';
  end;
  if FCurrent <> nil then
    SaveSession(FCurrent);
  FStreamMsg := nil;
  FNeedChatLayout := True;
  Invalidate;
end;

procedure TAgentChatForm.CopyAnswer(AMsgIndex: Integer);
var
  S: string;
begin
  if (FCurrent = nil) or (AMsgIndex < 0) or (AMsgIndex >= FCurrent.MessageCount) then
    Exit;
  S := FCurrent.Messages[AMsgIndex].Text;
  Clipboard.AsText := S;
  ShowToast('已复制回答');
end;

{ --------------------------------------------------------------------------- }
{ Demo data / screenshot                                                      }
{ --------------------------------------------------------------------------- }

function TAgentChatForm.MakeDemoImage: TChatImage;
var
  PNG: TPortableNetworkGraphic;
  MS: TMemoryStream;
  Data: TBytes;
  R: TRect;
begin
  PNG := TPortableNetworkGraphic.Create;
  MS := TMemoryStream.Create;
  try
    PNG.SetSize(480, 300);
    PNG.Canvas.Brush.Color := RGBToColor(238, 244, 255);
    PNG.Canvas.FillRect(0, 0, 480, 300);
    PNG.Canvas.Brush.Color := RGBToColor(47, 111, 238);
    PNG.Canvas.FillRect(0, 0, 480, 56);
    PNG.Canvas.Font.Name := 'Microsoft YaHei UI';
    PNG.Canvas.Font.Height := -20;
    PNG.Canvas.Font.Color := clWhite;
    PNG.Canvas.TextOut(20, 14, 'Z-AgentChat 识图演示');
    PNG.Canvas.Brush.Color := clWhite;
    PNG.Canvas.Pen.Color := RGBToColor(207, 220, 240);
    PNG.Canvas.RoundRect(20, 76, 460, 276, 18, 18);
    PNG.Canvas.Font.Height := -22;
    PNG.Canvas.Font.Color := RGBToColor(27, 36, 54);
    PNG.Canvas.TextOut(40, 100, '图片里的文字：桌面演示');
    PNG.Canvas.Font.Height := -16;
    PNG.Canvas.Font.Color := RGBToColor(104, 118, 141);
    PNG.Canvas.TextOut(40, 142, '42 · 本地网关 · 多模态对话');
    PNG.Canvas.Brush.Color := RGBToColor(47, 111, 238);
    PNG.Canvas.FillRect(40, 188, 200, 212);
    PNG.Canvas.Brush.Color := RGBToColor(120, 170, 255);
    PNG.Canvas.FillRect(210, 188, 440, 212);
    PNG.SaveToStream(MS);
    SetLength(Data, MS.Size);
    if MS.Size > 0 then
      Move(MS.Memory^, Data[0], MS.Size);
    Result := TChatImage.Create('image/png', 'demo.png', DataURLFromBytes('image/png', Data));
  finally
    MS.Free;
    PNG.Free;
  end;
end;

procedure TAgentChatForm.BuildDemoData;
var
  S: TChatSession;
  M: TChatMessage;
  Demo: TChatSession;

begin
  FSessions.Clear;
  // sidebar demo entries
  Demo := nil;
  S := TChatSession.Create;
  S.Title := 'Z-AgentHub 网关接入说明';
  S.CreatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 160);
  S.UpdatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 160);
  M := S.AddMessage(crUser); M.Text := '网关地址是什么？';
  M := S.AddMessage(crAssistant); M.Text := '默认走本机中转网关 http://127.0.0.1:19100。';
  FSessions.Add(S);
  S := TChatSession.Create;
  S.Title := 'Pascal 代码风格检查';
  S.CreatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 420);
  S.UpdatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 420);
  M := S.AddMessage(crUser); M.Text := '帮我看看这段 Pascal 代码';
  M := S.AddMessage(crAssistant); M.Text := '整体没问题，建议把全局变量收进类里。';
  FSessions.Add(S);
  S := TChatSession.Create;
  S.Title := '周报要点整理';
  S.CreatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 1500);
  S.UpdatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 1500);
  M := S.AddMessage(crUser); M.Text := '把这几条工作整理成周报';
  M := S.AddMessage(crAssistant); M.Text := '好的，已按完成项、进行中、风险点整理。';
  FSessions.Add(S);
  S := TChatSession.Create;
  S.Title := '中英互译小练习';
  S.CreatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 2900);
  S.UpdatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 2900);
  M := S.AddMessage(crUser); M.Text := '翻译：practice makes perfect';
  M := S.AddMessage(crAssistant); M.Text := '熟能生巧。';
  FSessions.Add(S);

  // current demo conversation
  Demo := TChatSession.Create;
  Demo.Title := '图片识别与网关接入';
  Demo.CreatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 6);
  Demo.UpdatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 1);

  M := Demo.AddMessage(crUser);
  M.TimeText := FormatDateTime('hh:nn', Now - 5);
  M.Text := '帮我看看这张图里写了什么，顺便说说这个界面是什么风格。';
  M.AddImage(MakeDemoImage);

  M := Demo.AddMessage(crAssistant);
  M.TimeText := FormatDateTime('hh:nn', Now - 5);
  M.Model := 'local/qwen3-vl-4b-instruct';
  M.Text := '图中文字为 **“Z-AgentChat 识图演示”** 和 `42 · 本地网关 · 多模态对话`。' + #10 +
    '这是一张简洁的卡片式界面：蓝色顶栏 + 白底圆角内容区，整体是轻量的现代工具风格。' + #10 + #10 +
    '你可以直接在输入框里继续追问，或者贴一张新截图：' + #10 +
    '- 支持 `PNG / JPG / GIF / BMP` 图片，一次最多 4 张' + #10 +
    '- 点击顶部模型胶囊可切换带 **识图** 标记的视觉模型' + #10 +
    '- 发送后回答会流式返回，可随时停止' + #10 + #10 +
    '```pascal' + #10 +
    'uses ZAgentChat.Api;' + #10 +
    'Client := TChatRequest.Create(ChatEndpoint(BaseURL), APIKey, Body);' + #10 +
    'Client.Start;' + #10 +
    '```';

  M := Demo.AddMessage(crUser);
  M.TimeText := FormatDateTime('hh:nn', Now - 2);
  M.Text := '那网关请求的 JSON 长什么样？';

  M := Demo.AddMessage(crAssistant);
  M.TimeText := FormatDateTime('hh:nn', Now - 1);
  M.Model := 'local/qwen3-vl-4b-instruct';
  M.Text := '走的是 OpenAI 兼容的 `POST /v1/chat/completions`，图片以 data URL 放进 content 数组：' + #10 + #10 +
    '```json' + #10 +
    '{' + #10 +
    '  "model": "local/qwen3-vl-4b-instruct",' + #10 +
    '  "stream": true,' + #10 +
    '  "messages": [{"role": "user", "content": [' + #10 +
    '    {"type": "text", "text": "描述这张图"},' + #10 +
    '    {"type": "image_url", "image_url": {"url": "data:image/png;base64,..."}}' + #10 +
    '  ]}]' + #10 +
    '}' + #10 +
    '```' + #10 +
    'v2.0 起内置 Z-AgentHub 智能体运行时与本地模型运行时：点开即自动准备环境，智能体模式可调用工具，也支持接入 DeepSeek / OpenAI 账号。';

  FSessions.Insert(0, Demo);
  FCurrent := Demo;
end;

procedure TAgentChatForm.CaptureClient(const APath: string);
var
  {$IFDEF MSWINDOWS}
  R: Windows.TRect;
  P: Windows.TPoint;
  W, H: Integer;
  Bmp: Graphics.TBitmap;
  DC: HDC;
  {$ENDIF}
  Png: TPortableNetworkGraphic;
begin
  {$IFDEF MSWINDOWS}
  Windows.SetWindowPos(Handle, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_SHOWWINDOW);
  Windows.SetForegroundWindow(Handle);
  Sleep(200);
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
  {$ELSE}
  Png := TPortableNetworkGraphic.Create;
  try
    Png.SetSize(ClientWidth, ClientHeight);
    Png.Canvas.CopyRect(Rect(0, 0, ClientWidth, ClientHeight), Canvas, Rect(0, 0, ClientWidth, ClientHeight));
    Png.SaveToFile(APath);
  finally
    Png.Free;
  end;
  {$ENDIF}
end;

end.