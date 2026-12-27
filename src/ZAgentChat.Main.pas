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
  ZAgentChat.Runtime, ZAgentChat.ModelCenter, ZAgentChat.Files, ZAgentChat.Rag,
  ZAgentChat.Search, ZAgentChat.SearchConfigForm, ZAgentChat.Voice,
  ZAgentChat.VoiceConfigForm, Windows, ShellApi;

type
  TConnState = (csUnknown, csOnline, csOffline);

  THitKind = (hkNone, hkNewChat, hkSession, hkSessionDelete, hkTheme, hkSettings,
    hkModelChip, hkModelItem, hkSend, hkStop, hkAttachFile, hkAttachImage,
    hkRemoveImage, hkRemoveFile, hkSuggestion, hkScrollTrack, hkScrollBottom,
    hkCopyAnswer, hkCopyCode, hkModelCenter, hkAgentChip, hkRetry,
    hkRegenerate, hkRetryBoot, hkNavChat, hkNavKnowledge, hkRagToggle, hkCommand,
    hkRagSearch, hkRagImport, hkRagDocDelete, hkRagSample, hkRagRefresh,
    hkRagHit, hkCmdItem, hkCmdClose, hkNavSearch, hkSearchChip, hkSearchBadge,
    hkSpeakToggle, hkAsrToggle);

  TWorkMode = (wmChat, wmKnowledge);

  TCommandEntry = record
    Kind: Integer;
    Index: Integer;
    Title: string;
    Sub: string;
    Shortcut: string;
  end;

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
    EdRagQuery: TEdit;
    EdCommand: TEdit;
    OpenDialogImage: TOpenDialog;
    OpenDialogFile: TOpenDialog;
    OpenDialogRag: TOpenDialog;
    TimerAnim: TTimer;
    TimerToast: TTimer;
    TimerConnect: TTimer;
    TimerVoice: TTimer;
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
    procedure EdRagQueryChange(Sender: TObject);
    procedure EdRagQueryEnter(Sender: TObject);
    procedure EdRagQueryExit(Sender: TObject);
    procedure EdRagQueryKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure EdCommandChange(Sender: TObject);
    procedure EdCommandEnter(Sender: TObject);
    procedure EdCommandExit(Sender: TObject);
    procedure EdCommandKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure TimerAnimTimer(Sender: TObject);
    procedure TimerToastTimer(Sender: TObject);
    procedure TimerConnectTimer(Sender: TObject);
    procedure TimerVoiceTimer(Sender: TObject);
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
    FNavChatRect: TRect;
    FNavKnowledgeRect: TRect;
    FNavSearchRect: TRect;
    FNavModelRect: TRect;
    FNavSettingsRect: TRect;
    FRagToggleRect: TRect;
    FSearchChipRect: TRect;
    FCommandBtnRect: TRect;
    FCommandRect: TRect;
    FCommandEditRect: TRect;
    FRagSearchCard: TRect;
    FRagSearchBtnRect: TRect;
    FRagQueryEditRect: TRect;
    FRagImportBtnRect: TRect;
    FRagRefreshRect: TRect;
    FRagResultsTop: Integer;
    FInputLines: Integer;
    FNeedChatLayout: Boolean;
    FMemoFocused: Boolean;
    FSearchFocused: Boolean;
    FShotPath: string;
    FDemoMode: Boolean;
    FDemoEmpty: Boolean;
    FDemoKnowledge: Boolean;
    FDemoCommand: Boolean;
    FDemoVoice: Boolean;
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
    { v3 workspace / knowledge / command palette state }
    FWorkMode: TWorkMode;
    FRagAuto: Boolean;
    FRagStatus: TRagStatus;
    FRagDocs: TRagDocs;
    FRagStatusLoaded: Boolean;
    FRagQuery: string;
    FRagSearchResult: TRagSearchResult;
    FRagSearchBusy: Boolean;
    FRagSearchFocused: Boolean;
    FRagManageJob: TRagJobThread;
    FRagSearchJob: TRagJobThread;
    FRagChatJob: TRagJobThread;
    FRagStatusJob: TRagJobThread;
    FRagBusyText: string;
    FRagScroll: Integer;
    FDocScroll: Integer;
    FRagContentH: Integer;
    FRagIngestQueue: TStringArray;
    FRagIngestDone: Integer;
    FRagIngestFailed: Integer;
    FRagImportSummary: string;
    FRagLastError: string;
    FRagLoadedOnce: Boolean;
    FPendingRagMsg: TChatMessage;
    FCommandOpen: Boolean;
    FCommandQuery: string;
    FCommandSel: Integer;
    FCommandItems: array of TCommandEntry;
    FCommandHover: Integer;
    { v3.1 ZSearch Studio bridge state }
    FSearchExePath: string;
    FSearchJob: TSearchJobThread;
    FPendingSearchMsg: TChatMessage;
    FSearchMsg: TChatMessage;
    FPrefill: string;
    FSearchNoExeHinted: Boolean;
    { v3.4 Z Speech Studio bridge state }
    FSpeakBtnRect: TRect;
    FAsrBtnRect: TRect;
    FVoiceSpeaker: TVoiceSpeaker;
    FVoiceAsr: TVoiceAsrListener;
    FSpeakBuffer: string;
    FSpeakCodeFence: Boolean;
    FAsrOnline: Boolean;
    FAsrStateKnown: Boolean;
    FAsrLastErr: string;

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
    procedure DrawRail(W, H: Integer);
    procedure DrawSidebarStatusCard;
    procedure DrawKnowledgeSidebar(W, H: Integer);
    procedure DrawKnowledgeArea(W, H: Integer);
    procedure DrawCommandPalette(W, H: Integer);
    procedure DrawMessages(ViewLeft, ViewRight, ViewTop, ViewBottom: Integer);
    procedure DrawComposer(W, H: Integer);
    procedure DrawModelMenu(W, H: Integer);
    procedure DrawToast(W, H: Integer);
    procedure DrawRunRow(const ARuns: TRunArray; X, Y: Integer; APoints: Double;
      AColor, ACodeColor, ACodeBg: TColor);
    procedure DrawThumb(const APic: TPicture; const AR: TRect; ARadius: Integer; ABg: TColor);

    { actions }
    procedure SwitchWorkMode(AMode: TWorkMode);
    procedure UpdateRagEditBounds;
    procedure StartRagRefresh;
    procedure StartRagSearch(const AQuery: string);
    procedure StartRagIngestPaths(const APaths: TStringArray);
    procedure StartNextRagIngest;
    procedure StartRagDelete(const ADocId: string);
    procedure OnRagManageDone(AJob: TRagJobThread);
    procedure OnRagStatusDone(AJob: TRagJobThread);
    procedure StartRagDocsLoad;
    procedure OnRagSearchDone(AJob: TRagJobThread);
    procedure OnRagChatDone(AJob: TRagJobThread);
    procedure TryStartSearchForMsg(AMsg: TChatMessage);
    procedure OnSearchJobDone(AJob: TSearchJobThread);
    procedure StartNextAssistantAfterSearch;
    function SearchHistoryHint: string;
    procedure DoOpenSearchConfig;
    procedure DoOpenZSearchForCurrent;
    procedure DoOpenVoiceConfig;
    procedure ApplyVoiceSettings;
    procedure DoToggleSpeak;
    procedure DoToggleAsr;
    procedure StartAsrListener;
    procedure StopAsrListener;
    procedure PumpVoiceEvents;
    procedure SpeakAssistantDelta(const ADelta: string);
    procedure FlushSpeakBuffer(AFlush: Boolean);
    procedure AppendAsrText(const AText: string);
    procedure DoRagSearch;
    procedure DoRagImport;
    procedure DoRagRefresh;
    procedure DoRagSample(AIndex: Integer);
    procedure DoRagDeleteDoc(AIndex: Integer);
    procedure DoToggleRagAuto;
    procedure OpenCommandPalette;
    procedure CloseCommandPalette;
    procedure RebuildCommandItems;
    procedure MoveCommandSelection(ADelta: Integer);
    procedure ExecuteCommandItem(AIndex: Integer);
    procedure DoCommand();
    procedure BuildDemoRag;
    procedure ApplyIcon;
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
  RAIL_W = 70;
  SIDEBAR_W = 272;
  LEFT_W = RAIL_W + SIDEBAR_W;
  TOPBAR_H = 68;
  SCROLLBAR_W = 12;
  CHAT_MAX_W = 900;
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

function ExtractPrefillParam: string;
var
  I: Integer;
  P: string;
begin
  Result := '';
  for I := 1 to ParamCount do
  begin
    P := ParamStr(I);
    if Copy(P, 1, 10) = '--prefill=' then
      Exit(Trim(Copy(P, 11, MaxInt)));
    if (P = '--prefill') and (I < ParamCount) then
      Exit(Trim(ParamStr(I + 1)));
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

procedure DrawMicGlyph(ACanvas: TCanvas; CX, CY: Integer; AColor: TColor);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 1;
  ACanvas.Pen.Color := AColor;
  ACanvas.Brush.Style := bsClear;
  ACanvas.RoundRect(CX - 4, CY - 8, CX + 4, CY + 2, 6, 6);
  ACanvas.MoveTo(CX - 7, CY - 1);
  ACanvas.LineTo(CX - 7, CY + 2);
  ACanvas.LineTo(CX - 4, CY + 6);
  ACanvas.LineTo(CX + 4, CY + 6);
  ACanvas.LineTo(CX + 7, CY + 2);
  ACanvas.LineTo(CX + 7, CY - 1);
  ACanvas.MoveTo(CX, CY + 6);
  ACanvas.LineTo(CX, CY + 10);
  ACanvas.MoveTo(CX - 4, CY + 10);
  ACanvas.LineTo(CX + 4, CY + 10);
  ACanvas.Pen.Style := psClear;
end;

procedure DrawSpeakerGlyph(ACanvas: TCanvas; CX, CY: Integer; AColor: TColor);
var
  Pts: array[0..5] of TPoint;
begin
  ACanvas.Pen.Style := psClear;
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := AColor;
  Pts[0].X := CX - 8; Pts[0].Y := CY - 2;
  Pts[1].X := CX - 4; Pts[1].Y := CY - 2;
  Pts[2].X := CX + 1; Pts[2].Y := CY - 7;
  Pts[3].X := CX + 1; Pts[3].Y := CY + 7;
  Pts[4].X := CX - 4; Pts[4].Y := CY + 2;
  Pts[5].X := CX - 8; Pts[5].Y := CY + 2;
  ACanvas.Polygon(Pts);
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 1;
  ACanvas.Pen.Color := AColor;
  ACanvas.Brush.Style := bsClear;
  ACanvas.MoveTo(CX + 4, CY - 3);
  ACanvas.LineTo(CX + 6, CY);
  ACanvas.LineTo(CX + 4, CY + 3);
  ACanvas.MoveTo(CX + 7, CY - 6);
  ACanvas.LineTo(CX + 9, CY);
  ACanvas.LineTo(CX + 7, CY + 6);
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


function RailEmber(APal: TPalette): TColor;
begin
  Result := RGBToColor(129, 140, 248); // Flux indigo 400 on midnight rail
end;

procedure DrawBrandGlyph(ACanvas: TCanvas; X, Y, ASize: Integer; APal: TPalette);
var
  S, R, T: Integer;
begin
  S := ASize;
  R := Max(6, S div 4);
  T := Max(3, S div 8);
  FillRoundRect(ACanvas, X, Y, S, S, R, APal.Accent);
  // folded ribbon Z mark, matched to the application icon
  FillRoundRect(ACanvas, X + S * 22 div 100, Y + S * 27 div 100, S * 56 div 100, T, T div 2,
    APal.AccentText);
  FillRoundRect(ACanvas, X + S * 22 div 100, Y + S * 64 div 100, S * 56 div 100, T, T div 2,
    APal.AccentText);
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := T;
  ACanvas.Pen.Color := APal.AccentText;
  ACanvas.MoveTo(X + S * 70 div 100, Y + S * 34 div 100);
  ACanvas.LineTo(X + S * 30 div 100, Y + S * 66 div 100);
  ACanvas.Pen.Style := psClear;
end;

procedure DrawChatGlyph(ACanvas: TCanvas; CX, CY: Integer; AColor: TColor);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 2;
  ACanvas.Pen.Color := AColor;
  ACanvas.Brush.Style := bsClear;
  ACanvas.RoundRect(CX - 9, CY - 8, CX + 9, CY + 5, 8, 8);
  ACanvas.MoveTo(CX - 5, CY + 4);
  ACanvas.LineTo(CX - 7, CY + 9);
  ACanvas.LineTo(CX - 1, CY + 5);
  ACanvas.Pen.Style := psClear;
  ACanvas.Pen.Width := 2;
  ACanvas.Pen.Color := AColor;
  ACanvas.MoveTo(CX - 4, CY - 1);
  ACanvas.LineTo(CX - 3, CY - 1);
  ACanvas.MoveTo(CX, CY - 1);
  ACanvas.LineTo(CX + 1, CY - 1);
  ACanvas.MoveTo(CX + 4, CY - 1);
  ACanvas.LineTo(CX + 5, CY - 1);
  ACanvas.Pen.Style := psClear;
end;

procedure DrawBookGlyph(ACanvas: TCanvas; CX, CY: Integer; AColor: TColor);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 2;
  ACanvas.Pen.Color := AColor;
  ACanvas.Brush.Style := bsClear;
  ACanvas.MoveTo(CX - 8, CY - 8);
  ACanvas.LineTo(CX + 1, CY - 8);
  ACanvas.LineTo(CX + 8, CY - 4);
  ACanvas.LineTo(CX + 8, CY + 8);
  ACanvas.LineTo(CX - 8, CY + 8);
  ACanvas.LineTo(CX - 8, CY - 8);
  ACanvas.MoveTo(CX - 3, CY - 1);
  ACanvas.LineTo(CX + 4, CY - 1);
  ACanvas.MoveTo(CX - 3, CY + 3);
  ACanvas.LineTo(CX + 4, CY + 3);
  ACanvas.Pen.Style := psClear;
end;

procedure DrawModelGlyph(ACanvas: TCanvas; CX, CY: Integer; AColor: TColor);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 1;
  ACanvas.Pen.Color := AColor;
  ACanvas.Brush.Style := bsClear;
  ACanvas.Rectangle(CX - 5, CY - 5, CX + 5, CY + 5);
  ACanvas.Rectangle(CX - 2, CY - 2, CX + 2, CY + 2);
  ACanvas.Pen.Style := psClear;
  ACanvas.Pen.Width := 2;
  ACanvas.Pen.Color := AColor;
  ACanvas.MoveTo(CX - 8, CY - 3); ACanvas.LineTo(CX - 5, CY - 3);
  ACanvas.MoveTo(CX - 8, CY + 3); ACanvas.LineTo(CX - 5, CY + 3);
  ACanvas.MoveTo(CX + 5, CY - 3); ACanvas.LineTo(CX + 8, CY - 3);
  ACanvas.MoveTo(CX + 5, CY + 3); ACanvas.LineTo(CX + 8, CY + 3);
  ACanvas.MoveTo(CX - 3, CY - 8); ACanvas.LineTo(CX - 3, CY - 5);
  ACanvas.MoveTo(CX + 3, CY - 8); ACanvas.LineTo(CX + 3, CY - 5);
  ACanvas.MoveTo(CX - 3, CY + 5); ACanvas.LineTo(CX - 3, CY + 8);
  ACanvas.MoveTo(CX + 3, CY + 5); ACanvas.LineTo(CX + 3, CY + 8);
  ACanvas.Pen.Style := psClear;
end;

procedure DrawArrowRightGlyph(ACanvas: TCanvas; CX, CY: Integer; AColor: TColor);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 2;
  ACanvas.Pen.Color := AColor;
  ACanvas.MoveTo(CX - 6, CY);
  ACanvas.LineTo(CX + 6, CY);
  ACanvas.MoveTo(CX + 1, CY - 5);
  ACanvas.LineTo(CX + 6, CY);
  ACanvas.LineTo(CX + 1, CY + 5);
  ACanvas.Pen.Style := psClear;
end;

procedure DrawArrowDownGlyph(ACanvas: TCanvas; CX, CY: Integer; AColor: TColor);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 2;
  ACanvas.Pen.Color := AColor;
  ACanvas.MoveTo(CX, CY - 6);
  ACanvas.LineTo(CX, CY + 6);
  ACanvas.MoveTo(CX - 5, CY + 1);
  ACanvas.LineTo(CX, CY + 6);
  ACanvas.LineTo(CX + 5, CY + 1);
  ACanvas.Pen.Style := psClear;
end;

procedure DrawTrashGlyph(ACanvas: TCanvas; CX, CY: Integer; AColor: TColor);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 1;
  ACanvas.Pen.Color := AColor;
  ACanvas.Brush.Style := bsClear;
  ACanvas.Rectangle(CX - 4, CY - 3, CX + 4, CY + 6);
  ACanvas.MoveTo(CX - 6, CY - 3);
  ACanvas.LineTo(CX + 6, CY - 3);
  ACanvas.MoveTo(CX - 2, CY - 6);
  ACanvas.LineTo(CX + 2, CY - 6);
  ACanvas.Pen.Style := psClear;
  ACanvas.Brush.Style := bsSolid;
end;

procedure DrawSparkGlyph(ACanvas: TCanvas; CX, CY: Integer; AColor: TColor);
begin
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 2;
  ACanvas.Pen.Color := AColor;
  ACanvas.MoveTo(CX, CY - 8);
  ACanvas.LineTo(CX, CY + 8);
  ACanvas.MoveTo(CX - 8, CY);
  ACanvas.LineTo(CX + 8, CY);
  ACanvas.MoveTo(CX - 5, CY - 5);
  ACanvas.LineTo(CX + 5, CY + 5);
  ACanvas.MoveTo(CX + 5, CY - 5);
  ACanvas.LineTo(CX - 5, CY + 5);
  ACanvas.Pen.Style := psClear;
end;


{ --------------------------------------------------------------------------- }
{ Form lifecycle                                                              }
{ --------------------------------------------------------------------------- }

function IfStrNonEmpty(const AValue, AFallback: string): string;
begin
  if Trim(AValue) <> '' then
    Result := AValue
  else
    Result := AFallback;
end;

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
  FWorkMode := wmChat;
  FRagAuto := True;
  FRagStatusLoaded := False;
  FRagStatus := Default(TRagStatus);
  FRagSearchResult := Default(TRagSearchResult);
  FRagQuery := '';
  FRagSearchBusy := False;
  FRagManageJob := nil;
  FRagSearchJob := nil;
  FRagChatJob := nil;
  FPendingRagMsg := nil;
  FRagScroll := 0;
  FDocScroll := 0;
  FRagContentH := 0;
  FRagIngestDone := 0;
  FRagIngestFailed := 0;
  FRagLoadedOnce := False;
  FSearchExePath := LocateZSearchExe(FSettings.SearchExe);
  FSearchJob := nil;
  FPendingSearchMsg := nil;
  FSearchMsg := nil;
  FPrefill := ExtractPrefillParam;
  FSearchNoExeHinted := False;
  FSpeakBuffer := '';
  FSpeakCodeFence := False;
  FAsrOnline := False;
  FAsrStateKnown := False;
  FAsrLastErr := '';
  FVoiceAsr := nil;
  FVoiceSpeaker := TVoiceSpeaker.Create(FSettings.TtsURL, FSettings.TtsVoice,
    FSettings.TtsEngine, FSettings.TtsSpeed);
  FCommandOpen := False;
  FCommandQuery := '';
  FCommandSel := 0;
  FCommandHover := -1;
  SetLength(FRagIngestQueue, 0);

  if FSettings.Theme = 'dark' then
    FTheme := tkDark
  else
    FTheme := tkLight;
  FPal := GetThemePalette(FTheme);
  ApplyIcon;

  FShotPath := ExtractDemoShotPath;
  FDemoMode := FShotPath <> '';
  FDemoEmpty := FDemoMode and HasFlagParam('--demo-empty');
  FDemoKnowledge := FDemoMode and HasFlagParam('--demo-kb');
  FDemoCommand := FDemoMode and HasFlagParam('--demo-cmd');
  FDemoVoice := FDemoMode and HasFlagParam('--demo-voice');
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
    if FDemoKnowledge then
    begin
      FWorkMode := wmKnowledge;
      BuildDemoRag;
    end;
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
  EdRagQuery.Font.Name := UiFontName;
  EdRagQuery.Font.Height := FontPx(11.5);
  EdRagQuery.Font.Color := FPal.Text;
  EdRagQuery.Color := FPal.Card;
  EdRagQuery.TextHint := '输入问题，检索本地知识库…';
  EdRagQuery.Visible := False;
  EdCommand.Font.Name := UiFontName;
  EdCommand.Font.Height := FontPx(11);
  EdCommand.Font.Color := FPal.Text;
  EdCommand.Color := FPal.Card;
  EdCommand.TextHint := '输入命令或会话名称…';
  EdCommand.Visible := False;
  MemoInput.SendToBack;
  LblPlaceholder.BringToFront;
  LblSearchHint.Visible := False;
  EditSearch.TextHint := '搜索会话…';
  OpenDialogFile.Filter := SupportedFileDialogFilter;
  FRagAuto := FSettings.RagAuto;
  RebuildVisibleSessions;
  UpdateChromeLayout;
  UpdateComposerLayout;
  EdRagQuery.Visible := FWorkMode = wmKnowledge;
  if FWorkMode = wmKnowledge then
    EdRagQuery.BringToFront;
  if FDemoCommand then
  begin
    FCommandOpen := True;
    RebuildCommandItems;
    EdCommand.Visible := True;
    EdCommand.BringToFront;
  end;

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
  if FRagManageJob <> nil then
    FRagManageJob.OnDone := nil;
  if FRagSearchJob <> nil then
    FRagSearchJob.OnDone := nil;
  if FRagChatJob <> nil then
    FRagChatJob.OnDone := nil;
  if FRagStatusJob <> nil then
    FRagStatusJob.OnDone := nil;
  if FSearchJob <> nil then
  begin
    FSearchJob.OnDone := nil;
    FSearchJob.RequestCancel;
  end;
  if FVoiceAsr <> nil then
  begin
    FVoiceAsr.Terminate;
    FVoiceAsr.WaitFor;
    FreeAndNil(FVoiceAsr);
  end;
  if FVoiceSpeaker <> nil then
    FreeAndNil(FVoiceSpeaker);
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
  if EdRagQuery.HandleAllocated then
    DragAcceptFiles(EdRagQuery.Handle, True);
  if FWorkMode = wmKnowledge then
    EdRagQuery.SetFocus
  else
    MemoInput.SetFocus;
  if (FPrefill <> '') and (not FDemoMode) then
  begin
    MemoInput.Text := FPrefill;
    MemoInput.SelStart := Length(MemoInput.Text);
    MemoInput.SelLength := 0;
    UpdatePlaceholder;
    UpdateComposerLayout;
    FNeedChatLayout := True;
    Invalidate;
    MemoInput.SetFocus;
    ShowToast('已从 ZSearch Studio 带入当前需求，按 Enter 发送');
    FPrefill := '';
  end;
  if (not FDemoMode) and FSettings.AsrAutoListen then
    StartAsrListener;
end;

procedure TAgentChatForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
var
  T0: QWord;
begin
  if FSearchJob <> nil then
  begin
    FSearchJob.OnDone := nil;
    FSearchJob.RequestCancel;
    T0 := GetTickCount64;
    while GetTickCount64 - T0 < 600 do
    begin
      CheckSynchronize(10);
      Sleep(10);
    end;
  end;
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
  if (Key = Ord('K')) and (ssCtrl in Shift) then
  begin
    if FCommandOpen then
      CloseCommandPalette
    else
      OpenCommandPalette;
    Key := 0;
    Exit;
  end;
  if FCommandOpen then
  begin
    if Key = VK_ESCAPE then
    begin
      CloseCommandPalette;
      Key := 0;
    end
    else if Key = VK_DOWN then
    begin
      MoveCommandSelection(1);
      Key := 0;
    end
    else if Key = VK_UP then
    begin
      MoveCommandSelection(-1);
      Key := 0;
    end
    else if Key = VK_RETURN then
    begin
      if (FCommandSel >= 0) and (FCommandSel < Length(FCommandItems)) then
        ExecuteCommandItem(FCommandSel);
      Key := 0;
    end;
    Exit;
  end;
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
    if FWorkMode = wmKnowledge then
      DoRagImport
    else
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
var
  Dlg: TVoiceConfigForm;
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
    if FDemoVoice then
    begin
      Dlg := TVoiceConfigForm.Create(Self);
      try
        Dlg.LoadFromConfig(FSettings, FTheme);
        Dlg.Left := Left + (Width - Dlg.Width) div 2;
        Dlg.Top := Top + (Height - Dlg.Height) div 2;
        Dlg.Show;
        Application.ProcessMessages;
        Dlg.SaveShot(FShotPath);
        Dlg.Hide;
      finally
        Dlg.Free;
      end;
    end
    else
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

procedure TAgentChatForm.TimerVoiceTimer(Sender: TObject);
begin
  if not FInitialized then
    Exit;
  PumpVoiceEvents;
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
  EdRagQuery.Font.Name := UiFontName;
  EdRagQuery.Font.Height := FontPx(11.5);
  EdRagQuery.Font.Color := FPal.Text;
  EdRagQuery.Color := FPal.Card;
  EdCommand.Font.Name := UiFontName;
  EdCommand.Font.Height := FontPx(11);
  EdCommand.Font.Color := FPal.Text;
  EdCommand.Color := FPal.Card;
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
  LblPlaceholder.Visible := (FWorkMode = wmChat) and (MemoInput.Text = '') and (not FMemoFocused);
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
  ViewW := W - LEFT_W - SCROLLBAR_W;
  ColW := Min(CHAT_MAX_W, Max(320, ViewW - 56));
  Result := LEFT_W + (ViewW - ColW) div 2;
  if Result < LEFT_W + 20 then
    Result := LEFT_W + 20;
end;

function TAgentChatForm.ChatColumnRight: Integer;
var
  W, ViewW, ColW, L: Integer;
begin
  W := ClientWidth;
  ViewW := W - LEFT_W - SCROLLBAR_W;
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
  SearchX := RAIL_W + 16;
  SearchY := 132;
  SearchW := SIDEBAR_W - 32;
  FSearchRect := Rct(SearchX, SearchY, SearchX + SearchW, SearchY + 36);
  EditSearch.SetBounds(SearchX + 32, SearchY + 7, SearchW - 44, 24);
  LblSearchHint.SetBounds(SearchX + 33, SearchY + 9, SearchW - 46, 20);
  FModelCenterRect := Rct(RAIL_W + 14, H - 118, LEFT_W - 14, H - 20);
  if FWorkMode = wmKnowledge then
    UpdateRagEditBounds
  else
  begin
    EdRagQuery.Visible := False;
    EdCommand.Visible := FCommandOpen;
  end;
end;

procedure TAgentChatForm.UpdateRagEditBounds;
var
  W, H, ColW, ColX, TopY: Integer;
begin
  W := ClientWidth;
  H := ClientHeight;
  if (W <= 0) or (H <= 0) then
    Exit;
  ColW := Min(900, W - LEFT_W - 56);
  if ColW < 320 then
    ColW := Max(200, W - LEFT_W - 24);
  ColX := LEFT_W + (W - LEFT_W - ColW) div 2;
  TopY := TOPBAR_H + 24;
  FRagSearchCard := Rct(ColX, TopY + 186, ColX + ColW, TopY + 186 + 112);
  FRagSearchBtnRect := Rct(FRagSearchCard.Right - 16 - 116, FRagSearchCard.Top + 14,
    FRagSearchCard.Right - 16, FRagSearchCard.Top + 52);
  FRagQueryEditRect := Rct(FRagSearchCard.Left + 54, FRagSearchCard.Top + 20,
    FRagSearchBtnRect.Left - 14, FRagSearchCard.Top + 48);
  if FRagQueryEditRect.Right - FRagQueryEditRect.Left < 80 then
    FRagQueryEditRect.Right := FRagQueryEditRect.Left + 80;
  EdRagQuery.SetBounds(FRagQueryEditRect.Left, FRagQueryEditRect.Top + 2,
    FRagQueryEditRect.Right - FRagQueryEditRect.Left, 26);
  FRagResultsTop := FRagSearchCard.Bottom + 42;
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
  if FWorkMode <> wmChat then
  begin
    MemoInput.Visible := False;
    LblPlaceholder.Visible := False;
    EditSearch.Visible := False;
    FComposerH := 0;
    FComposerCard := Rct(0, H, 0, H);
    FComposerTop := H;
    Exit;
  end;
  MemoInput.Visible := True;
  EditSearch.Visible := True;
  UpdatePlaceholder;
  FInputLines := MemoVisualLines;
  CL := ChatColumnLeft;
  CW := ChatColumnRight - CL;
  if CW > 900 then
  begin
    CL := CL + (CW - 900) div 2;
    CW := 900;
  end;
  InnerW := CW - 40;
  LayoutAttachmentItems(InnerW);
  MemoH := FInputLines * MEMO_LINE_H + 10;
  CardH := 14 + FAttachAreaH + IfInt(FAttachAreaH > 0, 10, 0) + MemoH + 52 + 8;
  FComposerTop := H - 18 - CardH;
  FComposerCard := Rct(CL, FComposerTop, CL + CW, FComposerTop + CardH);
  FComposerH := H - FComposerTop + 2;
  MemoTop := FComposerCard.Top + 14 + FAttachAreaH + IfInt(FAttachAreaH > 0, 10, 0);
  FMemoRect := Rct(FComposerCard.Left + 20, MemoTop, FComposerCard.Right - 20, MemoTop + MemoH);
  MemoInput.SetBounds(FMemoRect.Left + 2, FMemoRect.Top + 2, FMemoRect.Right - FMemoRect.Left - 4, MemoH - 2);
  LblPlaceholder.SetBounds(FMemoRect.Left + 4, FMemoRect.Top + 4, FMemoRect.Right - FMemoRect.Left - 8, 24);
  BtnTop := MemoTop + MemoH + 4;
  FAttachFileBtnRect := Rct(FComposerCard.Left + 18, BtnTop + 3, FComposerCard.Left + 18 + 118, BtnTop + 37);
  FAttachImageBtnRect := Rct(FAttachFileBtnRect.Right + 8, BtnTop + 3, FAttachFileBtnRect.Right + 8 + 82, BtnTop + 37);
  FSpeakBtnRect := Rct(FAttachImageBtnRect.Right + 8, BtnTop + 3, FAttachImageBtnRect.Right + 8 + 76, BtnTop + 37);
  FAsrBtnRect := Rct(FSpeakBtnRect.Right + 8, BtnTop + 3, FSpeakBtnRect.Right + 8 + 76, BtnTop + 37);
  FSendBtnRect := Rct(FComposerCard.Right - 18 - 38, BtnTop + 1, FComposerCard.Right - 18, BtnTop + 39);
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
  CardTop: Integer;
  Rows: TRunRows;
  RowWs: TIntArray;
  RowN: Integer;
  Blocks: TBlockArray;
  B: TBlock;
  Runs, CodeLines: TRunArray;
  CodeMaxW, BodyTop, BodyBottom, CardH, NoteCount: Integer;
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
  // Assistant answers live inside a rounded card with a header row (avatar /
  // name / model / time) and an action row beneath it.
  BubbleLeft := AViewLeft + 46;
  MaxBubbleW := AViewRight - BubbleLeft;
  if MaxBubbleW > 860 then
    MaxBubbleW := 860;
  if MaxBubbleW < 260 then
  begin
    BubbleLeft := AViewLeft + 4;
    MaxBubbleW := Max(200, AViewRight - BubbleLeft);
  end;
  InnerMaxW := Max(160, MaxBubbleW - 36);
  CardTop := ATop + 30;

  TL := FStreamMsg;
  if FStreaming and (TL <> nil) and (TL = AMsg) and (Trim(AMsg.Text) = '') then
  begin
    Result.Bubble := Rct(BubbleLeft, CardTop, BubbleLeft + MaxBubbleW, CardTop + 58);
    Result.Top := ATop;
    Result.Height := 30 + 58 + 18;
    Cur := NewItem(IK_THINK, BubbleLeft + 18, CardTop + 17, 260, 24);
    AddItem(Cur);
    Exit;
  end;

  if AMsg.IsError then
  begin
    Rows := nil;
    RowWs := nil;
    if AMsg.Text <> '' then
      RowN := WrapMessageText(AMsg.Text, InnerMaxW, 10.5, False, Rows, RowWs)
    else
      RowN := 0;
    CardH := 14 + 26 + 6;
    for I := 0 to RowN - 1 do
      if RowWs[I] < 0 then
        Inc(CardH, 8)
      else
        Inc(CardH, LINE_H);
    Inc(CardH, 12 + 32 + 14);
    Result.Bubble := Rct(BubbleLeft, CardTop, BubbleLeft + MaxBubbleW, CardTop + CardH);
    Result.Top := ATop;
    Cur := NewItem(IK_ERR_TITLE, BubbleLeft + 18, CardTop + 14, MaxBubbleW - 36, 26);
    Cur.Text := '回答未完成';
    AddItem(Cur);
    CY := CardTop + 14 + 26 + 6;
    for I := 0 to RowN - 1 do
    begin
      if RowWs[I] < 0 then
        Inc(CY, 8)
      else
      begin
        Cur := AddRowItem(BubbleLeft + 18, CY, RowWs[I], LINE_H, Rows[I]);
        AddItem(Cur);
        Inc(CY, LINE_H);
      end;
    end;
    Cur := NewItem(IK_RETRY, BubbleLeft + 18, CY + 12, 92, 32);
    Cur.Text := '重试';
    AddItem(Cur);
    Result.Height := 30 + CardH + 18;
    Exit;
  end;

  // normal assistant answer inside a card
  Blocks := ParseMarkdown(AMsg.Text);
  NoteCount := 0;
  if Trim(AMsg.RagNote) <> '' then
    Inc(NoteCount);
  if Trim(AMsg.SearchNote) <> '' then
    Inc(NoteCount);
  BodyTop := CardTop + 14 + NoteCount * 26;
  CY := BodyTop;
  for I := 0 to High(Blocks) do
  begin
    B := Blocks[I];
    if I > 0 then
      Inc(CY, 10);
    case B.Kind of
      bkCode:
      begin
        WrapCode(B.Text, InnerMaxW, CodeLines, CodeMaxW);
        Cur := NewItem(IK_CODE, BubbleLeft + 18, CY, InnerMaxW, 32 + 8 + Length(CodeLines) * CODE_LINE_H + 12);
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
        RowN := WrapRuns(Canvas, Runs, InnerMaxW, 11.5, Rows, RowWs);
        for J := 0 to RowN - 1 do
        begin
          if RowWs[J] < 0 then
            Inc(CY, 8)
          else
          begin
            Cur := AddRowItem(BubbleLeft + 18, CY, RowWs[J], 27, Rows[J]);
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
        RowN := WrapRuns(Canvas, Runs, InnerMaxW, 10.5, Rows, RowWs);
        for J := 0 to RowN - 1 do
        begin
          if RowWs[J] < 0 then
            Inc(CY, 8)
          else
          begin
            Cur := AddRowItem(BubbleLeft + 18, CY, RowWs[J], LINE_H, Rows[J]);
            AddItem(Cur);
            Inc(CY, LINE_H);
          end;
        end;
      end;
    else
      begin
        Runs := ParseInlineRuns(B.Text);
        RowN := WrapRuns(Canvas, Runs, InnerMaxW, 10.5, Rows, RowWs);
        for J := 0 to RowN - 1 do
        begin
          if RowWs[J] < 0 then
            Inc(CY, 8)
          else
          begin
            Cur := AddRowItem(BubbleLeft + 18, CY, RowWs[J], LINE_H, Rows[J]);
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
  Result.Bubble := Rct(BubbleLeft, CardTop, BubbleLeft + MaxBubbleW, BodyBottom + 14);
  Result.Top := ATop;
  // header (30) + card + action row (8 gap + 26) + bottom gap (18)
  Result.Height := (BodyBottom + 14 + 8 + 26 + 18) - ATop;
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
  if Button <> mbLeft then
    Exit;
  FLastClickY := Y;
  if FDragScroll then
    Exit;

  if FCommandOpen then
  begin
    K := HitAt(X, Y);
    if (K >= 0) and (FHitList[K].Kind = hkCmdItem) then
      HandleHit(FHitList[K])
    else if not InRect(X, Y, FCommandRect) then
      CloseCommandPalette;
    Exit;
  end;

  if (FWorkMode = wmChat) and (FContentH > FViewH) and InRect(X, Y, FThumbRect) then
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
  if FWorkMode = wmChat then
    MemoInput.SetFocus
  else if EdRagQuery.CanFocus then
    EdRagQuery.SetFocus;
end;

procedure TAgentChatForm.FormMouseMoveEvt(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  K, I, OldMsg, OldCmdHover: Integer;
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
      hkRetry, hkRegenerate, hkRetryBoot, hkNavChat, hkNavKnowledge,
      hkRagToggle, hkCommand, hkRagSearch, hkRagImport, hkRagSample,
      hkRagRefresh, hkRagHit, hkCmdItem, hkRagDocDelete:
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

  OldCmdHover := FCommandHover;
  if NK = hkCmdItem then
    FCommandHover := NI
  else
    FCommandHover := -1;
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
  else if (OldMsg <> FHoverMsg) or (OldCmdHover <> FCommandHover) then
    Invalidate;

  if NK in [hkNewChat, hkSession, hkSessionDelete, hkTheme, hkSettings, hkModelChip,
    hkModelItem, hkSend, hkStop, hkAttachFile, hkAttachImage, hkRemoveImage,
    hkRemoveFile, hkSuggestion, hkScrollBottom, hkCopyAnswer, hkCopyCode,
    hkModelCenter, hkAgentChip, hkRetry, hkRegenerate, hkRetryBoot, hkNavChat,
    hkNavKnowledge, hkRagToggle, hkCommand, hkRagSearch, hkRagImport, hkRagSample,
    hkRagRefresh, hkRagHit, hkCmdItem, hkRagDocDelete] then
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
  Steps, MaxS, H, ViewH: Integer;
begin
  Steps := WheelDelta div 120;
  if Steps = 0 then
  begin
    if WheelDelta > 0 then
      Steps := 1
    else if WheelDelta < 0 then
      Steps := -1;
  end;
  if FCommandOpen then
    Exit;
  H := ClientHeight;
  if FWorkMode = wmKnowledge then
  begin
    if MousePos.X < LEFT_W then
    begin
      MaxS := Length(FRagDocs) * 64 - ((H - 134) - 232);
      if MaxS < 0 then
        MaxS := 0;
      FDocScroll := EnsureRange(FDocScroll - Steps * 64, 0, MaxS);
      Invalidate;
      Handled := True;
      Exit;
    end;
    ViewH := (H - 10) - FRagResultsTop;
    MaxS := FRagContentH - ViewH;
    if MaxS < 0 then
      MaxS := 0;
    FRagScroll := EnsureRange(FRagScroll - Steps * 84, 0, MaxS);
    Invalidate;
    Handled := True;
    Exit;
  end;

  if MousePos.X < LEFT_W then
  begin
    MaxS := Length(FVisible) * 68 - ((H - 134) - 208);
    if MaxS < 0 then
      MaxS := 0;
    FSessionScroll := EnsureRange(FSessionScroll - Steps * 68, 0, MaxS);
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
    hkNavChat: SwitchWorkMode(wmChat);
    hkNavKnowledge: SwitchWorkMode(wmKnowledge);
    hkNavSearch: DoOpenZSearchForCurrent;
    hkSpeakToggle: DoToggleSpeak;
    hkAsrToggle: DoToggleAsr;
    hkSearchChip:
      begin
        FSettings.SearchMode := SearchModeToStr(SearchNextMode(SearchModeFromStr(FSettings.SearchMode)));
        FSettings.Save(SettingsFile);
        FSearchExePath := LocateZSearchExe(FSettings.SearchExe);
        if FSettings.SearchMode <> 'off' then
        begin
          if FSearchExePath = '' then
            ShowToast('联网模式：' + SearchModeLabel(SearchModeFromStr(FSettings.SearchMode)) +
              ' · 未找到 ZSearch Studio，请在“设置 → ZSearch 联动…”中配置')
          else
            ShowToast('联网模式：' + SearchModeLabel(SearchModeFromStr(FSettings.SearchMode)) +
              ' · 已就绪');
        end
        else
          ShowToast('联网搜索已关闭');
        Invalidate;
      end;
    hkSearchBadge:
      begin
        FSearchExePath := LocateZSearchExe(FSettings.SearchExe);
        if FSearchExePath = '' then
          ShowToast('未找到 ZSearch Studio，请在“设置 → ZSearch 联动…”中配置')
        else if LaunchZSearchStudio(FSearchExePath, H.Text) then
          ShowToast('已在 ZSearch Studio 中打开该搜索')
        else
          ShowToast('无法启动 ZSearch Studio');
      end;
    hkRagToggle: DoToggleRagAuto;
    hkCommand:
      begin
        if FCommandOpen then
          CloseCommandPalette
        else
          OpenCommandPalette;
      end;
    hkRagSearch: DoRagSearch;
    hkRagImport: DoRagImport;
    hkRagDocDelete: DoRagDeleteDoc(H.Index);
    hkRagSample: DoRagSample(H.Index);
    hkRagRefresh: DoRagRefresh;
    hkRagHit:
      begin
        Clipboard.AsText := H.Text;
        ShowToast('已复制出处：' + Copy(H.Text, 1, 34));
      end;
    hkCmdItem: ExecuteCommandItem(H.Index);
    hkCmdClose: CloseCommandPalette;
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
  if FWorkMode = wmChat then
  begin
    if FNeedChatLayout then
    begin
      FNeedChatLayout := False;
      BuildChatLayout;
    end;
  end
  else
    UpdateRagEditBounds;
  DrawRail(W, H);
  if FWorkMode = wmChat then
    DrawSidebar(W, H)
  else
    DrawKnowledgeSidebar(W, H);
  DrawTopBar(W, H);
  if FWorkMode = wmChat then
  begin
    DrawChatArea(W, H);
    DrawComposer(W, H);
  end
  else
    DrawKnowledgeArea(W, H);
  if FModelMenuOpen then
    DrawModelMenu(W, H);
  if FCommandOpen then
    DrawCommandPalette(W, H);
  DrawToast(W, H);
end;

procedure TAgentChatForm.DrawRail(W, H: Integer);
var
  P: TPalette;
  Ember: TColor;
  R, ItemR: TRect;
  Y, I: Integer;
  MutedColor: TColor;

  procedure NavItem(AY: Integer; const ALabel: string; AActive: Boolean; AKind: THitKind;
    AGlyph: Integer);
  var
    IR: TRect;
    Col: TColor;
  begin
    IR := Rct(11, AY, RAIL_W - 11, AY + 58);
    if AActive then
    begin
      FillRoundRect(Canvas, IR.Left, IR.Top, IR.Right - IR.Left, IR.Bottom - IR.Top, 14,
        MixColor(P.Rail, Ember, 0.20));
      FillRoundRect(Canvas, 0, AY + 16, 3, 26, 2, Ember);
      Col := Ember;
    end
    else if IsHover(AKind, -1) then
    begin
      FillRoundRect(Canvas, IR.Left, IR.Top, IR.Right - IR.Left, IR.Bottom - IR.Top, 14, P.RailHover);
      Col := P.RailText;
    end
    else
      Col := P.RailMuted;
    case AGlyph of
      0: DrawChatGlyph(Canvas, RAIL_W div 2, AY + 20, Col);
      1: DrawBookGlyph(Canvas, RAIL_W div 2, AY + 20, Col);
      2: DrawSearchGlyph(Canvas, RAIL_W div 2, AY + 20, Col);
      3: DrawModelGlyph(Canvas, RAIL_W div 2, AY + 20, Col);
      4: DrawSlidersGlyph(Canvas, RAIL_W div 2, AY + 20, Col);
    end;
    DrawTextAt(Canvas, (RAIL_W - TextWidthOf(Canvas, ALabel, 8, False)) div 2, AY + 35,
      ALabel, Col, 8, AActive);
    AddHit(AKind, IR, -1);
  end;

begin
  P := FPal;
  Ember := RailEmber(P);
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := P.Rail;
  Canvas.FillRect(0, 0, RAIL_W, H);
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;
  Canvas.Pen.Color := MixColor(P.Rail, clWhite, 0.08);
  Canvas.MoveTo(RAIL_W - 1, 0);
  Canvas.LineTo(RAIL_W - 1, H);
  Canvas.Pen.Style := psClear;

  // brand mark
  DrawBrandGlyph(Canvas, (RAIL_W - 38) div 2, 18, 38, P);
  FillCircle(Canvas, RAIL_W div 2 + 8, 22, 9, P.Rail);
  FillCircle(Canvas, RAIL_W div 2 + 10, 24, 5, RGBToColor(255, 243, 227));

  Y := 86;
  NavItem(Y, '对话', FWorkMode = wmChat, hkNavChat, 0);
  FNavChatRect := Rct(11, Y, RAIL_W - 11, Y + 58);
  Inc(Y, 64);
  NavItem(Y, '知识库', FWorkMode = wmKnowledge, hkNavKnowledge, 1);
  FNavKnowledgeRect := Rct(11, Y, RAIL_W - 11, Y + 58);
  Inc(Y, 64);
  NavItem(Y, '搜索', False, hkNavSearch, 2);
  FNavSearchRect := Rct(11, Y, RAIL_W - 11, Y + 58);
  Inc(Y, 64);
  NavItem(Y, '模型', False, hkModelCenter, 3);
  FNavModelRect := Rct(11, Y, RAIL_W - 11, Y + 58);
  FSettingsBtnRect := FNavModelRect;
  // note: model nav opens the model center; settings nav is separate below it
  Inc(Y, 64);
  NavItem(Y, '设置', False, hkSettings, 4);
  FNavSettingsRect := Rct(11, Y, RAIL_W - 11, Y + 58);

  // theme toggle pinned at the bottom
  FThemeBtnRect := Rct((RAIL_W - 42) div 2, H - 62, (RAIL_W - 42) div 2 + 42, H - 20);
  if IsHover(hkTheme, -1) then
    FillRoundRect(Canvas, FThemeBtnRect.Left, FThemeBtnRect.Top, 42, 42, 12, P.RailHover);
  DrawMoonGlyph(Canvas, RAIL_W div 2, H - 41, MixColor(P.RailText, P.RailMuted, 0.25),
    FTheme = tkDark, P.Rail);
  AddHit(hkTheme, FThemeBtnRect, -1);
  DrawTextAt(Canvas, (RAIL_W - TextWidthOf(Canvas, 'v3.2', 7.2, False)) div 2, H - 16,
    'v3.2', P.RailMuted, 7.2);
end;

procedure TAgentChatForm.DrawSidebarStatusCard;
var
  P: TPalette;
  R: TRect;
  StateTxt, Sub: string;
  DotC: TColor;
  HoverStatus: Boolean;
begin
  P := FPal;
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
  HoverStatus := IsHover(hkModelCenter, -1) or IsHover(hkModelCenter, 99);
  R := FModelCenterRect;
  FillRoundRect(Canvas, R.Left, R.Top + 2, R.Right - R.Left, R.Bottom - R.Top, 14,
    MixColor(P.Sidebar, P.Shadow, 0.45));
  FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 14, P.Card);
  StrokeRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 14,
    PickColor(HoverStatus, P.Accent, P.CardBorder));
  FillCircle(Canvas, R.Left + 14, R.Top + 14, 8, DotC);
  DrawTextAt(Canvas, R.Left + 28, R.Top + 9, StateTxt, P.Text, 9.2, True);
  Sub := '模型中心 ›';
  DrawTextAt(Canvas, R.Right - 12 - TextWidthOf(Canvas, Sub, 8.2, False), R.Top + 11, Sub,
    P.AccentInk, 8.2, False);
  if FBootRunning and (not FDemoMode) then
  begin
    if FBootPct >= 0 then
      Sub := '自动准备 · ' + IntToStr(FBootPct) + '%'
    else
      Sub := '正在自动准备运行环境…';
    DrawTextAt(Canvas, R.Left + 14, R.Top + 32,
      EllipsizeToWidth(Canvas, Sub, R.Right - R.Left - 28, 8.2, False), P.TextFaint, 8.2);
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
    DrawTextAt(Canvas, R.Left + 14, R.Top + 30,
      EllipsizeToWidth(Canvas, Sub, R.Right - R.Left - 28, 8.2, False), P.TextSub, 8.2);
    if FRagStatusLoaded and FRagStatus.Reachable and FRagStatus.Enabled then
    begin
      if FRagStatus.McpConnected and (FRagStatus.McpToolCount > 0) then
        Sub := '工具 ' + IntToStr(FRagStatus.McpToolCount) + ' 个 · ' + RagStatusSummary(FRagStatus)
      else
        Sub := '知识库 · ' + RagStatusSummary(FRagStatus);
    end
    else if FRagStatusLoaded and FRagStatus.Reachable then
      Sub := '知识库 · 未启用'
    else
      Sub := '知识库 · 打开查看状态';
    DrawTextAt(Canvas, R.Left + 32, R.Top + 56,
      EllipsizeToWidth(Canvas, Sub, R.Right - R.Left - 46, 8, False),
      PickColor(FRagStatusLoaded and FRagStatus.Enabled, P.TextSub, P.TextFaint), 8);
    FillCircle(Canvas, R.Left + 15, R.Top + 61, 6,
      PickColor(FRagStatusLoaded and FRagStatus.Enabled, P.AccentInk, P.TextFaint));
  end;
  AddHit(hkModelCenter, R, 99);
end;

procedure TAgentChatForm.DrawSidebar(W, H: Integer);
var
  P: TPalette;
  I, K, ActualIdx, ItemY, ItemH, VisTop, VisBottom, MaxScroll: Integer;
  S: TChatSession;
  R, DR, SR, IR: TRect;
  Selected, Hov: Boolean;
  Sub, Txt: string;
begin
  P := FPal;
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := P.Sidebar;
  Canvas.FillRect(RAIL_W, 0, LEFT_W, H);
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;
  Canvas.Pen.Color := P.SidebarBorder;
  Canvas.MoveTo(LEFT_W - 1, 0);
  Canvas.LineTo(LEFT_W - 1, H);
  Canvas.Pen.Style := psClear;

  // brand block
  DrawBrandGlyph(Canvas, RAIL_W + 16, 18, 34, P);
  DrawTextAt(Canvas, RAIL_W + 60, 15, 'Z-AgentChat', P.Text, 13, True);
  DrawTextAt(Canvas, RAIL_W + 60, 39, '桌面智能工作台 · v3.2', P.TextSub, 8.2);

  // new chat button
  FNewChatRect := Rct(RAIL_W + 16, 74, LEFT_W - 16, 116);
  FillRoundRect(Canvas, FNewChatRect.Left, FNewChatRect.Top + 2, FNewChatRect.Right - FNewChatRect.Left, 42, 12,
    MixColor(P.Sidebar, P.Shadow, 0.35));
  FillRoundRect(Canvas, FNewChatRect.Left, FNewChatRect.Top, FNewChatRect.Right - FNewChatRect.Left, 42, 12,
    PickColor(IsHover(hkNewChat, -1), P.AccentHover, P.Accent));
  DrawPlusGlyph(Canvas, FNewChatRect.Left + 22, FNewChatRect.Top + 21, 5, P.AccentText);
  DrawTextAt(Canvas, FNewChatRect.Left + 42, FNewChatRect.Top + 11, '新建对话', P.AccentText, 10, True);
  Sub := 'Ctrl N';
  DrawTextAt(Canvas, FNewChatRect.Right - 12 - TextWidthOf(Canvas, Sub, 8, False),
    FNewChatRect.Top + 14, Sub, MixColor(P.Accent, P.AccentText, 0.55), 8);
  AddHit(hkNewChat, FNewChatRect, -1);

  // search box chrome (native TEdit sits inside)
  SR := FSearchRect;
  FillRoundRect(Canvas, SR.Left, SR.Top, SR.Right - SR.Left, SR.Bottom - SR.Top, 10, P.Card);
  StrokeRoundRect(Canvas, SR.Left, SR.Top, SR.Right - SR.Left, SR.Bottom - SR.Top, 10,
    PickColor(FSearchFocused, P.Accent, P.CardBorder));
  DrawSearchGlyph(Canvas, SR.Left + 15, SR.Top + 18, P.TextFaint);

  // section header
  DrawTextAt(Canvas, RAIL_W + 20, 186, '最近会话', P.TextFaint, 8.2, True);
  if FSessionQuery <> '' then
    Sub := IntToStr(Length(FVisible)) + ' / ' + IntToStr(FSessions.Count)
  else
    Sub := IntToStr(FSessions.Count) + ' 个';
  DrawTextAt(Canvas, LEFT_W - 20 - TextWidthOf(Canvas, Sub, 8.2, False), 186, Sub, P.TextFaint, 8.2);

  // session list
  VisTop := 208;
  VisBottom := H - 134;
  ItemH := 68;
  MaxScroll := Length(FVisible) * ItemH - (VisBottom - VisTop);
  if MaxScroll < 0 then
    MaxScroll := 0;
  if FSessionScroll > MaxScroll then
    FSessionScroll := MaxScroll;
  if FSessionScroll < 0 then
    FSessionScroll := 0;

  Canvas.Clipping := True;
  Canvas.ClipRect := Rct(RAIL_W, VisTop, LEFT_W - 1, VisBottom);
  ItemY := VisTop - FSessionScroll;
  for K := 0 to High(FVisible) do
  begin
    ActualIdx := FVisible[K];
    if (ActualIdx < 0) or (ActualIdx >= FSessions.Count) then
      Continue;
    S := TChatSession(FSessions[ActualIdx]);
    R := Rct(RAIL_W + 10, ItemY, LEFT_W - 10, ItemY + 62);
    if ItemY + ItemH >= VisTop then
    begin
      Selected := S = FCurrent;
      Hov := IsHover(hkSession, ActualIdx);
      if Selected then
      begin
        FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 12, P.SelItem);
        FillRoundRect(Canvas, R.Left, R.Top + 12, 3, R.Bottom - R.Top - 24, 2, P.Accent);
      end
      else if Hov then
        FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 12, P.HoverItem);

      IR := Rct(R.Left + 13, R.Top + 15, R.Left + 45, R.Top + 47);
      FillRoundRect(Canvas, IR.Left, IR.Top, 32, 32, 9,
        PickColor(Selected, P.AccentSoft, MixColor(P.Sidebar, P.Card, 0.6)));
      DrawChatGlyph(Canvas, IR.Left + 16, IR.Top + 16,
        PickColor(Selected, P.AccentInk, P.TextSub));

      Txt := EllipsizeToWidth(Canvas, S.Title, R.Right - (R.Left + 56) - 12, 9.8, Selected);
      DrawTextAt(Canvas, R.Left + 56, R.Top + 11, Txt, P.Text, 9.8, Selected);
      Sub := EllipsizeToWidth(Canvas, SessionPreview(S), R.Right - (R.Left + 56) - 50, 8.2, False);
      DrawTextAt(Canvas, R.Left + 56, R.Top + 34, Sub, P.TextSub, 8.2);
      Sub := ShortSessionTime(S.UpdatedAt);
      DrawTextAt(Canvas, R.Right - 10 - TextWidthOf(Canvas, Sub, 7.8, False), R.Top + 35, Sub, P.TextFaint, 7.8);

      DR := Rct(R.Right - 30, R.Top + 19, R.Right - 6, R.Top + 43);
      if Hov or IsHover(hkSessionDelete, ActualIdx) then
      begin
        if IsHover(hkSessionDelete, ActualIdx) then
          FillRoundRect(Canvas, DR.Left, DR.Top, 24, 24, 8, P.Err)
        else
          FillRoundRect(Canvas, DR.Left, DR.Top, 24, 24, 8, MixColor(P.SelItem, P.Text, 0.06));
        DrawCloseGlyph(Canvas, DR.Left + 12, DR.Top + 12, 3,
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
    DrawTextAt(Canvas, RAIL_W + 22, VisTop + 10, '还没有会话', P.TextSub, 9.5, True);
    DrawTextAt(Canvas, RAIL_W + 22, VisTop + 32, '点击上方“新建对话”开始聊天', P.TextFaint, 8.4);
  end
  else if Length(FVisible) = 0 then
  begin
    DrawTextAt(Canvas, RAIL_W + 22, VisTop + 10, '没有匹配的会话', P.TextSub, 9.5, True);
    DrawTextAt(Canvas, RAIL_W + 22, VisTop + 32, '换个关键词，或清除搜索框', P.TextFaint, 8.4);
  end;

  DrawSidebarStatusCard;
end;

procedure TAgentChatForm.DrawKnowledgeSidebar(W, H: Integer);
var
  P: TPalette;
  R, DR, IR: TRect;
  I, ItemY, ItemH, VisTop, VisBottom, MaxScroll, DocTop: Integer;
  Sub, Badge, Txt: string;
  HovDel: Boolean;
begin
  P := FPal;
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := P.Sidebar;
  Canvas.FillRect(RAIL_W, 0, LEFT_W, H);
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;
  Canvas.Pen.Color := P.SidebarBorder;
  Canvas.MoveTo(LEFT_W - 1, 0);
  Canvas.LineTo(LEFT_W - 1, H);
  Canvas.Pen.Style := psClear;

  DrawBrandGlyph(Canvas, RAIL_W + 16, 18, 34, P);
  DrawTextAt(Canvas, RAIL_W + 60, 15, '知识库', P.Text, 13, True);
  DrawTextAt(Canvas, RAIL_W + 60, 39, 'Z-AgentHub RAG 工作区', P.TextSub, 8.2);

  // status summary
  if FRagStatusLoaded and FRagStatus.Reachable and FRagStatus.Enabled then
  begin
    Sub := IntToStr(FRagStatus.DocCount) + ' 篇文档 · ' + IntToStr(FRagStatus.ChunkCount) + ' 个分块';
    FillCircle(Canvas, RAIL_W + 17, 80, 7, P.Ok);
  end
  else if FRagStatusLoaded and not FRagStatus.Reachable then
  begin
    Sub := '无法连接 RAG 服务';
    FillCircle(Canvas, RAIL_W + 17, 80, 7, P.Err);
  end
  else if FRagStatusLoaded then
  begin
    Sub := 'RAG 未启用';
    FillCircle(Canvas, RAIL_W + 17, 80, 7, P.Warn);
  end
  else
  begin
    Sub := '正在读取知识库状态…';
    FillCircle(Canvas, RAIL_W + 17, 80, 7, P.Warn);
  end;
  DrawTextAt(Canvas, RAIL_W + 28, 76, EllipsizeToWidth(Canvas, Sub, SIDEBAR_W - 48, 8.6, False),
    P.TextSub, 8.6);

  // import button
  FRagImportBtnRect := Rct(RAIL_W + 16, 108, LEFT_W - 16, 150);
  if FRagManageJob <> nil then
  begin
    FillRoundRect(Canvas, FRagImportBtnRect.Left, FRagImportBtnRect.Top,
      FRagImportBtnRect.Right - FRagImportBtnRect.Left, 42, 12, P.Card);
    StrokeRoundRect(Canvas, FRagImportBtnRect.Left, FRagImportBtnRect.Top,
      FRagImportBtnRect.Right - FRagImportBtnRect.Left, 42, 12, P.CardBorder);
    DrawTextAt(Canvas, FRagImportBtnRect.Left + 16, FRagImportBtnRect.Top + 12,
      '正在处理…', P.TextSub, 9.5, True);
  end
  else
  begin
    FillRoundRect(Canvas, FRagImportBtnRect.Left, FRagImportBtnRect.Top,
      FRagImportBtnRect.Right - FRagImportBtnRect.Left, 42, 12,
      PickColor(IsHover(hkRagImport, -1), P.AccentHover, P.Accent));
    DrawPlusGlyph(Canvas, FRagImportBtnRect.Left + 22, FRagImportBtnRect.Top + 21, 5, P.AccentText);
    DrawTextAt(Canvas, FRagImportBtnRect.Left + 42, FRagImportBtnRect.Top + 11, '导入文档', P.AccentText, 10, True);
    Sub := 'Ctrl O';
    DrawTextAt(Canvas, FRagImportBtnRect.Right - 12 - TextWidthOf(Canvas, Sub, 8, False),
      FRagImportBtnRect.Top + 14, Sub, MixColor(P.Accent, P.AccentText, 0.55), 8);
  end;
  AddHit(hkRagImport, FRagImportBtnRect, -1);

  DrawTextAt(Canvas, RAIL_W + 20, 160, 'PDF · Word · Markdown · TXT', P.TextFaint, 7.8);
  DrawTextAt(Canvas, RAIL_W + 20, 176, 'HTML · Excel · PPTX · JSON（本地转换）', P.TextFaint, 7.8);

  // docs header
  DrawTextAt(Canvas, RAIL_W + 20, 208, '文档库', P.TextFaint, 8.2, True);
  Sub := IntToStr(Length(FRagDocs)) + ' 篇';
  FRagRefreshRect := Rct(LEFT_W - 60, 202, LEFT_W - 14, 226);
  DrawTextAt(Canvas, FRagRefreshRect.Left - 2, 208, Sub, P.TextFaint, 8);
  if IsHover(hkRagRefresh, -1) then
    FillRoundRect(Canvas, FRagRefreshRect.Left, FRagRefreshRect.Top, FRagRefreshRect.Right - FRagRefreshRect.Left, 24, 6, P.HoverItem);
  DrawTextAt(Canvas, FRagRefreshRect.Left + 6, 208, '刷新', P.AccentInk, 8, True);
  AddHit(hkRagRefresh, FRagRefreshRect, -1);

  // doc list
  DocTop := 232;
  VisTop := DocTop;
  VisBottom := H - 134;
  ItemH := 64;
  MaxScroll := Length(FRagDocs) * ItemH - (VisBottom - VisTop);
  if MaxScroll < 0 then
    MaxScroll := 0;
  if FDocScroll > MaxScroll then
    FDocScroll := MaxScroll;
  if FDocScroll < 0 then
    FDocScroll := 0;

  Canvas.Clipping := True;
  Canvas.ClipRect := Rct(RAIL_W, VisTop, LEFT_W - 1, VisBottom);
  ItemY := VisTop - FDocScroll;
  for I := 0 to High(FRagDocs) do
  begin
    if ItemY + ItemH >= VisTop then
    begin
      R := Rct(RAIL_W + 10, ItemY, LEFT_W - 10, ItemY + 60);
      if IsHover(hkRagDocDelete, I) then
        FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, 58, 10, P.HoverItem);
      IR := Rct(R.Left + 10, R.Top + 13, R.Left + 42, R.Top + 45);
      FillRoundRect(Canvas, IR.Left, IR.Top, 32, 32, 9, P.AccentSoft);
      Badge := UpperCase(StringReplace(ExtractFileExt(FRagDocs[I].Source), '.', '', [rfReplaceAll]));
      if Badge = '' then
        Badge := 'DOC';
      if Length(Badge) > 3 then
        Badge := Copy(Badge, 1, 3);
      DrawTextAt(Canvas, IR.Left + (32 - TextWidthOf(Canvas, Badge, 7.3, True)) div 2,
        IR.Top + 10, Badge, P.AccentInk, 7.3, True);
      Txt := EllipsizeToWidth(Canvas, FRagDocs[I].Title, R.Right - (R.Left + 50) - 34, 9.3, True);
      DrawTextAt(Canvas, R.Left + 50, R.Top + 10, Txt, P.Text, 9.3, True);
      Sub := IntToStr(FRagDocs[I].ChunkCount) + ' 分块';
      if FRagDocs[I].Source <> '' then
        Sub := Sub + ' · ' + ExtractFileName(FRagDocs[I].Source);
      DrawTextAt(Canvas, R.Left + 50, R.Top + 32,
        EllipsizeToWidth(Canvas, Sub, R.Right - (R.Left + 50) - 34, 7.8, False), P.TextSub, 7.8);
      DR := Rct(R.Right - 30, R.Top + 18, R.Right - 6, R.Top + 42);
      HovDel := IsHover(hkRagDocDelete, I);
      if HovDel then
        FillRoundRect(Canvas, DR.Left, DR.Top, 24, 24, 8, P.ErrorBg)
      else
        FillRoundRect(Canvas, DR.Left, DR.Top, 24, 24, 8, P.Card);
      DrawTrashGlyph(Canvas, DR.Left + 12, DR.Top + 12,
        PickColor(HovDel, P.Err, P.TextFaint));
      AddHit(hkRagDocDelete, DR, I);
    end;
    Inc(ItemY, ItemH);
  end;
  Canvas.Clipping := False;

  if Length(FRagDocs) = 0 then
  begin
    if FRagManageJob <> nil then
      Sub := '正在整理文档…'
    else
      Sub := '还没有文档';
    DrawTextAt(Canvas, RAIL_W + 20, VisTop + 10, Sub, P.TextSub, 9.3, True);
    DrawTextAt(Canvas, RAIL_W + 20, VisTop + 32, '点击“导入文档”建立本地知识库', P.TextFaint, 8.2);
  end;

  DrawSidebarStatusCard;
end;

procedure TAgentChatForm.DrawTopBar(W, H: Integer);
var
  P: TPalette;
  Title, Sub, ModelTxt, Txt: string;
  MaxTitleW, MsgCount, X: Integer;
  Vis, RagOn, AgentOn, SearchOn: Boolean;
  SearchMode: TSearchMode;
  R: TRect;
begin
  P := FPal;
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := P.TopBar;
  Canvas.FillRect(LEFT_W, 0, W, TOPBAR_H);
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;
  Canvas.Pen.Color := P.SidebarBorder;
  Canvas.MoveTo(LEFT_W, TOPBAR_H - 1);
  Canvas.LineTo(W, TOPBAR_H - 1);
  Canvas.Pen.Style := psClear;

  RagOn := FRagAuto and FRagStatusLoaded and FRagStatus.Reachable and FRagStatus.Enabled;
  AgentOn := FSettings.AgentMode;
  SearchMode := SearchModeFromStr(FSettings.SearchMode);
  SearchOn := SearchMode <> smOff;
  if FModel = '' then
    ModelTxt := '未选择模型'
  else
    ModelTxt := ShortModelId(FModel);
  Vis := HasVision(FModel);

  if FWorkMode = wmKnowledge then
  begin
    Title := '知识库';
    if not FRagStatusLoaded then
      Sub := '正在读取 Z-AgentHub RAG 状态…'
    else if not FRagStatus.Reachable then
      Sub := 'RAG 服务不可用 · 检查网关后重试'
    else if not FRagStatus.Enabled then
      Sub := 'RAG 未启用 · 请在 Z-AgentHub 配置中开启'
    else
      Sub := 'RAG 已启用 · ' + RagStatusSummary(FRagStatus) + ' · ' +
        IfStrNonEmpty(FRagStatus.ConverterDesc, '内置转换器');
  end
  else
  begin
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
    if FConnState = csOffline then
      Sub := '网关未连接 · 请在“设置”中检查网关地址'
    else if FBootRunning and (not FDemoMode) then
      Sub := '正在准备本地运行环境…'
    else
    begin
      if AgentOn then
        Sub := IntToStr(MsgCount) + ' 条消息 · 智能体已开启'
      else
        Sub := IntToStr(MsgCount) + ' 条消息 · 纯对话模式';
      if RagOn then
        Sub := Sub + ' · 知识库增强';
      if SearchOn then
        Sub := Sub + ' · 联网搜索';
      Sub := Sub + ' · ' + GatewayHost(FSettings.BaseURL);
    end;
  end;

  // command palette trigger (rightmost)
  FCommandBtnRect := Rct(W - 20 - 88, 17, W - 20, 51);
  FillRoundRect(Canvas, FCommandBtnRect.Left, FCommandBtnRect.Top, 88, 34, 10,
    PickColor(IsHover(hkCommand, -1), P.CardHover, P.Card));
  StrokeRoundRect(Canvas, FCommandBtnRect.Left, FCommandBtnRect.Top, 88, 34, 10, P.CardBorder);
  DrawSearchGlyph(Canvas, FCommandBtnRect.Left + 18, FCommandBtnRect.Top + 17, P.TextSub);
  DrawTextAt(Canvas, FCommandBtnRect.Left + 31, FCommandBtnRect.Top + 9, 'Ctrl K', P.TextSub, 8.2);
  AddHit(hkCommand, FCommandBtnRect, -1);

  // model chip
  FModelChipRect := Rct(FCommandBtnRect.Left - 8 - 216, 17, FCommandBtnRect.Left - 8, 51);
  FillRoundRect(Canvas, FModelChipRect.Left, FModelChipRect.Top, 216, 34, 10,
    PickColor(FModelMenuOpen, P.AccentSoft, PickColor(IsHover(hkModelChip, -1), P.CardHover, P.Card)));
  StrokeRoundRect(Canvas, FModelChipRect.Left, FModelChipRect.Top, 216, 34, 10,
    PickColor(FModelMenuOpen, P.Accent, P.CardBorder));
  DrawModelGlyph(Canvas, FModelChipRect.Left + 17, FModelChipRect.Top + 17,
    PickColor(Vis, P.AccentInk, P.TextSub));
  Txt := EllipsizeToWidth(Canvas, ModelTxt, 146, 9.4, False);
  DrawTextAt(Canvas, FModelChipRect.Left + 31, FModelChipRect.Top + 8, Txt, P.Text, 9.4);
  if Vis then
  begin
    Sub := '识图';
    DrawTextAt(Canvas, FModelChipRect.Right - 40 - TextWidthOf(Canvas, '识图', 7.4, False) - 4,
      FModelChipRect.Top + 10, '识图', P.AccentInk, 7.4, True);
  end;
  DrawChevronDown(Canvas, FModelChipRect.Right - 15, FModelChipRect.Top + 17, P.TextSub, 4);
  AddHit(hkModelChip, FModelChipRect, -1);

  FAgentChipRect := FModelChipRect;
  FRagToggleRect := FModelChipRect;
  FSearchChipRect := FModelChipRect;
  if FWorkMode = wmChat then
  begin
    FAgentChipRect := Rct(FModelChipRect.Left - 8 - 86, 17, FModelChipRect.Left - 8, 51);
    FillRoundRect(Canvas, FAgentChipRect.Left, FAgentChipRect.Top, 86, 34, 10,
      PickColor(AgentOn, P.AccentSoft,
        PickColor(IsHover(hkAgentChip, -1), P.CardHover, P.Card)));
    StrokeRoundRect(Canvas, FAgentChipRect.Left, FAgentChipRect.Top, 86, 34, 10,
      PickColor(AgentOn, P.Accent, P.CardBorder));
    FillCircle(Canvas, FAgentChipRect.Left + 13, FAgentChipRect.Top + 13, 8,
      PickColor(AgentOn, P.Accent, P.TextFaint));
    DrawTextAt(Canvas, FAgentChipRect.Left + 26, FAgentChipRect.Top + 8, '智能体',
      PickColor(AgentOn, P.AccentInk, P.TextSub), 9.2, AgentOn);
    AddHit(hkAgentChip, FAgentChipRect, -1);

    FRagToggleRect := Rct(FAgentChipRect.Left - 8 - 98, 17, FAgentChipRect.Left - 8, 51);
    FillRoundRect(Canvas, FRagToggleRect.Left, FRagToggleRect.Top, 98, 34, 10,
      PickColor(RagOn, P.AccentSoft,
        PickColor(IsHover(hkRagToggle, -1), P.CardHover, P.Card)));
    StrokeRoundRect(Canvas, FRagToggleRect.Left, FRagToggleRect.Top, 98, 34, 10,
      PickColor(RagOn, P.Accent, P.CardBorder));
    DrawBookGlyph(Canvas, FRagToggleRect.Left + 17, FRagToggleRect.Top + 17,
      PickColor(RagOn, P.AccentInk, P.TextSub));
    DrawTextAt(Canvas, FRagToggleRect.Left + 31, FRagToggleRect.Top + 8, '知识库',
      PickColor(RagOn, P.AccentInk, P.TextSub), 9.2, RagOn);
    FillCircle(Canvas, FRagToggleRect.Right - 15, FRagToggleRect.Top + 13, 8,
      PickColor(RagOn, P.Accent, P.TextFaint));
    AddHit(hkRagToggle, FRagToggleRect, -1);

    FSearchChipRect := Rct(FRagToggleRect.Left - 8 - 120, 17, FRagToggleRect.Left - 8, 51);
    FillRoundRect(Canvas, FSearchChipRect.Left, FSearchChipRect.Top, 120, 34, 10,
      PickColor(SearchOn, P.AccentSoft,
        PickColor(IsHover(hkSearchChip, -1), P.CardHover, P.Card)));
    StrokeRoundRect(Canvas, FSearchChipRect.Left, FSearchChipRect.Top, 120, 34, 10,
      PickColor(SearchOn, P.Accent, P.CardBorder));
    DrawSearchGlyph(Canvas, FSearchChipRect.Left + 17, FSearchChipRect.Top + 17,
      PickColor(SearchOn, P.AccentInk, P.TextSub));
    DrawTextAt(Canvas, FSearchChipRect.Left + 29, FSearchChipRect.Top + 9,
      SearchModeChipText(SearchMode), PickColor(SearchOn, P.AccentInk, P.TextSub), 8.6, SearchOn);
    FillCircle(Canvas, FSearchChipRect.Right - 13, FSearchChipRect.Top + 13, 8,
      PickColor(SearchOn and (FSearchExePath <> ''), P.Accent,
        PickColor(SearchOn, P.Warn, P.TextFaint)));
    AddHit(hkSearchChip, FSearchChipRect, -1);
  end;

  // title + subtitle
  X := LEFT_W + 24;
  if FWorkMode = wmChat then
  begin
    MaxTitleW := FRagToggleRect.Left - 16 - X;
    if (FSearchChipRect.Right > FSearchChipRect.Left) and (FSearchChipRect.Left - 16 - X < MaxTitleW) then
      MaxTitleW := FSearchChipRect.Left - 16 - X;
  end
  else
    MaxTitleW := FModelChipRect.Left - 16 - X;
  if MaxTitleW < 100 then
    MaxTitleW := 100;
  DrawTextAt(Canvas, X, 11, EllipsizeToWidth(Canvas, Title, MaxTitleW, 12.5, True), P.Text, 12.5, True);
  DrawTextAt(Canvas, X, 38, EllipsizeToWidth(Canvas, Sub, MaxTitleW, 8.4, False), P.TextSub, 8.4);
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
  // Draw inside the destination rect only; never toggle Canvas.Clipping here,
  // because callers such as DrawMessages rely on an active outer clip region.
  Canvas.StretchDraw(Dst, APic.Graphic);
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
  I, J, K, DY, AY, LastW, LastH, BadgeY: Integer;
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
  Canvas.ClipRect := Rct(LEFT_W, TOPBAR_H, ViewRight, FComposerTop - 8);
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
      // soft shadow, ink bubble and a hairline warm edge
      FillRoundRect(Canvas, BR.Left, BR.Top + 3, BR.Right - BR.Left, BR.Bottom - BR.Top, 16,
        MixColor(P.Bg, P.Shadow, 0.5));
      FillRoundRect(Canvas, BR.Left, BR.Top, BR.Right - BR.Left, BR.Bottom - BR.Top, 16, P.UserBubble);
      StrokeRoundRect(Canvas, BR.Left, BR.Top, BR.Right - BR.Left, BR.Bottom - BR.Top, 16, P.UserBorder);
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
    // avatar tile matches the application icon mark
    AR := Rct(ChatColumnLeft, ML.Top + DY + 2, ChatColumnLeft + 34, ML.Top + DY + 36);
    DrawBrandGlyph(Canvas, AR.Left, AR.Top, 34, P);

    // header line: name, model chip, time, streaming indicator
    DrawTextAt(Canvas, ML.Bubble.Left, ML.Top + DY + 6, 'Z-AgentChat', P.Text, 9.8, True);
    J := TextWidthOf(Canvas, 'Z-AgentChat', 9.8, True);
    Badge := '';
    if ML.Msg.Model <> '' then
      Badge := ShortModelId(ML.Msg.Model);
    if Badge <> '' then
    begin
      Phase := TextWidthOf(Canvas, Badge, 7.7, False);
      FillRoundRect(Canvas, ML.Bubble.Left + J + 9, ML.Top + DY + 2, Phase + 16, 21, 7, P.ChipBg);
      StrokeRoundRect(Canvas, ML.Bubble.Left + J + 9, ML.Top + DY + 2, Phase + 16, 21, 7, P.ChipBorder);
      DrawTextAt(Canvas, ML.Bubble.Left + J + 17, ML.Top + DY + 6, Badge, P.TextSub, 7.7);
      Inc(J, Phase + 9 + 16);
    end;
    if ML.Msg.TimeText <> '' then
      DrawTextAt(Canvas, ML.Bubble.Left + J + 10, ML.Top + DY + 6, ML.Msg.TimeText, P.TextFaint, 8);
    if FStreaming and (ML.Msg = FStreamMsg) then
    begin
      Phase := (FAnimTick div 4) mod 4;
      Dots := Copy('...', 1, Phase);
      Badge := ML.Msg.TimeText;
      DrawTextAt(Canvas, ML.Bubble.Left + J + 20 + TextWidthOf(Canvas, Badge, 8, False),
        ML.Top + DY + 6, '正在生成' + Dots, P.AccentInk, 8, True);
    end;

    // card surface (error cards use the danger tint)
    if ML.IsError then
    begin
      FillRoundRect(Canvas, BR.Left, BR.Top + 3, BR.Right - BR.Left, BR.Bottom - BR.Top, 16,
        MixColor(P.Bg, P.Shadow, 0.45));
      FillRoundRect(Canvas, BR.Left, BR.Top, BR.Right - BR.Left, BR.Bottom - BR.Top, 16, P.ErrorBg);
      StrokeRoundRect(Canvas, BR.Left, BR.Top, BR.Right - BR.Left, BR.Bottom - BR.Top, 16, P.ErrorBorder);
    end
    else
    begin
      FillRoundRect(Canvas, BR.Left, BR.Top + 3, BR.Right - BR.Left, BR.Bottom - BR.Top, 16,
        MixColor(P.Bg, P.Shadow, 0.45));
      FillRoundRect(Canvas, BR.Left, BR.Top, BR.Right - BR.Left, BR.Bottom - BR.Top, 16, P.BotBubble);
      StrokeRoundRect(Canvas, BR.Left, BR.Top, BR.Right - BR.Left, BR.Bottom - BR.Top, 16, P.BotBorder);
      // retrieval provenance badge inside the card
      BadgeY := BR.Top + 12;
      if Trim(ML.Msg.RagNote) <> '' then
      begin
        Badge := EllipsizeToWidth(Canvas, ML.Msg.RagNote, BR.Right - BR.Left - 68, 8.2, True);
        BtnR := Rct(BR.Left + 18, BadgeY,
          Min(BR.Right - 18, BR.Left + 18 + 34 + TextWidthOf(Canvas, Badge, 8.2, True)),
          BadgeY + 22);
        FillRoundRect(Canvas, BtnR.Left, BtnR.Top, BtnR.Right - BtnR.Left, 22, 8, P.AccentSoft);
        DrawBookGlyph(Canvas, BtnR.Left + 13, BtnR.Top + 11, P.AccentInk);
        DrawTextAt(Canvas, BtnR.Left + 25, BtnR.Top + 4, Badge, P.AccentInk, 8.2, True);
        Inc(BadgeY, 26);
      end;
      if Trim(ML.Msg.SearchNote) <> '' then
      begin
        Badge := EllipsizeToWidth(Canvas, ML.Msg.SearchNote, BR.Right - BR.Left - 68, 8.2, True);
        BtnR := Rct(BR.Left + 18, BadgeY,
          Min(BR.Right - 18, BR.Left + 18 + 32 + TextWidthOf(Canvas, Badge, 8.2, True)),
          BadgeY + 22);
        FillRoundRect(Canvas, BtnR.Left, BtnR.Top, BtnR.Right - BtnR.Left, 22, 8,
          PickColor(IsHover(hkSearchBadge, ML.MsgIndex), MixColor(P.AccentSoft, P.Accent, 0.12), P.AccentSoft));
        DrawSearchGlyph(Canvas, BtnR.Left + 12, BtnR.Top + 11, P.AccentInk);
        DrawTextAt(Canvas, BtnR.Left + 24, BtnR.Top + 4, Badge, P.AccentInk, 8.2, True);
        AddHit(hkSearchBadge, BtnR, ML.MsgIndex, ML.Msg.SearchQuery);
      end;
    end;

    if ML.IsError then
    begin
      for J := 0 to High(ML.Items) do
      begin
        It := ML.Items[J];
        R := Rct(It.X, It.Y + DY, It.X + It.W, It.Y + It.H + DY);
        case It.Kind of
          IK_ERR_TITLE:
            begin
              FillCircle(Canvas, R.Left, R.Top, 19, P.Err);
              DrawTextAt(Canvas, R.Left + 7, R.Top + 2, '!', clWhite, 8.5, True);
              DrawTextAt(Canvas, R.Left + 28, R.Top + 1, It.Text, P.Err, 10.5, True);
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
            DrawBrandGlyph(Canvas, R.Left, R.Top + 2, 20, P);
            if FSearchJob <> nil then
              DrawTextAt(Canvas, R.Left + 30, R.Top + 1, '正在联网搜索' + Dots, P.AccentInk, 9.5, True)
            else
              DrawTextAt(Canvas, R.Left + 30, R.Top + 1, '正在思考' + Dots, P.TextSub, 9.5);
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
            Badge := LowerCase(Badge);
            DrawTextAt(Canvas, R.Left + 14, R.Top + 8, Badge,
              MixColor(P.CodeText, P.CodeHeader, 0.30), 8.3, False, True);
            // copy chip
            BtnR := Rct(R.Right - 14 - 54, R.Top + 4, R.Right - 14, R.Top + 26);
            FillRoundRect(Canvas, BtnR.Left, BtnR.Top, BtnR.Right - BtnR.Left, BtnR.Bottom - BtnR.Top, 7,
              PickColor(IsHover(hkCopyCode, It.AuxIndex),
                MixColor(P.CodeHeader, clWhite, 0.12), P.CodeHeader));
            DrawCopyGlyph(Canvas, BtnR.Left + 12, BtnR.Top + 11,
              MixColor(P.CodeText, P.CodeHeader, 0.25));
            DrawTextAt(Canvas, BtnR.Left + 23, BtnR.Top + 6, '复制',
              MixColor(P.CodeText, P.CodeHeader, 0.25), 8);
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
          LastItem.Y + DY + 38 + Max(0, Length(LastItem.Runs) - 1) * CODE_LINE_H + 16), RGBToColor(255, 166, 110));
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
      AY := ML.Bubble.Bottom + DY + 8;
      if AY + 26 <= ViewBottom then
      begin
        BtnR := Rct(ML.Bubble.Left, AY, ML.Bubble.Left + 68, AY + 26);
        if IsHover(hkCopyAnswer, ML.MsgIndex) or (FHoverMsg = ML.MsgIndex) then
          FillRoundRect(Canvas, BtnR.Left, BtnR.Top, 68, 26, 8, P.HoverItem);
        DrawCopyGlyph(Canvas, BtnR.Left + 12, BtnR.Top + 12, P.TextSub);
        DrawTextAt(Canvas, BtnR.Left + 23, BtnR.Top + 5, '复制', P.TextSub, 8.5);
        AddHit(hkCopyAnswer, BtnR, ML.MsgIndex);

        IsLast := (FCurrent <> nil) and (ML.MsgIndex = FCurrent.MessageCount - 1) and
          (ML.Msg.Role = crAssistant) and (not ML.Msg.IsError);
        if IsLast then
        begin
          BtnR := Rct(ML.Bubble.Left + 74, AY, ML.Bubble.Left + 74 + 96, AY + 26);
          if IsHover(hkRegenerate, ML.MsgIndex) then
            FillRoundRect(Canvas, BtnR.Left, BtnR.Top, 96, 26, 8, P.HoverItem);
          DrawTextAt(Canvas, BtnR.Left + 12, BtnR.Top + 5, '重新生成', P.TextSub, 8.5);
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
  GridW, CardW, ZoneW, StartY, I, Col, Row, X, Y, GridLeft, W, SW: Integer;
  R: TRect;
  Titles, Descs: array[0..3] of string;
  Sub, StageText, Txt: string;
  Steps: array[0..2] of string;
  StepDone: array[0..2] of Boolean;
  Phase: Integer;
begin
  P := FPal;
  GridW := Min(760, Max(340, ColW - 24));
  GridLeft := CX - GridW div 2;
  StartY := TOPBAR_H + Max(14, (FViewH - 470) div 2 - 6);

  if FBootRunning and (not FDemoMode) then
  begin
    W := Min(580, GridW);
    X := CX - W div 2;
    Y := TOPBAR_H + Max(24, (FViewH - 340) div 2);
    FillRoundRect(Canvas, X, Y + 4, W, 334, 20, MixColor(P.Bg, P.Shadow, 0.5));
    FillRoundRect(Canvas, X, Y, W, 334, 20, P.Card);
    StrokeRoundRect(Canvas, X, Y, W, 334, 20, P.CardBorder);
    DrawBrandGlyph(Canvas, CX - 26, Y + 26, 52, P);
    Sub := '正在准备对话与知识库环境';
    DrawTextAt(Canvas, CX - TextWidthOf(Canvas, Sub, 15.5, True) div 2, Y + 94, Sub, P.Text, 15.5, True);
    StageText := FBootText;
    if StageText = '' then
      StageText := '检查 Z-AgentHub 网关、RAG 索引与本地模型…';
    StageText := EllipsizeToWidth(Canvas, StageText, W - 64, 9.3, False);
    DrawTextAt(Canvas, CX - TextWidthOf(Canvas, StageText, 9.3, False) div 2, Y + 126,
      StageText, P.TextSub, 9.3);
    // progress track
    FillRoundRect(Canvas, X + 40, Y + 160, W - 80, 6, 3, MixColor(P.Card, P.Text, 0.10));
    if FBootPct >= 0 then
      FillRoundRect(Canvas, X + 40, Y + 160, Max(6, (W - 80) * Min(100, FBootPct) div 100), 6, 3, P.Accent)
    else
      FillRoundRect(Canvas, X + 40 + ((FAnimTick * 9) mod (W - 130)), Y + 160, 48, 6, 3, P.Accent);

    Steps[0] := '检查或启动内置 Z-AgentHub 网关';
    Steps[1] := '准备本地 GGUF 模型与推理服务';
    Steps[2] := '启用知识库 RAG 并连接对话能力';
    StepDone[0] := FBootStage in [ssLocal, ssDownload, ssGateway, ssReady];
    StepDone[1] := FBootStage in [ssGateway, ssReady];
    StepDone[2] := FBootStage = ssReady;
    Y := TOPBAR_H + Max(24, (FViewH - 340) div 2) + 196;
    for I := 0 to 2 do
    begin
      if StepDone[I] then
      begin
        FillCircle(Canvas, X + 42, Y, 18, P.AccentSoft);
        DrawCheckGlyph(Canvas, X + 51, Y + 9, P.AccentInk);
      end
      else
      begin
        FillCircle(Canvas, X + 42, Y, 18, MixColor(P.Card, P.Text, 0.08));
        FillCircle(Canvas, X + 48, Y + 6, 6, P.TextFaint);
      end;
      DrawTextAt(Canvas, X + 70, Y + 1, Steps[I], PickColor(StepDone[I], P.TextSub, P.Text), 9.3);
      Inc(Y, 32);
    end;
    Exit;
  end;

  // eyebrow pill
  Txt := 'Z-AGENTHUB WORKBENCH · V3.0';
  SW := TextWidthOf(Canvas, Txt, 7.8, True) + 30;
  FillRoundRect(Canvas, GridLeft, StartY, SW, 24, 9, P.AccentSoft);
  FillCircle(Canvas, GridLeft + 10, StartY + 9, 6, P.Accent);
  DrawTextAt(Canvas, GridLeft + 21, StartY + 5, Txt, P.AccentInk, 7.8, True);

  // hero title + subtitle
  Sub := '把问题交给它，把时间留给你。';
  DrawTextAt(Canvas, GridLeft, StartY + 34, Sub, P.Text, 22.5, True);
  Sub := '本地模型开箱即用；拖入代码与截图，接入知识库与智能体，一个窗口完成日常对话。';
  DrawTextAt(Canvas, GridLeft, StartY + 74, EllipsizeToWidth(Canvas, Sub, GridW, 9.4, False),
    P.TextSub, 9.4);

  // capability ribbon
  X := GridLeft;
  for I := 0 to 4 do
  begin
    case I of
      0: Txt := '本地模型';
      1: Txt := '拖入代码';
      2: Txt := '截图识别';
      3: Txt := '知识库 RAG';
      4: Txt := '智能体工具';
    end;
    SW := 24 + TextWidthOf(Canvas, Txt, 8, False);
    if X + SW <= GridLeft + GridW then
    begin
      FillRoundRect(Canvas, X, StartY + 108, SW, 26, 8, P.ChipBg);
      StrokeRoundRect(Canvas, X, StartY + 108, SW, 26, 8, P.ChipBorder);
      FillCircle(Canvas, X + 10, StartY + 117, 6, P.AccentInk);
      DrawTextAt(Canvas, X + 20, StartY + 112, Txt, P.TextSub, 8);
      Inc(X, SW + 6);
    end;
  end;

  // drop zone
  ZoneW := GridW;
  R := Rct(GridLeft, StartY + 148, GridLeft + ZoneW, StartY + 148 + 86);
  FillRoundRect(Canvas, R.Left, R.Top + 2, ZoneW, 86, 16, MixColor(P.Bg, P.Shadow, 0.35));
  FillRoundRect(Canvas, R.Left, R.Top, ZoneW, 86, 16,
    PickColor(IsHover(hkAttachFile, -1), P.AccentSoft, P.Card));
  StrokeRoundRect(Canvas, R.Left, R.Top, ZoneW, 86, 16,
    PickColor(IsHover(hkAttachFile, -1), P.Accent, P.CardBorder));
  FillRoundRect(Canvas, R.Left + 20, R.Top + 20, 46, 46, 13, P.AccentSoft);
  DrawFileGlyph(Canvas, R.Left + 37, R.Top + 35, P.AccentInk);
  DrawTextAt(Canvas, R.Left + 82, R.Top + 20, '拖入文件或图片到这里', P.Text, 10.5, True);
  DrawTextAt(Canvas, R.Left + 82, R.Top + 44,
    EllipsizeToWidth(Canvas, '支持代码 / 文本 / PDF / Office 与截图 · 也可 Ctrl+V 粘贴或 Ctrl+O 选择', ZoneW - 180, 8.4, False),
    P.TextSub, 8.4);
  // right action hint
  SW := 112;
  if ZoneW > 520 then
  begin
    Txt := '选择文件';
    R := Rct(GridLeft + ZoneW - 20 - 92, R.Top + 25, GridLeft + ZoneW - 20, R.Top + 61);
    FillRoundRect(Canvas, R.Left, R.Top, 92, 36, 10, P.Accent);
    DrawTextAt(Canvas, R.Left + (92 - TextWidthOf(Canvas, Txt, 9, True)) div 2, R.Top + 9,
      Txt, P.AccentText, 9, True);
  end;
  AddHit(hkAttachFile, Rct(GridLeft, StartY + 148, GridLeft + ZoneW, StartY + 148 + 86), -1);

  Titles[0] := '解释一段代码';
  Descs[0] := '拖入源码或粘贴片段，逐段讲清楚';
  Titles[1] := '读取项目文件';
  Descs[1] := '选择代码文件，总结结构与潜在问题';
  Titles[2] := '识别图片内容';
  Descs[2] := '拖入或粘贴截图，询问图中信息';
  Titles[3] := '检索知识库';
  Descs[3] := '导入文档，用 RAG 找到可引用的答案';
  CardW := (GridW - 12) div 2;
  for I := 0 to 3 do
  begin
    Col := I mod 2;
    Row := I div 2;
    X := GridLeft + Col * (CardW + 12);
    Y := StartY + 250 + Row * (82 + 12);
    R := Rct(X, Y, X + CardW, Y + 82);
    FillRoundRect(Canvas, R.Left, R.Top + 2, CardW, 82, 14, MixColor(P.Bg, P.Shadow, 0.3));
    FillRoundRect(Canvas, R.Left, R.Top, CardW, 82, 14,
      PickColor(IsHover(hkSuggestion, I), P.AccentSoft, P.Card));
    StrokeRoundRect(Canvas, R.Left, R.Top, CardW, 82, 14,
      PickColor(IsHover(hkSuggestion, I), P.Accent, P.CardBorder));
    FillRoundRect(Canvas, R.Left + 16, R.Top + 20, 40, 40, 12,
      PickColor(IsHover(hkSuggestion, I), P.Card, P.AccentSoft));
    case I of
      0: DrawTextAt(Canvas, R.Left + 26, R.Top + 29, '</>', P.AccentInk, 9.5, True, True);
      1: DrawFileGlyph(Canvas, R.Left + 28, R.Top + 32, P.AccentInk);
      2: DrawImageGlyph(Canvas, R.Left + 27, R.Top + 33, P.AccentInk);
      3: DrawBookGlyph(Canvas, R.Left + 36, R.Top + 40, P.AccentInk);
    end;
    DrawTextAt(Canvas, R.Left + 68, R.Top + 19, Titles[I], P.Text, 10.2, True);
    DrawTextAt(Canvas, R.Left + 68, R.Top + 43,
      EllipsizeToWidth(Canvas, Descs[I], CardW - 106, 8.3, False), P.TextSub, 8.3);
    DrawArrowRightGlyph(Canvas, R.Right - 24, R.Top + 41,
      PickColor(IsHover(hkSuggestion, I), P.AccentInk, P.TextFaint));
    AddHit(hkSuggestion, R, I);
  end;

  if FConnState = csOffline then
  begin
    Sub := '网关当前未连接：可打开“模型中心”重新检测，或在“设置”中检查网关地址。';
    DrawTextAt(Canvas, GridLeft + (GridW - TextWidthOf(Canvas, Sub, 8.4, False)) div 2,
      StartY + 438, Sub, P.Warn, 8.4);
  end
  else
  begin
    Sub := 'Enter 发送 · Shift+Enter 换行 · Ctrl+O 添加文件 · Ctrl+K 命令面板 · Ctrl+N 新对话';
    DrawTextAt(Canvas, GridLeft + (GridW - TextWidthOf(Canvas, Sub, 8.2, False)) div 2,
      StartY + 438, Sub, P.TextFaint, 8.2);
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

  DrawMessages(LEFT_W, ViewRight, ViewTop, ViewBottom);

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
  FillRoundRect(Canvas, R.Left, R.Top + 4, R.Right - R.Left, R.Bottom - R.Top, 18,
    MixColor(P.Bg, P.Shadow, 0.5));
  FillRoundRect(Canvas, R.Left, R.Top + 1, R.Right - R.Left, R.Bottom - R.Top, 18,
    MixColor(P.Bg, P.Shadow, 0.28));
  FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 18, P.Card);
  if FMemoFocused then
    StrokeRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 18, P.FocusRing, 2)
  else
    StrokeRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 18, P.BorderStrong);

  // attachment strip
  for I := 0 to High(FAttachLayout) do
  begin
    Item := FAttachLayout[I];
    MR := Rct(R.Left + 20 + Item.R.Left, R.Top + 14 + Item.R.Top,
      R.Left + 20 + Item.R.Right, R.Top + 14 + Item.R.Bottom);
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
  FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 10,
    PickColor(IsHover(hkAttachFile, -1), MixColor(P.AccentSoft, P.Accent, 0.20), P.AccentSoft));
  StrokeRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 10,
    PickColor(IsHover(hkAttachFile, -1), P.Accent, P.AccentRing));
  DrawPlusGlyph(Canvas, R.Left + 18, R.Top + 16, 4, P.AccentInk);
  DrawTextAt(Canvas, R.Left + 31, R.Top + 9, '添加文件', P.AccentInk, 9, True);
  AddHit(hkAttachFile, R, -1);

  R := FAttachImageBtnRect;
  FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 10,
    PickColor(IsHover(hkAttachImage, -1), P.CardHover, P.Bg));
  StrokeRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 10, P.ChipBorder);
  DrawImageGlyph(Canvas, R.Left + 14, R.Top + 11, P.TextSub);
  DrawTextAt(Canvas, R.Left + 36, R.Top + 9, '图片', P.Text, 9);
  AddHit(hkAttachImage, R, -1);

  R := FSpeakBtnRect;
  FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 10,
    PickColor(FSettings.TtsAutoSpeak, P.AccentSoft,
      PickColor(IsHover(hkSpeakToggle, -1), P.CardHover, P.Bg)));
  StrokeRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 10,
    PickColor(FSettings.TtsAutoSpeak, P.Accent, P.ChipBorder));
  DrawSpeakerGlyph(Canvas, R.Left + 15, R.Top + 16,
    PickColor(FSettings.TtsAutoSpeak, P.AccentInk, P.TextSub));
  DrawTextAt(Canvas, R.Left + 27, R.Top + 9, '播报',
    PickColor(FSettings.TtsAutoSpeak, P.AccentInk, P.Text), 9, FSettings.TtsAutoSpeak);
  if FSettings.TtsAutoSpeak then
    FillCircle(Canvas, R.Right - 9, R.Top + 10, 8, P.Accent);
  AddHit(hkSpeakToggle, R, -1);

  R := FAsrBtnRect;
  FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 10,
    PickColor(FVoiceAsr <> nil, P.AccentSoft,
      PickColor(IsHover(hkAsrToggle, -1), P.CardHover, P.Bg)));
  StrokeRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 10,
    PickColor(FVoiceAsr <> nil, P.Accent, P.ChipBorder));
  DrawMicGlyph(Canvas, R.Left + 15, R.Top + 15,
    PickColor(FVoiceAsr <> nil, P.AccentInk, P.TextSub));
  DrawTextAt(Canvas, R.Left + 27, R.Top + 9, '听写',
    PickColor(FVoiceAsr <> nil, P.AccentInk, P.Text), 9, FVoiceAsr <> nil);
  if FVoiceAsr <> nil then
    FillCircle(Canvas, R.Right - 9, R.Top + 10, 8, PickColor(FAsrOnline, P.Ok, P.Warn));
  AddHit(hkAsrToggle, R, -1);

  // shortcut hint between toolbar and send button
  TX := FAsrBtnRect.Right + 16;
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
      PickColor(IsHover(hkStop, -1), MixColor(P.ErrorBg, P.Err, 0.18), P.ErrorBg));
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
      FillCircle(Canvas, R.Left, R.Top, 38, MixColor(P.Card, P.Text, 0.10));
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
  PanelW := 356;
  X := FModelChipRect.Right - PanelW;
  if X < LEFT_W + 8 then
    X := LEFT_W + 8;
  if X + PanelW > W - 8 then
    X := W - 8 - PanelW;
  Y := TOPBAR_H - 6;
  if Length(FModels) > 0 then
    PanelH := 46 + Length(FModels) * 46 + 10 + 44
  else
    PanelH := 46 + 54 + 10 + 44;
  if Y + PanelH > H - 20 then
    PanelH := Max(120, H - 20 - Y);

  R := Rct(X, Y, X + PanelW, Y + PanelH);
  FillRoundRect(Canvas, R.Left, R.Top + 5, PanelW, PanelH, 16, MixColor(P.Bg, P.Shadow, 0.45));
  FillRoundRect(Canvas, R.Left, R.Top, PanelW, PanelH, 16, P.Card);
  StrokeRoundRect(Canvas, R.Left, R.Top, PanelW, PanelH, 16, P.BorderStrong);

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
        FillRoundRect(Canvas, RowR.Left, RowR.Top, RowR.Right - RowR.Left, 44, 11, P.HoverItem)
      else if Selected then
        FillRoundRect(Canvas, RowR.Left, RowR.Top, RowR.Right - RowR.Left, 44, 11, P.AccentSoft);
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

procedure TAgentChatForm.DrawKnowledgeArea(W, H: Integer);
var
  P: TPalette;
  ColW, MainLeft, HeroTop, TileW, TileH, I, J, Y, X, RowN, CardH, TotalH, MaxS: Integer;
  R, TileR, BtnR, ViewR, HR: TRect;
  Heights: array of Integer;
  Rows: TRunRows;
  RowWs: TIntArray;
  Sub, Txt, Badge, ValTxt, SubVal: string;
  EnabledOK, HoverCard: Boolean;
  DotC: TColor;
  ScrollTop, ScrollH, ThumbH, ThumbY: Integer;
  StartCard: Integer;
begin
  P := FPal;
  UpdateRagEditBounds;
  ColW := FRagSearchCard.Right - FRagSearchCard.Left;
  MainLeft := FRagSearchCard.Left;
  HeroTop := TOPBAR_H + 24;
  EnabledOK := FRagStatusLoaded and FRagStatus.Reachable and FRagStatus.Enabled;

  // ----- hero ---------------------------------------------------------------
  Txt := 'Z-AGENTHUB RETRIEVAL · LOCAL FIRST';
  BtnR := Rct(MainLeft, HeroTop, MainLeft + TextWidthOf(Canvas, Txt, 7.8, True) + 30, HeroTop + 24);
  FillRoundRect(Canvas, BtnR.Left, BtnR.Top, BtnR.Right - BtnR.Left, 24, 9, P.AccentSoft);
  FillCircle(Canvas, BtnR.Left + 10, BtnR.Top + 9, 6, P.Accent);
  DrawTextAt(Canvas, BtnR.Left + 21, BtnR.Top + 5, Txt, P.AccentInk, 7.8, True);

  DrawTextAt(Canvas, MainLeft, HeroTop + 34, '把资料变成可对话的知识', P.Text, 21.5, True);
  Sub := '文档在本地完成转换、切块与混合检索；聊天时开启“知识库”，回答会自动引用命中的资料。';
  DrawTextAt(Canvas, MainLeft, HeroTop + 74, EllipsizeToWidth(Canvas, Sub, ColW - 120, 9.3, False), P.TextSub, 9.3);

  // status pill (top right of hero)
  if not FRagStatusLoaded then
  begin
    Txt := '读取状态中';
    DotC := P.Warn;
  end
  else if EnabledOK then
  begin
    Txt := 'RAG 已启用';
    DotC := P.Ok;
  end
  else if not FRagStatus.Reachable then
  begin
    Txt := 'RAG 服务离线';
    DotC := P.Err;
  end
  else
  begin
    Txt := 'RAG 未启用';
    DotC := P.Warn;
  end;
  BtnR := Rct(MainLeft + ColW - 112, HeroTop + 1, MainLeft + ColW, HeroTop + 29);
  FillRoundRect(Canvas, BtnR.Left, BtnR.Top, 112, 28, 9, P.Card);
  StrokeRoundRect(Canvas, BtnR.Left, BtnR.Top, 112, 28, 9, P.CardBorder);
  FillCircle(Canvas, BtnR.Left + 12, BtnR.Top + 10, 8, DotC);
  DrawTextAt(Canvas, BtnR.Left + 26, BtnR.Top + 7, Txt, P.TextSub, 8.4, True);

  // ----- stat tiles ---------------------------------------------------------
  TileW := (ColW - 24) div 3;
  TileH := 64;
  for I := 0 to 2 do
  begin
    TileR := Rct(MainLeft + I * (TileW + 12), HeroTop + 112, MainLeft + I * (TileW + 12) + TileW, HeroTop + 112 + TileH);
    FillRoundRect(Canvas, TileR.Left, TileR.Top, TileW, TileH, 13, P.Card);
    StrokeRoundRect(Canvas, TileR.Left, TileR.Top, TileW, TileH, 13, P.CardBorder);
    case I of
      0:
        begin
          DrawTextAt(Canvas, TileR.Left + 14, TileR.Top + 10, '知识库规模', P.TextFaint, 7.8, True);
          if FRagStatusLoaded and FRagStatus.Enabled then
          begin
            ValTxt := IntToStr(FRagStatus.DocCount) + ' 篇 · ' + IntToStr(FRagStatus.ChunkCount) + ' 分块';
            SubVal := IntToStr(FRagStatus.VectorCount) + ' 条向量 · 随包可用';
          end
          else
          begin
            ValTxt := '—';
            SubVal := '等待 RAG 状态';
          end;
          DrawTextAt(Canvas, TileR.Left + 14, TileR.Top + 27, ValTxt, P.Text, 13, True);
          DrawTextAt(Canvas, TileR.Left + 14, TileR.Top + 47,
            EllipsizeToWidth(Canvas, SubVal, TileW - 28, 7.6, False), P.TextSub, 7.6);
        end;
      1:
        begin
          DrawTextAt(Canvas, TileR.Left + 14, TileR.Top + 10, '向量与检索', P.TextFaint, 7.8, True);
          if FRagStatusLoaded and FRagStatus.Enabled then
          begin
            if FRagStatus.EmbeddingMode = 'openai' then
              ValTxt := '远程 Embedding'
            else if (FRagStatus.EmbeddingMode = 'hash') or (FRagStatus.EmbeddingMode = 'hash_lexical') then
              ValTxt := '离线哈希向量'
            else if FRagStatus.EmbeddingMode <> '' then
              ValTxt := FRagStatus.EmbeddingMode
            else
              ValTxt := '内置向量';
            if FRagStatus.EmbeddingModel <> '' then
              SubVal := FRagStatus.EmbeddingModel + ' · 混合检索'
            else
              SubVal := 'BM25 + 哈希向量（离线可用）';
          end
          else
          begin
            ValTxt := '—';
            SubVal := 'BM25 + 向量混合检索';
          end;
          DrawTextAt(Canvas, TileR.Left + 14, TileR.Top + 27,
            EllipsizeToWidth(Canvas, ValTxt, TileW - 28, 13, True), P.Text, 13, True);
          DrawTextAt(Canvas, TileR.Left + 14, TileR.Top + 47,
            EllipsizeToWidth(Canvas, SubVal, TileW - 28, 7.6, False), P.TextSub, 7.6);
        end;
      2:
        begin
          DrawTextAt(Canvas, TileR.Left + 14, TileR.Top + 10, '文档转换器', P.TextFaint, 7.8, True);
          if FRagStatusLoaded and FRagStatus.Enabled then
            ValTxt := IfStrNonEmpty(FRagStatus.ConverterDesc, '内置转换器')
          else
            ValTxt := '—';
          DrawTextAt(Canvas, TileR.Left + 14, TileR.Top + 27,
            EllipsizeToWidth(Canvas, ValTxt, TileW - 28, 13, True), P.Text, 13, True);
          DrawTextAt(Canvas, TileR.Left + 14, TileR.Top + 47,
            'PDF / Word / Markdown / Excel / PPTX', P.TextSub, 7.6);
        end;
    end;
  end;

  // ----- search card --------------------------------------------------------
  R := FRagSearchCard;
  FillRoundRect(Canvas, R.Left, R.Top + 4, R.Right - R.Left, R.Bottom - R.Top, 16,
    MixColor(P.Bg, P.Shadow, 0.45));
  FillRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 16, P.Card);
  if FRagSearchFocused then
    StrokeRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 16, P.FocusRing, 2)
  else
    StrokeRoundRect(Canvas, R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, 16, P.BorderStrong);
  DrawSearchGlyph(Canvas, R.Left + 26, R.Top + 33, P.AccentInk);
  // native EdRagQuery sits over FRagQueryEditRect

  BtnR := FRagSearchBtnRect;
  if FRagSearchBusy then
  begin
    FillRoundRect(Canvas, BtnR.Left, BtnR.Top, BtnR.Right - BtnR.Left, 38, 11, MixColor(P.Card, P.Text, 0.08));
    DrawTextAt(Canvas, BtnR.Left + (116 - TextWidthOf(Canvas, '检索中…', 9.2, True)) div 2,
      BtnR.Top + 10, '检索中…', P.TextSub, 9.2, True);
  end
  else
  begin
    FillRoundRect(Canvas, BtnR.Left, BtnR.Top, BtnR.Right - BtnR.Left, 38, 11,
      PickColor(IsHover(hkRagSearch, -1), P.AccentHover, P.Accent));
    DrawTextAt(Canvas, BtnR.Left + (116 - TextWidthOf(Canvas, '检索知识库', 9.2, True)) div 2,
      BtnR.Top + 10, '检索知识库', P.AccentText, 9.2, True);
  end;
  AddHit(hkRagSearch, BtnR, -1);

  // sample chips
  Y := R.Top + 70;
  DrawTextAt(Canvas, R.Left + 22, Y + 5, '试试', P.TextFaint, 8, True);
  X := R.Left + 48;
  for I := 0 to 2 do
  begin
    case I of
      0: Txt := 'RAG 常见问题';
      1: Txt := 'Z-AgentHub 是什么';
      2: Txt := '怎样引用资料';
    end;
    CardH := 22 + TextWidthOf(Canvas, Txt, 8, False);
    if X + CardH > R.Right - 150 then
      Break;
    BtnR := Rct(X, Y, X + CardH, Y + 26);
    if IsHover(hkRagSample, I) then
      FillRoundRect(Canvas, BtnR.Left, BtnR.Top, CardH, 26, 8, P.AccentSoft)
    else
      FillRoundRect(Canvas, BtnR.Left, BtnR.Top, CardH, 26, 8, P.Bg);
    StrokeRoundRect(Canvas, BtnR.Left, BtnR.Top, CardH, 26, 8,
      PickColor(IsHover(hkRagSample, I), P.Accent, P.CardBorder));
    DrawTextAt(Canvas, BtnR.Left + 11, BtnR.Top + 6, Txt, P.TextSub, 8);
    AddHit(hkRagSample, BtnR, I);
    Inc(X, CardH + 6);
  end;
  Txt := 'TopK ' + IntToStr(Max(1, IfInt(FRagStatus.TopK > 0, FRagStatus.TopK, 5))) + ' · 混合检索';
  DrawTextAt(Canvas, R.Right - 20 - TextWidthOf(Canvas, Txt, 7.8, False), Y + 6, Txt, P.TextFaint, 7.8);

  // ----- results header -----------------------------------------------------
  Y := FRagSearchCard.Bottom + 14;
  DrawTextAt(Canvas, MainLeft + 2, Y, '检索结果', P.Text, 10.5, True);
  Sub := '';
  if FRagSearchBusy then
    Sub := '正在检索…'
  else if FRagSearchResult.Ok then
  begin
    Sub := IntToStr(Length(FRagSearchResult.Hits)) + ' 条结果';
    if FRagSearchResult.RetrievalMode <> '' then
      Sub := Sub + ' · ' + FRagSearchResult.RetrievalMode;
    if FRagSearchResult.ElapsedMs > 0 then
      Sub := Sub + ' · ' + FormatFloat('0', FRagSearchResult.ElapsedMs) + ' ms';
    if FRagSearchResult.Degraded <> '' then
      Sub := Sub + ' · ' + FRagSearchResult.Degraded;
  end
  else if FRagSearchResult.ErrorMsg <> '' then
    Sub := FRagSearchResult.ErrorMsg
  else
    Sub := '输入问题后按 Enter';
  DrawTextAt(Canvas, MainLeft + 2 + TextWidthOf(Canvas, '检索结果', 10.5, True) + 12, Y + 3,
    EllipsizeToWidth(Canvas, Sub, ColW - 110, 8.2, False), P.TextFaint, 8.2);

  ViewR := Rct(MainLeft - 4, FRagResultsTop - 4, MainLeft + ColW + 4, H - 12);
  ScrollTop := FRagResultsTop;
  ScrollH := Max(60, (H - 12) - FRagResultsTop);

  Canvas.Clipping := True;
  Canvas.ClipRect := Rct(MainLeft - 4, ScrollTop - 4, MainLeft + ColW + 4, H - 10);

  if FRagSearchBusy then
  begin
    R := Rct(MainLeft, FRagResultsTop, MainLeft + ColW, FRagResultsTop + 92);
    FillRoundRect(Canvas, R.Left, R.Top, ColW, 92, 14, P.Card);
    StrokeRoundRect(Canvas, R.Left, R.Top, ColW, 92, 14, P.CardBorder);
    Txt := '正在检索本地知识库' + Copy('...', 1, (FAnimTick div 4) mod 4);
    DrawTextAt(Canvas, R.Left + 22, R.Top + 24, Txt, P.Text, 10.5, True);
    DrawTextAt(Canvas, R.Left + 22, R.Top + 48,
      '混合检索 BM25 与向量索引，稍等片刻…', P.TextSub, 8.6);
    FillRoundRect(Canvas, R.Left + 22, R.Top + 70, ColW - 44, 4, 2, MixColor(P.Card, P.Text, 0.08));
    FillRoundRect(Canvas, R.Left + 22 + ((FAnimTick * 11) mod Max(1, ColW - 140)), R.Top + 70, 92, 4, 2, P.Accent);
  end
  else if not FRagStatusLoaded then
  begin
    R := Rct(MainLeft, FRagResultsTop, MainLeft + ColW, FRagResultsTop + 120);
    FillRoundRect(Canvas, R.Left, R.Top, ColW, 120, 14, P.Card);
    StrokeRoundRect(Canvas, R.Left, R.Top, ColW, 120, 14, P.CardBorder);
    DrawBrandGlyph(Canvas, R.Left + 22, R.Top + 22, 36, P);
    DrawTextAt(Canvas, R.Left + 72, R.Top + 22, '正在读取知识库状态', P.Text, 10.5, True);
    DrawTextAt(Canvas, R.Left + 72, R.Top + 44,
      '正在连接 Z-AgentHub RAG 接口 /v1/rag/status …', P.TextSub, 8.6);
    DrawTextAt(Canvas, R.Left + 72, R.Top + 70, '如果刚启动应用，稍等几秒即可。', P.TextFaint, 8.4);
  end
  else if not EnabledOK then
  begin
    R := Rct(MainLeft, FRagResultsTop, MainLeft + ColW, FRagResultsTop + 158);
    FillRoundRect(Canvas, R.Left, R.Top, ColW, 158, 14, P.Card);
    StrokeRoundRect(Canvas, R.Left, R.Top, ColW, 158, 14, P.ErrorBorder);
    FillRoundRect(Canvas, R.Left + 20, R.Top + 22, 42, 42, 12, P.ErrorBg);
    DrawTextAt(Canvas, R.Left + 34, R.Top + 31, '!', P.Err, 13, True);
    if not FRagStatus.Reachable then
      Txt := '无法连接 RAG 服务'
    else
      Txt := 'RAG 尚未启用';
    DrawTextAt(Canvas, R.Left + 76, R.Top + 22, Txt, P.Text, 11.5, True);
    if FRagStatus.ErrorMsg <> '' then
      Sub := FRagStatus.ErrorMsg
    else
      Sub := '检查网关地址，或确认 Z-AgentHub 配置里的 rag.enabled 已开启。';
    DrawTextAt(Canvas, R.Left + 76, R.Top + 46, EllipsizeToWidth(Canvas, Sub, ColW - 120, 8.8, False), P.TextSub, 8.8);
    DrawTextAt(Canvas, R.Left + 76, R.Top + 68,
      '随包运行时默认启用 RAG，本地索引位于应用数据目录；外部网关请按其配置为准。', P.TextFaint, 8.2);
    BtnR := Rct(R.Left + 76, R.Top + 108, R.Left + 76 + 104, R.Top + 142);
    FillRoundRect(Canvas, BtnR.Left, BtnR.Top, 104, 34, 10,
      PickColor(IsHover(hkRagRefresh, 7), P.AccentHover, P.Accent));
    DrawTextAt(Canvas, BtnR.Left + 26, BtnR.Top + 8, '重新检测', P.AccentText, 9, True);
    AddHit(hkRagRefresh, BtnR, 7);
  end
  else if not FRagSearchResult.Ok then
  begin
    // first-run prompt
    R := Rct(MainLeft, FRagResultsTop, MainLeft + ColW, FRagResultsTop + 152);
    FillRoundRect(Canvas, R.Left, R.Top, ColW, 152, 14, P.Card);
    StrokeRoundRect(Canvas, R.Left, R.Top, ColW, 152, 14, P.CardBorder);
    FillRoundRect(Canvas, R.Left + 22, R.Top + 24, 44, 44, 13, P.AccentSoft);
    DrawBookGlyph(Canvas, R.Left + 44, R.Top + 46, P.AccentInk);
    DrawTextAt(Canvas, R.Left + 80, R.Top + 24, '还没有检索', P.Text, 11.5, True);
    DrawTextAt(Canvas, R.Left + 80, R.Top + 48,
      '在上方输入问题，或点击示例；检索结果会显示片段、相关度与出处。', P.TextSub, 8.8);
    DrawTextAt(Canvas, R.Left + 80, R.Top + 72,
      '聊天时开启顶栏“知识库”开关，回答前会自动检索并把引用注入上下文。', P.TextFaint, 8.4);
    // three steps
    Txt := '① 导入文档';
    DrawTextAt(Canvas, R.Left + 24, R.Top + 110, Txt, P.AccentInk, 8.8, True);
    Txt := '② 检索验证';
    DrawTextAt(Canvas, R.Left + 140, R.Top + 110, Txt, P.AccentInk, 8.8, True);
    Txt := '③ 对话引用';
    DrawTextAt(Canvas, R.Left + 256, R.Top + 110, Txt, P.AccentInk, 8.8, True);
    if FRagSearchResult.ErrorMsg <> '' then
      DrawTextAt(Canvas, R.Left + 24, R.Top + 132,
        EllipsizeToWidth(Canvas, FRagSearchResult.ErrorMsg, ColW - 48, 8.2, False), P.Err, 8.2);
    BtnR := Rct(R.Right - 20 - 130, R.Top + 92, R.Right - 20, R.Top + 126);
    FillRoundRect(Canvas, BtnR.Left, BtnR.Top, 130, 34, 10,
      PickColor(IsHover(hkRagImport, -1), P.AccentHover, P.Accent));
    DrawTextAt(Canvas, BtnR.Left + 22, BtnR.Top + 8, '导入第一篇文档', P.AccentText, 8.8, True);
    AddHit(hkRagImport, BtnR, -1);
  end
  else if Length(FRagSearchResult.Hits) = 0 then
  begin
    R := Rct(MainLeft, FRagResultsTop, MainLeft + ColW, FRagResultsTop + 116);
    FillRoundRect(Canvas, R.Left, R.Top, ColW, 116, 14, P.Card);
    StrokeRoundRect(Canvas, R.Left, R.Top, ColW, 116, 14, P.CardBorder);
    DrawTextAt(Canvas, R.Left + 24, R.Top + 22, '没有命中相关片段', P.Text, 11, True);
    DrawTextAt(Canvas, R.Left + 24, R.Top + 48,
      '试试换一种问法、导入更多文档，或检查知识库是否已包含相关资料。', P.TextSub, 8.8);
    DrawTextAt(Canvas, R.Left + 24, R.Top + 72, '本次查询：' + FRagSearchResult.Query, P.TextFaint, 8.4);
  end
  else
  begin
    // measure first so scrolling clamps correctly
    SetLength(Heights, Length(FRagSearchResult.Hits));
    TotalH := 0;
    for I := 0 to High(FRagSearchResult.Hits) do
    begin
      RowN := WrapMessageText(FRagSearchResult.Hits[I].Text, ColW - 32, 9.2, False, Rows, RowWs);
      if RowN < 1 then
        RowN := 1;
      Heights[I] := 62 + RowN * 20 + 14;
      TotalH := TotalH + Heights[I];
      if I < High(FRagSearchResult.Hits) then
        Inc(TotalH, 12);
    end;
    FRagContentH := TotalH;
    MaxS := TotalH - ScrollH;
    if MaxS < 0 then
      MaxS := 0;
    if FRagScroll > MaxS then
      FRagScroll := MaxS;
    if FRagScroll < 0 then
      FRagScroll := 0;

    Y := FRagResultsTop - FRagScroll;
    for I := 0 to High(FRagSearchResult.Hits) do
    begin
      CardH := Heights[I];
      if (Y + CardH >= ScrollTop) and (Y <= H - 10) then
      begin
        R := Rct(MainLeft, Y, MainLeft + ColW, Y + CardH);
        HoverCard := IsHover(hkRagHit, I);
        FillRoundRect(Canvas, R.Left, R.Top + 2, ColW, CardH, 14, MixColor(P.Bg, P.Shadow, 0.28));
        FillRoundRect(Canvas, R.Left, R.Top, ColW, CardH, 14,
          PickColor(HoverCard, P.CardHover, P.Card));
        StrokeRoundRect(Canvas, R.Left, R.Top, ColW, CardH, 14,
          PickColor(HoverCard, P.Accent, P.CardBorder));
        // index badge
        FillRoundRect(Canvas, R.Left + 16, R.Top + 14, 28, 28, 9, P.AccentSoft);
        DrawTextAt(Canvas, R.Left + 16 + (28 - TextWidthOf(Canvas, '[' + IntToStr(I + 1) + ']', 7.8, True)) div 2,
          R.Top + 21, '[' + IntToStr(I + 1) + ']', P.AccentInk, 7.8, True);
        // title
        Txt := EllipsizeToWidth(Canvas, FRagSearchResult.Hits[I].Title, ColW - 48 - 100, 10, True);
        DrawTextAt(Canvas, R.Left + 54, R.Top + 12, Txt, P.Text, 10, True);
        // score
        Badge := FormatFloat('0.00', FRagSearchResult.Hits[I].Score);
        DrawTextAt(Canvas, R.Right - 16 - TextWidthOf(Canvas, Badge, 9.2, True), R.Top + 12,
          Badge, P.AccentInk, 9.2, True);
        DrawTextAt(Canvas, R.Right - 16 - TextWidthOf(Canvas, '相关度', 7.6, False), R.Top + 30,
          '相关度', P.TextFaint, 7.6);
        // meta
        Sub := Trim(FRagSearchResult.Hits[I].Heading);
        if Sub = '' then
          Sub := Trim(FRagSearchResult.Hits[I].Source)
        else if Trim(FRagSearchResult.Hits[I].Source) <> '' then
          Sub := Sub + ' · ' + ExtractFileName(FRagSearchResult.Hits[I].Source);
        DrawTextAt(Canvas, R.Left + 54, R.Top + 36,
          EllipsizeToWidth(Canvas, Sub, ColW - 54 - 86, 8.1, False), P.TextSub, 8.1);
        // snippet rows
        RowN := WrapMessageText(FRagSearchResult.Hits[I].Text, ColW - 32, 9.2, False, Rows, RowWs);
        if RowN < 1 then
          RowN := 1;
        for J := 0 to RowN - 1 do
          DrawRunRow(Rows[J], R.Left + 16, R.Top + 62 + J * 20, 9.2, P.TextSub, P.AccentInk, P.InlineCodeBg);
        HR := Rct(R.Left, Max(Y, ScrollTop - 4), R.Right, Min(Y + CardH, H - 10));
        if HR.Bottom > HR.Top then
          AddHit(hkRagHit, HR, I, FRagSearchResult.Hits[I].Title + ' — ' +
            IfStrNonEmpty(FRagSearchResult.Hits[I].Heading, FRagSearchResult.Hits[I].Source));
      end;
      Inc(Y, CardH + 12);
    end;

    // slim scrollbar when the hit list overflows
    if TotalH > ScrollH then
    begin
      ThumbH := Max(36, Round(ScrollH * ScrollH / TotalH));
      ThumbY := ScrollTop + Round((ScrollH - ThumbH) * FRagScroll / Max(1, MaxS));
      FillRoundRect(Canvas, W - SCROLLBAR_W + 4, ThumbY, 4, ThumbH, 2, P.ScrollThumb);
    end;
  end;

  Canvas.Clipping := False;
  // suppress unused warning for ViewR
  if ViewR.Left = 0 then ;
end;

procedure TAgentChatForm.DrawCommandPalette(W, H: Integer);
var
  P: TPalette;
  PanelW, PanelH, PanelX, PanelY, I, RowY, MaxRows, SW, TopIdx: Integer;
  R, RowR, IR: TRect;
  Txt, Sub: string;
  Selected: Boolean;
begin
  P := FPal;
  PanelW := Min(620, W - 80);
  if PanelW < 360 then
    PanelW := Max(320, W - 40);
  PanelX := (W - PanelW) div 2;
  PanelY := 84;
  MaxRows := (H - 180) div 46;
  if MaxRows < 4 then
    MaxRows := 4;
  if MaxRows > 9 then
    MaxRows := 9;
  if Length(FCommandItems) < MaxRows then
    MaxRows := Length(FCommandItems);
  PanelH := 62 + MaxRows * 46 + 36;
  if PanelY + PanelH > H - 24 then
    PanelY := Max(12, H - 24 - PanelH);
  FCommandRect := Rct(PanelX, PanelY, PanelX + PanelW, PanelY + PanelH);

  FillRoundRect(Canvas, PanelX, PanelY + 7, PanelW, PanelH, 16, MixColor(P.Bg, P.Shadow, 0.42));
  FillRoundRect(Canvas, PanelX, PanelY, PanelW, PanelH, 16, P.Card);
  StrokeRoundRect(Canvas, PanelX, PanelY, PanelW, PanelH, 16, P.BorderStrong);

  // search row (native EdCommand sits inside)
  DrawSearchGlyph(Canvas, PanelX + 24, PanelY + 29, P.AccentInk);
  FCommandEditRect := Rct(PanelX + 42, PanelY + 16, PanelX + PanelW - 18, PanelY + 44);
  EdCommand.SetBounds(FCommandEditRect.Left, FCommandEditRect.Top + 1,
    FCommandEditRect.Right - FCommandEditRect.Left, 26);
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;
  Canvas.Pen.Color := P.CardBorder;
  Canvas.MoveTo(PanelX + 12, PanelY + 56);
  Canvas.LineTo(PanelX + PanelW - 12, PanelY + 56);
  Canvas.Pen.Style := psClear;

  RowY := PanelY + 62;
  TopIdx := 0;
  if FCommandSel >= MaxRows then
    TopIdx := FCommandSel - MaxRows + 1;
  if TopIdx > Length(FCommandItems) - MaxRows then
    TopIdx := Length(FCommandItems) - MaxRows;
  if TopIdx < 0 then
    TopIdx := 0;
  for I := TopIdx to TopIdx + MaxRows - 1 do
  begin
    if I >= Length(FCommandItems) then
      Break;
    Selected := I = FCommandSel;
    RowR := Rct(PanelX + 8, RowY, PanelX + PanelW - 8, RowY + 44);
    if Selected then
    begin
      FillRoundRect(Canvas, RowR.Left, RowR.Top, RowR.Right - RowR.Left, 42, 10, P.AccentSoft);
      FillRoundRect(Canvas, RowR.Left, RowR.Top + 9, 3, 24, 2, P.Accent);
    end
    else if I = FCommandHover then
      FillRoundRect(Canvas, RowR.Left, RowR.Top, RowR.Right - RowR.Left, 42, 10, P.HoverItem);
    IR := Rct(RowR.Left + 10, RowY + 7, RowR.Left + 38, RowY + 35);
    FillRoundRect(Canvas, IR.Left, IR.Top, 28, 28, 8,
      PickColor(Selected, P.Card, P.ChipBg));
    StrokeRoundRect(Canvas, IR.Left, IR.Top, 28, 28, 8, P.ChipBorder);
    case FCommandItems[I].Kind of
      0: DrawPlusGlyph(Canvas, IR.Left + 14, IR.Top + 14, 4, P.AccentInk);
      1, 10: DrawChatGlyph(Canvas, IR.Left + 14, IR.Top + 14, P.AccentInk);
      2, 3, 5, 9: DrawBookGlyph(Canvas, IR.Left + 14, IR.Top + 14, P.AccentInk);
      4: DrawModelGlyph(Canvas, IR.Left + 14, IR.Top + 14, P.AccentInk);
      7: DrawMoonGlyph(Canvas, IR.Left + 14, IR.Top + 14, P.AccentInk, FTheme = tkDark, P.Card);
      8: DrawSlidersGlyph(Canvas, IR.Left + 14, IR.Top + 14, P.AccentInk);
    else
      DrawSparkGlyph(Canvas, IR.Left + 14, IR.Top + 14, P.AccentInk);
    end;
    Txt := EllipsizeToWidth(Canvas, FCommandItems[I].Title, PanelW - 190, 9.5, Selected);
    DrawTextAt(Canvas, RowR.Left + 46, RowY + 5, Txt, P.Text, 9.5, Selected);
    Sub := EllipsizeToWidth(Canvas, FCommandItems[I].Sub, PanelW - 190, 8, False);
    DrawTextAt(Canvas, RowR.Left + 46, RowY + 23, Sub, P.TextSub, 8);
    if FCommandItems[I].Shortcut <> '' then
    begin
      SW := TextWidthOf(Canvas, FCommandItems[I].Shortcut, 7.6, False) + 14;
      R := Rct(RowR.Right - 10 - SW, RowY + 12, RowR.Right - 10, RowY + 32);
      FillRoundRect(Canvas, R.Left, R.Top, SW, 20, 6, P.Bg);
      StrokeRoundRect(Canvas, R.Left, R.Top, SW, 20, 6, P.CardBorder);
      DrawTextAt(Canvas, R.Left + 7, R.Top + 4, FCommandItems[I].Shortcut, P.TextFaint, 7.6);
    end;
    AddHit(hkCmdItem, RowR, I);
    Inc(RowY, 46);
  end;

  // footer hints
  Sub := '↑↓ 选择 · Enter 执行 · Esc 关闭';
  DrawTextAt(Canvas, PanelX + 18, PanelY + PanelH - 27, Sub, P.TextFaint, 8);
  Txt := 'Z-AgentChat Command';
  DrawTextAt(Canvas, PanelX + PanelW - 18 - TextWidthOf(Canvas, Txt, 7.8, True), PanelY + PanelH - 27,
    Txt, P.TextFaint, 7.8, True);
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
  if Length(Paths) = 0 then
    Exit;
  if FWorkMode = wmKnowledge then
    StartRagIngestPaths(Paths)
  else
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
    3: SwitchWorkMode(wmKnowledge);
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
  UseRag: Boolean;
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

  UseRag := FRagAuto and (not FDemoMode) and (Trim(Prompt) <> '') and
    FRagStatusLoaded and FRagStatus.Reachable and FRagStatus.Enabled;
  if UseRag and (FRagChatJob = nil) then
  begin
    FPendingRagMsg := Msg;
    FStreaming := True;
    FAnimTick := 0;
    TimerAnim.Enabled := True;
    FRagChatJob := TRagJobThread.Create(rjSearch, FSettings.BaseURL, FSettings.ApiKey,
      Prompt, '', IfInt(FRagStatus.TopK > 0, FRagStatus.TopK, 5), DetectRuntime, @OnRagChatDone);
    FRagChatJob.Start;
    ShowToast('正在检索知识库，为回答准备引用…');
    Invalidate;
    Exit;
  end;
  TryStartSearchForMsg(Msg);
end;

procedure TAgentChatForm.StartAssistantReply;
var
  Body, Note, SearchNote, SearchQuery: string;
  I: Integer;
  ReusePlaceholder: Boolean;
begin
  if FCurrent = nil then
    Exit;
  Note := '';
  SearchNote := '';
  SearchQuery := '';
  for I := FCurrent.MessageCount - 1 downto 0 do
    if FCurrent.Messages[I].Role = crUser then
    begin
      Note := FCurrent.Messages[I].RagNote;
      SearchNote := FCurrent.Messages[I].SearchNote;
      SearchQuery := FCurrent.Messages[I].SearchQuery;
      Break;
    end;
  ReusePlaceholder := (FStreamMsg <> nil) and (FStreamMsg.Role = crAssistant) and
    (FCurrent.MessageCount > 0) and
    (FCurrent.Messages[FCurrent.MessageCount - 1] = FStreamMsg) and
    (Trim(FStreamMsg.Text) = '') and (not FStreamMsg.IsError);
  if ReusePlaceholder then
    FStreamMsg := FCurrent.Messages[FCurrent.MessageCount - 1]
  else
    FStreamMsg := FCurrent.AddMessage(crAssistant);
  FStreamMsg.Model := FModel;
  FStreamMsg.RagNote := Note;
  FStreamMsg.SearchNote := SearchNote;
  FStreamMsg.SearchQuery := SearchQuery;
  FStreaming := True;
  FSpeakBuffer := '';
  FSpeakCodeFence := False;
  if FVoiceSpeaker <> nil then
    FVoiceSpeaker.StopAll;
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
  if PrevUser <> nil then
  begin
    PrevUser.SearchNote := '';
    PrevUser.SearchContext := '';
    PrevUser.SearchQuery := '';
  end;
  SaveSession(FCurrent);
  FStickBottom := True;
  FSnapScroll := False;
  FNeedChatLayout := True;
  TryStartSearchForMsg(PrevUser);
end;

procedure TAgentChatForm.DoStop;
begin
  if not FStreaming then
    Exit;
  if FSearchJob <> nil then
  begin
    FSearchJob.RequestCancel;
    ShowToast('正在停止联网搜索…');
    Exit;
  end;
  if FRequest = nil then
  begin
    if FRagChatJob <> nil then
      ShowToast('正在检索知识库，请稍候…');
    Exit;
  end;
  FSpeakBuffer := '';
  if FVoiceSpeaker <> nil then
    FVoiceSpeaker.StopAll;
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
  SpeakAssistantDelta(ADelta);
end;

procedure TAgentChatForm.HandleRequestDone(const AFullText, AError: string; ACancelled: Boolean);
begin
  FStreaming := False;
  FRequest := nil;
  if FSettings.TtsAutoSpeak then
  begin
    if ACancelled or (AError <> '') then
    begin
      FSpeakBuffer := '';
      if FVoiceSpeaker <> nil then
        FVoiceSpeaker.StopAll;
    end
    else
      FlushSpeakBuffer(True);
  end;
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
      FSearchExePath := LocateZSearchExe(FSettings.SearchExe);
      ApplyVoiceSettings;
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
    if (not FDemoMode) and (FRagStatusJob = nil) then
      StartRagRefresh;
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
  M.RagNote := '已参考知识库 · 《Z-AgentHub 网关架构说明》';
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


{ --------------------------------------------------------------------------- }
{ v3 workspace: knowledge base (RAG), command palette and v3 extras               }
{ --------------------------------------------------------------------------- }

procedure TAgentChatForm.SwitchWorkMode(AMode: TWorkMode);
begin
  if FModelMenuOpen then
    FModelMenuOpen := False;
  if FCommandOpen then
    CloseCommandPalette;
  FWorkMode := AMode;
  if FWorkMode = wmKnowledge then
  begin
    EdRagQuery.Visible := True;
    EdRagQuery.BringToFront;
    UpdateRagEditBounds;
    if (not FDemoMode) and (not FRagStatusLoaded) and (FRagStatusJob = nil) then
      StartRagRefresh;
    UpdateChromeLayout;
    UpdateComposerLayout;
    Invalidate;
    if not FDemoMode then
    begin
      if EdRagQuery.CanFocus then
        EdRagQuery.SetFocus;
    end;
  end
  else
  begin
    EdRagQuery.Visible := False;
    UpdateChromeLayout;
    UpdateComposerLayout;
    FNeedChatLayout := True;
    Invalidate;
    if not FDemoMode then
      MemoInput.SetFocus;
  end;
end;

procedure TAgentChatForm.StartRagRefresh;
var
  Paths: TRuntimePaths;
begin
  if FDemoMode then
    Exit;
  if FRagStatusJob <> nil then
    Exit;
  Paths := DetectRuntime;
  FRagStatusJob := TRagJobThread.Create(rjStatus, FSettings.BaseURL, FSettings.ApiKey,
    '', '', 0, Paths, @OnRagStatusDone);
  FRagStatusJob.Start;
end;

procedure TAgentChatForm.StartRagDocsLoad;
var
  Paths: TRuntimePaths;
begin
  if FDemoMode or (FRagStatusJob <> nil) then
    Exit;
  Paths := DetectRuntime;
  FRagStatusJob := TRagJobThread.Create(rjDocs, FSettings.BaseURL, FSettings.ApiKey,
    '', '', 0, Paths, @OnRagStatusDone);
  FRagStatusJob.Start;
end;

procedure TAgentChatForm.OnRagStatusDone(AJob: TRagJobThread);
begin
  FRagStatusJob := nil;
  if AJob = nil then
    Exit;
  if AJob.Kind = rjStatus then
  begin
    FRagStatus := AJob.Status;
    FRagStatusLoaded := True;
    if (not AJob.Ok) and (not FRagStatus.Reachable) and (AJob.ErrorMsg <> '') then
      FRagStatus.ErrorMsg := AJob.ErrorMsg;
    if FRagStatus.Reachable and FRagStatus.Enabled then
      StartRagDocsLoad;
    Invalidate;
  end
  else if AJob.Kind = rjDocs then
  begin
    if AJob.Ok then
      FRagDocs := AJob.Docs
    else
      SetLength(FRagDocs, 0);
    if FDocScroll > Length(FRagDocs) * 64 then
      FDocScroll := 0;
    Invalidate;
  end;
end;

procedure TAgentChatForm.StartRagSearch(const AQuery: string);
var
  Q: string;
  Paths: TRuntimePaths;
begin
  Q := Trim(AQuery);
  if Q = '' then
  begin
    ShowToast('请输入要检索的问题');
    Exit;
  end;
  if FDemoMode then
  begin
    BuildDemoRag;
    Invalidate;
    Exit;
  end;
  if FRagSearchBusy then
    Exit;
  FRagQuery := Q;
  FRagSearchBusy := True;
  FRagSearchResult := Default(TRagSearchResult);
  FRagSearchResult.Query := Q;
  FRagScroll := 0;
  FRagContentH := 0;
  Invalidate;
  Paths := DetectRuntime;
  FRagSearchJob := TRagJobThread.Create(rjSearch, FSettings.BaseURL, FSettings.ApiKey,
    Q, '', IfInt(FRagStatus.TopK > 0, FRagStatus.TopK, 5), Paths, @OnRagSearchDone);
  FRagSearchJob.Start;
end;

procedure TAgentChatForm.OnRagSearchDone(AJob: TRagJobThread);
begin
  FRagSearchJob := nil;
  FRagSearchBusy := False;
  if AJob <> nil then
  begin
    if AJob.Ok then
      FRagSearchResult := AJob.Search
    else
    begin
      FRagSearchResult := AJob.Search;
      FRagSearchResult.Ok := False;
      if AJob.ErrorMsg <> '' then
        FRagSearchResult.ErrorMsg := AJob.ErrorMsg;
      if FRagSearchResult.Query = '' then
        FRagSearchResult.Query := FRagQuery;
    end;
  end;
  FRagScroll := 0;
  Invalidate;
end;

procedure TAgentChatForm.OnRagChatDone(AJob: TRagJobThread);
var
  Msg: TChatMessage;
begin
  FRagChatJob := nil;
  Msg := FPendingRagMsg;
  FPendingRagMsg := nil;
  if (AJob <> nil) and AJob.Ok and AJob.Search.Ok and (Length(AJob.Search.Hits) > 0) then
  begin
    if Msg <> nil then
    begin
      Msg.RagContext := RagContextFromHits(AJob.Search.Hits, 4, 6000);
      Msg.RagNote := RagNoteFromHits(AJob.Search.Hits, 3);
      if FCurrent <> nil then
        SaveSession(FCurrent);
    end;
  end;
  FNeedChatLayout := True;
  if (FCurrent <> nil) and FStreaming then
    TryStartSearchForMsg(Msg)
  else
    FStreaming := False;
end;

function TAgentChatForm.SearchHistoryHint: string;
var
  Lines: TStringList;
  I, LastIdx, StartIdx: Integer;
  M: TChatMessage;
  Txt, Prefix: string;
begin
  Result := '';
  if FCurrent = nil then
    Exit;
  Lines := TStringList.Create;
  try
    LastIdx := FCurrent.MessageCount - 1;
    if (LastIdx >= 0) and (FCurrent.Messages[LastIdx].Role = crUser) then
      Dec(LastIdx);
    StartIdx := Max(0, LastIdx - 5);
    for I := StartIdx to LastIdx do
    begin
      M := FCurrent.Messages[I];
      Txt := CollapseWhitespace(M.Text);
      if Txt = '' then
        Continue;
      if M.Role = crUser then
        Prefix := '用户：'
      else
        Prefix := '助手：';
      Lines.Add(Prefix + Utf8Ellipsize(Txt, 260));
    end;
    Result := Lines.Text;
    if Length(Result) > 1600 then
      SetLength(Result, 1600);
  finally
    Lines.Free;
  end;
end;

procedure TAgentChatForm.TryStartSearchForMsg(AMsg: TChatMessage);
var
  Mode: TSearchMode;
  ExePath, Prompt, History: string;
  Job: TSearchJobThread;
begin
  if FCurrent = nil then
  begin
    StartAssistantReply;
    Exit;
  end;
  if FDemoMode or (AMsg = nil) or (Trim(AMsg.Text) = '') then
  begin
    StartAssistantReply;
    Exit;
  end;
  Mode := SearchModeFromStr(FSettings.SearchMode);
  if Mode = smOff then
  begin
    StartAssistantReply;
    Exit;
  end;
  if FSearchJob <> nil then
  begin
    StartAssistantReply;
    Exit;
  end;

  ExePath := LocateZSearchExe(FSettings.SearchExe);
  FSearchExePath := ExePath;
  if ExePath = '' then
  begin
    if not FSearchNoExeHinted then
    begin
      ShowToast('未找到 ZSearch Studio，本次直接对话；可在“设置 → ZSearch 联动…”配置');
      FSearchNoExeHinted := True;
    end;
    StartAssistantReply;
    Exit;
  end;

  Prompt := Trim(AMsg.Text);
  History := SearchHistoryHint;
  FPendingSearchMsg := AMsg;
  FSearchMsg := FCurrent.AddMessage(crAssistant);
  FStreamMsg := FSearchMsg;
  FStreaming := True;
  FModelMenuOpen := False;
  FStickBottom := True;
  FUnseenAway := False;
  FAnimTick := 0;
  TimerAnim.Enabled := True;
  FNeedChatLayout := True;

  Job := TSearchJobThread.Create(FSettings.BaseURL, FSettings.ApiKey, FModel,
    SearchModeToStr(Mode), ExePath, FSettings.SearchEngines, Prompt, History,
    FSettings.SearchTimeoutSec, @OnSearchJobDone);
  FSearchJob := Job;
  Job.Start;
  ShowToast('正在判断是否需要联网搜索…');
  Invalidate;
end;

procedure TAgentChatForm.OnSearchJobDone(AJob: TSearchJobThread);
var
  Msg: TChatMessage;
  Outc: TSearchOutcome;
  LastIdx: Integer;
begin
  FSearchJob := nil;
  if AJob = nil then
  begin
    FStreaming := False;
    FStreamMsg := nil;
    FSearchMsg := nil;
    FNeedChatLayout := True;
    Invalidate;
    Exit;
  end;
  Outc := AJob.Outcome;
  Msg := FPendingSearchMsg;
  FPendingSearchMsg := nil;

  if AJob.Cancelled or (Outc.Error = '已取消') then
  begin
    if (FCurrent <> nil) and (FSearchMsg <> nil) and (FCurrent.MessageCount > 0) then
    begin
      LastIdx := FCurrent.MessageCount - 1;
      if FCurrent.Messages[LastIdx] = FSearchMsg then
        FCurrent.RemoveMessage(LastIdx);
    end;
    FSearchMsg := nil;
    FStreamMsg := nil;
    FStreaming := False;
    FNeedChatLayout := True;
    if FCurrent <> nil then
      SaveSession(FCurrent);
    ShowToast('已停止联网搜索');
    Invalidate;
    Exit;
  end;

  if Outc.Skipped then
  begin
    FNeedChatLayout := True;
    StartAssistantReply;
    Exit;
  end;

  if (not Outc.Ok) or (Trim(Outc.Context) = '') then
  begin
    if Trim(Outc.Error) <> '' then
      ShowToast('联网搜索未完成：' + Utf8Ellipsize(Outc.Error, 36) + '，继续直接回答')
    else
      ShowToast('联网搜索没有可用来源，继续直接回答');
    FNeedChatLayout := True;
    StartAssistantReply;
    Exit;
  end;

  if Msg <> nil then
  begin
    Msg.SearchContext := Outc.Context;
    Msg.SearchNote := Outc.Note;
    Msg.SearchQuery := Outc.Query;
  end;
  if FCurrent <> nil then
    SaveSession(FCurrent);
  FNeedChatLayout := True;
  ShowToast(Outc.Note + ' · 正在生成带引用回答…');
  StartAssistantReply;
end;

procedure TAgentChatForm.StartNextAssistantAfterSearch;
begin
  StartAssistantReply;
end;

procedure TAgentChatForm.DoOpenSearchConfig;
var
  Dlg: TSearchConfigForm;
begin
  Dlg := TSearchConfigForm.Create(Self);
  try
    Dlg.LoadFromConfig(FSettings, FTheme);
    if Dlg.ShowModal = mrOk then
    begin
      FSettings.Save(SettingsFile);
      FSearchExePath := LocateZSearchExe(FSettings.SearchExe);
      ShowToast('ZSearch 联动设置已保存');
      Invalidate;
    end;
  finally
    Dlg.Free;
  end;
end;

procedure TAgentChatForm.DoOpenZSearchForCurrent;
var
  Q, ExePath: string;
  I: Integer;
begin
  Q := Trim(MemoInput.Text);
  if (Q = '') and (FCurrent <> nil) then
    for I := FCurrent.MessageCount - 1 downto 0 do
      if FCurrent.Messages[I].Role = crUser then
      begin
        Q := Trim(FCurrent.Messages[I].Text);
        Break;
      end;
  ExePath := LocateZSearchExe(FSettings.SearchExe);
  FSearchExePath := ExePath;
  if ExePath = '' then
  begin
    ShowToast('未找到 ZSearch Studio，请在“设置 → ZSearch 联动…”中配置');
    Exit;
  end;
  if LaunchZSearchStudio(ExePath, Q) then
  begin
    if Q <> '' then
      ShowToast('已在 ZSearch Studio 中打开当前内容')
    else
      ShowToast('已打开 ZSearch Studio');
  end
  else
    ShowToast('无法启动 ZSearch Studio');
end;

procedure TAgentChatForm.ApplyVoiceSettings;
var
  WasListening: Boolean;
begin
  if FVoiceSpeaker <> nil then
  begin
    FVoiceSpeaker.Configure(FSettings.TtsURL, FSettings.TtsVoice,
      FSettings.TtsEngine, FSettings.TtsSpeed);
    if not FSettings.TtsAutoSpeak then
      FVoiceSpeaker.StopAll;
  end;
  WasListening := FVoiceAsr <> nil;
  if WasListening then
    StopAsrListener;
  if (not FDemoMode) and (FSettings.AsrAutoListen or WasListening) then
  begin
    if FSettings.AsrAutoListen then
      StartAsrListener;
  end;
  Invalidate;
end;

procedure TAgentChatForm.DoOpenVoiceConfig;
var
  Dlg: TVoiceConfigForm;
begin
  Dlg := TVoiceConfigForm.Create(Self);
  try
    Dlg.LoadFromConfig(FSettings, FTheme);
    if Dlg.ShowModal = mrOk then
    begin
      FSettings.Save(SettingsFile);
      ApplyVoiceSettings;
      ShowToast('语音联动设置已保存');
      Invalidate;
    end;
  finally
    Dlg.Free;
  end;
end;

procedure TAgentChatForm.DoToggleSpeak;
var
  Err: string;
  Launched, Ready: Boolean;
  Note: string;
begin
  FSettings.TtsAutoSpeak := not FSettings.TtsAutoSpeak;
  Note := '';
  if FSettings.TtsAutoSpeak then
  begin
    Ready := VoiceProbe(FSettings.TtsURL, Err);
    if not Ready then
    begin
      ShowToast('正在启动本地 zTTS-Studio…');
      Ready := VoiceEnsureStudioRunning(FSettings.TtsURL, 'tts', 30000, Launched, Err);
      if Ready and Launched then
        Note := '（已自动启动本地 Studio）'
      else if not Ready then
        Note := '；但 zTTS-Studio 未连接：' + Err;
    end;
  end;
  FSettings.Save(SettingsFile);
  if FVoiceSpeaker <> nil then
  begin
    FVoiceSpeaker.Configure(FSettings.TtsURL, FSettings.TtsVoice,
      FSettings.TtsEngine, FSettings.TtsSpeed);
    if not FSettings.TtsAutoSpeak then
      FVoiceSpeaker.StopAll;
  end;
  if FSettings.TtsAutoSpeak then
    ShowToast('语音播报已开启：' + FSettings.TtsVoice + '（边生成边按句播报）' + Note)
  else
    ShowToast('语音播报已关闭');
  Invalidate;
end;

procedure TAgentChatForm.StartAsrListener;
begin
  if FVoiceAsr <> nil then
    Exit;
  FAsrOnline := False;
  FAsrStateKnown := False;
  FAsrLastErr := '';
  FVoiceAsr := TVoiceAsrListener.Create(FSettings.AsrURL, FSettings.AsrTarget);
  Invalidate;
end;

procedure TAgentChatForm.StopAsrListener;
begin
  if FVoiceAsr <> nil then
  begin
    FVoiceAsr.Terminate;
    FVoiceAsr.WaitFor;
    FreeAndNil(FVoiceAsr);
  end;
  FAsrOnline := False;
  FAsrStateKnown := False;
  FAsrLastErr := '';
  Invalidate;
end;

procedure TAgentChatForm.DoToggleAsr;
var
  Err, AsrNote: string;
  Launched: Boolean;
begin
  AsrNote := '';
  if FVoiceAsr <> nil then
  begin
    StopAsrListener;
    FSettings.AsrAutoListen := False;
    FSettings.Save(SettingsFile);
    ShowToast('语音听写已关闭');
  end
  else
  begin
    if not VoiceProbe(FSettings.AsrURL, Err) then
    begin
      ShowToast('正在启动本地 zASR-Studio…');
      if VoiceEnsureStudioRunning(FSettings.AsrURL, 'asr', 30000, Launched, Err) then
        AsrNote := '（已自动启动本地 Studio）'
      else
        AsrNote := '；但 zASR-Studio 未连接：' + Err;
    end;
    FSettings.AsrAutoListen := True;
    FSettings.Save(SettingsFile);
    StartAsrListener;
    if AsrNote = '' then
      ShowToast('语音听写已开启，正在连接 zASR-Studio…')
    else
      ShowToast('语音听写已开启' + AsrNote);
  end;
  Invalidate;
end;

procedure TAgentChatForm.AppendAsrText(const AText: string);
var
  T, Cur: string;
begin
  T := Trim(AText);
  if T = '' then
    Exit;
  if FWorkMode <> wmChat then
    SwitchWorkMode(wmChat);
  Cur := MemoInput.Text;
  if (Cur <> '') and (not (Cur[Length(Cur)] in [' ', #9, #10, #13])) then
    Cur := Cur + ' ';
  MemoInput.Text := Cur + T;
  MemoInput.SelStart := Length(MemoInput.Text);
  MemoInput.SelLength := 0;
  UpdatePlaceholder;
  UpdateComposerLayout;
  FNeedChatLayout := True;
  Invalidate;
  if MemoInput.CanFocus then
    MemoInput.SetFocus;
  ShowToast('语音已填入：' + Copy(T, 1, 34));
end;

procedure TAgentChatForm.SpeakAssistantDelta(const ADelta: string);
var
  Speakable: string;
  Parts: TStringArray;
  I: Integer;
  Cleaned: string;
begin
  if (not FSettings.TtsAutoSpeak) or (FVoiceSpeaker = nil) or (ADelta = '') then
    Exit;
  Speakable := VoiceFilterStreamCode(FSpeakCodeFence, ADelta);
  if Speakable = '' then
    Exit;
  FSpeakBuffer := FSpeakBuffer + Speakable;
  Parts := VoiceExtractSentences(FSpeakBuffer, False);
  for I := 0 to High(Parts) do
  begin
    Cleaned := VoiceTextForSpeech(Parts[I]);
    if Cleaned <> '' then
      FVoiceSpeaker.Enqueue(Cleaned);
  end;
end;

procedure TAgentChatForm.FlushSpeakBuffer(AFlush: Boolean);
var
  Parts: TStringArray;
  I: Integer;
  Cleaned: string;
begin
  if (FVoiceSpeaker = nil) or (FSpeakBuffer = '') then
    Exit;
  Parts := VoiceExtractSentences(FSpeakBuffer, AFlush);
  for I := 0 to High(Parts) do
  begin
    Cleaned := VoiceTextForSpeech(Parts[I]);
    if Cleaned <> '' then
      FVoiceSpeaker.Enqueue(Cleaned);
  end;
end;

procedure TAgentChatForm.PumpVoiceEvents;
var
  Err: string;
  Online: Boolean;
  Texts: TStringArray;
  I: Integer;
begin
  if FVoiceSpeaker <> nil then
  begin
    while FVoiceSpeaker.TakeError(Err) do
      ShowToast('语音播报不可用：' + Copy(Err, 1, 52) + ' · 请在“设置 → 语音联动…”检查 zTTS-Studio');
  end;
  if FVoiceAsr <> nil then
  begin
    if FVoiceAsr.TakeState(Online, Err) then
    begin
      if (not FAsrStateKnown) or (FAsrOnline <> Online) then
      begin
        FAsrStateKnown := True;
        FAsrOnline := Online;
        if Online then
          ShowToast('zASR-Studio 已连接，听写结果会自动填入输入框')
        else
          ShowToast('语音听写未连接：' + Copy(Err, 1, 48) + ' · 请在“设置 → 语音联动…”检查');
        Invalidate;
      end;
      FAsrLastErr := Err;
    end;
    Texts := FVoiceAsr.DrainTexts;
    for I := 0 to High(Texts) do
      AppendAsrText(Texts[I]);
  end;
end;

procedure TAgentChatForm.StartNextRagIngest;
var
  Path: string;
  Paths: TRuntimePaths;
begin
  if FRagManageJob <> nil then
    Exit;
  if Length(FRagIngestQueue) = 0 then
  begin
    FRagBusyText := '';
    Exit;
  end;
  Path := FRagIngestQueue[0];
  Delete(FRagIngestQueue, 0, 1);
  FRagBusyText := '正在导入 ' + ExtractFileName(Path) + ' …';
  Paths := DetectRuntime;
  FRagManageJob := TRagJobThread.Create(rjIngest, FSettings.BaseURL, FSettings.ApiKey,
    '', Path, 0, Paths, @OnRagManageDone);
  FRagManageJob.Start;
  Invalidate;
end;

procedure TAgentChatForm.StartRagIngestPaths(const APaths: TStringArray);
begin
  if FDemoMode then
  begin
    ShowToast('演示模式不写入知识库');
    Exit;
  end;
  if FRagManageJob <> nil then
  begin
    ShowToast('正在处理知识库任务，请稍候再导入');
    Exit;
  end;
  if Length(APaths) = 0 then
    Exit;
  FRagIngestQueue := Copy(APaths);
  FRagIngestDone := 0;
  FRagIngestFailed := 0;
  FRagImportSummary := '';
  FRagLastError := '';
  FRagBusyText := '准备导入…';
  StartNextRagIngest;
end;

procedure TAgentChatForm.OnRagManageDone(AJob: TRagJobThread);
var
  Title: string;
  Total: Integer;
begin
  if AJob = nil then
    Exit;
  if AJob.Kind = rjIngest then
  begin
    Total := FRagIngestDone + FRagIngestFailed + 1;
    if AJob.Ok then
    begin
      Inc(FRagIngestDone);
      Title := Trim(AJob.ErrorMsg);
      if Title <> '' then
      begin
        if FRagImportSummary <> '' then
          FRagImportSummary := FRagImportSummary + '、';
        FRagImportSummary := FRagImportSummary + Title;
      end;
    end
    else
    begin
      Inc(FRagIngestFailed);
      Title := Trim(AJob.ErrorMsg);
      if Title <> '' then
        FRagLastError := Title;
    end;
    FRagManageJob := nil;
    if Length(FRagIngestQueue) > 0 then
    begin
      FRagBusyText := '已完成 ' + IntToStr(Total) + ' 篇，继续导入…';
      StartNextRagIngest;
      Invalidate;
      Exit;
    end;
    FRagBusyText := '';
    if (FRagIngestFailed = 0) and (FRagIngestDone > 0) then
      ShowToast('已导入 ' + IntToStr(FRagIngestDone) + ' 篇：' + Copy(FRagImportSummary, 1, 42))
    else if FRagIngestDone > 0 then
      ShowToast('导入完成：成功 ' + IntToStr(FRagIngestDone) + ' 篇，失败 ' + IntToStr(FRagIngestFailed) + ' 篇')
    else if FRagLastError <> '' then
      ShowToast('导入失败：' + Copy(FRagLastError, 1, 46))
    else
      ShowToast('导入失败');
    FRagSearchResult := Default(TRagSearchResult);
    StartRagRefresh;
    Invalidate;
  end
  else if AJob.Kind = rjDelete then
  begin
    FRagManageJob := nil;
    FRagBusyText := '';
    if AJob.Ok then
    begin
      ShowToast('文档已删除');
      FRagSearchResult := Default(TRagSearchResult);
      StartRagRefresh;
    end
    else
      ShowToast('删除失败：' + Copy(AJob.ErrorMsg, 1, 46));
    Invalidate;
  end;
end;

procedure TAgentChatForm.StartRagDelete(const ADocId: string);
var
  Paths: TRuntimePaths;
begin
  if FDemoMode then
  begin
    ShowToast('演示模式不删除文档');
    Exit;
  end;
  if FRagManageJob <> nil then
  begin
    ShowToast('正在处理知识库任务，请稍候');
    Exit;
  end;
  if Trim(ADocId) = '' then
    Exit;
  FRagBusyText := '正在删除文档…';
  Paths := DetectRuntime;
  FRagManageJob := TRagJobThread.Create(rjDelete, FSettings.BaseURL, FSettings.ApiKey,
    '', ADocId, 0, Paths, @OnRagManageDone);
  FRagManageJob.Start;
  Invalidate;
end;

procedure TAgentChatForm.DoRagSearch;
begin
  if Trim(EdRagQuery.Text) = '' then
  begin
    ShowToast('请输入要检索的问题');
    if EdRagQuery.CanFocus then
      EdRagQuery.SetFocus;
    Exit;
  end;
  StartRagSearch(EdRagQuery.Text);
end;

procedure TAgentChatForm.DoRagImport;
var
  Paths: TStringArray;
  I: Integer;
begin
  if FDemoMode then
  begin
    ShowToast('演示模式不导入文档');
    Exit;
  end;
  if FRagManageJob <> nil then
  begin
    ShowToast('正在处理知识库任务，请稍候');
    Exit;
  end;
  if not OpenDialogRag.Execute then
    Exit;
  SetLength(Paths, OpenDialogRag.Files.Count);
  for I := 0 to OpenDialogRag.Files.Count - 1 do
    Paths[I] := OpenDialogRag.Files[I];
  StartRagIngestPaths(Paths);
end;

procedure TAgentChatForm.DoRagRefresh;
begin
  if FDemoMode then
  begin
    BuildDemoRag;
    Invalidate;
    Exit;
  end;
  if FRagManageJob <> nil then
  begin
    ShowToast('文档正在导入或删除，稍后会自动刷新');
    Exit;
  end;
  FRagStatusLoaded := False;
  StartRagRefresh;
  ShowToast('正在刷新知识库状态…');
  Invalidate;
end;

procedure TAgentChatForm.DoRagSample(AIndex: Integer);
var
  Q: string;
begin
  case AIndex of
    0: Q := '知识库 RAG 常见问题';
    1: Q := 'Z-AgentHub 是什么';
    2: Q := '如何在对话中引用资料';
  else
    Q := '知识库';
  end;
  EdRagQuery.Text := Q;
  FRagQuery := Q;
  StartRagSearch(Q);
end;

procedure TAgentChatForm.DoRagDeleteDoc(AIndex: Integer);
var
  Doc: TRagDoc;
begin
  if (AIndex < 0) or (AIndex >= Length(FRagDocs)) then
    Exit;
  Doc := FRagDocs[AIndex];
  if MessageDlg('删除知识库文档',
    '确定要从本地知识库删除《' + Doc.Title + '》吗？' + #13#10 +
    '删除后相关分块与向量会同步移除，可随时重新导入。',
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  StartRagDelete(Doc.DocId);
end;

procedure TAgentChatForm.DoToggleRagAuto;
begin
  FRagAuto := not FRagAuto;
  FSettings.RagAuto := FRagAuto;
  FSettings.Save(SettingsFile);
  if FRagAuto then
  begin
    if FRagStatusLoaded and FRagStatus.Reachable and FRagStatus.Enabled then
      ShowToast('已开启知识库增强：回答前自动检索并引用资料')
    else
      ShowToast('已开启知识库增强（等待 RAG 状态就绪）');
  end
  else
    ShowToast('已关闭知识库增强：只使用对话上下文与附件');
  Invalidate;
end;

{ ----- command palette ---------------------------------------------------- }

procedure TAgentChatForm.OpenCommandPalette;
begin
  FModelMenuOpen := False;
  FCommandOpen := True;
  FCommandQuery := '';
  FCommandSel := 0;
  FCommandHover := -1;
  RebuildCommandItems;
  EdCommand.Text := '';
  EdCommand.Visible := True;
  EdCommand.BringToFront;
  if EdCommand.CanFocus then
    EdCommand.SetFocus;
  Invalidate;
end;

procedure TAgentChatForm.CloseCommandPalette;
begin
  if not FCommandOpen then
    Exit;
  FCommandOpen := False;
  FCommandHover := -1;
  EdCommand.Visible := False;
  EdCommand.Text := '';
  Invalidate;
  if not FDemoMode then
  begin
    if FWorkMode = wmChat then
      MemoInput.SetFocus
    else if EdRagQuery.CanFocus then
      EdRagQuery.SetFocus;
  end;
end;

procedure TAgentChatForm.RebuildCommandItems;
var
  Count: Integer;

  function TokensMatch(const AText: string): Boolean;
  var
    Q, S, Tok: string;
    P: Integer;
  begin
    Q := LowerCase(Trim(FCommandQuery));
    if Q = '' then
      Exit(True);
    S := LowerCase(AText);
    while Q <> '' do
    begin
      P := Pos(' ', Q);
      if P > 0 then
      begin
        Tok := Copy(Q, 1, P - 1);
        Delete(Q, 1, P);
      end
      else
      begin
        Tok := Q;
        Q := '';
      end;
      if (Tok <> '') and (Pos(Tok, S) = 0) then
        Exit(False);
    end;
    Result := True;
  end;

  procedure AddCmd(AKind, AIndex: Integer; const ATitle, ASub, AShortcut: string);
  begin
    if Count >= 12 then
      Exit;
    if not TokensMatch(ATitle + ' ' + ASub) then
      Exit;
    SetLength(FCommandItems, Count + 1);
    FCommandItems[Count].Kind := AKind;
    FCommandItems[Count].Index := AIndex;
    FCommandItems[Count].Title := ATitle;
    FCommandItems[Count].Sub := ASub;
    FCommandItems[Count].Shortcut := AShortcut;
    Inc(Count);
  end;

var
  I, AddedSessions: Integer;
  S: TChatSession;
  T: string;
begin
  SetLength(FCommandItems, 0);
  Count := 0;
  FCommandHover := -1;

  AddCmd(0, 0, '新建对话', '开始一个新会话', 'Ctrl N');
  if FWorkMode = wmKnowledge then
    AddCmd(1, 0, '返回对话', '回到日常对话、附件与流式回答', '')
  else
    AddCmd(2, 0, '知识库工作区', '导入文档、检索片段并查看引用出处', '');
  AddCmd(3, 0, '导入知识库文档', 'PDF · Word · Markdown · TXT · Excel · PPTX', 'Ctrl O');
  AddCmd(4, 0, '模型中心', '管理本地 GGUF、DeepSeek 与 OpenAI 账号', '');
  if FRagAuto then
    AddCmd(5, 0, '关闭知识库增强', '当前已开启：回答前自动检索并注入引用', '')
  else
    AddCmd(5, 0, '开启知识库增强', '当前已关闭：仅使用会话上下文与附件回答', '');
  if FSettings.AgentMode then
    AddCmd(6, 0, '关闭智能体模式', '当前已开启：Z-AgentHub 自动调度搜索、计算等工具', '')
  else
    AddCmd(6, 0, '开启智能体模式', '当前已关闭：纯对话，不调用工具', '');
  if FTheme = tkDark then
    AddCmd(7, 0, '切换到浅色主题', '当前为深色 · 余烬与岩板', '')
  else
    AddCmd(7, 0, '切换到深色主题', '当前为浅色 · 余烬与岩板', '');
  AddCmd(8, 0, '打开设置', '网关地址、API Key、模型与启动选项', '');
  if FWorkMode = wmKnowledge then
    AddCmd(9, 0, '刷新知识库状态', '重新读取文档列表、索引统计与转换器', '');
  AddCmd(11, 0, 'ZSearch 联动设置…', '联网搜索模式、指定引擎与 ZSearch Studio 路径', '');
  AddCmd(12, 0, '打开 ZSearch Studio', '把当前输入带入独立搜索器继续探索', '');
  AddCmd(13, 0, '语音联动设置…', 'zTTS-Studio 播报与 zASR-Studio 听写地址、音色和开关', '');

  // matching sessions are appended after the static commands
  AddedSessions := 0;
  if Trim(FCommandQuery) <> '' then
  begin
    for I := 0 to FSessions.Count - 1 do
    begin
      if Count >= 12 then
        Break;
      S := TChatSession(FSessions[I]);
      if not TokensMatch(S.Title + ' ' + SessionPreview(S)) then
        Continue;
      T := '切换到会话';
      SetLength(FCommandItems, Count + 1);
      FCommandItems[Count].Kind := 10;
      FCommandItems[Count].Index := I;
      FCommandItems[Count].Title := S.Title;
      FCommandItems[Count].Sub := T + ' · ' + IntToStr(S.MessageCount) + ' 条消息';
      FCommandItems[Count].Shortcut := '';
      Inc(Count);
      Inc(AddedSessions);
    end;
  end;

  if FCommandSel >= Count then
    FCommandSel := Max(0, Count - 1);
  if FCommandSel < 0 then
    FCommandSel := 0;
end;

procedure TAgentChatForm.MoveCommandSelection(ADelta: Integer);
var
  N: Integer;
begin
  N := Length(FCommandItems);
  if N = 0 then
    Exit;
  FCommandSel := (FCommandSel + ADelta + N) mod N;
  FCommandHover := -1;
  Invalidate;
end;

procedure TAgentChatForm.ExecuteCommandItem(AIndex: Integer);
var
  E: TCommandEntry;
begin
  if (AIndex < 0) or (AIndex >= Length(FCommandItems)) then
    Exit;
  E := FCommandItems[AIndex];
  CloseCommandPalette;
  case E.Kind of
    0: DoNewChat;
    1: SwitchWorkMode(wmChat);
    2: SwitchWorkMode(wmKnowledge);
    3: DoRagImport;
    4: DoOpenModelCenter;
    5: DoToggleRagAuto;
    6:
      begin
        FSettings.AgentMode := not FSettings.AgentMode;
        FSettings.Save(SettingsFile);
        if FSettings.AgentMode then
          ShowToast('已开启智能体模式：Z-AgentHub 自动调用搜索、计算等工具')
        else
          ShowToast('已关闭智能体模式：纯对话，不调用工具');
        Invalidate;
      end;
    7: DoToggleTheme;
    8: DoOpenSettings;
    9: DoRagRefresh;
    10: DoSelectSession(E.Index);
    11: DoOpenSearchConfig;
    12: DoOpenZSearchForCurrent;
    13: DoOpenVoiceConfig;
  end;
end;

procedure TAgentChatForm.DoCommand;
begin
  OpenCommandPalette;
end;

procedure TAgentChatForm.EdRagQueryChange(Sender: TObject);
begin
  if not FInitialized then
    Exit;
  FRagQuery := EdRagQuery.Text;
end;

procedure TAgentChatForm.EdRagQueryEnter(Sender: TObject);
begin
  FRagSearchFocused := True;
  Invalidate;
end;

procedure TAgentChatForm.EdRagQueryExit(Sender: TObject);
begin
  FRagSearchFocused := False;
  Invalidate;
end;

procedure TAgentChatForm.EdRagQueryKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    DoRagSearch;
    Key := 0;
  end
  else if Key = VK_ESCAPE then
  begin
    if EdRagQuery.CanFocus then
      EdRagQuery.SetFocus;
    Key := 0;
  end;
end;

procedure TAgentChatForm.EdCommandChange(Sender: TObject);
begin
  if not FInitialized then
    Exit;
  FCommandQuery := Trim(EdCommand.Text);
  FCommandSel := 0;
  RebuildCommandItems;
  Invalidate;
end;

procedure TAgentChatForm.EdCommandEnter(Sender: TObject);
begin
  Invalidate;
end;

procedure TAgentChatForm.EdCommandExit(Sender: TObject);
begin
  Invalidate;
end;

procedure TAgentChatForm.EdCommandKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_DOWN then
  begin
    MoveCommandSelection(1);
    Key := 0;
  end
  else if Key = VK_UP then
  begin
    MoveCommandSelection(-1);
    Key := 0;
  end
  else if Key = VK_RETURN then
  begin
    ExecuteCommandItem(FCommandSel);
    Key := 0;
  end
  else if Key = VK_ESCAPE then
  begin
    CloseCommandPalette;
    Key := 0;
  end;
end;

{ ----- brand icon --------------------------------------------------------- }

procedure TAgentChatForm.ApplyIcon;
var
  ExeDir, Cand, Dir: string;

  procedure TryLoad(const APath: string);
  begin
    if not FileExists(APath) then
      Exit;
    try
      Application.Icon.LoadFromFile(APath);
    except
    end;
    try
      Self.Icon.LoadFromFile(APath);
    except
    end;
  end;

begin
  ExeDir := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  TryLoad(ExeDir + 'assets' + PathDelim + 'zagentchat.ico');
  if not FileExists(ExeDir + 'assets' + PathDelim + 'zagentchat.ico') then
  begin
    Dir := ExeDir;
    Cand := ExtractFileDir(ExeDir);
    if Cand <> '' then
      TryLoad(Cand + PathDelim + 'assets' + PathDelim + 'zagentchat.ico');
    if ExtractFileName(ExtractFileDir(Cand)) = 'Temp' then
      TryLoad(Cand + PathDelim + 'assets' + PathDelim + 'zagentchat.ico');
  end;
end;

{ ----- demo knowledge workspace ------------------------------------------ }

procedure TAgentChatForm.BuildDemoRag;
var
  Doc: TRagDoc;
  Hit: TRagHit;
begin
  FRagStatusLoaded := True;
  FRagStatus := Default(TRagStatus);
  FRagStatus.Reachable := True;
  FRagStatus.Enabled := True;
  FRagStatus.DocCount := 12;
  FRagStatus.ChunkCount := 148;
  FRagStatus.VectorCount := 148;
  FRagStatus.EmbeddingMode := 'openai';
  FRagStatus.EmbeddingModel := 'nomic-embed-text-v1.5';
  FRagStatus.EmbeddingProbeOk := True;
  FRagStatus.MarkItDown := True;
  FRagStatus.ConverterDesc := 'MarkItDown 0.1.10';
  FRagStatus.TopK := 5;
  FRagStatus.Alpha := 0.65;
  FRagStatus.Hybrid := True;
  FRagStatus.ChunkSize := 800;

  SetLength(FRagDocs, 5);
  Doc := Default(TRagDoc);
  Doc.DocId := 'demo-arch'; Doc.Title := 'Z-AgentHub 网关架构说明';
  Doc.Source := 'z_agenthub_architecture.md'; Doc.Converter := 'markdown';
  Doc.ChunkCount := 14; Doc.Chars := 12840;
  FRagDocs[0] := Doc;
  Doc := Default(TRagDoc);
  Doc.DocId := 'demo-guide'; Doc.Title := 'Z-AgentChat 使用手册';
  Doc.Source := 'Z-AgentChat_User_Guide.md'; Doc.Converter := 'markdown';
  Doc.ChunkCount := 11; Doc.Chars := 9640;
  FRagDocs[1] := Doc;
  Doc := Default(TRagDoc);
  Doc.DocId := 'demo-rag'; Doc.Title := 'RAG 知识库接入指南';
  Doc.Source := 'RAG_接入指南.pdf'; Doc.Converter := 'pdf';
  Doc.ChunkCount := 18; Doc.Chars := 15320;
  FRagDocs[2] := Doc;
  Doc := Default(TRagDoc);
  Doc.DocId := 'demo-mcp'; Doc.Title := 'MCP 工具清单';
  Doc.Source := 'mcp_tools.json'; Doc.Converter := 'json';
  Doc.ChunkCount := 9; Doc.Chars := 5210;
  FRagDocs[3] := Doc;
  Doc := Default(TRagDoc);
  Doc.DocId := 'demo-lingofuse'; Doc.Title := 'LingoFuse 多语言项目介绍';
  Doc.Source := 'LingoFuse_Overview.docx'; Doc.Converter := 'docx';
  Doc.ChunkCount := 12; Doc.Chars := 8730;
  FRagDocs[4] := Doc;

  FRagSearchResult := Default(TRagSearchResult);
  FRagSearchResult.Ok := True;
  FRagSearchResult.Query := '如何在对话中引用知识库资料？';
  FRagSearchResult.RetrievalMode := 'hybrid';
  FRagSearchResult.EmbeddingModel := 'nomic-embed-text-v1.5';
  FRagSearchResult.ElapsedMs := 86;
  SetLength(FRagSearchResult.Hits, 3);
  Hit := Default(TRagHit);
  Hit.ChunkId := 'c1'; Hit.DocId := 'demo-rag'; Hit.Title := 'RAG 知识库接入指南';
  Hit.Source := 'RAG_接入指南.pdf'; Hit.Heading := '2.3 对话引用与溯源';
  Hit.Text := '在顶栏开启“知识库”开关后，Z-AgentChat 会在每次提问前调用 Z-AgentHub 的混合检索接口，把命中的片段注入当前用户轮的上下文，并在回答卡片上标注“已参考知识库”。';
  Hit.Chars := Length(Hit.Text); Hit.Score := 0.86; Hit.DenseScore := 0.82; Hit.BM25Score := 0.91;
  FRagSearchResult.Hits[0] := Hit;
  Hit := Default(TRagHit);
  Hit.ChunkId := 'c2'; Hit.DocId := 'demo-arch'; Hit.Title := 'Z-AgentHub 网关架构说明';
  Hit.Source := 'z_agenthub_architecture.md'; Hit.Heading := '3.1 RAG 服务与本地存储';
  Hit.Text := 'RAG 索引以 JSON 文件保存在本地数据目录，支持 Markdown、PDF、Word、Excel 与 PPTX 等格式；未配置远程 Embedding 时自动回退到离线哈希向量与 BM25 混合检索。';
  Hit.Chars := Length(Hit.Text); Hit.Score := 0.74; Hit.DenseScore := 0.71; Hit.BM25Score := 0.83;
  FRagSearchResult.Hits[1] := Hit;
  Hit := Default(TRagHit);
  Hit.ChunkId := 'c3'; Hit.DocId := 'demo-guide'; Hit.Title := 'Z-AgentChat 使用手册';
  Hit.Source := 'Z-AgentChat_User_Guide.md'; Hit.Heading := '4. 检索与出处';
  Hit.Text := '在“知识库”工作区可以直接输入问题检索片段，点击结果卡片即可复制标题与章节出处；在聊天里开启知识库增强后，回答会保留引用来源，方便后续核对。';
  Hit.Chars := Length(Hit.Text); Hit.Score := 0.68; Hit.DenseScore := 0.65; Hit.BM25Score := 0.77;
  FRagSearchResult.Hits[2] := Hit;
  FRagScroll := 0;
  FRagContentH := 0;
  FRagSearchBusy := False;
end;

end.
