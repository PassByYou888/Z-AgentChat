unit ZAgentChat.Theme;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }


{ Visual theme tokens and small drawing helpers for the Z-AgentChat LCL UI.
  Light and dark palettes share the same token names so every painted part
  follows one switch. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Graphics, SysUtils;

type
  TThemeKind = (tkLight, tkDark);

  TPalette = record
    Bg: TColor;
    TopBar: TColor;
    Sidebar: TColor;
    SidebarBorder: TColor;
    Rail: TColor;
    RailHover: TColor;
    RailActive: TColor;
    RailText: TColor;
    RailMuted: TColor;
    Card: TColor;
    CardBorder: TColor;
    CardHover: TColor;
    BorderStrong: TColor;
    FocusRing: TColor;
    Text: TColor;
    TextSub: TColor;
    TextFaint: TColor;
    Accent: TColor;
    AccentHover: TColor;
    AccentInk: TColor;
    AccentSoft: TColor;
    AccentRing: TColor;
    AccentText: TColor;
    UserBubble: TColor;
    UserText: TColor;
    UserBorder: TColor;
    BotBubble: TColor;
    BotBorder: TColor;
    CodeBg: TColor;
    CodeBorder: TColor;
    CodeHeader: TColor;
    CodeText: TColor;
    InlineCodeBg: TColor;
    ChipBg: TColor;
    ChipBorder: TColor;
    ScrollThumb: TColor;
    ScrollTrack: TColor;
    Ok: TColor;
    Err: TColor;
    Warn: TColor;
    ErrorBg: TColor;
    ErrorBorder: TColor;
    SelItem: TColor;
    HoverItem: TColor;
    AvatarBg: TColor;
    ThumbBg: TColor;
    OverlayBg: TColor;
    OverlayText: TColor;
    Shadow: TColor;
  end;

function GetThemePalette(AKind: TThemeKind): TPalette;
function MixColor(A, B: TColor; AFrac: Double): TColor;
function FontPx(APoints: Double): Integer;

procedure FillRoundRect(ACanvas: TCanvas; X, Y, W, H, R: Integer; AColor: TColor);
procedure StrokeRoundRect(ACanvas: TCanvas; X, Y, W, H, R: Integer; AColor: TColor; AWidth: Integer = 1);
procedure FillCircle(ACanvas: TCanvas; X, Y, D: Integer; AColor: TColor);
procedure DrawTextAt(ACanvas: TCanvas; X, Y: Integer; const AText: string;
  AColor: TColor; APoints: Double; ABold: Boolean = False; AMono: Boolean = False);
procedure SetCanvasFont(ACanvas: TCanvas; APoints: Double; ABold, AMono: Boolean; AColor: TColor);
function TextWidthOf(ACanvas: TCanvas; const AText: string; APoints: Double;
  ABold: Boolean; AMono: Boolean = False): Integer;
function EllipsizeToWidth(ACanvas: TCanvas; const AText: string; AMaxWidth: Integer;
  APoints: Double; ABold: Boolean; AMono: Boolean = False): string;

const
  UiFontName = 'Microsoft YaHei UI';
  MonoFontName = 'Consolas';

implementation

uses
  ZAgentChat.Types;

function C(AR, AG, AB: Integer): TColor;
begin
  Result := RGBToColor(AR, AG, AB);
end;

function GetThemePalette(AKind: TThemeKind): TPalette;
begin
  Result := Default(TPalette);
  if AKind = tkLight then
  begin
    // "Flux Workbench" light: cool mist canvas, midnight rail, indigo action.
    Result.Bg := C(243, 245, 251);
    Result.TopBar := C(255, 255, 255);
    Result.Sidebar := C(241, 244, 250);
    Result.SidebarBorder := C(220, 227, 239);
    Result.Rail := C(15, 23, 42);
    Result.RailHover := C(30, 41, 59);
    Result.RailActive := C(30, 42, 79);
    Result.RailText := C(241, 245, 249);
    Result.RailMuted := C(148, 163, 184);
    Result.Card := C(255, 255, 255);
    Result.CardBorder := C(220, 227, 239);
    Result.CardHover := C(248, 250, 253);
    Result.BorderStrong := C(180, 192, 208);
    Result.FocusRing := C(67, 56, 202);
    Result.Text := C(15, 23, 42);
    Result.TextSub := C(92, 107, 130);
    Result.TextFaint := C(100, 116, 139);
    Result.Accent := C(67, 56, 202);
    Result.AccentHover := C(55, 48, 163);
    Result.AccentInk := C(55, 48, 163);
    Result.AccentSoft := C(238, 242, 255);
    Result.AccentRing := C(199, 210, 254);
    Result.AccentText := C(255, 255, 255);
    Result.UserBubble := C(30, 41, 59);
    Result.UserText := C(241, 245, 249);
    Result.UserBorder := C(51, 65, 85);
    Result.BotBubble := C(255, 255, 255);
    Result.BotBorder := C(220, 227, 239);
    Result.CodeBg := C(15, 23, 42);
    Result.CodeBorder := C(30, 41, 59);
    Result.CodeHeader := C(23, 35, 60);
    Result.CodeText := C(226, 232, 240);
    Result.InlineCodeBg := C(241, 244, 250);
    Result.ChipBg := C(255, 255, 255);
    Result.ChipBorder := C(203, 211, 225);
    Result.ScrollThumb := C(203, 211, 225);
    Result.ScrollTrack := C(0, 0, 0);
    Result.Ok := C(21, 128, 61);
    Result.Err := C(190, 18, 60);
    Result.Warn := C(180, 83, 9);
    Result.ErrorBg := C(255, 228, 233);
    Result.ErrorBorder := C(253, 164, 175);
    Result.SelItem := C(224, 231, 255);
    Result.HoverItem := C(241, 244, 250);
    Result.AvatarBg := C(67, 56, 202);
    Result.ThumbBg := C(241, 244, 250);
    Result.OverlayBg := C(15, 23, 42);
    Result.OverlayText := C(249, 250, 251);
    Result.Shadow := C(203, 211, 225);
  end
  else
  begin
    // "Flux Workbench" dark: midnight blue surfaces with indigo light.
    Result.Bg := C(11, 17, 32);
    Result.TopBar := C(14, 23, 42);
    Result.Sidebar := C(17, 26, 46);
    Result.SidebarBorder := C(42, 58, 85);
    Result.Rail := C(8, 15, 30);
    Result.RailHover := C(23, 35, 60);
    Result.RailActive := C(30, 42, 79);
    Result.RailText := C(230, 238, 249);
    Result.RailMuted := C(148, 163, 184);
    Result.Card := C(17, 26, 46);
    Result.CardBorder := C(42, 58, 85);
    Result.CardHover := C(23, 35, 60);
    Result.BorderStrong := C(71, 85, 105);
    Result.FocusRing := C(129, 140, 248);
    Result.Text := C(230, 238, 249);
    Result.TextSub := C(148, 163, 184);
    Result.TextFaint := C(124, 141, 165);
    Result.Accent := C(129, 140, 248);
    Result.AccentHover := C(165, 180, 252);
    Result.AccentInk := C(199, 210, 254);
    Result.AccentSoft := C(30, 42, 79);
    Result.AccentRing := C(67, 86, 160);
    Result.AccentText := C(11, 17, 32);
    Result.UserBubble := C(30, 42, 79);
    Result.UserText := C(230, 238, 249);
    Result.UserBorder := C(42, 58, 85);
    Result.BotBubble := C(17, 26, 46);
    Result.BotBorder := C(42, 58, 85);
    Result.CodeBg := C(8, 13, 24);
    Result.CodeBorder := C(31, 44, 69);
    Result.CodeHeader := C(14, 23, 42);
    Result.CodeText := C(226, 232, 240);
    Result.InlineCodeBg := C(23, 35, 60);
    Result.ChipBg := C(14, 23, 42);
    Result.ChipBorder := C(42, 58, 85);
    Result.ScrollThumb := C(71, 85, 105);
    Result.ScrollTrack := C(0, 0, 0);
    Result.Ok := C(52, 211, 153);
    Result.Err := C(251, 113, 133);
    Result.Warn := C(251, 191, 36);
    Result.ErrorBg := C(62, 26, 39);
    Result.ErrorBorder := C(136, 58, 78);
    Result.SelItem := C(30, 44, 86);
    Result.HoverItem := C(23, 35, 60);
    Result.AvatarBg := C(129, 140, 248);
    Result.ThumbBg := C(23, 35, 60);
    Result.OverlayBg := C(230, 238, 249);
    Result.OverlayText := C(11, 17, 32);
    Result.Shadow := C(3, 7, 16);
  end;
  Result.ScrollTrack := MixColor(Result.Bg, Result.Text, 0.08);
end;

function MixColor(A, B: TColor; AFrac: Double): TColor;
var
  R1, G1, B1, R2, G2, B2: Byte;
  R, G, Bl: Integer;
begin
  if AFrac < 0 then
    AFrac := 0
  else if AFrac > 1 then
    AFrac := 1;
  R1 := Red(A); G1 := Green(A); B1 := Blue(A);
  R2 := Red(B); G2 := Green(B); B2 := Blue(B);
  R := Round(R1 + (R2 - R1) * AFrac);
  G := Round(G1 + (G2 - G1) * AFrac);
  Bl := Round(B1 + (B2 - B1) * AFrac);
  Result := RGBToColor(R, G, Bl);
end;

function FontPx(APoints: Double): Integer;
begin
  Result := -Round(APoints * 96.0 / 72.0);
end;

procedure FillRoundRect(ACanvas: TCanvas; X, Y, W, H, R: Integer; AColor: TColor);
begin
  if (W <= 0) or (H <= 0) then
    Exit;
  if R * 2 > W then
    R := W div 2;
  if R * 2 > H then
    R := H div 2;
  ACanvas.Pen.Style := psClear;
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := AColor;
  ACanvas.RoundRect(X, Y, X + W, Y + H, R * 2, R * 2);
end;

procedure StrokeRoundRect(ACanvas: TCanvas; X, Y, W, H, R: Integer; AColor: TColor; AWidth: Integer);
begin
  if (W <= 0) or (H <= 0) then
    Exit;
  if AWidth < 1 then
    AWidth := 1;
  if R * 2 > W then
    R := W div 2;
  if R * 2 > H then
    R := H div 2;
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := AWidth;
  ACanvas.Pen.Color := AColor;
  ACanvas.Brush.Style := bsClear;
  ACanvas.RoundRect(X, Y, X + W, Y + H, R * 2, R * 2);
  ACanvas.Pen.Style := psClear;
end;

procedure FillCircle(ACanvas: TCanvas; X, Y, D: Integer; AColor: TColor);
begin
  if D <= 0 then
    Exit;
  ACanvas.Pen.Style := psClear;
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := AColor;
  ACanvas.Ellipse(X, Y, X + D, Y + D);
end;

procedure SetCanvasFont(ACanvas: TCanvas; APoints: Double; ABold, AMono: Boolean; AColor: TColor);
begin
  ACanvas.Font.Style := [];
  if AMono then
    ACanvas.Font.Name := MonoFontName
  else
    ACanvas.Font.Name := UiFontName;
  ACanvas.Font.Height := FontPx(APoints);
  ACanvas.Font.Color := AColor;
  if ABold then
    ACanvas.Font.Style := [fsBold];
end;

procedure DrawTextAt(ACanvas: TCanvas; X, Y: Integer; const AText: string;
  AColor: TColor; APoints: Double; ABold: Boolean; AMono: Boolean);
begin
  SetCanvasFont(ACanvas, APoints, ABold, AMono, AColor);
  ACanvas.Brush.Style := bsClear;
  ACanvas.TextOut(X, Y, AText);
end;

function TextWidthOf(ACanvas: TCanvas; const AText: string; APoints: Double;
  ABold: Boolean; AMono: Boolean): Integer;
begin
  if AText = '' then
    Exit(0);
  SetCanvasFont(ACanvas, APoints, ABold, AMono, ACanvas.Font.Color);
  Result := ACanvas.TextWidth(AText);
end;

function EllipsizeToWidth(ACanvas: TCanvas; const AText: string; AMaxWidth: Integer;
  APoints: Double; ABold: Boolean; AMono: Boolean): string;
var
  W, I, N, P, L: Integer;
  Ch, Cur: string;
begin
  if (AText = '') or (AMaxWidth <= 0) then
    Exit('');
  SetCanvasFont(ACanvas, APoints, ABold, AMono, ACanvas.Font.Color);
  if ACanvas.TextWidth(AText) <= AMaxWidth then
    Exit(AText);
  Result := '';
  N := Length(AText);
  P := 1;
  I := 0;
  while P <= N do
  begin
    Ch := Utf8NextChar(AText, P);
    Cur := Result + Ch;
    W := ACanvas.TextWidth(Cur + '…');
    if W > AMaxWidth then
      Break;
    Result := Cur;
    Inc(I);
  end;
  if Result = '' then
  begin
    // At least keep the first character when the box is wider than one glyph.
    L := Utf8CharLen(Ord(AText[1]));
    Result := Copy(AText, 1, L);
  end
  else
    Result := Result + '…';
end;

end.