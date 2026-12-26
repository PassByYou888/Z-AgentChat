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
    Card: TColor;
    CardBorder: TColor;
    CardHover: TColor;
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
    // "Ink & Teal" light: warm paper canvas, crisp teal action, quiet chrome.
    Result.Bg := C(246, 245, 241);
    Result.TopBar := C(251, 250, 247);
    Result.Sidebar := C(239, 237, 231);
    Result.SidebarBorder := C(222, 219, 211);
    Result.Card := C(255, 255, 255);
    Result.CardBorder := C(220, 217, 209);
    Result.CardHover := C(247, 245, 239);
    Result.Text := C(30, 36, 39);
    Result.TextSub := C(94, 104, 109);
    Result.TextFaint := C(139, 148, 153);
    Result.Accent := C(15, 118, 110);
    Result.AccentHover := C(11, 97, 91);
    Result.AccentInk := C(15, 118, 110);
    Result.AccentSoft := C(225, 241, 238);
    Result.AccentRing := C(154, 209, 201);
    Result.AccentText := C(255, 255, 255);
    Result.UserBubble := C(15, 118, 110);
    Result.UserText := C(255, 255, 255);
    Result.BotBubble := C(251, 250, 247);
    Result.BotBorder := C(228, 225, 217);
    Result.CodeBg := C(241, 240, 236);
    Result.CodeBorder := C(223, 220, 212);
    Result.CodeHeader := C(232, 230, 223);
    Result.CodeText := C(38, 50, 54);
    Result.InlineCodeBg := C(237, 235, 228);
    Result.ChipBg := C(255, 255, 255);
    Result.ChipBorder := C(214, 211, 203);
    Result.ScrollThumb := C(196, 193, 185);
    Result.ScrollTrack := C(0, 0, 0);
    Result.Ok := C(21, 128, 95);
    Result.Err := C(194, 74, 58);
    Result.Warn := C(182, 118, 22);
    Result.ErrorBg := C(251, 234, 231);
    Result.ErrorBorder := C(231, 179, 169);
    Result.SelItem := C(219, 237, 233);
    Result.HoverItem := C(231, 229, 222);
    Result.AvatarBg := C(15, 118, 110);
    Result.ThumbBg := C(233, 231, 224);
    Result.OverlayBg := C(34, 40, 43);
    Result.OverlayText := C(255, 255, 255);
    Result.Shadow := C(225, 222, 214);
  end
  else
  begin
    // "Ink & Teal" dark: deep charcoal with a warm paper text tone.
    Result.Bg := C(20, 23, 25);
    Result.TopBar := C(24, 28, 30);
    Result.Sidebar := C(16, 18, 20);
    Result.SidebarBorder := C(36, 41, 44);
    Result.Card := C(29, 34, 37);
    Result.CardBorder := C(45, 52, 56);
    Result.CardHover := C(35, 41, 45);
    Result.Text := C(236, 233, 226);
    Result.TextSub := C(166, 169, 166);
    Result.TextFaint := C(120, 126, 128);
    Result.Accent := C(14, 124, 116);
    Result.AccentHover := C(18, 145, 137);
    Result.AccentInk := C(111, 209, 199);
    Result.AccentSoft := C(18, 51, 48);
    Result.AccentRing := C(31, 95, 89);
    Result.AccentText := C(255, 255, 255);
    Result.UserBubble := C(18, 105, 99);
    Result.UserText := C(245, 249, 248);
    Result.BotBubble := C(24, 28, 30);
    Result.BotBorder := C(42, 48, 52);
    Result.CodeBg := C(14, 18, 20);
    Result.CodeBorder := C(40, 48, 52);
    Result.CodeHeader := C(22, 27, 30);
    Result.CodeText := C(216, 222, 223);
    Result.InlineCodeBg := C(38, 48, 51);
    Result.ChipBg := C(29, 34, 37);
    Result.ChipBorder := C(52, 60, 64);
    Result.ScrollThumb := C(72, 82, 86);
    Result.ScrollTrack := C(0, 0, 0);
    Result.Ok := C(77, 181, 146);
    Result.Err := C(224, 122, 107);
    Result.Warn := C(217, 160, 85);
    Result.ErrorBg := C(43, 28, 26);
    Result.ErrorBorder := C(93, 50, 45);
    Result.SelItem := C(23, 59, 55);
    Result.HoverItem := C(30, 37, 40);
    Result.AvatarBg := C(14, 124, 116);
    Result.ThumbBg := C(26, 32, 35);
    Result.OverlayBg := C(233, 230, 223);
    Result.OverlayText := C(22, 25, 27);
    Result.Shadow := C(8, 10, 11);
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