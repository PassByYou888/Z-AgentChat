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
    // "Ember & Slate" light: warm parchment canvas, charcoal rail, ember action.
    Result.Bg := C(247, 244, 238);
    Result.TopBar := C(251, 249, 244);
    Result.Sidebar := C(241, 236, 227);
    Result.SidebarBorder := C(222, 214, 201);
    Result.Rail := C(34, 30, 27);
    Result.RailHover := C(48, 42, 37);
    Result.RailActive := C(58, 42, 32);
    Result.RailText := C(244, 237, 227);
    Result.RailMuted := C(169, 158, 146);
    Result.Card := C(255, 255, 255);
    Result.CardBorder := C(222, 214, 201);
    Result.CardHover := C(248, 243, 234);
    Result.BorderStrong := C(184, 172, 156);
    Result.FocusRing := C(194, 65, 12);
    Result.Text := C(33, 28, 24);
    Result.TextSub := C(104, 95, 85);
    Result.TextFaint := C(137, 126, 114);
    Result.Accent := C(194, 65, 12);
    Result.AccentHover := C(168, 56, 9);
    Result.AccentInk := C(178, 60, 13);
    Result.AccentSoft := C(251, 234, 223);
    Result.AccentRing := C(242, 182, 157);
    Result.AccentText := C(255, 255, 255);
    Result.UserBubble := C(36, 32, 29);
    Result.UserText := C(246, 239, 231);
    Result.UserBorder := C(59, 52, 46);
    Result.BotBubble := C(255, 255, 255);
    Result.BotBorder := C(222, 214, 201);
    Result.CodeBg := C(23, 24, 29);
    Result.CodeBorder := C(43, 46, 55);
    Result.CodeHeader := C(32, 35, 44);
    Result.CodeText := C(237, 232, 223);
    Result.InlineCodeBg := C(241, 234, 224);
    Result.ChipBg := C(255, 255, 255);
    Result.ChipBorder := C(201, 190, 174);
    Result.ScrollThumb := C(201, 191, 176);
    Result.ScrollTrack := C(0, 0, 0);
    Result.Ok := C(31, 122, 77);
    Result.Err := C(180, 35, 24);
    Result.Warn := C(154, 103, 0);
    Result.ErrorBg := C(252, 238, 235);
    Result.ErrorBorder := C(233, 182, 174);
    Result.SelItem := C(246, 225, 211);
    Result.HoverItem := C(236, 229, 218);
    Result.AvatarBg := C(36, 32, 29);
    Result.ThumbBg := C(239, 232, 223);
    Result.OverlayBg := C(33, 28, 24);
    Result.OverlayText := C(251, 247, 241);
    Result.Shadow := C(201, 191, 175);
  end
  else
  begin
    // "Ember & Slate" dark: warm obsidian surfaces with tonal elevation and ember light.
    Result.Bg := C(18, 16, 14);
    Result.TopBar := C(23, 20, 17);
    Result.Sidebar := C(21, 18, 15);
    Result.SidebarBorder := C(44, 37, 32);
    Result.Rail := C(12, 10, 9);
    Result.RailHover := C(28, 23, 20);
    Result.RailActive := C(42, 27, 19);
    Result.RailText := C(244, 237, 227);
    Result.RailMuted := C(168, 157, 145);
    Result.Card := C(28, 25, 22);
    Result.CardBorder := C(50, 43, 37);
    Result.CardHover := C(36, 32, 27);
    Result.BorderStrong := C(90, 81, 71);
    Result.FocusRing := C(255, 138, 91);
    Result.Text := C(244, 238, 230);
    Result.TextSub := C(182, 171, 160);
    Result.TextFaint := C(143, 131, 119);
    Result.Accent := C(255, 138, 91);
    Result.AccentHover := C(255, 156, 116);
    Result.AccentInk := C(255, 162, 122);
    Result.AccentSoft := C(51, 35, 26);
    Result.AccentRing := C(122, 65, 39);
    Result.AccentText := C(31, 14, 7);
    Result.UserBubble := C(40, 35, 30);
    Result.UserText := C(247, 240, 231);
    Result.UserBorder := C(60, 52, 44);
    Result.BotBubble := C(28, 25, 22);
    Result.BotBorder := C(50, 43, 37);
    Result.CodeBg := C(14, 12, 11);
    Result.CodeBorder := C(45, 39, 34);
    Result.CodeHeader := C(30, 26, 22);
    Result.CodeText := C(239, 234, 226);
    Result.InlineCodeBg := C(50, 42, 35);
    Result.ChipBg := C(31, 27, 24);
    Result.ChipBorder := C(66, 58, 50);
    Result.ScrollThumb := C(87, 77, 67);
    Result.ScrollTrack := C(0, 0, 0);
    Result.Ok := C(88, 192, 140);
    Result.Err := C(240, 119, 103);
    Result.Warn := C(226, 172, 85);
    Result.ErrorBg := C(49, 27, 23);
    Result.ErrorBorder := C(112, 58, 49);
    Result.SelItem := C(51, 36, 26);
    Result.HoverItem := C(39, 33, 28);
    Result.AvatarBg := C(255, 138, 91);
    Result.ThumbBg := C(38, 33, 28);
    Result.OverlayBg := C(244, 238, 230);
    Result.OverlayText := C(27, 22, 18);
    Result.Shadow := C(7, 6, 5);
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