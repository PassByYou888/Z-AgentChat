unit ZAgentChat.Main;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }

{ Main window of Z-AgentChat (v2.1 redesign).

  The form declares its native skeleton in ZAgentChat.Main.lfm (composer memo,
  search edit, open dialogs, timers) and paints the conversation surface on a
  double-buffered LCL canvas from semantic theme tokens. All hit targets are
  rebuilt while painting so mouse and keyboard behaviour stay in sync with the
  pixels. Files can be dropped on the window, picked from the file dialog or
  pasted as clipboard screenshots. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, Graphics, Dialogs, ExtCtrls,
  StdCtrls, Clipbrd, LCLType,
  ZAgentChat.Types, ZAgentChat.Store, ZAgentChat.Api, ZAgentChat.Theme,
  ZAgentChat.Markdown, ZAgentChat.Settings, ZAgentChat.Models,
  ZAgentChat.Runtime, ZAgentChat.ModelCenter, ZAgentChat.Files, Windows, ShellApi;

type
  TConnState = (csUnknown, csOnline, csOffline);

  THitKind = (hkNone, hkNewChat, hkSession, hkSessionDelete, hkTheme, hkSettings,
    hkModelChip, hkModelItem, hkSend, hkStop, hkAttachFile, hkAttachImage,
    hkRemoveImage, hkRemoveFile, hkSuggestion, hkScrollTrack, hkScrollBottom,
    hkCopyAnswer, hkCopyCode, hkModelCenter, hkAgentChip, hkRetry,
    hkRegenerate, hkRetryBoot);

  THitTarget = record
    Kind: THitKind;
    R: TRect;
    Index: Integer;
    Text: string;
  end;

  TRunRows = array of TRunArray;
  TIntArray = array of Integer;

  { One painted element inside a message block (content coordinates) }
  TDrawItem = record
    Kind: Integer;        // IK_* constants below
    X, Y, W, H: Integer;
    Runs: TRunArray;      // wrapped text rows or wrapped code lines
    Text: string;         // raw text (code body, labels, metadata)
    Lang: string;
    ImgIndex: Integer;
    FileIndex: Integer;
    AuxIndex: Integer;    // per-block hover id (code copy button)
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

  TAttachLayoutItem = record
    Kind: Integer;        // 0 image, 1 file
    Index: Integer;
    R: TRect;
  end;

  TSearchKind = (skNone, skNewChat, skSession, skSessionDelete, skTheme, skSettings,
    skStatus, skModelChip, skAgentChip, skSend, skStop, skAttachFile, skAttachImage,
    skRemoveImage, skRemoveFile, skSuggestion, skScrollBottom, skCopyAnswer,
    skCopyCode, skRetry, skRegenerate, skRetryBoot);

  TAgentChatForm = class(TForm)
    MemoInput: TMemo;
    LblPlaceholder: TLabel;
    EditSearch: TEdit;
    LblSearchHint: TLabel;
    OpenDialogImage: TOpenDialog;
    OpenDialogFile: TOpenDialog;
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
    procedure EditSearchChange(Sender: TObject);
    procedure EditSearchEnter(Sender: TObject);
    procedure EditSearchExit(Sender: TObject);
    procedure EditSearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure LblSearchHintClick(Sender: TObject);
    procedure TimerAnimTimer(Sender: TObject);
    procedure TimerToastTimer(Sender: TObject);
    procedure TimerConnectTimer(Sender: TObject);
  private
    { window events wired in code }
    procedure FormPaintEvt(Sender: TObject);
    procedure FormResizeEvt(Sender: TObject);
    procedure FormMouseDownEvt(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure FormMouseMoveEvt(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure FormMouseUpEvt(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure FormMouseWheelEvt(Sender: TObject; Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
    procedure AppIdleEvt(Sender: TObject; var Done: Boolean);
    procedure FormDropFilesEvt(Sender: TObject; const FileNames: array of String);

  private
    { data / state }
    FInitialized: Boolean;
    FShowEntered: Boolean;
    FSettings: TAppSettings;
    FSessions: TList;
    FCurrent: TChatSession;
    FVisible: TIntArray;
    FSessionQuery: string;
    FTheme: TThemeKind;
    FPal: TPalette;
    FModels: TModelInfoArray;
    FModelsLoaded: Boolean;
    FModel: string;
    FConnState: TConnState;
    FImages: TList;
    FFiles: TList;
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
    FContentH, FViewH, FScrollY, FScrollTarget: Integer;
    FScrollAnimating: Boolean;
    FStickBottom: Boolean;
    FSnapScroll: Boolean;
    FUnseenAway: Boolean;
    FDragScroll: Boolean;
    FDragOffset: Integer;
    FLastClickY: Integer;
    FThumbRect: TRect;
    FScrollBottomRect: TRect;
    FSessionScroll: Integer;
    FComposerTop, FComposerH: Integer;
    FComposerCard: TRect;
    FMemoRect: TRect;
    FSendBtnRect: TRect;
    FAttachFileBtnRect: TRect;
    FAttachImageBtnRect: TRect;
    FModelChipRect: TRect;
    FThemeBtnRect: TRect;
    FSettingsBtnRect: TRect;
    FTopThemeBtnRect: TRect;
    FNewChatRect: TRect;
    FSearchRect: TRect;
    FInputLines: Integer;
    FNeedChatLayout: Boolean;
    FMemoFocused: Boolean;
    FSearchFocused: Boolean;
    FShotPath: string;
    FDemoMode: Boolean;
    FDemoEmpty: Boolean;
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
    FAttachLayout: array of TAttachLayoutItem;
    FAttachAreaH: Integer;

    { hit table }
    procedure ClearHits;
    procedure AddHit(AKind: THitKind; const AR: TRect; AIndex: Integer;
      const AText: string = '');
    function HitAt(X, Y: Integer): Integer;
    procedure HandleHit(const H: THitTarget);
    function IsHover(AKind: THitKind; AIndex: Integer): Boolean;

    { layout }
    function ChatColumnLeft: Integer;
    function ChatColumnRight: Integer;
    function ChatColumnW: Integer;
    procedure UpdateChromeLayout;
    procedure UpdateComposerLayout;
    procedure LayoutAttachmentItems(AWidth: Integer);
    function ComposerTextWidth: Integer;
    function MemoVisualLines: Integer;
    procedure ClampScroll;
    procedure AnimateScrollTo(ATarget: Integer; ASnap: Boolean = False);
    procedure ScrollChatBy(ADelta: Integer);
    procedure RebuildVisibleSessions;
    function SessionPreview(S: TChatSession): string;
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
    procedure DrawEmptyState(CX, CY, ColW: Integer);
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
    procedure DoAttachFiles;
    procedure DoAttachImages;
    procedure AddPathsAsAttachments(const APaths: TStringArray);
    procedure DoPasteClipboardImage;
    procedure RemoveImageAttachment(AIndex: Integer);
    procedure RemoveFileAttachment(AIndex: Integer);
    procedure ClearAttachments;
    function FileAttachChars: Integer;
    procedure DoSuggestion(AIndex: Integer);
    procedure DoSend;
    procedure StartAssistantReply;
    procedure DoRegenerateLast;
    procedure DoStop;
    procedure CopyAnswer(AMsgIndex: Integer);
    procedure CopyCode(const ACode: string);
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
    property CurrentModel: string read FModel;
  end;

var
  AgentChatForm: TAgentChatForm;

implementation

{$IFDEF MSWINDOWS}
{$ENDIF}

{$R *.lfm}

const
  SIDEBAR_W = 276;
  TOPBAR_H = 62;
  SCROLLBAR_W = 12;
  CHAT_MAX_W = 860;
  PADX = 16;
  PADY = 12;
  IMG_SIZE = 132;
  IMG_GAP = 8;
  FILE_CARD_W = 208;
  FILE_CARD_H = 48;
  FILE_CARD_GAP = 8;
  LINE_H = 23;
  CODE_LINE_H = 20;
  MEMO_LINE_H = 22;
  MSG_GAP = 20;

  IK_TEXT = 0;
  IK_CODE = 1;
  IK_IMAGE = 2;
  IK_META = 3;
  IK_THINK = 4;
  IK_FILE = 5;
  IK_ERR_TITLE = 6;
  IK_RETRY = 7;
  IK_ACTIONS = 8;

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

function ShortModelId(const AId: string): string;
begin
  Result := AId;
  if Pos('local/', Result) = 1 then
    Result := Copy(Result, 7, MaxInt);
end;

function ShortSessionTime(const AIso: string): string;
var
  Today: string;
begin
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

function IfInt(ACond: Boolean; ATrue, AFalse: Integer): Integer;
begin
  if ACond then
    Result := ATrue
  else
    Result := AFalse;
end;

procedure FillBox(ACanvas: TCanvas; const R: TRect; AColor: TColor);
begin
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := AColor;
  ACanvas.FillRect(R);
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

function HasFlagParam(const AFlag: string): Boolean;
var
  I: Integer;
begin
  for I := 1 to ParamCount do
    if ParamStr(I) = AFlag then
      Exit(True);
  Result := False;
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
{ Small painted glyphs                                                        }
{ --------------------------------------------------------------------------- }

procedure DrawPlusGlyph(ACanvas: TCanvas; CX, CY, ASize: Integer; AColor: TColor; AWidth: Integer = 2);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := AWidth;
  ACanvas.Pen.Color := AColor;
  ACanvas.MoveTo(CX - ASize, CY);
  ACanvas.LineTo(CX + ASize + 1, CY);
  ACanvas.MoveTo(CX, CY - ASize);
  ACanvas.LineTo(CX, CY + ASize + 1);
  ACanvas.Pen.Style := psClear;
end;

procedure DrawChevronDown(ACanvas: TCanvas; CX, CY: Integer; AColor: TColor; ASize: Integer = 4);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 2;
  ACanvas.Pen.Color := AColor;
  ACanvas.MoveTo(CX - ASize, CY - ASize div 2);
  ACanvas.LineTo(CX, CY + ASize div 2);
  ACanvas.LineTo(CX + ASize, CY - ASize div 2);
  ACanvas.Pen.Style := psClear;
end;

procedure DrawCheckGlyph(ACanvas: TCanvas; CX, CY: Integer; AColor: TColor);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 2;
  ACanvas.Pen.Color := AColor;
  ACanvas.MoveTo(CX - 5, CY);
  ACanvas.LineTo(CX - 1, CY + 4);
  ACanvas.LineTo(CX + 6, CY - 5);
  ACanvas.Pen.Style := psClear;
end;

procedure DrawCloseGlyph(ACanvas: TCanvas; CX, CY, ASize: Integer; AColor: TColor);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 2;
  ACanvas.Pen.Color := AColor;
  ACanvas.MoveTo(CX - ASize, CY - ASize);
  ACanvas.LineTo(CX + ASize + 1, CY + ASize + 1);
  ACanvas.MoveTo(CX + ASize, CY - ASize);
  ACanvas.LineTo(CX - ASize, CY + ASize + 1);
  ACanvas.Pen.Style := psClear;
end;

procedure DrawSearchGlyph(ACanvas: TCanvas; CX, CY: Integer; AColor: TColor);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 2;
  ACanvas.Pen.Color := AColor;
  ACanvas.Brush.Style := bsClear;
  ACanvas.Ellipse(CX - 6, CY - 6, CX + 3, CY + 3);
  ACanvas.MoveTo(CX + 2, CY + 2);
  ACanvas.LineTo(CX + 7, CY + 7);
  ACanvas.Pen.Style := psClear;
end;

procedure DrawArrowUpGlyph(ACanvas: TCanvas; CX, CY: Integer; AColor: TColor);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 2;
  ACanvas.Pen.Color := AColor;
  ACanvas.MoveTo(CX, CY + 8);
  ACanvas.LineTo(CX, CY - 7);
  ACanvas.MoveTo(CX - 6, CY - 1);
  ACanvas.LineTo(CX, CY - 7);
  ACanvas.LineTo(CX + 6, CY - 1);
  ACanvas.Pen.Style := psClear;
end;

procedure DrawCopyGlyph(ACanvas: TCanvas; CX, CY: Integer; AColor: TColor);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 1;
  ACanvas.Pen.Color := AColor;
  ACanvas.Brush.Style := bsClear;
  ACanvas.Rectangle(CX - 2, CY - 2, CX + 6, CY + 6);
  ACanvas.Rectangle(CX - 6, CY - 6, CX + 2, CY + 2);
  ACanvas.Pen.Style := psClear;
end;

procedure DrawFileGlyph(ACanvas: TCanvas; X, Y: Integer; AColor: TColor);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 1;
  ACanvas.Pen.Color := AColor;
  ACanvas.Brush.Style := bsClear;
  ACanvas.MoveTo(X + 2, Y);
  ACanvas.LineTo(X + 8, Y);
  ACanvas.LineTo(X + 12, Y + 4);
  ACanvas.LineTo(X + 12, Y + 15);
  ACanvas.LineTo(X + 2, Y + 15);
  ACanvas.LineTo(X + 2, Y);
  ACanvas.MoveTo(X + 8, Y);
  ACanvas.LineTo(X + 8, Y + 4);
  ACanvas.LineTo(X + 12, Y + 4);
  ACanvas.Pen.Style := psClear;
end;

procedure DrawImageGlyph(ACanvas: TCanvas; X, Y: Integer; AColor: TColor);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 1;
  ACanvas.Pen.Color := AColor;
  ACanvas.Brush.Style := bsClear;
  ACanvas.Rectangle(X, Y, X + 15, Y + 13);
  ACanvas.MoveTo(X + 2, Y + 10);
  ACanvas.LineTo(X + 6, Y + 6);
  ACanvas.LineTo(X + 9, Y + 9);
  ACanvas.LineTo(X + 11, Y + 7);
  ACanvas.LineTo(X + 14, Y + 10);
  ACanvas.Pen.Style := psClear;
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := AColor;
  ACanvas.Ellipse(X + 10, Y + 3, X + 12, Y + 5);
end;

procedure DrawMoonGlyph(ACanvas: TCanvas; CX, CY: Integer; AColor: TColor; ADark: Boolean;
  ACutColor: TColor = clNone);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 2;
  ACanvas.Pen.Color := AColor;
  ACanvas.Brush.Style := bsClear;
  if ADark then
  begin
    // sun in dark mode
    ACanvas.Ellipse(CX - 5, CY - 5, CX + 6, CY + 6);
    ACanvas.MoveTo(CX, CY - 9);
    ACanvas.LineTo(CX, CY - 7);
    ACanvas.MoveTo(CX, CY + 7);
    ACanvas.LineTo(CX, CY + 9);
    ACanvas.MoveTo(CX - 9, CY);
    ACanvas.LineTo(CX - 7, CY);
    ACanvas.MoveTo(CX + 7, CY);
    ACanvas.LineTo(CX + 9, CY);
  end
  else
  begin
    // crescent moon: filled disc with a second disc carved out in the button colour
    if ACutColor = clNone then
      ACutColor := clWhite;
    ACanvas.Pen.Style := psClear;
    ACanvas.Brush.Style := bsSolid;
    ACanvas.Brush.Color := AColor;
    ACanvas.Ellipse(CX - 7, CY - 7, CX + 7, CY + 7);
    ACanvas.Brush.Color := ACutColor;
    ACanvas.Ellipse(CX - 1, CY - 9, CX + 13, CY + 5);
  end;
  ACanvas.Pen.Style := psClear;
  ACanvas.Brush.Style := bsSolid;
end;

procedure DrawSlidersGlyph(ACanvas: TCanvas; CX, CY: Integer; AColor: TColor);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 2;
  ACanvas.Pen.Color := AColor;
  ACanvas.MoveTo(CX - 7, CY - 4);
  ACanvas.LineTo(CX + 7, CY - 4);
  ACanvas.MoveTo(CX - 7, CY + 4);
  ACanvas.LineTo(CX + 7, CY + 4);
  ACanvas.Pen.Style := psClear;
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := AColor;
  ACanvas.Ellipse(CX - 3, CY - 7, CX + 2, CY - 2);
  ACanvas.Ellipse(CX - 1, CY + 2, CX + 4, CY + 7);
end;

{ --------------------------------------------------------------------------- }
{ Form lifecycle                                                              }
{ --------------------------------------------------------------------------- }

function IfDouble(ACond: Boolean; ATrue, AFalse: Double): Double;
begin
  if ACond then
    Result := ATrue
  else
    Result := AFalse;
end;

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
  FImages := TList.Create;
  FFiles := TList.Create;
  FConnState := csUnknown;
  FHoverKind := hkNone;
  FHoverIndex := -1;
  FHoverMsg := -1;
  FStickBottom := True;
  FSnapScroll := True;
  FNeedChatLayout := True;
  FSessionQuery := '';

  if FSettings.Theme = 'dark' then
    FTheme := tkDark
  else
    FTheme := tkLight;
  FPal := GetThemePalette(FTheme);

  FShotPath := ExtractDemoShotPath;
  FDemoMode := FShotPath <> '';
  FDemoEmpty := FDemoMode and HasFlagParam('--demo-empty');
  if FDemoMode then
  begin
    FStickBottom := False;
    if HasParamValue('--theme', 'dark') then
      FTheme := tkDark
    else if HasParamValue('--theme', 'light') then
      FTheme := tkLight;
    FPal := GetThemePalette(FTheme);
  end;

  EnsureDataDirs;
  LoadAllSessions(FSessions);
  if FDemoMode then
  begin
    BuildDemoData;
    if FDemoEmpty then
      FCurrent := nil;
  end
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
  EditSearch.Font.Name := UiFontName;
  EditSearch.Font.Height := FontPx(9.5);
  EditSearch.Font.Color := FPal.Text;
  EditSearch.Color := FPal.Card;
  LblSearchHint.Font.Name := UiFontName;
  LblSearchHint.Font.Height := FontPx(9.5);
  LblSearchHint.Color := FPal.Card;
  LblSearchHint.Font.Color := FPal.TextFaint;
  MemoInput.SendToBack;
  LblPlaceholder.BringToFront;
  LblSearchHint.Visible := False;
  EditSearch.TextHint := '搜索会话…';
  OpenDialogFile.Filter := SupportedFileDialogFilter;
  RebuildVisibleSessions;
  UpdateChromeLayout;
  UpdateComposerLayout;

  FInitialized := True;
  AllowDropFiles := True;
  OnDropFiles := @FormDropFilesEvt;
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
  FImages.Free;
  FFiles.Free;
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
  UpdateChromeLayout;
  UpdateComposerLayout;
  UpdatePlaceholder;
  TimerConnect.Enabled := True;
  FNeedInitialRefresh := True;
  Application.OnIdle := @AppIdleEvt;
  if MemoInput.HandleAllocated then
    DragAcceptFiles(MemoInput.Handle, True);
  if EditSearch.HandleAllocated then
    DragAcceptFiles(EditSearch.Handle, True);
  MemoInput.SetFocus;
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
  end
  else if (Key = Ord('O')) and (ssCtrl in Shift) then
  begin
    DoAttachFiles;
    Key := 0;
  end
  else if (Key = Ord('V')) and (ssCtrl in Shift) and (not (ssShift in Shift)) then
  begin
    if (ActiveControl <> MemoInput) and Clipboard.HasFormat(CF_Picture) then
    begin
      DoPasteClipboardImage;
      Key := 0;
    end;
  end
  else if (ActiveControl <> MemoInput) and (Key in [VK_PRIOR, VK_NEXT, VK_HOME, VK_END]) then
  begin
    if Key = VK_PRIOR then
      ScrollChatBy(-Max(120, FViewH - 80))
    else if Key = VK_NEXT then
      ScrollChatBy(Max(120, FViewH - 80))
    else if Key = VK_HOME then
    begin
      FStickBottom := False;
      AnimateScrollTo(0);
    end
    else if Key = VK_END then
    begin
      FStickBottom := True;
      AnimateScrollTo(Max(0, FContentH - FViewH));
    end;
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
    Sleep(120);
    Application.ProcessMessages;
    Update;
    CaptureClient(FShotPath);
    Close;
    Exit;
  end;
  Application.OnIdle := nil;
end;

{ --------------------------------------------------------------------------- }
{ Memo / search / composer events                                             }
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
  Invalidate;
end;

procedure TAgentChatForm.MemoInputExit(Sender: TObject);
begin
  FMemoFocused := False;
  UpdatePlaceholder;
  Invalidate;
end;

procedure TAgentChatForm.LblPlaceholderClick(Sender: TObject);
begin
  MemoInput.SetFocus;
end;

procedure TAgentChatForm.LblSearchHintClick(Sender: TObject);
begin
  EditSearch.SetFocus;
end;

procedure TAgentChatForm.EditSearchChange(Sender: TObject);
begin
  if not FInitialized then
    Exit;
  FSessionQuery := Trim(LowerCase(EditSearch.Text));
  RebuildVisibleSessions;
  Invalidate;
end;

procedure TAgentChatForm.EditSearchEnter(Sender: TObject);
begin
  FSearchFocused := True;
  Invalidate;
end;

procedure TAgentChatForm.EditSearchExit(Sender: TObject);
begin
  FSearchFocused := False;
  Invalidate;
end;

procedure TAgentChatForm.EditSearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    if EditSearch.Text <> '' then
    begin
      EditSearch.Text := '';
      Key := 0;
    end
    else
    begin
      MemoInput.SetFocus;
      Key := 0;
    end;
  end;
end;

procedure TAgentChatForm.MemoInputKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    if not (ssShift in Shift) then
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
var
  MaxS, Diff: Integer;
begin
  Inc(FAnimTick);
  if FScrollAnimating then
  begin
    MaxS := FContentH - FViewH;
    if MaxS < 0 then
      MaxS := 0;
    if FScrollTarget < 0 then
      FScrollTarget := 0;
    if FScrollTarget > MaxS then
      FScrollTarget := MaxS;
    Diff := FScrollTarget - FScrollY;
    if Abs(Diff) <= 1 then
    begin
      FScrollY := FScrollTarget;
      FScrollAnimating := False;
    end
    else
    begin
      FScrollY := FScrollY + Trunc(Diff * 0.32);
      if FScrollY = FScrollTarget then
        FScrollAnimating := False;
    end;
    ClampScroll;
    Invalidate;
  end
  else if FStreaming then
    Invalidate;
  if (not FStreaming) and (not FScrollAnimating) then
    TimerAnim.Enabled := False;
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
  EditSearch.Font.Name := UiFontName;
  EditSearch.Font.Height := FontPx(9.5);
  EditSearch.Font.Color := FPal.Text;
  EditSearch.Color := FPal.Card;
  LblSearchHint.Color := FPal.Card;
  LblSearchHint.Font.Color := FPal.TextFaint;
  Invalidate;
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
{ Toast / placeholder                                                         }
{ --------------------------------------------------------------------------- }

procedure TAgentChatForm.ShowToast(const AText: string);
begin
  FToastText := AText;
  TimerToast.Enabled := False;
  TimerToast.Enabled := True;
  Invalidate;
end;

procedure TAgentChatForm.UpdatePlaceholder;
begin
  LblPlaceholder.Visible := (MemoInput.Text = '') and (not FMemoFocused);
  if LblPlaceholder.Visible then
  begin
    LblPlaceholder.Color := FPal.Card;
    LblPlaceholder.Font.Color := FPal.TextFaint;
  end;
  LblSearchHint.Visible := False;
  EditSearch.TextHint := '搜索会话…';
end;

{ --------------------------------------------------------------------------- }
{ Layout: columns, chrome, composer, chat                                     }
{ --------------------------------------------------------------------------- }

function TAgentChatForm.ChatColumnLeft: Integer;
var
  W, ViewW, ColW: Integer;
begin
  W := ClientWidth;
  ViewW := W - SIDEBAR_W - SCROLLBAR_W;
  ColW := Min(CHAT_MAX_W, Max(320, ViewW - 56));
  Result := SIDEBAR_W + (ViewW - ColW) div 2;
  if Result < SIDEBAR_W + 20 then
    Result := SIDEBAR_W + 20;
end;

function TAgentChatForm.ChatColumnRight: Integer;
var
  W, ViewW, ColW, L: Integer;
begin
  W := ClientWidth;
  ViewW := W - SIDEBAR_W - SCROLLBAR_W;
  ColW := Min(CHAT_MAX_W, Max(320, ViewW - 56));
  L := ChatColumnLeft;
  Result := L + ColW;
  if Result > W - SCROLLBAR_W - 12 then
    Result := W - SCROLLBAR_W - 12;
end;

function TAgentChatForm.ChatColumnW: Integer;
begin
  Result := ChatColumnRight - ChatColumnLeft;
  if Result < 200 then
    Result := 200;
end;

procedure TAgentChatForm.UpdateChromeLayout;
var
  W, H, SearchX, SearchY, SearchW: Integer;
begin
  W := ClientWidth;
  H := ClientHeight;
  if (W <= 0) or (H <= 0) then
    Exit;
  SearchX := 16;
  SearchY := 126;
  SearchW := SIDEBAR_W - 32;
  FSearchRect := Rct(SearchX, SearchY, SearchX + SearchW, SearchY + 34);
  EditSearch.SetBounds(SearchX + 30, SearchY + 6, SearchW - 40, 24);
  LblSearchHint.SetBounds(SearchX + 31, SearchY + 8, SearchW - 42, 20);
  // chat column edges are computed dynamically; nothing else is a child control
  FModelCenterRect := Rct(12, H - 148, SIDEBAR_W - 12, H - 74);
end;

procedure TAgentChatForm.LayoutAttachmentItems(AWidth: Integer);
var
  I, X, Y, RowH, ItemW, ItemH, Kind, Idx: Integer;
  N: Integer;

  procedure AddItem(AKind, AIndex, AX, AY, AW, AH: Integer);
  begin
    SetLength(FAttachLayout, N + 1);
    FAttachLayout[N].Kind := AKind;
    FAttachLayout[N].Index := AIndex;
    FAttachLayout[N].R := Rct(AX, AY, AX + AW, AY + AH);
    Inc(N);
  end;

begin
  SetLength(FAttachLayout, 0);
  N := 0;
  FAttachAreaH := 0;
  if AWidth < 80 then
    AWidth := 80;
  X := 0;
  Y := 0;
  RowH := 0;
  for Kind := 0 to 1 do
  begin
    if Kind = 0 then
    begin
      ItemW := 64;
      ItemH := 64;
      for I := 0 to FImages.Count - 1 do
      begin
        if (X > 0) and (X + ItemW > AWidth) then
        begin
          X := 0;
          Inc(Y, RowH + 8);
          RowH := 0;
        end;
        AddItem(0, I, X, Y, ItemW, ItemH);
        Inc(X, ItemW + 8);
        if ItemH > RowH then
          RowH := ItemH;
      end;
    end
    else
    begin
      ItemW := Min(FILE_CARD_W, AWidth);
      ItemH := FILE_CARD_H;
      for I := 0 to FFiles.Count - 1 do
      begin
        if (X > 0) and (X + ItemW > AWidth) then
        begin
          X := 0;
          Inc(Y, RowH + 8);
          RowH := 0;
        end;
        AddItem(1, I, X, Y, ItemW, ItemH);
        Inc(X, ItemW + FILE_CARD_GAP);
        if ItemH > RowH then
          RowH := ItemH;
      end;
    end;
  end;
  if RowH > 0 then
    FAttachAreaH := Y + RowH
  else
    FAttachAreaH := 0;
end;

function TAgentChatForm.ComposerTextWidth: Integer;
begin
  Result := Max(220, ChatColumnW - 40);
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
  if N > 8 then
    N := 8;
  Result := N;
end;

procedure TAgentChatForm.UpdateComposerLayout;
var
  W, H, CW, CL, CardH, MemoH, MemoTop, BtnTop: Integer;
  InnerW: Integer;
begin
  W := ClientWidth;
  H := ClientHeight;
  if (W <= 0) or (H <= 0) then
    Exit;
  UpdateChromeLayout;
  FInputLines := MemoVisualLines;
  CL := ChatColumnLeft;
  CW := ChatColumnRight - CL;
  if CW > 900 then
  begin
    CL := CL + (CW - 900) div 2;
    CW := 900;
  end;
  InnerW := CW - 36;
  LayoutAttachmentItems(InnerW);
  MemoH := FInputLines * MEMO_LINE_H + 8;
  CardH := 10 + FAttachAreaH + IfInt(FAttachAreaH > 0, 10, 0) + MemoH + 48 + 8;
  FComposerTop := H - 16 - CardH;
  FComposerCard := Rct(CL, FComposerTop, CL + CW, FComposerTop + CardH);
  FComposerH := H - FComposerTop + 2;
  MemoTop := FComposerCard.Top + 10 + FAttachAreaH + IfInt(FAttachAreaH > 0, 10, 0);
  FMemoRect := Rct(FComposerCard.Left + 18, MemoTop, FComposerCard.Right - 18, MemoTop + MemoH);
  MemoInput.SetBounds(FMemoRect.Left, FMemoRect.Top, FMemoRect.Right - FMemoRect.Left, MemoH);
  LblPlaceholder.SetBounds(FMemoRect.Left + 2, FMemoRect.Top + 2, FMemoRect.Right - FMemoRect.Left - 4, 22);
  BtnTop := MemoTop + MemoH + 4;
  FAttachFileBtnRect := Rct(FComposerCard.Left + 16, BtnTop + 3, FComposerCard.Left + 16 + 116, BtnTop + 35);
  FAttachImageBtnRect := Rct(FAttachFileBtnRect.Right + 8, BtnTop + 3, FAttachFileBtnRect.Right + 8 + 78, BtnTop + 35);
  FSendBtnRect := Rct(FComposerCard.Right - 16 - 38, BtnTop + 1, FComposerCard.Right - 16, BtnTop + 39);
  FNeedChatLayout := True;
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
  if FScrollTarget > MaxS then
    FScrollTarget := MaxS;
  if FScrollTarget < 0 then
    FScrollTarget := 0;
end;

procedure TAgentChatForm.AnimateScrollTo(ATarget: Integer; ASnap: Boolean);
var
  MaxS: Integer;
begin
  MaxS := FContentH - FViewH;
  if MaxS < 0 then
    MaxS := 0;
  if ATarget < 0 then
    ATarget := 0;
  if ATarget > MaxS then
    ATarget := MaxS;
  FScrollTarget := ATarget;
  if ASnap then
  begin
    FScrollY := ATarget;
    FScrollAnimating := False;
    Invalidate;
  end
  else if FScrollY <> ATarget then
  begin
    FScrollAnimating := True;
    TimerAnim.Enabled := True;
  end;
end;

procedure TAgentChatForm.ScrollChatBy(ADelta: Integer);
var
  Base, MaxS: Integer;
begin
  MaxS := FContentH - FViewH;
  if MaxS <= 0 then
    Exit;
  if FScrollAnimating then
    Base := FScrollTarget
  else
    Base := FScrollY;
  Base := Base + ADelta;
  if Base < 0 then
    Base := 0;
  if Base > MaxS then
    Base := MaxS;
  FStickBottom := Base >= MaxS - 4;
  if FStickBottom then
  begin
    FUnseenAway := False;
    AnimateScrollTo(MaxS);
  end
  else
    AnimateScrollTo(Base);
end;

procedure TAgentChatForm.RebuildVisibleSessions;
var
  I, J, N: Integer;
  S: TChatSession;
  Q, Hay: string;
  Match: Boolean;
begin
  SetLength(FVisible, 0);
  N := 0;
  Q := LowerCase(Trim(FSessionQuery));
  for I := 0 to FSessions.Count - 1 do
  begin
    S := TChatSession(FSessions[I]);
    if Q = '' then
      Match := True
    else
    begin
      Hay := LowerCase(S.Title);
      Match := Pos(Q, Hay) > 0;
      if not Match then
      begin
        for J := 0 to S.MessageCount - 1 do
        begin
          Hay := LowerCase(S.Messages[J].Text);
          if Pos(Q, Hay) > 0 then
          begin
            Match := True;
            Break;
          end;
        end;
      end;
    end;
    if Match then
    begin
      SetLength(FVisible, N + 1);
      FVisible[N] := I;
      Inc(N);
    end;
  end;
  if FSessionScroll > 0 then
    FSessionScroll := 0;
end;

function TAgentChatForm.SessionPreview(S: TChatSession): string;
var
  I: Integer;
  M: TChatMessage;
begin
  Result := '';
  if S = nil then
    Exit;
  for I := S.MessageCount - 1 downto 0 do
  begin
    M := S.Messages[I];
    if M.FileCount > 0 then
    begin
      Result := '文件：' + M.Files[0].Name;
      Exit;
    end;
    if Trim(M.Text) <> '' then
    begin
      Result := CollapseWhitespace(M.Text);
      Exit;
    end;
    if M.ImageCount > 0 then
    begin
      Result := '图片对话';
      Exit;
    end;
  end;
  Result := IntToStr(S.MessageCount) + ' 条消息';
end;

procedure TAgentChatForm.BuildChatLayout;
var
  I, K, ColL, ColR, ColW, Y, MaxS, ViewBottom: Integer;
  Msg: TChatMessage;
  ML: TMsgLayout;
begin
  ColL := ChatColumnLeft;
  ColR := ChatColumnRight;
  ColW := ColR - ColL;
  ViewBottom := FComposerTop - 10;
  FViewH := ViewBottom - TOPBAR_H;
  if FViewH < 40 then
    FViewH := 40;
  SetLength(FMsgLayouts, 0);
  // message coordinates are absolute client coords, starting below the top bar
  Y := TOPBAR_H + 20;
  if FCurrent <> nil then
  begin
    for I := 0 to FCurrent.MessageCount - 1 do
    begin
      Msg := FCurrent.Messages[I];
      ML := LayoutMessage(Msg, I, Y, ColL, ColR, ColW);
      K := Length(FMsgLayouts);
      SetLength(FMsgLayouts, K + 1);
      FMsgLayouts[K] := ML;
      Y := ML.Top + ML.Height + MSG_GAP;
    end;
  end;
  FContentH := Y - TOPBAR_H + 12;
  if FContentH < FViewH then
    FContentH := FViewH;
  MaxS := FContentH - FViewH;
  if MaxS < 0 then
    MaxS := 0;
  if FStickBottom then
  begin
    FScrollTarget := MaxS;
    FUnseenAway := False;
    if FSnapScroll then
    begin
      FScrollY := MaxS;
      FScrollAnimating := False;
      FSnapScroll := False;
    end
    else if (FScrollY <> MaxS) or FStreaming then
    begin
      if FScrollY <> MaxS then
        FScrollTarget := MaxS;
      FScrollAnimating := True;
      TimerAnim.Enabled := True;
    end;
  end;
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
      if (Trim(Line) = '') and (I = Lines.Count - 1) then
        Continue;
      if Trim(Line) = '' then
      begin
        SetLength(ARows, Cnt + 1);
        SetLength(ARowWs, Cnt + 1);
        SetLength(ARows[Cnt], 0);
        ARowWs[Cnt] := -1;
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

procedure ImageRowMetrics(ACount, AInnerW, AItemW, AGap: Integer;
  out ACols, ARows, ARowW: Integer);
begin
  if ACount <= 0 then
  begin
    ACols := 0;
    ARows := 0;
    ARowW := 0;
    Exit;
  end;
  ACols := (AInnerW + AGap) div (AItemW + AGap);
  if ACols < 1 then
    ACols := 1;
  if ACols > 3 then
    ACols := 3;
  if ACols > ACount then
    ACols := ACount;
  ARows := (ACount + ACols - 1) div ACols;
  ARowW := ACols * AItemW + (ACols - 1) * AGap;
end;

function TAgentChatForm.LayoutMessage(AMsg: TChatMessage; AMsgIndex, ATop, AViewLeft, AViewRight, AViewW: Integer): TMsgLayout;
var
  I, J, CY, ImgCount, ImgCols, ImgRows, ImgRowW, FileCount, FileCols, FileRows, FileRowW: Integer;
  MaxBubbleW, InnerMaxW, InnerW, NeededW, BubbleW, BubbleH, BubbleLeft, BubbleTop, BubbleRight, BubbleH2: Integer;
  Rows: TRunRows;
  RowWs: TIntArray;
  RowN: Integer;
  Blocks: TBlockArray;
  B: TBlock;
  Runs, CodeLines: TRunArray;
  CodeMaxW, BodyTop, BodyBottom, CardH: Integer;
  Cur: TDrawItem;
  TL: TChatMessage;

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
    Result := Default(TDrawItem);
    Result.Kind := AKind;
    Result.X := X;
    Result.Y := Y;
    Result.W := W;
    Result.H := H;
    Result.ImgIndex := -1;
    Result.FileIndex := -1;
    Result.AuxIndex := -1;
  end;

  function AddRowItem(AX, AY, AW, AH: Integer; const ARuns: TRunArray): TDrawItem;
  begin
    Result := NewItem(IK_TEXT, AX, AY, AW, AH);
    Result.Runs := ARuns;
  end;

begin
  Result := Default(TMsgLayout);
  Result.Msg := AMsg;
  Result.MsgIndex := AMsgIndex;
  Result.Role := AMsg.Role;
  Result.Top := ATop;
  Result.Height := 0;
  Result.IsError := AMsg.IsError;
  Result.Bubble := Rct(0, 0, 0, 0);

  if AMsg.Role = crUser then
  begin
    MaxBubbleW := Round(AViewW * 0.68);
    if MaxBubbleW > 640 then
      MaxBubbleW := 640;
    if MaxBubbleW < 260 then
      MaxBubbleW := Max(200, AViewW - 40);
    InnerMaxW := Max(160, MaxBubbleW - 2 * PADX);

    ImgCount := AMsg.ImageCount;
    ImageRowMetrics(ImgCount, InnerMaxW, IMG_SIZE, IMG_GAP, ImgCols, ImgRows, ImgRowW);
    FileCount := AMsg.FileCount;
    FileCols := 1;
    if InnerMaxW >= FILE_CARD_W * 2 + FILE_CARD_GAP then
      FileCols := 2;
    if FileCount > 0 then
      FileRows := (FileCount + FileCols - 1) div FileCols
    else
      FileRows := 0;
    if FileCount > 0 then
    begin
      FileRowW := FileCols * FILE_CARD_W + (FileCols - 1) * FILE_CARD_GAP;
      if FileRowW > InnerMaxW then
      begin
        FileCols := 1;
        FileRows := FileCount;
        FileRowW := Min(FILE_CARD_W, InnerMaxW);
      end;
    end
    else
      FileRowW := 0;

    RowN := 0;
    Rows := nil;
    RowWs := nil;
    if Trim(AMsg.Text) <> '' then
      RowN := WrapMessageText(AMsg.Text, InnerMaxW, 10.5, True, Rows, RowWs);

    NeededW := 0;
    for I := 0 to RowN - 1 do
      if RowWs[I] > NeededW then
        NeededW := RowWs[I];
    if ImgRowW > NeededW then
      NeededW := ImgRowW;
    if FileRowW > NeededW then
      NeededW := FileRowW;

    BubbleW := NeededW + 2 * PADX;
    if BubbleW < 76 then
      BubbleW := 76;
    if BubbleW > MaxBubbleW then
      BubbleW := MaxBubbleW;
    InnerW := BubbleW - 2 * PADX;

    // Recalculate image columns against the final inner width.
    ImageRowMetrics(ImgCount, InnerW, IMG_SIZE, IMG_GAP, ImgCols, ImgRows, ImgRowW);

    BubbleH := PADY;
    if ImgRows > 0 then
    begin
      Inc(BubbleH, ImgRows * IMG_SIZE + (ImgRows - 1) * IMG_GAP);
      Inc(BubbleH, 8);
    end;
    if FileRows > 0 then
    begin
      Inc(BubbleH, FileRows * FILE_CARD_H + (FileRows - 1) * FILE_CARD_GAP);
      Inc(BubbleH, 8);
    end;
    for I := 0 to RowN - 1 do
      if RowWs[I] < 0 then
        Inc(BubbleH, 8)
      else
        Inc(BubbleH, LINE_H);
    if RowN = 0 then
      Dec(BubbleH, 0);
    Inc(BubbleH, PADY);
    if (ImgRows = 0) and (FileRows = 0) and (RowN = 0) then
      BubbleH := PADY * 2 + LINE_H;

    BubbleRight := AViewRight;
    BubbleLeft := BubbleRight - BubbleW;
    BubbleTop := ATop;
    Result.Bubble := Rct(BubbleLeft, BubbleTop, BubbleRight, BubbleTop + BubbleH);
    Result.Top := ATop;
    Result.Height := BubbleTop + BubbleH + 6 + 16 - ATop;

    CY := BubbleTop + PADY;
    for I := 0 to ImgCount - 1 do
    begin
      Cur := NewItem(IK_IMAGE,
        BubbleLeft + PADX + (I mod ImgCols) * (IMG_SIZE + IMG_GAP),
        CY + (I div ImgCols) * (IMG_SIZE + IMG_GAP), IMG_SIZE, IMG_SIZE);
      Cur.ImgIndex := I;
      AddItem(Cur);
    end;
    if ImgRows > 0 then
    begin
      Inc(CY, ImgRows * IMG_SIZE + (ImgRows - 1) * IMG_GAP);
      Inc(CY, 8);
    end;
    for I := 0 to FileCount - 1 do
    begin
      Cur := NewItem(IK_FILE,
        BubbleLeft + PADX + (I mod FileCols) * (FILE_CARD_W + FILE_CARD_GAP),
        CY + (I div FileCols) * (FILE_CARD_H + FILE_CARD_GAP),
        Min(FILE_CARD_W, InnerW), FILE_CARD_H);
      Cur.FileIndex := I;
      AddItem(Cur);
    end;
    if FileRows > 0 then
    begin
      Inc(CY, FileRows * FILE_CARD_H + (FileRows - 1) * FILE_CARD_GAP);
      Inc(CY, 8);
    end;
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
    Cur := NewItem(IK_META, BubbleLeft, BubbleTop + BubbleH + 6, BubbleW, 16);
    Cur.Text := AMsg.TimeText;
    AddItem(Cur);
    Exit;
  end;

  // ----- assistant / error --------------------------------------------------
  BubbleLeft := AViewLeft + 40;
  MaxBubbleW := AViewRight - BubbleLeft;
  if MaxBubbleW > 760 then
    MaxBubbleW := 760;
  if MaxBubbleW < 220 then
    MaxBubbleW := Max(180, AViewRight - BubbleLeft);
  InnerMaxW := MaxBubbleW;

  TL := FStreamMsg;
  if FStreaming and (TL <> nil) and (TL = AMsg) and (Trim(AMsg.Text) = '') then
  begin
    Result.Bubble := Rct(BubbleLeft, ATop + 28, BubbleLeft + 200, ATop + 56);
    Result.Top := ATop;
    Result.Height := 64;
    Cur := NewItem(IK_THINK, BubbleLeft, ATop + 32, 180, 22);
    AddItem(Cur);
    Exit;
  end;

  if AMsg.IsError then
  begin
    Rows := nil;
    RowWs := nil;
    if AMsg.Text <> '' then
      RowN := WrapMessageText(AMsg.Text, InnerMaxW - 32, 10.5, False, Rows, RowWs)
    else
      RowN := 0;
    CardH := 12 + 26 + 6 + 10;
    for I := 0 to RowN - 1 do
      if RowWs[I] < 0 then
        Inc(CardH, 8)
      else
        Inc(CardH, LINE_H);
    Inc(CardH, 10 + 32 + 12);
    Result.Bubble := Rct(BubbleLeft, ATop + 28, BubbleLeft + MaxBubbleW, ATop + 28 + CardH);
    Result.Top := ATop;
    Cur := NewItem(IK_ERR_TITLE, BubbleLeft + 16, ATop + 28 + 12, MaxBubbleW - 32, 26);
    Cur.Text := '回答未完成';
    AddItem(Cur);
    CY := ATop + 28 + 12 + 26 + 6;
    for I := 0 to RowN - 1 do
    begin
      if RowWs[I] < 0 then
        Inc(CY, 8)
      else
      begin
        Cur := AddRowItem(BubbleLeft + 16, CY, RowWs[I], LINE_H, Rows[I]);
        AddItem(Cur);
        Inc(CY, LINE_H);
      end;
    end;
    Cur := NewItem(IK_RETRY, BubbleLeft + 16, CY + 10, 86, 32);
    Cur.Text := '重试';
    AddItem(Cur);
    Result.Height := 28 + CardH + 10;
    Exit;
  end;

  // normal assistant answer rendered flat on the canvas
  Blocks := ParseMarkdown(AMsg.Text);
  BodyTop := ATop + 28;
  CY := BodyTop;
  for I := 0 to High(Blocks) do
  begin
    B := Blocks[I];
    if I > 0 then
      Inc(CY, 10);
    case B.Kind of
      bkCode:
      begin
        WrapCode(B.Text, MaxBubbleW - 32, CodeLines, CodeMaxW);
        Cur := NewItem(IK_CODE, BubbleLeft, CY, MaxBubbleW, 32 + 8 + Length(CodeLines) * CODE_LINE_H + 12);
        Cur.Runs := CodeLines;
        Cur.Lang := B.Lang;
        Cur.Text := B.Text;
        Cur.AuxIndex := AMsgIndex * 1000 + I;
        AddItem(Cur);
        Inc(CY, Cur.H);
      end;
      bkHeading:
      begin
        Runs := ParseInlineRuns(B.Text);
        for J := 0 to High(Runs) do
          Runs[J].Bold := True;
        RowN := WrapRuns(Canvas, Runs, MaxBubbleW, 11.5, Rows, RowWs);
        for J := 0 to RowN - 1 do
        begin
          if RowWs[J] < 0 then
            Inc(CY, 8)
          else
          begin
            Cur := AddRowItem(BubbleLeft, CY, RowWs[J], 27, Rows[J]);
            AddItem(Cur);
            Inc(CY, 27);
          end;
        end;
      end;
      bkBullet:
      begin
        Runs := ParseInlineRuns(B.Text);
        SetLength(Runs, Length(Runs) + 1);
        for J := High(Runs) downto 1 do
          Runs[J] := Runs[J - 1];
        Runs[0].Text := '•  ';
        Runs[0].Bold := False;
        Runs[0].Code := False;
        RowN := WrapRuns(Canvas, Runs, MaxBubbleW, 10.5, Rows, RowWs);
        for J := 0 to RowN - 1 do
        begin
          if RowWs[J] < 0 then
            Inc(CY, 8)
          else
          begin
            Cur := AddRowItem(BubbleLeft, CY, RowWs[J], LINE_H, Rows[J]);
            AddItem(Cur);
            Inc(CY, LINE_H);
          end;
        end;
      end;
    else
      begin
        Runs := ParseInlineRuns(B.Text);
        RowN := WrapRuns(Canvas, Runs, MaxBubbleW, 10.5, Rows, RowWs);
        for J := 0 to RowN - 1 do
        begin
          if RowWs[J] < 0 then
            Inc(CY, 8)
          else
          begin
            Cur := AddRowItem(BubbleLeft, CY, RowWs[J], LINE_H, Rows[J]);
            AddItem(Cur);
            Inc(CY, LINE_H);
          end;
        end;
      end;
    end;
  end;
  BodyBottom := CY;
  if BodyBottom <= BodyTop then
    BodyBottom := BodyTop + LINE_H;
  BubbleH2 := BodyBottom - BodyTop;
  Result.Bubble := Rct(BubbleLeft, BodyTop, BubbleLeft + MaxBubbleW, BodyTop + BubbleH2);
  Result.Top := ATop;
  // body + action row (copy / regenerate)
  Result.Height := 28 + BubbleH2 + 6 + 24;
end;

{ --------------------------------------------------------------------------- }
{ Hit table                                                                   }
{ --------------------------------------------------------------------------- }

procedure TAgentChatForm.ClearHits;
begin
  FHitCount := 0;
  SetLength(FHitList, 0);
end;

procedure TAgentChatForm.AddHit(AKind: THitKind; const AR: TRect; AIndex: Integer;
  const AText: string);
begin
  if FHitCount >= Length(FHitList) then
    SetLength(FHitList, FHitCount + 32);
  FHitList[FHitCount].Kind := AKind;
  FHitList[FHitCount].R := AR;
  FHitList[FHitCount].Index := AIndex;
  FHitList[FHitCount].Text := AText;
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
{ Window input events                                                         }
{ --------------------------------------------------------------------------- }

procedure TAgentChatForm.FormPaintEvt(Sender: TObject);
begin
  PaintAll;
end;

procedure TAgentChatForm.FormResizeEvt(Sender: TObject);
begin
  if not FInitialized then
    Exit;
  if FModelMenuOpen then
    FModelMenuOpen := False;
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
  if FDragScroll then
    Exit;
  if (FContentH > FViewH) and InRect(X, Y, FThumbRect) then
  begin
    FDragScroll := True;
    FDragOffset := Y - FThumbRect.Top;
    FScrollAnimating := False;
    Exit;
  end;
  K := HitAt(X, Y);
  if K >= 0 then
  begin
    if FModelMenuOpen and (FHitList[K].Kind <> hkModelItem) and (FHitList[K].Kind <> hkModelChip) then
      FModelMenuOpen := False;
    HandleHit(FHitList[K]);
    Exit;
  end;
  if FModelMenuOpen then
  begin
    FModelMenuOpen := False;
    Invalidate;
  end;
  MemoInput.SetFocus;
end;

procedure TAgentChatForm.FormMouseMoveEvt(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  K, I, OldMsg: Integer;
  NK, NE: THitKind;
  NI: Integer;
  CursorNew: TCursor;
  TrackTop, TrackH, ThumbH, MaxS: Integer;
  ViewBottom: Integer;
begin
  if FDragScroll and (FContentH > FViewH) then
  begin
    ViewBottom := FComposerTop - 10;
    TrackTop := TOPBAR_H + 8;
    TrackH := ViewBottom - TOPBAR_H - 16;
    ThumbH := Max(40, Round(TrackH * FViewH / FContentH));
    MaxS := FContentH - FViewH;
    if TrackH - ThumbH > 0 then
      FScrollY := Round((Y - FDragOffset - TrackTop) * MaxS / (TrackH - ThumbH));
    ClampScroll;
    FScrollY := EnsureRange(FScrollY, 0, MaxS);
    FScrollTarget := FScrollY;
    FScrollAnimating := False;
    FStickBottom := FScrollY >= MaxS - 3;
    FUnseenAway := FUnseenAway and (not FStickBottom);
    Invalidate;
    Exit;
  end;

  NK := hkNone;
  NI := -1;
  K := HitAt(X, Y);
  if K >= 0 then
  begin
    NE := FHitList[K].Kind;
    NI := FHitList[K].Index;
    case NE of
      hkNewChat, hkTheme, hkSettings, hkModelChip, hkModelItem, hkSend, hkStop,
      hkAttachFile, hkAttachImage, hkRemoveImage, hkRemoveFile, hkSuggestion,
      hkScrollBottom, hkCopyAnswer, hkCopyCode, hkModelCenter, hkAgentChip,
      hkRetry, hkRegenerate, hkRetryBoot:
        NK := NE;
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
  if (NK = hkNone) and (Y > TOPBAR_H) and (Y < FComposerTop - 8) then
    for I := 0 to High(FMsgLayouts) do
      if (FMsgLayouts[I].Role = crAssistant) and not FMsgLayouts[I].IsError and
        (FMsgLayouts[I].Bubble.Top - FScrollY <= Y) and
        (FMsgLayouts[I].Bubble.Bottom - FScrollY + 26 >= Y) then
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
    hkModelItem, hkSend, hkStop, hkAttachFile, hkAttachImage, hkRemoveImage,
    hkRemoveFile, hkSuggestion, hkScrollBottom, hkCopyAnswer, hkCopyCode,
    hkModelCenter, hkAgentChip, hkRetry, hkRegenerate, hkRetryBoot] then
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
    MaxS := Length(FVisible) * 64 - ((ClientHeight - 162) - 246);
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
  ScrollChatBy(-Steps * 96);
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
    hkAttachFile: DoAttachFiles;
    hkAttachImage: DoAttachImages;
    hkRemoveImage: RemoveImageAttachment(H.Index);
    hkRemoveFile: RemoveFileAttachment(H.Index);
    hkSuggestion: DoSuggestion(H.Index);
    hkScrollBottom:
      begin
        FStickBottom := True;
        FUnseenAway := False;
        AnimateScrollTo(Max(0, FContentH - FViewH));
      end;
    hkCopyAnswer: CopyAnswer(H.Index);
    hkCopyCode: CopyCode(H.Text);
    hkRetry: DoRegenerateLast;
    hkRegenerate: DoRegenerateLast;
    hkRetryBoot:
      if not FDemoMode then
        StartBootstrap;
    hkScrollTrack:
      begin
        if FContentH > FViewH then
        begin
          if FLastClickY < FThumbRect.Top then
            ScrollChatBy(-(FViewH - 80))
          else
            ScrollChatBy(FViewH - 80);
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
  UpdatePlaceholder;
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
  I, K, ActualIdx, ItemY, ItemH, VisTop, VisBottom, MaxScroll, BtnW: Integer;
  S: TChatSession;
  R, DR, SR: TRect;
  Selected, Hov: Boolean;
  Txt, Sub, StateTxt: string;
  DotC: TColor;
  HoverStatus: Boolean;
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
  Canvas.Pen.Style := psClear;

  // brand block
  FillRoundRect(Canvas, 20, 20, 38, 38, 11, P.Accent);
  DrawTextAt(Canvas, 20 + (38 - TextWidthOf(Canvas, 'Z', 14.5, True)) div 2, 24, 'Z', P.AccentText, 14.5, True);
  FillRoundRect(Canvas, 48, 49, 10, 7, 3, P.Accent);
  DrawTextAt(Canvas, 68, 17, 'Z-AgentChat', P.Text, 13, True);
  DrawTextAt(Canvas, 68, 40, 'Z-AgentHub 对话工作台', P.TextSub, 8.5);

  // new chat button
  FNewChatRect := Rct(16, 76, SIDEBAR_W - 16, 76 + 40);
  FillRoundRect(Canvas, FNewChatRect.Left, FNewChatRect.Top, FNewChatRect.Right - FNewChatRect.Left, 40, 10,
    PickColor(IsHover(hkNewChat, -1), P.AccentHover, P.Accent));
  DrawPlusGlyph(Canvas, FNewChatRect.Left + 22, FNewChatRect.Top + 20, 5, P.AccentText);
  DrawTextAt(Canvas, FNewChatRect.Left + 42, FNewChatRect.Top + 10, '新建对话', P.AccentText, 10, True);
  Sub := 'Ctrl+N';
  DrawTextAt(Canvas, FNewChatRect.Right - 12 - TextWidthOf(Canvas, Sub, 8, False),
    FNewChatRect.Top + 13, Sub, MixColor(P.Accent, P.AccentText, 0.55), 8);
  AddHit(hkNewChat, FNewChatRect, -1);

  // search box chrome (native TEdit sits inside)
  SR := FSearchRect;
  FillRoundRect(Canvas, SR.Left, SR.Top, SR.Right - SR.Left, SR.Bottom - SR.Top, 9, P.Card);
  StrokeRoundRect(Canvas, SR.Left, SR.Top, SR.Right - SR.Left, SR.Bottom - SR.Top, 9,
    PickColor(FSearchFocused, P.Accent, P.CardBorder));
  DrawSearchGlyph(Canvas, SR.Left + 15, SR.Top + 16, P.TextFaint);

  // section header
  DrawTextAt(Canvas, 22, 172, '会话', P.TextFaint, 8.5, True);
  if FSessionQuery <> '' then
    Sub := IntToStr(Length(FVisible)) + ' / ' + IntToStr(FSessions.Count)
  else
    Sub := IntToStr(FSessions.Count) + ' 个';
  DrawTextAt(Canvas, SIDEBAR_W - 22 - TextWidthOf(Canvas, Sub, 8.5, False), 172, Sub, P.TextFaint, 8.5);

  // session list
  VisTop := 194;
  VisBottom := H - 160;
  ItemH := 64;
  MaxScroll := Length(FVisible) * ItemH - (VisBottom - VisTop);
  if MaxScroll < 0 then
    MaxScroll := 0;
  if FSessionScroll > MaxScroll then
    FSessionScroll := MaxScroll;
  if FSessionScroll < 0 then
    FSessionScroll := 0;

  Canvas.Clipping := True;
  Canvas.ClipRect := Rct(0, VisTop, SIDEBAR_W - 1, VisBottom);
  ItemY := VisTop - FSessionScroll;
  for K := 0 to High(FVisible) do
  begin
    ActualIdx := FVisible[K];
    if (ActualIdx < 0) or (ActualIdx >= FSessions.Count) then
      Continue;
    S := TChatSession(FSessions[ActualIdx]);
    R := Rct(12, ItemY, SIDEBAR_W - 12, ItemY + ItemH - 6);
    if ItemY + ItemH >= VisTop then
    begin
      Selected := S = FCurrent;
      Hov := IsHover(hkSession, ActualIdx);
      if Selected then
        FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 10, P.SelItem)
      else if Hov then
        FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 10, P.HoverItem);
      if Selected then
        FillRoundRect(Canvas, R.Left, R.Top + 12, 3, R.Bottom - R.Top - 24, 2, P.Accent);

      Txt := EllipsizeToWidth(Canvas, S.Title, R.Right - R.Left - 30 - 44, 10, Selected);
      DrawTextAt(Canvas, R.Left + 14, R.Top + 9, Txt, P.Text, 10, Selected);
      Sub := ShortSessionTime(S.UpdatedAt);
      DrawTextAt(Canvas, R.Right - 10 - TextWidthOf(Canvas, Sub, 8, False), R.Top + 11, Sub, P.TextFaint, 8);
      Sub := EllipsizeToWidth(Canvas, SessionPreview(S), R.Right - R.Left - 32, 8.5, False);
      DrawTextAt(Canvas, R.Left + 14, R.Top + 32, Sub, P.TextSub, 8.5);

      DR := Rct(R.Right - 30, R.Top + (R.Bottom - R.Top - 22) div 2, R.Right - 8,
        R.Top + (R.Bottom - R.Top - 22) div 2 + 22);
      if Hov or IsHover(hkSessionDelete, ActualIdx) then
      begin
        if IsHover(hkSessionDelete, ActualIdx) then
          FillRoundRect(Canvas, DR.Left, DR.Top, 22, 22, 7, P.Err)
        else
          FillRoundRect(Canvas, DR.Left, DR.Top, 22, 22, 7, MixColor(P.SelItem, P.Text, 0.06));
        DrawCloseGlyph(Canvas, DR.Left + 11, DR.Top + 11, 3,
          PickColor(IsHover(hkSessionDelete, ActualIdx), clWhite, P.TextSub));
        AddHit(hkSessionDelete, DR, ActualIdx);
      end;
      AddHit(hkSession, Rct(R.Left, R.Top, R.Right - Ord(Hov) * 26, R.Bottom), ActualIdx);
    end;
    Inc(ItemY, ItemH);
  end;
  Canvas.Clipping := False;

  if FSessions.Count = 0 then
  begin
    DrawTextAt(Canvas, 24, VisTop + 14, '还没有会话', P.TextSub, 9.5, True);
    DrawTextAt(Canvas, 24, VisTop + 36, '点击上方“新建对话”开始聊天', P.TextFaint, 8.5);
  end
  else if Length(FVisible) = 0 then
  begin
    DrawTextAt(Canvas, 24, VisTop + 14, '没有匹配的会话', P.TextSub, 9.5, True);
    DrawTextAt(Canvas, 24, VisTop + 36, '换个关键词，或清除搜索框内容', P.TextFaint, 8.5);
  end;

  // runtime / connection status card, clickable to model center
  if FBootRunning and (not FDemoMode) then
  begin
    StateTxt := FBootText;
    if Length(StateTxt) > 18 then
      StateTxt := Copy(StateTxt, 1, 17) + '…';
    DotC := P.Warn;
  end
  else
  begin
    case FConnState of
      csOnline: begin StateTxt := '网关已连接'; DotC := P.Ok; end;
      csOffline: begin StateTxt := '网关未连接'; DotC := P.Err; end;
    else
      begin StateTxt := '正在检测网关…'; DotC := P.Warn; end;
    end;
  end;
  HoverStatus := IsHover(hkModelCenter, -1);
  R := FModelCenterRect;
  FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 12, P.Card);
  StrokeRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 12,
    PickColor(HoverStatus, P.Accent, P.CardBorder));
  FillCircle(Canvas, R.Left + 14, R.Top + 14, 8, DotC);
  DrawTextAt(Canvas, R.Left + 28, R.Top + 10, StateTxt, P.Text, 9.5, True);
  Sub := '模型中心 ›';
  DrawTextAt(Canvas, R.Right - 12 - TextWidthOf(Canvas, Sub, 8.5, False), R.Top + 11, Sub,
    P.AccentInk, 8.5, False);
  if FBootRunning and (not FDemoMode) then
  begin
    if FBootPct >= 0 then
      Sub := '自动准备 · ' + IntToStr(FBootPct) + '%'
    else
      Sub := '正在自动准备运行环境…';
    DrawTextAt(Canvas, R.Left + 14, R.Top + 34, EllipsizeToWidth(Canvas, Sub, R.Right - R.Left - 28, 8.5, False),
      P.TextFaint, 8.5);
    FillRoundRect(Canvas, R.Left + 14, R.Bottom - 15, R.Right - R.Left - 28, 4, 2,
      MixColor(P.Card, P.Text, 0.10));
    if FBootPct > 0 then
      FillRoundRect(Canvas, R.Left + 14, R.Bottom - 15,
        Max(4, (R.Right - R.Left - 28) * FBootPct div 100), 4, 2, P.Accent);
  end
  else
  begin
    Sub := GatewayHost(FSettings.BaseURL);
    if FLocalCount > 0 then
      Sub := Sub + ' · ' + IntToStr(FLocalCount) + ' 个本地模型'
    else
      Sub := Sub + ' · 可下载本地模型';
    DrawTextAt(Canvas, R.Left + 14, R.Top + 34, EllipsizeToWidth(Canvas, Sub, R.Right - R.Left - 28, 8.5, False),
      P.TextSub, 8.5);
  end;
  AddHit(hkModelCenter, R, -1);

  // bottom row: theme + settings
  BtnW := (SIDEBAR_W - 32 - 8) div 2;
  FThemeBtnRect := Rct(16, H - 64, 16 + BtnW, H - 26);
  FillRoundRect(Canvas, FThemeBtnRect.Left, FThemeBtnRect.Top, BtnW, 38, 10,
    PickColor(IsHover(hkTheme, -1), P.CardHover, P.Card));
  StrokeRoundRect(Canvas, FThemeBtnRect.Left, FThemeBtnRect.Top, BtnW, 38, 10, P.CardBorder);
  DrawMoonGlyph(Canvas, FThemeBtnRect.Left + 22, FThemeBtnRect.Top + 19, P.TextSub, FTheme = tkDark,
    PickColor(IsHover(hkTheme, -1), P.CardHover, P.Card));
  if FTheme = tkDark then
    Txt := '深色'
  else
    Txt := '浅色';
  DrawTextAt(Canvas, FThemeBtnRect.Left + 36, FThemeBtnRect.Top + 11, Txt, P.Text, 9.5);
  AddHit(hkTheme, FThemeBtnRect, -1);

  FSettingsBtnRect := Rct(16 + BtnW + 8, H - 64, 16 + BtnW + 8 + BtnW, H - 26);
  FillRoundRect(Canvas, FSettingsBtnRect.Left, FSettingsBtnRect.Top, BtnW, 38, 10,
    PickColor(IsHover(hkSettings, -1), P.CardHover, P.Card));
  StrokeRoundRect(Canvas, FSettingsBtnRect.Left, FSettingsBtnRect.Top, BtnW, 38, 10, P.CardBorder);
  DrawSlidersGlyph(Canvas, FSettingsBtnRect.Left + 22, FSettingsBtnRect.Top + 19, P.TextSub);
  DrawTextAt(Canvas, FSettingsBtnRect.Left + 36, FSettingsBtnRect.Top + 11, '设置', P.Text, 9.5);
  AddHit(hkSettings, FSettingsBtnRect, -1);
end;

procedure TAgentChatForm.DrawTopBar(W, H: Integer);
var
  P: TPalette;
  Title, Sub, ModelTxt, Txt: string;
  MaxTitleW, MsgCount: Integer;
  Vis: Boolean;
begin
  P := FPal;
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := P.TopBar;
  Canvas.FillRect(SIDEBAR_W, 0, W, TOPBAR_H);
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;
  Canvas.Pen.Color := P.SidebarBorder;
  Canvas.MoveTo(SIDEBAR_W, TOPBAR_H - 1);
  Canvas.LineTo(W, TOPBAR_H - 1);
  Canvas.Pen.Style := psClear;

  if FCurrent <> nil then
  begin
    Title := FCurrent.Title;
    MsgCount := FCurrent.MessageCount;
  end
  else
  begin
    Title := '新对话';
    MsgCount := 0;
  end;
  if FModel = '' then
    ModelTxt := '未选择模型'
  else
    ModelTxt := ShortModelId(FModel);
  Vis := HasVision(FModel);

  if FConnState = csOffline then
    Sub := '网关未连接 · 请在“设置”中检查网关地址'
  else if FBootRunning and (not FDemoMode) then
    Sub := '正在准备本地运行环境…'
  else
  begin
    if FSettings.AgentMode then
      Sub := IntToStr(MsgCount) + ' 条消息 · 智能体已开启'
    else
      Sub := IntToStr(MsgCount) + ' 条消息 · 纯对话模式';
    Sub := Sub + ' · ' + GatewayHost(FSettings.BaseURL);
  end;

  // right controls
  FTopThemeBtnRect := Rct(W - 20 - 34, 14, W - 20, 48);
  FillRoundRect(Canvas, FTopThemeBtnRect.Left, FTopThemeBtnRect.Top, 34, 34, 10,
    PickColor(IsHover(hkTheme, -2), P.CardHover, P.Card));
  StrokeRoundRect(Canvas, FTopThemeBtnRect.Left, FTopThemeBtnRect.Top, 34, 34, 10, P.CardBorder);
  DrawMoonGlyph(Canvas, FTopThemeBtnRect.Left + 17, FTopThemeBtnRect.Top + 17, P.TextSub, FTheme = tkDark,
    PickColor(IsHover(hkTheme, -2), P.CardHover, P.Card));
  AddHit(hkTheme, FTopThemeBtnRect, -2);

  FModelChipRect := Rct(FTopThemeBtnRect.Left - 8 - 232, 14, FTopThemeBtnRect.Left - 8, 48);
  FillRoundRect(Canvas, FModelChipRect.Left, FModelChipRect.Top, 232, 34, 10,
    PickColor(FModelMenuOpen, P.AccentSoft, PickColor(IsHover(hkModelChip, -1), P.CardHover, P.Card)));
  StrokeRoundRect(Canvas, FModelChipRect.Left, FModelChipRect.Top, 232, 34, 10,
    PickColor(FModelMenuOpen, P.Accent, P.CardBorder));
  FillCircle(Canvas, FModelChipRect.Left + 13, FModelChipRect.Top + 13, 8,
    PickColor(Vis, P.Accent, P.TextFaint));
  Txt := EllipsizeToWidth(Canvas, ModelTxt, 162, 9.5, False);
  DrawTextAt(Canvas, FModelChipRect.Left + 26, FModelChipRect.Top + 8, Txt, P.Text, 9.5);
  if Vis then
  begin
    Sub := '识图';
    DrawTextAt(Canvas, FModelChipRect.Right - 26 - TextWidthOf(Canvas, '识图', 7.5, False) - 8,
      FModelChipRect.Top + 10, '识图', P.AccentInk, 7.5);
  end;
  DrawChevronDown(Canvas, FModelChipRect.Right - 15, FModelChipRect.Top + 17, P.TextSub, 4);
  AddHit(hkModelChip, FModelChipRect, -1);

  FAgentChipRect := Rct(FModelChipRect.Left - 8 - 88, 14, FModelChipRect.Left - 8, 48);
  FillRoundRect(Canvas, FAgentChipRect.Left, FAgentChipRect.Top, 88, 34, 10,
    PickColor(FSettings.AgentMode, P.AccentSoft,
      PickColor(IsHover(hkAgentChip, -1), P.CardHover, P.Card)));
  StrokeRoundRect(Canvas, FAgentChipRect.Left, FAgentChipRect.Top, 88, 34, 10,
    PickColor(FSettings.AgentMode, P.Accent, P.CardBorder));
  FillCircle(Canvas, FAgentChipRect.Left + 14, FAgentChipRect.Top + 13, 8,
    PickColor(FSettings.AgentMode, P.Accent, P.TextFaint));
  DrawTextAt(Canvas, FAgentChipRect.Left + 27, FAgentChipRect.Top + 8, '智能体',
    PickColor(FSettings.AgentMode, P.AccentInk, P.TextSub), 9.5, FSettings.AgentMode);
  AddHit(hkAgentChip, FAgentChipRect, -1);

  // title + subtitle, hidden behind right controls if the window is narrow
  MaxTitleW := FAgentChipRect.Left - 16 - (SIDEBAR_W + 26);
  if MaxTitleW < 120 then
    MaxTitleW := 120;
  DrawTextAt(Canvas, SIDEBAR_W + 26, 10, EllipsizeToWidth(Canvas, Title, MaxTitleW, 12, True), P.Text, 12, True);
  DrawTextAt(Canvas, SIDEBAR_W + 26, 36, EllipsizeToWidth(Canvas, Sub, MaxTitleW, 8.5, False), P.TextSub, 8.5);
end;

procedure TAgentChatForm.DrawThumb(const APic: TPicture; const AR: TRect; ARadius: Integer; ABg: TColor);
var
  W, H, VW, VH, TW, TH: Integer;
  Src, Dst: TRect;
  Scale: Double;
begin
  W := AR.Right - AR.Left;
  H := AR.Bottom - AR.Top;
  FillRoundRect(Canvas, AR.Left, AR.Top, W, H, ARadius, ABg);
  if (APic = nil) or (APic.Graphic = nil) or (APic.Width <= 0) or (APic.Height <= 0) then
  begin
    DrawTextAt(Canvas, AR.Left + (W - TextWidthOf(Canvas, '图片', 9, False)) div 2,
      AR.Top + (H - 16) div 2, '图片', FPal.TextFaint, 9);
    Exit;
  end;
  VW := APic.Width;
  VH := APic.Height;
  // contain: show the whole picture inside the square (letterboxed with the tile colour)
  if W / VW < H / VH then
    Scale := W / VW
  else
    Scale := H / VH;
  TW := Max(1, Round(VW * Scale));
  TH := Max(1, Round(VH * Scale));
  Src := Rct(0, 0, VW, VH);
  Dst := Rct(AR.Left + (W - TW) div 2, AR.Top + (H - TH) div 2,
    AR.Left + (W - TW) div 2 + TW, AR.Top + (H - TH) div 2 + TH);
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

procedure TAgentChatForm.DrawMessages(ViewLeft, ViewRight, ViewTop, ViewBottom: Integer);
var
  I, J, K, DY, AY, LastW, LastH: Integer;
  ML: TMsgLayout;
  P: TPalette;
  It: TDrawItem;
  R, BR, AR: TRect;
  Img: TChatImage;
  F: TChatFile;
  BubbleR: TRect;
  LastItem: TDrawItem;
  HasLastItem: Boolean;
  IsLast, Selected: Boolean;
  Dots: string;
  Phase: Integer;
  Badge: string;
  BtnR: TRect;
begin
  P := FPal;
  Canvas.Clipping := True;
  Canvas.ClipRect := Rct(SIDEBAR_W, TOPBAR_H, ViewRight, FComposerTop - 8);
  for I := 0 to High(FMsgLayouts) do
  begin
    ML := FMsgLayouts[I];
    DY := -FScrollY;
    if ML.Top + DY > ViewBottom then
      Continue;
    if ML.Top + ML.Height + DY < ViewTop then
      Continue;

    if ML.Role = crUser then
    begin
      BR := ML.Bubble;
      OffsetRect(BR, 0, DY);
      // soft shadow and bubble
      FillRoundRect(Canvas, BR.Left, BR.Top + 2, BR.Right - BR.Left, BR.Bottom - BR.Top, 15,
        MixColor(P.Bg, P.Shadow, 0.6));
      FillRoundRect(Canvas, BR.Left, BR.Top, BR.Right - BR.Left, BR.Bottom - BR.Top, 15, P.UserBubble);
      for J := 0 to High(ML.Items) do
      begin
        It := ML.Items[J];
        R := Rct(It.X, It.Y + DY, It.X + It.W, It.Y + It.H + DY);
        case It.Kind of
          IK_IMAGE:
            if (It.ImgIndex >= 0) and (It.ImgIndex < ML.Msg.ImageCount) then
            begin
              Img := ML.Msg.Images[It.ImgIndex];
              DrawThumb(Img.Picture, R, 10, MixColor(P.UserBubble, clWhite, 0.18));
            end;
          IK_FILE:
            if (It.FileIndex >= 0) and (It.FileIndex < ML.Msg.FileCount) then
            begin
              F := ML.Msg.Files[It.FileIndex];
              FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 10,
                MixColor(P.UserBubble, clWhite, 0.13));
              StrokeRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 10,
                MixColor(P.UserBubble, clWhite, 0.30));
              FillRoundRect(Canvas, R.Left + 9, R.Top + 9, 30, 30, 8,
                MixColor(P.UserBubble, clWhite, 0.22));
              Badge := FileExtBadge(F.Name);
              SetCanvasFont(Canvas, 7.5, True, False, P.UserText);
              DrawTextAt(Canvas, R.Left + 9 + (30 - TextWidthOf(Canvas, Badge, 7.5, True)) div 2,
                R.Top + 17, Badge, P.UserText, 7.5, True);
              DrawTextAt(Canvas, R.Left + 47, R.Top + 7,
                EllipsizeToWidth(Canvas, F.Name, R.Right - R.Left - 56, 9, True), P.UserText, 9, True);
              Badge := FormatFileSize(F.SizeBytes);
              if F.Truncated then
                Badge := Badge + ' · 已截断';
              DrawTextAt(Canvas, R.Left + 47, R.Top + 25,
                EllipsizeToWidth(Canvas, Badge, R.Right - R.Left - 56, 7.5, False),
                MixColor(P.UserBubble, clWhite, 0.72), 7.5);
            end;
          IK_TEXT:
            DrawRunRow(It.Runs, R.Left, R.Top + 2, 10.5, P.UserText, P.UserText,
              MixColor(P.UserBubble, clWhite, 0.20));
          IK_META:
            begin
              if ML.Msg.TimeText <> '' then
                DrawTextAt(Canvas, BR.Right - TextWidthOf(Canvas, ML.Msg.TimeText, 8, False),
                  R.Top, ML.Msg.TimeText, P.TextFaint, 8);
            end;
        end;
      end;
      Continue;
    end;

    // ---------------- assistant / error --------------------------------------
    BR := ML.Bubble;
    OffsetRect(BR, 0, DY);
    // avatar
    AR := Rct(ChatColumnLeft, ML.Top + DY + 1, ChatColumnLeft + 28, ML.Top + DY + 29);
    FillCircle(Canvas, AR.Left, AR.Top, 28, P.AvatarBg);
    DrawTextAt(Canvas, AR.Left + (28 - TextWidthOf(Canvas, 'Z', 10.5, True)) div 2, AR.Top + 5,
      'Z', P.AccentText, 10.5, True);

    // header line: name, model, time, streaming indicator
    DrawTextAt(Canvas, ML.Bubble.Left, ML.Top + DY + 4, 'Z-AgentChat', P.Text, 9.5, True);
    J := TextWidthOf(Canvas, 'Z-AgentChat', 9.5, True);
    Badge := '';
    if ML.Msg.Model <> '' then
      Badge := ShortModelId(ML.Msg.Model);
    if ML.Msg.TimeText <> '' then
      if Badge <> '' then
        Badge := Badge + ' · ' + ML.Msg.TimeText
      else
        Badge := ML.Msg.TimeText;
    if Badge <> '' then
      DrawTextAt(Canvas, ML.Bubble.Left + J + 10, ML.Top + DY + 6,
        EllipsizeToWidth(Canvas, Badge, 240, 8, False), P.TextFaint, 8);
    if FStreaming and (ML.Msg = FStreamMsg) then
    begin
      Phase := (FAnimTick div 4) mod 4;
      Dots := Copy('...', 1, Phase);
      DrawTextAt(Canvas, ML.Bubble.Left + J + 10 + TextWidthOf(Canvas, Badge, 8, False) +
        IfInt(Badge <> '', 10, 0), ML.Top + DY + 6, '正在生成' + Dots, P.AccentInk, 8, True);
    end;

    if ML.IsError then
    begin
      FillRoundRect(Canvas, BR.Left, BR.Top, BR.Right - BR.Left, BR.Bottom - BR.Top, 12, P.ErrorBg);
      StrokeRoundRect(Canvas, BR.Left, BR.Top, BR.Right - BR.Left, BR.Bottom - BR.Top, 12, P.ErrorBorder);
      for J := 0 to High(ML.Items) do
      begin
        It := ML.Items[J];
        R := Rct(It.X, It.Y + DY, It.X + It.W, It.Y + It.H + DY);
        case It.Kind of
          IK_ERR_TITLE:
            begin
              FillCircle(Canvas, R.Left, R.Top + 4, 18, P.Err);
              DrawTextAt(Canvas, R.Left + 7, R.Top + 5, '!', clWhite, 8.5, True);
              DrawTextAt(Canvas, R.Left + 26, R.Top + 2, It.Text, P.Err, 10.5, True);
            end;
          IK_TEXT:
            DrawRunRow(It.Runs, R.Left, R.Top + 2, 10.5, P.Text, P.InlineCodeBg, P.InlineCodeBg);
          IK_RETRY:
            begin
              FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 8,
                PickColor(IsHover(hkRetry, ML.MsgIndex), MixColor(P.Err, clWhite, 0.12), P.Err));
              DrawTextAt(Canvas, R.Left + (R.Right - R.Left - TextWidthOf(Canvas, '重试', 9, True)) div 2,
                R.Top + 7, '重试', clWhite, 9, True);
              AddHit(hkRetry, R, ML.MsgIndex);
            end;
        end;
      end;
      Continue;
    end;

    HasLastItem := False;
    LastItem := Default(TDrawItem);
    for J := 0 to High(ML.Items) do
    begin
      It := ML.Items[J];
      R := Rct(It.X, It.Y + DY, It.X + It.W, It.Y + It.H + DY);
      case It.Kind of
        IK_THINK:
          begin
            Phase := (FAnimTick div 4) mod 4;
            Dots := Copy('...', 1, Phase);
            DrawTextAt(Canvas, R.Left, R.Top, '正在思考' + Dots, P.TextSub, 9.5);
          end;
        IK_CODE:
          begin
            FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 10, P.CodeBg);
            StrokeRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 10, P.CodeBorder);
            // header strip
            FillRoundRect(Canvas, R.Left + 1, R.Top + 1, R.Right - R.Left - 2, 30, 9, P.CodeHeader);
            FillBox(Canvas, Rct(R.Left + 1, R.Top + 18, R.Right - 1, R.Top + 32), P.CodeHeader);
            Canvas.Pen.Style := psSolid;
            Canvas.Pen.Width := 1;
            Canvas.Pen.Color := P.CodeBorder;
            Canvas.MoveTo(R.Left + 1, R.Top + 31);
            Canvas.LineTo(R.Right - 1, R.Top + 31);
            Canvas.Pen.Style := psClear;
            Badge := It.Lang;
            if Badge = '' then
              Badge := '代码';
            DrawTextAt(Canvas, R.Left + 14, R.Top + 8, Badge, P.TextSub, 8.5, False, True);
            // copy chip
            BtnR := Rct(R.Right - 14 - 54, R.Top + 4, R.Right - 14, R.Top + 26);
            FillRoundRect(Canvas, BtnR.Left, BtnR.Top, BtnR.Right - BtnR.Left, BtnR.Bottom - BtnR.Top, 7,
              PickColor(IsHover(hkCopyCode, It.AuxIndex), P.CardHover, P.CodeHeader));
            DrawCopyGlyph(Canvas, BtnR.Left + 12, BtnR.Top + 11, P.TextSub);
            DrawTextAt(Canvas, BtnR.Left + 23, BtnR.Top + 6, '复制', P.TextSub, 8);
            AddHit(hkCopyCode, BtnR, It.AuxIndex, It.Text);
            SetCanvasFont(Canvas, 9.5, False, True, P.CodeText);
            for K := 0 to High(It.Runs) do
              if It.Runs[K].Text <> '' then
                Canvas.TextOut(R.Left + 14, R.Top + 38 + K * CODE_LINE_H, It.Runs[K].Text);
            HasLastItem := True;
            LastItem := It;
          end;
        IK_TEXT:
          begin
            DrawRunRow(It.Runs, R.Left, R.Top + IfInt(It.H >= 26, 3, 2),
              IfDouble(It.H >= 26, 11.5, 10.5), P.Text, P.AccentInk, P.InlineCodeBg);
            HasLastItem := True;
            LastItem := It;
          end;
      end;
    end;

    // streaming caret at the tail of the last paragraph/code
    if FStreaming and (ML.Msg = FStreamMsg) and HasLastItem and ((FAnimTick div 8) mod 2 = 0) then
    begin
      if LastItem.Kind = IK_CODE then
      begin
        if Length(LastItem.Runs) > 0 then
        begin
          SetCanvasFont(Canvas, 9.5, False, True, P.CodeText);
          LastW := Canvas.TextWidth(LastItem.Runs[High(LastItem.Runs)].Text);
        end
        else
          LastW := 0;
        FillBox(Canvas, Rct(LastItem.X + 14 + LastW + 2,
          LastItem.Y + DY + 38 + Max(0, Length(LastItem.Runs) - 1) * CODE_LINE_H + 2,
          LastItem.X + 14 + LastW + 4,
          LastItem.Y + DY + 38 + Max(0, Length(LastItem.Runs) - 1) * CODE_LINE_H + 16), P.AccentInk);
      end
      else if LastItem.Kind = IK_TEXT then
      begin
        LastH := 15;
        FillBox(Canvas, Rct(LastItem.X + LastItem.W + 3, LastItem.Y + DY + 5,
          LastItem.X + LastItem.W + 5, LastItem.Y + DY + 5 + LastH), P.AccentInk);
      end;
    end;

    // action row (copy / regenerate)
    if not (FStreaming and (ML.Msg = FStreamMsg)) and (Trim(ML.Msg.Text) <> '') then
    begin
      AY := ML.Bubble.Bottom + DY + 6;
      if AY + 24 <= ViewBottom then
      begin
        BtnR := Rct(ML.Bubble.Left, AY, ML.Bubble.Left + 66, AY + 24);
        if IsHover(hkCopyAnswer, ML.MsgIndex) or (FHoverMsg = ML.MsgIndex) then
          FillRoundRect(Canvas, BtnR.Left, BtnR.Top, 66, 24, 7, P.HoverItem);
        DrawCopyGlyph(Canvas, BtnR.Left + 12, BtnR.Top + 11, P.TextSub);
        DrawTextAt(Canvas, BtnR.Left + 23, BtnR.Top + 4, '复制', P.TextSub, 8.5);
        AddHit(hkCopyAnswer, BtnR, ML.MsgIndex);

        IsLast := (FCurrent <> nil) and (ML.MsgIndex = FCurrent.MessageCount - 1) and
          (ML.Msg.Role = crAssistant) and (not ML.Msg.IsError);
        if IsLast then
        begin
          BtnR := Rct(ML.Bubble.Left + 72, AY, ML.Bubble.Left + 72 + 92, AY + 24);
          if IsHover(hkRegenerate, ML.MsgIndex) then
            FillRoundRect(Canvas, BtnR.Left, BtnR.Top, 92, 24, 7, P.HoverItem);
          DrawTextAt(Canvas, BtnR.Left + 12, BtnR.Top + 4, '重新生成', P.TextSub, 8.5);
          AddHit(hkRegenerate, BtnR, ML.MsgIndex);
        end;
      end;
    end;
  end;
  Canvas.Clipping := False;
end;

procedure TAgentChatForm.DrawEmptyState(CX, CY, ColW: Integer);
var
  P: TPalette;
  GridW, CardW, ZoneW, ZoneH, StartY, I, Col, Row, X, Y: Integer;
  R: TRect;
  Titles, Descs: array[0..3] of string;
  Sub, StageText: string;
  Steps: array[0..2] of string;
  StepDone: array[0..2] of Boolean;
  Phase, W: Integer;
begin
  P := FPal;
  GridW := Min(600, Max(360, ColW - 24));
  StartY := TOPBAR_H + Max(18, (FViewH - 430) div 2);

  if FBootRunning and (not FDemoMode) then
  begin
    W := Min(560, GridW);
    X := CX - W div 2;
    Y := TOPBAR_H + Max(30, (FViewH - 330) div 2);
    FillRoundRect(Canvas, X, Y + 4, W, 318, 18, MixColor(P.Bg, P.Shadow, 0.55));
    FillRoundRect(Canvas, X, Y, W, 318, 18, P.Card);
    StrokeRoundRect(Canvas, X, Y, W, 318, 18, P.CardBorder);
    FillRoundRect(Canvas, CX - 26, Y + 28, 52, 52, 15, P.Accent);
    DrawTextAt(Canvas, CX - 7, Y + 38, 'Z', P.AccentText, 17, True);
    Sub := '正在准备对话环境';
    DrawTextAt(Canvas, CX - TextWidthOf(Canvas, Sub, 15, True) div 2, Y + 94, Sub, P.Text, 15, True);
    StageText := FBootText;
    if StageText = '' then
      StageText := '检查 Z-AgentHub 网关与本地模型…';
    DrawTextAt(Canvas, CX - TextWidthOf(Canvas, EllipsizeToWidth(Canvas, StageText, W - 60, 9.5, False), 9.5, False) div 2,
      Y + 124, EllipsizeToWidth(Canvas, StageText, W - 60, 9.5, False), P.TextSub, 9.5);
    // progress track
    FillRoundRect(Canvas, X + 36, Y + 158, W - 72, 6, 3, MixColor(P.Card, P.Text, 0.10));
    if FBootPct >= 0 then
      FillRoundRect(Canvas, X + 36, Y + 158, Max(6, (W - 72) * Min(100, FBootPct) div 100), 6, 3, P.Accent)
    else
      FillRoundRect(Canvas, X + 36 + ((FAnimTick * 9) mod (W - 120)), Y + 158, 48, 6, 3, P.Accent);

    Steps[0] := '检查或启动内置 Z-AgentHub 网关';
    Steps[1] := '准备本地 GGUF 模型与推理服务';
    Steps[2] := '连接模型并加载对话能力';
    StepDone[0] := FBootStage in [ssLocal, ssDownload, ssGateway, ssReady];
    StepDone[1] := FBootStage in [ssGateway, ssReady];
    StepDone[2] := FBootStage = ssReady;
    Y := TOPBAR_H + Max(30, (FViewH - 330) div 2) + 190;
    for I := 0 to 2 do
    begin
      if StepDone[I] then
      begin
        FillCircle(Canvas, X + 44, Y + 2, 16, P.AccentSoft);
        DrawCheckGlyph(Canvas, X + 52, Y + 10, P.AccentInk);
      end
      else
      begin
        FillCircle(Canvas, X + 44, Y + 2, 16, MixColor(P.Card, P.Text, 0.08));
        FillCircle(Canvas, X + 49, Y + 7, 6, P.TextFaint);
      end;
      DrawTextAt(Canvas, X + 70, Y + 2, Steps[I], PickColor(StepDone[I], P.TextSub, P.Text), 9.5);
      Inc(Y, 32);
    end;
    Exit;
  end;

  // brand mark
  FillRoundRect(Canvas, CX - 26, StartY, 52, 52, 15, P.Accent);
  DrawTextAt(Canvas, CX - 7, StartY + 10, 'Z', P.AccentText, 17, True);
  FillRoundRect(Canvas, CX + 16, StartY + 38, 13, 9, 4, P.Accent);

  Sub := '今天想聊点什么？';
  DrawTextAt(Canvas, CX - TextWidthOf(Canvas, Sub, 19, True) div 2, StartY + 64, Sub, P.Text, 19, True);
  Sub := '本地模型开箱即用 · 拖入代码文件、粘贴截图，或接入 DeepSeek / OpenAI 账号';
  DrawTextAt(Canvas, CX - TextWidthOf(Canvas, Sub, 9.5, False) div 2, StartY + 98,
    EllipsizeToWidth(Canvas, Sub, GridW, 9.5, False), P.TextSub, 9.5);

  // drop zone
  ZoneW := Min(580, GridW);
  ZoneH := 58;
  R := Rct(CX - ZoneW div 2, StartY + 130, CX + ZoneW div 2, StartY + 130 + ZoneH);
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := MixColor(P.Bg, P.Card, 0.45);
  Canvas.Pen.Style := psDot;
  Canvas.Pen.Width := 1;
  Canvas.Pen.Color := P.AccentRing;
  Canvas.RoundRect(R.Left, R.Top, R.Right, R.Bottom, 12, 12);
  Canvas.Pen.Style := psClear;
  DrawFileGlyph(Canvas, R.Left + 18, R.Top + 20, P.AccentInk);
  DrawTextAt(Canvas, R.Left + 40, R.Top + 12, '把代码 / 文本 / 配置文件或图片拖到这里',
    P.Text, 9.5, True);
  DrawTextAt(Canvas, R.Left + 40, R.Top + 32, '支持一次拖入多个文件 · 也可以 Ctrl+V 粘贴剪贴板截图',
    P.TextSub, 8.5);
  AddHit(hkAttachFile, R, -1);

  Titles[0] := '解释一段代码';
  Descs[0] := '拖入源码或粘贴片段，逐段讲清楚';
  Titles[1] := '读取项目文件';
  Descs[1] := '选择代码文件，总结结构与潜在问题';
  Titles[2] := '识别图片内容';
  Descs[2] := '拖入或粘贴截图，询问图中信息';
  Titles[3] := '打开模型中心';
  Descs[3] := '管理本地模型与 DeepSeek / OpenAI';
  CardW := (GridW - 12) div 2;
  for I := 0 to 3 do
  begin
    Col := I mod 2;
    Row := I div 2;
    X := CX - GridW div 2 + Col * (CardW + 12);
    Y := StartY + 204 + Row * (76 + 12);
    R := Rct(X, Y, X + CardW, Y + 76);
    FillRoundRect(Canvas, R.Left, R.Top, CardW, 76, 12,
      PickColor(IsHover(hkSuggestion, I), P.AccentSoft, P.Card));
    StrokeRoundRect(Canvas, R.Left, R.Top, CardW, 76, 12,
      PickColor(IsHover(hkSuggestion, I), P.Accent, P.CardBorder));
    // icon tile
    FillRoundRect(Canvas, R.Left + 14, R.Top + 18, 38, 38, 10,
      PickColor(IsHover(hkSuggestion, I), P.Card, P.AccentSoft));
    case I of
      0:
        begin
          DrawTextAt(Canvas, R.Left + 24, R.Top + 27, '</>', P.AccentInk, 9.5, True, True);
        end;
      1:
        DrawFileGlyph(Canvas, R.Left + 27, R.Top + 29, P.AccentInk);
      2:
        DrawImageGlyph(Canvas, R.Left + 25, R.Top + 30, P.AccentInk);
      3:
        begin
          Canvas.Pen.Style := psSolid;
          Canvas.Pen.Width := 2;
          Canvas.Pen.Color := P.AccentInk;
          Canvas.Brush.Style := bsClear;
          Canvas.Rectangle(R.Left + 26, R.Top + 29, R.Left + 40, R.Top + 43);
          Canvas.Rectangle(R.Left + 30, R.Top + 33, R.Left + 36, R.Top + 39);
          Canvas.Pen.Style := psClear;
          Canvas.Brush.Style := bsSolid;
        end;
    end;
    DrawTextAt(Canvas, R.Left + 64, R.Top + 17, Titles[I], P.Text, 10, True);
    DrawTextAt(Canvas, R.Left + 64, R.Top + 41,
      EllipsizeToWidth(Canvas, Descs[I], CardW - 74, 8.5, False), P.TextSub, 8.5);
    AddHit(hkSuggestion, R, I);
  end;

  if FConnState = csOffline then
  begin
    Sub := '网关当前未连接：可打开“模型中心”重新检测，或在“设置”中检查网关地址。';
    DrawTextAt(Canvas, CX - TextWidthOf(Canvas, Sub, 8.5, False) div 2,
      StartY + 388, Sub, P.Warn, 8.5);
    if not FDemoMode then
      AddHit(hkRetryBoot, Rct(CX - 60, StartY + 406, CX + 60, StartY + 436), -1);
  end
  else
  begin
    Sub := 'Enter 发送 · Shift+Enter 换行 · Ctrl+O 添加文件 · Ctrl+N 新建对话';
    DrawTextAt(Canvas, CX - TextWidthOf(Canvas, Sub, 8.5, False) div 2,
      StartY + 388, Sub, P.TextFaint, 8.5);
  end;
end;

procedure TAgentChatForm.DrawChatArea(W, H: Integer);
var
  P: TPalette;
  ViewRight, ViewTop, ViewBottom, TrackTop, TrackBottom, TrackH, ThumbH, MaxS, ThumbY: Integer;
  CX, ColW, PillW, PillX, PillY: Integer;
  R: TRect;
  Sub: string;
begin
  P := FPal;
  ViewRight := W - SCROLLBAR_W;
  ViewTop := TOPBAR_H;
  ViewBottom := FComposerTop - 10;
  if FViewH < 20 then
    FViewH := Max(20, ViewBottom - ViewTop);

  if (FCurrent = nil) or (FCurrent.MessageCount = 0) then
  begin
    CX := (ChatColumnLeft + ChatColumnRight) div 2;
    ColW := ChatColumnW;
    DrawEmptyState(CX, TOPBAR_H, ColW);
    Exit;
  end;

  DrawMessages(SIDEBAR_W, ViewRight, ViewTop, ViewBottom);

  if FContentH > FViewH then
  begin
    TrackTop := TOPBAR_H + 8;
    TrackBottom := ViewBottom - 8;
    TrackH := TrackBottom - TrackTop;
    if TrackH > 20 then
    begin
      MaxS := FContentH - FViewH;
      ThumbH := Max(36, Round(TrackH * FViewH / FContentH));
      if ThumbH > TrackH then
        ThumbH := TrackH;
      if MaxS > 0 then
        ThumbY := TrackTop + Round((TrackH - ThumbH) * FScrollY / MaxS)
      else
        ThumbY := TrackTop;
      FThumbRect := Rct(W - SCROLLBAR_W + 3, ThumbY, W - SCROLLBAR_W + 3 + 5, ThumbY + ThumbH);
      // scrollbar hit area
      FillRoundRect(Canvas, W - SCROLLBAR_W + 4, ThumbY, 3, ThumbH, 2,
        PickColor(FDragScroll or IsHover(hkScrollTrack, -1), P.AccentInk, P.ScrollThumb));
      AddHit(hkScrollTrack, Rct(W - SCROLLBAR_W + 1, TrackTop, W, TrackBottom), -1);
    end
    else
      FThumbRect := Rct(0, 0, 0, 0);

    // floating "back to latest" control when the reader is away from the tail
    if (not FStickBottom) and (FScrollY < MaxS - 6) then
    begin
      Sub := '回到最新';
      PillW := 108;
      PillX := ChatColumnRight - PillW;
      PillY := ViewBottom - 44;
      if PillY < TOPBAR_H + 6 then
        PillY := TOPBAR_H + 6;
      R := Rct(PillX, PillY, PillX + PillW, PillY + 34);
      FillRoundRect(Canvas, R.Left, R.Top + 2, PillW, 34, 17,
        MixColor(P.Bg, P.Shadow, 0.55));
      FillRoundRect(Canvas, R.Left, R.Top, PillW, 34, 17, P.Card);
      StrokeRoundRect(Canvas, R.Left, R.Top, PillW, 34, 17,
        PickColor(IsHover(hkScrollBottom, -1), P.Accent, P.CardBorder));
      // down arrow
      Canvas.Pen.Style := psSolid;
      Canvas.Pen.Width := 2;
      Canvas.Pen.Color := P.AccentInk;
      Canvas.MoveTo(R.Left + 17, R.Top + 12);
      Canvas.LineTo(R.Left + 22, R.Top + 17);
      Canvas.LineTo(R.Left + 27, R.Top + 12);
      Canvas.MoveTo(R.Left + 22, R.Top + 15);
      Canvas.LineTo(R.Left + 22, R.Top + 23);
      Canvas.Pen.Style := psClear;
      DrawTextAt(Canvas, R.Left + 34, R.Top + 8, Sub, P.Text, 9, True);
      if FStreaming and FUnseenAway then
        FillCircle(Canvas, R.Right - 17, R.Top + 11, 7, P.Accent);
      AddHit(hkScrollBottom, R, -1);
    end;
  end
  else
    FThumbRect := Rct(0, 0, 0, 0);
end;

procedure TAgentChatForm.DrawComposer(W, H: Integer);
var
  P: TPalette;
  R, MR, BR: TRect;
  I, BW, BH, Cat, TX: Integer;
  Item: TAttachLayoutItem;
  Img: TChatImage;
  F: TChatFile;
  Soft, Ink: TColor;
  Badge, Txt, HintTxt: string;
  CanSend: Boolean;
begin
  P := FPal;
  // shadow + card
  R := FComposerCard;
  FillRoundRect(Canvas, R.Left, R.Top + 3, R.Right - R.Left, R.Bottom - R.Top, 17,
    MixColor(P.Bg, P.Shadow, 0.62));
  FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 17, P.Card);
  StrokeRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 17,
    PickColor(FMemoFocused, P.Accent, P.CardBorder));

  // attachment strip
  for I := 0 to High(FAttachLayout) do
  begin
    Item := FAttachLayout[I];
    MR := Rct(R.Left + 18 + Item.R.Left, R.Top + 10 + Item.R.Top,
      R.Left + 18 + Item.R.Right, R.Top + 10 + Item.R.Bottom);
    BW := MR.Right - MR.Left;
    BH := MR.Bottom - MR.Top;
    if Item.Kind = 0 then
    begin
      if (Item.Index >= 0) and (Item.Index < FImages.Count) then
      begin
        Img := TChatImage(FImages[Item.Index]);
        DrawThumb(Img.Picture, MR, 10, P.ThumbBg);
        StrokeRoundRect(Canvas, MR.Left, MR.Top, BW, BH, 10, P.CardBorder);
        BR := Rct(MR.Right - 21, MR.Top - 4, MR.Right + 3, MR.Top + 20);
        FillRoundRect(Canvas, BR.Left, BR.Top, 24, 24, 12,
          PickColor(IsHover(hkRemoveImage, Item.Index), P.Err, P.OverlayBg));
        DrawCloseGlyph(Canvas, BR.Left + 12, BR.Top + 12, 3, P.OverlayText);
        AddHit(hkRemoveImage, BR, Item.Index);
      end;
    end
    else if (Item.Index >= 0) and (Item.Index < FFiles.Count) then
    begin
      F := TChatFile(FFiles[Item.Index]);
      FillRoundRect(Canvas, MR.Left, MR.Top, BW, BH, 10, P.Bg);
      StrokeRoundRect(Canvas, MR.Left, MR.Top, BW, BH, 10,
        PickColor(IsHover(hkRemoveFile, Item.Index), P.Accent, P.ChipBorder));
      Cat := FileCategoryOf(F.Name);
      Soft := P.AccentSoft;
      Ink := P.AccentInk;
      case Cat of
        FC_DATA: begin Soft := MixColor(P.Card, P.Warn, 0.16); Ink := P.Warn; end;
        FC_DOC: begin Soft := MixColor(P.Card, P.TextSub, 0.12); Ink := P.TextSub; end;
      end;
      FillRoundRect(Canvas, MR.Left + 8, MR.Top + 8, 32, 32, 8, Soft);
      Badge := FileExtBadge(F.Name);
      SetCanvasFont(Canvas, 7.5, True, False, Ink);
      DrawTextAt(Canvas, MR.Left + 8 + (32 - TextWidthOf(Canvas, Badge, 7.5, True)) div 2,
        MR.Top + 17, Badge, Ink, 7.5, True);
      DrawTextAt(Canvas, MR.Left + 47, MR.Top + 7,
        EllipsizeToWidth(Canvas, F.Name, BW - 47 - 28, 9, True), P.Text, 9, True);
      Txt := FormatFileSize(F.SizeBytes);
      if F.Truncated then
        Txt := Txt + ' · 已截断';
      DrawTextAt(Canvas, MR.Left + 47, MR.Top + 25,
        EllipsizeToWidth(Canvas, Txt, BW - 47 - 26, 7.5, False), P.TextSub, 7.5);
      BR := Rct(MR.Right - 26, MR.Top + 13, MR.Right - 4, MR.Top + 35);
      FillRoundRect(Canvas, BR.Left, BR.Top, 22, 22, 7,
        PickColor(IsHover(hkRemoveFile, Item.Index), P.Err, P.Bg));
      DrawCloseGlyph(Canvas, BR.Left + 11, BR.Top + 11, 3,
        PickColor(IsHover(hkRemoveFile, Item.Index), clWhite, P.TextSub));
      AddHit(hkRemoveFile, BR, Item.Index);
    end;
  end;

  // toolbar buttons
  R := FAttachFileBtnRect;
  FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 9,
    PickColor(IsHover(hkAttachFile, -1), MixColor(P.AccentSoft, P.Accent, 0.16), P.AccentSoft));
  StrokeRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 9,
    PickColor(IsHover(hkAttachFile, -1), P.Accent, P.AccentRing));
  DrawPlusGlyph(Canvas, R.Left + 17, R.Top + 16, 4, P.AccentInk);
  DrawTextAt(Canvas, R.Left + 29, R.Top + 8, '添加文件', P.AccentInk, 9, True);
  AddHit(hkAttachFile, R, -1);

  R := FAttachImageBtnRect;
  FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 9,
    PickColor(IsHover(hkAttachImage, -1), P.CardHover, P.Bg));
  StrokeRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 9, P.ChipBorder);
  DrawImageGlyph(Canvas, R.Left + 12, R.Top + 9, P.TextSub);
  DrawTextAt(Canvas, R.Left + 33, R.Top + 8, '图片', P.Text, 9);
  AddHit(hkAttachImage, R, -1);

  // shortcut hint between toolbar and send button
  TX := FAttachImageBtnRect.Right + 14;
  HintTxt := 'Enter 发送 · Shift+Enter 换行';
  if FFiles.Count > 0 then
    HintTxt := '已附 ' + IntToStr(FFiles.Count) + ' 个文件 · ' + HintTxt;
  if FSendBtnRect.Left - 12 - TX > 150 then
    DrawTextAt(Canvas, TX, FAttachFileBtnRect.Top + 9,
      EllipsizeToWidth(Canvas, HintTxt, FSendBtnRect.Left - 12 - TX, 8, False), P.TextFaint, 8);

  // send / stop button
  R := FSendBtnRect;
  if FStreaming then
  begin
    FillCircle(Canvas, R.Left, R.Top, 38,
      PickColor(IsHover(hkStop, -1), MixColor(P.ErrorBg, P.Err, 0.16), P.ErrorBg));
    StrokeRoundRect(Canvas, R.Left + 1, R.Top + 1, 36, 36, 18, P.ErrorBorder);
    FillRoundRect(Canvas, R.Left + 13, R.Top + 13, 12, 12, 3, P.Err);
    AddHit(hkStop, R, -1);
  end
  else
  begin
    CanSend := (Trim(MemoInput.Text) <> '') or (FImages.Count > 0) or (FFiles.Count > 0);
    if CanSend then
      FillCircle(Canvas, R.Left, R.Top, 38,
        PickColor(IsHover(hkSend, -1), P.AccentHover, P.Accent))
    else
      FillCircle(Canvas, R.Left, R.Top, 38, MixColor(P.Card, P.Text, 0.12));
    DrawArrowUpGlyph(Canvas, R.Left + 19, R.Top + 19,
      PickColor(CanSend, P.AccentText, P.TextFaint));
    AddHit(hkSend, R, -1);
  end;
end;

procedure TAgentChatForm.DrawModelMenu(W, H: Integer);
var
  P: TPalette;
  PanelW, PanelH, X, Y, I, RowY: Integer;
  R, RowR: TRect;
  Sub, Badge: string;
  Selected: Boolean;
begin
  P := FPal;
  PanelW := 344;
  X := FModelChipRect.Right - PanelW;
  if X < SIDEBAR_W + 8 then
    X := SIDEBAR_W + 8;
  if X + PanelW > W - 8 then
    X := W - 8 - PanelW;
  Y := 54;
  if Length(FModels) > 0 then
    PanelH := 46 + Length(FModels) * 46 + 10 + 44
  else
    PanelH := 46 + 54 + 10 + 44;
  if Y + PanelH > H - 20 then
    PanelH := Max(120, H - 20 - Y);

  R := Rct(X, Y, X + PanelW, Y + PanelH);
  FillRoundRect(Canvas, R.Left, R.Top + 4, PanelW, PanelH, 14, MixColor(P.Bg, P.Shadow, 0.5));
  FillRoundRect(Canvas, R.Left, R.Top, PanelW, PanelH, 14, P.Card);
  StrokeRoundRect(Canvas, R.Left, R.Top, PanelW, PanelH, 14, P.CardBorder);

  DrawTextAt(Canvas, R.Left + 16, R.Top + 13, '切换模型', P.TextFaint, 8.5, True);
  Sub := IntToStr(Length(FModels)) + ' 个可用';
  DrawTextAt(Canvas, R.Right - 16 - TextWidthOf(Canvas, Sub, 8, False), R.Top + 14, Sub, P.TextFaint, 8);

  RowY := R.Top + 40;
  Canvas.Clipping := True;
  Canvas.ClipRect := Rct(R.Left + 6, R.Top + 36, R.Right - 6, R.Bottom - 44);
  if Length(FModels) = 0 then
  begin
    RowR := Rct(R.Left + 8, RowY, R.Right - 8, RowY + 46);
    if IsHover(hkModelItem, -1) then
      FillRoundRect(Canvas, RowR.Left, RowR.Top, RowR.Right - RowR.Left, 44, 9, P.HoverItem);
    DrawTextAt(Canvas, RowR.Left + 12, RowR.Top + 7, '重新检测网关连接', P.Text, 9.5, True);
    DrawTextAt(Canvas, RowR.Left + 12, RowR.Top + 25, '没有缓存到模型列表，点击刷新', P.TextSub, 8);
    AddHit(hkModelItem, RowR, -1);
  end
  else
  begin
    for I := 0 to High(FModels) do
    begin
      if RowY + 46 > R.Bottom - 48 then
        Break;
      Selected := (FModel <> '') and (FModels[I].Id = FModel);
      RowR := Rct(R.Left + 8, RowY, R.Right - 8, RowY + 46);
      if IsHover(hkModelItem, I) then
        FillRoundRect(Canvas, RowR.Left, RowR.Top, RowR.Right - RowR.Left, 44, 9, P.HoverItem)
      else if Selected then
        FillRoundRect(Canvas, RowR.Left, RowR.Top, RowR.Right - RowR.Left, 44, 9, P.AccentSoft);
      if Selected then
        DrawCheckGlyph(Canvas, RowR.Left + 18, RowR.Top + 22, P.AccentInk);
      Sub := ShortModelId(FModels[I].Id);
      DrawTextAt(Canvas, RowR.Left + 34, RowR.Top + 7,
        EllipsizeToWidth(Canvas, Sub, PanelW - 110, 9.5, Selected), P.Text, 9.5, Selected);
      if FModels[I].Provider = 'local' then
        Badge := '本地模型'
      else
        Badge := FModels[I].Provider;
      if FModels[I].Vision then
        Badge := Badge + ' · 支持识图';
      DrawTextAt(Canvas, RowR.Left + 34, RowR.Top + 25,
        EllipsizeToWidth(Canvas, Badge, PanelW - 110, 7.5, False), P.TextSub, 7.5);
      if Selected then
        DrawTextAt(Canvas, RowR.Right - 42, RowR.Top + 15, '当前', P.AccentInk, 8, True);
      AddHit(hkModelItem, RowR, I);
      Inc(RowY, 46);
    end;
  end;
  Canvas.Clipping := False;

  // footer: refresh
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;
  Canvas.Pen.Color := P.CardBorder;
  Canvas.MoveTo(R.Left + 12, R.Bottom - 46);
  Canvas.LineTo(R.Right - 12, R.Bottom - 46);
  Canvas.Pen.Style := psClear;
  RowR := Rct(R.Left + 8, R.Bottom - 42, R.Right - 8, R.Bottom - 6);
  if IsHover(hkModelItem, -1) and (Length(FModels) > 0) then
    FillRoundRect(Canvas, RowR.Left, RowR.Top, RowR.Right - RowR.Left, 36, 9, P.HoverItem);
  DrawTextAt(Canvas, RowR.Left + 14, RowR.Top + 9, '刷新模型列表', P.AccentInk, 9);
  AddHit(hkModelItem, RowR, -1);
end;

procedure TAgentChatForm.DrawToast(W, H: Integer);
var
  P: TPalette;
  TW, BW, BH, X, Y: Integer;
  R: TRect;
  Txt: string;
begin
  if FToastText = '' then
    Exit;
  P := FPal;
  Txt := EllipsizeToWidth(Canvas, FToastText, Min(620, W - 120), 9, False);
  SetCanvasFont(Canvas, 9, False, False, P.OverlayText);
  TW := Canvas.TextWidth(Txt);
  BW := TW + 36;
  BH := 38;
  X := (W - BW) div 2;
  if X < 8 then
    X := 8;
  Y := FComposerTop - 12 - BH;
  if Y < TOPBAR_H + 8 then
    Y := TOPBAR_H + 8;
  R := Rct(X, Y, X + BW, Y + BH);
  FillRoundRect(Canvas, R.Left, R.Top + 2, BW, BH, 11, MixColor(P.Bg, P.Shadow, 0.55));
  FillRoundRect(Canvas, R.Left, R.Top, BW, BH, 11, P.OverlayBg);
  FillCircle(Canvas, R.Left + 12, R.Top + 15, 8, P.Accent);
  DrawTextAt(Canvas, R.Left + 24, R.Top + 10, Txt, P.OverlayText, 9);
end;

procedure TAgentChatForm.FormDropFilesEvt(Sender: TObject; const FileNames: array of String);
var
  Paths: TStringArray;
  I: Integer;
begin
  SetLength(Paths, Length(FileNames));
  for I := 0 to High(FileNames) do
    Paths[I] := FileNames[I];
  if Length(Paths) > 0 then
    AddPathsAsAttachments(Paths);
end;

procedure TAgentChatForm.AddPathsAsAttachments(const APaths: TStringArray);
var
  I, AddedFiles, AddedImages, Rejected: Integer;
  Path, Ext, Reason, Unsup, Msg: string;
  Img: TChatImage;
  F: TChatFile;
begin
  if FStreaming then
  begin
    ShowToast('正在生成回答，请先停止或等待完成');
    Exit;
  end;
  AddedFiles := 0;
  AddedImages := 0;
  Rejected := 0;
  Reason := '';
  Unsup := '';
  for I := 0 to High(APaths) do
  begin
    Path := Trim(APaths[I]);
    if Path = '' then
      Continue;
    if DirectoryExists(Path) then
    begin
      Inc(Rejected);
      if Reason = '' then
        Reason := '拖入的是文件夹，请选择具体文件';
      Continue;
    end;
    if not FileExists(Path) then
    begin
      Inc(Rejected);
      if Reason = '' then
        Reason := '找不到文件：' + ExtractFileName(Path);
      Continue;
    end;
    if IsImageFileName(Path) then
    begin
      if FImages.Count >= MAX_ATTACH_IMAGES then
      begin
        Inc(Rejected);
        if Reason = '' then
          Reason := '一次最多附加 ' + IntToStr(MAX_ATTACH_IMAGES) + ' 张图片';
        Continue;
      end;
      try
        Img := ImageFromFile(Path);
        FImages.Add(Img);
        Inc(AddedImages);
      except
        on E: Exception do
        begin
          Inc(Rejected);
          if Reason = '' then
            Reason := ExtractFileName(Path) + ' 无法读取：' + Copy(E.Message, 1, 36);
        end;
      end;
      Continue;
    end;
    if IsSupportedTextName(Path) then
    begin
      Ext := LowerCase(ExtractFileExt(Path));
      if FFiles.Count >= MAX_ATTACH_FILES then
      begin
        Inc(Rejected);
        if Reason = '' then
          Reason := '一次最多附加 ' + IntToStr(MAX_ATTACH_FILES) + ' 个文件';
        Continue;
      end;
      try
        F := ReadChatFile(Path);
        if FileAttachChars + Utf8Length(F.Content) > MAX_TOTAL_FILE_CHARS then
        begin
          F.Free;
          Inc(Rejected);
          if Reason = '' then
            Reason := '附件文本总量超过上限，请减少文件数量';
          Continue;
        end;
        FFiles.Add(F);
        Inc(AddedFiles);
      except
        on E: Exception do
        begin
          Inc(Rejected);
          if Reason = '' then
            Reason := E.Message;
        end;
      end;
      Continue;
    end;
    // unsupported type: collect up to four extension badges for one clear summary
    Inc(Rejected);
    Ext := LowerCase(ExtractFileExt(Path));
    if Ext = '' then
      Ext := '无扩展名';
    if Pos(Ext, Unsup) = 0 then
    begin
      if Unsup <> '' then
        Unsup := Unsup + '、';
      Unsup := Unsup + Ext;
    end;
    if Reason = '' then
      Reason := '不支持的文件类型：' + Ext + '（' + ExtractFileName(Path) + '）';
  end;

  // Keep lists/layout coherent even when nothing was accepted.
  UpdateComposerLayout;
  UpdatePlaceholder;
  FNeedChatLayout := True;
  Invalidate;
  MemoInput.SetFocus;

  if (AddedFiles = 0) and (AddedImages = 0) then
  begin
    if Rejected > 0 then
      ShowToast(Reason)
    else
      ShowToast('没有可添加的文件');
    Exit;
  end;
  Msg := '';
  if AddedFiles > 0 then
    Msg := '已添加 ' + IntToStr(AddedFiles) + ' 个文件';
  if AddedImages > 0 then
  begin
    if Msg <> '' then
      Msg := Msg + '、';
    Msg := Msg + IntToStr(AddedImages) + ' 张图片';
  end;
  if Rejected > 0 then
  begin
    if Unsup <> '' then
      Msg := Msg + '，已忽略 ' + IntToStr(Rejected) + ' 个不支持的文件（' + Unsup + '）'
    else
      Msg := Msg + '，已忽略 ' + IntToStr(Rejected) + ' 个（' + Reason + '）';
  end;
  if (AddedImages > 0) and (Length(FModels) > 0) and (not HasVision(FModel)) then
    Msg := Msg + '；当前模型不支持识图，发送前请切换视觉模型';
  ShowToast(Msg);
end;

procedure TAgentChatForm.DoAttachFiles;
var
  Paths: TStringArray;
  I: Integer;
begin
  if FStreaming then
  begin
    ShowToast('正在生成回答，请先停止或等待完成');
    Exit;
  end;
  OpenDialogFile.FileName := '';
  OpenDialogFile.Files.Clear;
  OpenDialogFile.Title := '添加文件到对话';
  if OpenDialogFile.Execute then
  begin
    SetLength(Paths, 0);
    if OpenDialogFile.Files.Count > 0 then
    begin
      SetLength(Paths, OpenDialogFile.Files.Count);
      for I := 0 to OpenDialogFile.Files.Count - 1 do
        Paths[I] := OpenDialogFile.Files[I];
    end
    else if OpenDialogFile.FileName <> '' then
    begin
      SetLength(Paths, 1);
      Paths[0] := OpenDialogFile.FileName;
    end;
    if Length(Paths) > 0 then
      AddPathsAsAttachments(Paths);
  end;
end;

procedure TAgentChatForm.DoAttachImages;
var
  Paths: TStringArray;
  I: Integer;
begin
  if FStreaming then
  begin
    ShowToast('正在生成回答，请先停止或等待完成');
    Exit;
  end;
  OpenDialogImage.FileName := '';
  OpenDialogImage.Files.Clear;
  OpenDialogImage.Title := '选择图片';
  if OpenDialogImage.Execute then
  begin
    SetLength(Paths, 0);
    if OpenDialogImage.Files.Count > 0 then
    begin
      SetLength(Paths, OpenDialogImage.Files.Count);
      for I := 0 to OpenDialogImage.Files.Count - 1 do
        Paths[I] := OpenDialogImage.Files[I];
    end
    else if OpenDialogImage.FileName <> '' then
    begin
      SetLength(Paths, 1);
      Paths[0] := OpenDialogImage.FileName;
    end;
    if Length(Paths) > 0 then
      AddPathsAsAttachments(Paths);
  end;
end;

procedure TAgentChatForm.DoPasteClipboardImage;
var
  Pic: TPicture;
  Img: TChatImage;
begin
  if FStreaming then
  begin
    ShowToast('正在生成回答，请先停止或等待完成');
    Exit;
  end;
  if FImages.Count >= MAX_ATTACH_IMAGES then
  begin
    ShowToast('最多附加 ' + IntToStr(MAX_ATTACH_IMAGES) + ' 张图片');
    Exit;
  end;
  if not Clipboard.HasFormat(CF_Picture) then
  begin
    ShowToast('剪贴板里没有图片');
    Exit;
  end;
  Pic := TPicture.Create;
  try
    try
      Pic.LoadFromClipboardFormat(CF_Picture);
      if (Pic.Graphic = nil) or Pic.Graphic.Empty then
      begin
        ShowToast('剪贴板里的图片无法读取');
        Exit;
      end;
      Img := ImageFromBitmap(Pic.Bitmap, '粘贴图片.png');
      FImages.Add(Img);
      UpdateComposerLayout;
      UpdatePlaceholder;
      Invalidate;
      MemoInput.SetFocus;
      if (Length(FModels) > 0) and (not HasVision(FModel)) then
        ShowToast('已添加剪贴板图片；当前模型不支持识图，发送前请切换视觉模型')
      else
        ShowToast('已添加剪贴板图片');
    except
      on E: Exception do
        ShowToast('剪贴板图片读取失败：' + Copy(E.Message, 1, 44));
    end;
  finally
    Pic.Free;
  end;
end;

procedure TAgentChatForm.RemoveImageAttachment(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FImages.Count) or FStreaming then
    Exit;
  TChatImage(FImages[AIndex]).Free;
  FImages.Delete(AIndex);
  UpdateComposerLayout;
  Invalidate;
end;

procedure TAgentChatForm.RemoveFileAttachment(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FFiles.Count) or FStreaming then
    Exit;
  TChatFile(FFiles[AIndex]).Free;
  FFiles.Delete(AIndex);
  UpdateComposerLayout;
  Invalidate;
end;

procedure TAgentChatForm.ClearAttachments;
var
  I: Integer;
begin
  for I := 0 to FImages.Count - 1 do
    TChatImage(FImages[I]).Free;
  FImages.Clear;
  for I := 0 to FFiles.Count - 1 do
    TChatFile(FFiles[I]).Free;
  FFiles.Clear;
  SetLength(FAttachLayout, 0);
  FAttachAreaH := 0;
end;

function TAgentChatForm.FileAttachChars: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FFiles.Count - 1 do
    Inc(Result, Utf8Length(TChatFile(FFiles[I]).Content));
end;

{ --------------------------------------------------------------------------- }
{ Session actions                                                             }
{ --------------------------------------------------------------------------- }

procedure TAgentChatForm.DoNewChat;
begin
  if FStreaming then
  begin
    ShowToast('正在生成回答，请先停止或等待完成');
    Exit;
  end;
  FCurrent := nil;
  FModelMenuOpen := False;
  FStickBottom := True;
  FSnapScroll := True;
  FUnseenAway := False;
  FScrollY := 0;
  FScrollTarget := 0;
  FScrollAnimating := False;
  FNeedChatLayout := True;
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
  FModelMenuOpen := False;
  FStickBottom := True;
  FSnapScroll := True;
  FUnseenAway := False;
  FNeedChatLayout := True;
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
    FSnapScroll := True;
  end;
  FSessions.Delete(AIndex);
  S.Free;
  if (FCurrent = nil) and (FSessions.Count > 0) and (AIndex = 0) then
  begin
    FCurrent := TChatSession(FSessions[0]);
    FNeedChatLayout := True;
    FSnapScroll := True;
  end;
  RebuildVisibleSessions;
  ShowToast('会话已删除');
  Invalidate;
end;

procedure TAgentChatForm.DoSuggestion(AIndex: Integer);
begin
  case AIndex of
    0:
      begin
        MemoInput.Text := '请逐段解释下面这段代码的作用，并指出潜在问题：';
        MemoInput.SetFocus;
        MemoInput.SelStart := Length(MemoInput.Text);
        UpdatePlaceholder;
        UpdateComposerLayout;
        Invalidate;
      end;
    1: DoAttachFiles;
    2: DoAttachImages;
    3: DoOpenModelCenter;
  end;
end;

{ --------------------------------------------------------------------------- }
{ Sending / streaming                                                         }
{ --------------------------------------------------------------------------- }

procedure TAgentChatForm.DoSend;
var
  Prompt: string;
  S: TChatSession;
  Msg: TChatMessage;
  FirstName: string;
begin
  if FStreaming then
    Exit;
  if FBootRunning then
  begin
    ShowToast('正在自动准备运行环境，请稍候再发送');
    Exit;
  end;
  Prompt := Trim(MemoInput.Text);
  if (Prompt = '') and (FImages.Count = 0) and (FFiles.Count = 0) then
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
  if (FImages.Count > 0) and (Length(FModels) > 0) and (not HasVision(FModel)) then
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
  while FImages.Count > 0 do
  begin
    Msg.AddImage(TChatImage(FImages[0]));
    FImages.Delete(0);
  end;
  while FFiles.Count > 0 do
  begin
    Msg.AddFile(TChatFile(FFiles[0]));
    FFiles.Delete(0);
  end;
  SetLength(FAttachLayout, 0);
  FAttachAreaH := 0;
  FirstName := '';
  if Msg.FileCount > 0 then
    FirstName := Msg.Files[0].Name;
  if (FCurrent.Title = '新对话') or (FCurrent.MessageCount = 1) then
    FCurrent.Title := MakeSessionTitleEx(Prompt, Msg.ImageCount > 0, Msg.FileCount > 0, FirstName);
  SaveSession(FCurrent);
  RebuildVisibleSessions;

  MemoInput.Clear;
  FModelMenuOpen := False;
  FStickBottom := True;
  FUnseenAway := False;
  FSnapScroll := False;
  UpdatePlaceholder;
  UpdateComposerLayout;
  StartAssistantReply;
end;

procedure TAgentChatForm.StartAssistantReply;
var
  Body: string;
begin
  if FCurrent = nil then
    Exit;
  FStreamMsg := FCurrent.AddMessage(crAssistant);
  FStreamMsg.Model := FModel;
  FStreaming := True;
  FModelMenuOpen := False;
  FStickBottom := True;
  FUnseenAway := False;
  FAnimTick := 0;
  TimerAnim.Enabled := True;
  FNeedChatLayout := True;

  Body := BuildChatRequestJSON(FCurrent, FSettings.SystemPrompt, FModel, FSettings.HistoryLimit,
    True, FSettings.AgentMode, 8);
  FRequest := TChatRequest.Create(ChatEndpoint(FSettings.BaseURL), FSettings.ApiKey, Body,
    FSettings.TimeoutSec, @HandleRequestDelta, @HandleRequestDone);
  FRequest.Start;
  Invalidate;
end;

procedure TAgentChatForm.DoRegenerateLast;
var
  Last, PrevUser: TChatMessage;
  I: Integer;
begin
  if FStreaming or (FCurrent = nil) or (FCurrent.MessageCount = 0) then
    Exit;
  Last := FCurrent.Messages[FCurrent.MessageCount - 1];
  if Last.Role <> crAssistant then
    Exit;
  if (FConnState = csOffline) and (not FDemoMode) then
  begin
    ShowToast('网关未连接，无法重新生成');
    Exit;
  end;
  if FModel = '' then
  begin
    RefreshModels(False);
    if FModel = '' then
    begin
      ShowToast('没有可用模型');
      Exit;
    end;
  end;
  PrevUser := nil;
  for I := FCurrent.MessageCount - 2 downto 0 do
    if FCurrent.Messages[I].Role = crUser then
    begin
      PrevUser := FCurrent.Messages[I];
      Break;
    end;
  if (PrevUser <> nil) and (PrevUser.ImageCount > 0) and (Length(FModels) > 0) and
    (not HasVision(FModel)) then
  begin
    ShowToast('当前模型不支持识图，请先切换到带“识图”标记的模型');
    Exit;
  end;
  FCurrent.RemoveMessage(FCurrent.MessageCount - 1);
  SaveSession(FCurrent);
  FStickBottom := True;
  FSnapScroll := False;
  FNeedChatLayout := True;
  StartAssistantReply;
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
    if not FStickBottom then
      FUnseenAway := True;
    TimerAnim.Enabled := True;
    Invalidate;
  end;
end;

procedure TAgentChatForm.HandleRequestDone(const AFullText, AError: string; ACancelled: Boolean);
begin
  FStreaming := False;
  FRequest := nil;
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
  FStreamMsg := nil;
  if FCurrent <> nil then
    SaveSession(FCurrent);
  FNeedChatLayout := True;
  if FStickBottom then
    FSnapScroll := False;
  TimerAnim.Enabled := True;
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

procedure TAgentChatForm.CopyCode(const ACode: string);
begin
  Clipboard.AsText := ACode;
  ShowToast('已复制代码块');
end;

{ --------------------------------------------------------------------------- }
{ Models / settings / bootstrap (same runtime contract as v2.0)              }
{ --------------------------------------------------------------------------- }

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
  for I := 0 to High(FModels) do
    if (Pos('local/', FModels[I].Id) = 1) and FModels[I].Vision then
      Exit(FModels[I].Id);
  for I := 0 to High(FModels) do
    if Pos('local/', FModels[I].Id) = 1 then
      Exit(FModels[I].Id);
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
    ShowToast('已切换模型：' + ShortModelId(FModels[AIndex].Id) + '（支持识图）')
  else
    ShowToast('已切换模型：' + ShortModelId(FModels[AIndex].Id) + '（纯文本）');
end;

{ --------------------------------------------------------------------------- }
{ Demo data / screenshot                                                      }
{ --------------------------------------------------------------------------- }

function TAgentChatForm.MakeDemoImage: TChatImage;
var
  PNG: TPortableNetworkGraphic;
  MS: TMemoryStream;
  Data: TBytes;
begin
  PNG := TPortableNetworkGraphic.Create;
  MS := TMemoryStream.Create;
  try
    PNG.SetSize(480, 280);
    PNG.Canvas.Brush.Color := RGBToColor(246, 245, 241);
    PNG.Canvas.FillRect(0, 0, 480, 280);
    PNG.Canvas.Brush.Color := RGBToColor(15, 118, 110);
    PNG.Canvas.FillRect(0, 0, 480, 48);
    PNG.Canvas.Font.Name := 'Microsoft YaHei UI';
    PNG.Canvas.Font.Height := -18;
    PNG.Canvas.Font.Color := clWhite;
    PNG.Canvas.TextOut(18, 12, 'Z-AgentChat · 网关链路示意');
    // three boxes
    PNG.Canvas.Brush.Color := clWhite;
    PNG.Canvas.Pen.Color := RGBToColor(200, 212, 209);
    PNG.Canvas.Pen.Width := 2;
    PNG.Canvas.RoundRect(18, 92, 146, 196, 12, 12);
    PNG.Canvas.RoundRect(176, 92, 304, 196, 12, 12);
    PNG.Canvas.RoundRect(334, 92, 462, 196, 12, 12);
    PNG.Canvas.Font.Height := -16;
    PNG.Canvas.Font.Color := RGBToColor(30, 36, 39);
    PNG.Canvas.TextOut(34, 118, '桌面客户端');
    PNG.Canvas.TextOut(196, 112, 'Z-AgentHub');
    PNG.Canvas.TextOut(198, 136, '网关');
    PNG.Canvas.TextOut(348, 118, '本地 / 云端');
    PNG.Canvas.Font.Height := -13;
    PNG.Canvas.Font.Color := RGBToColor(94, 104, 109);
    PNG.Canvas.TextOut(38, 146, 'Lazarus · LCL');
    PNG.Canvas.TextOut(382, 146, 'GGUF · API');
    // arrows
    PNG.Canvas.Pen.Color := RGBToColor(15, 118, 110);
    PNG.Canvas.Pen.Width := 3;
    PNG.Canvas.Line(148, 144, 172, 144);
    PNG.Canvas.Line(306, 144, 330, 144);
    PNG.Canvas.Brush.Color := RGBToColor(15, 118, 110);
    PNG.Canvas.Line(172, 144, 164, 139);
    PNG.Canvas.Line(172, 144, 164, 149);
    PNG.Canvas.Line(330, 144, 322, 139);
    PNG.Canvas.Line(330, 144, 322, 149);
    PNG.Canvas.Font.Height := -14;
    PNG.Canvas.Font.Color := RGBToColor(94, 104, 109);
    PNG.Canvas.TextOut(142, 226, '拖入代码文件 · 粘贴截图 · 流式回答');
    PNG.SaveToStream(MS);
    SetLength(Data, MS.Size);
    if MS.Size > 0 then
      Move(MS.Memory^, Data[0], MS.Size);
    Result := TChatImage.Create('image/png', 'gateway_demo.png', DataURLFromBytes('image/png', Data));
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
  F: TChatFile;
begin
  FSessions.Clear;
  S := TChatSession.Create;
  S.Title := 'Z-AgentHub 网关接入说明';
  S.CreatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 86400);
  S.UpdatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 86400);
  M := S.AddMessage(crUser); M.Text := '网关地址是什么？'; M.TimeText := '09:12';
  M := S.AddMessage(crAssistant); M.Text := '默认走本机中转网关 http://127.0.0.1:19100，内置运行时会自动拉起它。'; M.TimeText := '09:12';
  FSessions.Add(S);
  S := TChatSession.Create;
  S.Title := 'Pascal 代码风格检查';
  S.CreatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 172800);
  S.UpdatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 172800);
  M := S.AddMessage(crUser); M.Text := '帮我看看这段 Pascal 代码'; M.TimeText := '昨天';
  M := S.AddMessage(crAssistant); M.Text := '整体没问题，建议把全局变量收进类里。'; M.TimeText := '昨天';
  FSessions.Add(S);
  S := TChatSession.Create;
  S.Title := '周报要点整理';
  S.CreatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 200000);
  S.UpdatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 200000);
  M := S.AddMessage(crUser); M.Text := '把这几条工作整理成周报'; M.TimeText := '周二';
  M := S.AddMessage(crAssistant); M.Text := '好的，已按完成项、进行中、风险点整理。'; M.TimeText := '周二';
  FSessions.Add(S);
  S := TChatSession.Create;
  S.Title := '中英互译小练习';
  S.CreatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 300000);
  S.UpdatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 300000);
  M := S.AddMessage(crUser); M.Text := '翻译：practice makes perfect'; M.TimeText := '周一';
  M := S.AddMessage(crAssistant); M.Text := '熟能生巧。'; M.TimeText := '周一';
  FSessions.Add(S);

  Demo := TChatSession.Create;
  Demo.Title := '文件与截图分析';
  Demo.CreatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 60);
  Demo.UpdatedAt := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - 1);

  M := Demo.AddMessage(crUser);
  M.TimeText := FormatDateTime('hh:nn', Now - 6);
  M.Text := '帮我读一下 sample.py，并解释这张架构图里的网关链路。';
  M.AddImage(MakeDemoImage);
  F := TChatFile.Create('sample.py', '.py', 'python',
    'import requests' + #10 + 'resp = requests.post(url, json=payload, stream=True)' + #10 +
    'for line in resp.iter_lines():' + #10 + '    print(line.decode())', 164, False);
  M.AddFile(F);

  M := Demo.AddMessage(crAssistant);
  M.TimeText := FormatDateTime('hh:nn', Now - 5);
  M.Model := 'local/qwen3-vl-4b-instruct';
  M.Text := '图里是「客户端 → Z-AgentHub 网关 → 本地/云端模型」三段链路，sample.py 读流如下：' + #10 + #10 +
    '- 桌面端只说 OpenAI 兼容协议，换模型不用改代码' + #10 +
    '- 文件随问题注入上下文，图片以 data URL 发给视觉模型' + #10 + #10 +
    '```python' + #10 +
    'resp = requests.post(url, json=payload, stream=True)' + #10 +
    'for line in resp.iter_lines():' + #10 +
    '    if line.startswith(b"data: "): print(line[6:].decode())' + #10 +
    '```' + #10 +
    '继续拖入代码文件或粘贴截图，我会接着读。';

  FSessions.Insert(0, Demo);
  FCurrent := Demo;
  FStickBottom := True;
  FSnapScroll := True;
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