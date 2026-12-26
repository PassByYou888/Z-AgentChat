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
    AccentSoft: TColor;
    AccentText: TColor;
    UserBubble: TColor;
    UserText: TColor;
    BotBubble: TColor;
    BotBorder: TColor;
    CodeBg: TColor;
    CodeBorder: TColor;
    CodeText: TColor;
    InlineCodeBg: TColor;
    ChipBg: TColor;
    ChipBorder: TColor;
    ScrollThumb: TColor;
    ScrollTrack: TColor;
    Ok: TColor;
    Err: TColor;
    Warn: TColor;
    SelItem: TColor;
    HoverItem: TColor;
    AvatarBg: TColor;
    ThumbBg: TColor;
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
    Result.Bg := C(244, 246, 251);
    Result.Sidebar := C(255, 255, 255);
    Result.SidebarBorder := C(226, 232, 242);
    Result.Card := C(255, 255, 255);
    Result.CardBorder := C(219, 227, 240);
    Result.CardHover := C(246, 249, 255);
    Result.Text := C(27, 36, 54);
    Result.TextSub := C(104, 118, 141);
    Result.TextFaint := C(150, 162, 182);
    Result.Accent := C(47, 111, 238);
    Result.AccentHover := C(37, 94, 209);
    Result.AccentSoft := C(232, 240, 254);
    Result.AccentText := C(255, 255, 255);
    Result.UserBubble := C(47, 111, 238);
    Result.UserText := C(255, 255, 255);
    Result.BotBubble := C(255, 255, 255);
    Result.BotBorder := C(224, 231, 242);
    Result.CodeBg := C(244, 247, 252);
    Result.CodeBorder := C(226, 233, 244);
    Result.CodeText := C(36, 48, 70);
    Result.InlineCodeBg := C(234, 240, 250);
    Result.ChipBg := C(255, 255, 255);
    Result.ChipBorder := C(205, 217, 236);
    Result.ScrollThumb := C(196, 206, 222);
    Result.ScrollTrack := C(0, 0, 0);
    Result.Ok := C(31, 157, 107);
    Result.Err := C(222, 66, 66);
    Result.Warn := C(217, 132, 22);
    Result.SelItem := C(232, 240, 254);
    Result.HoverItem := C(244, 248, 255);
    Result.AvatarBg := C(47, 111, 238);
    Result.ThumbBg := C(240, 243, 249);
  end
  else
  begin
    Result.Bg := C(15, 22, 35);
    Result.Sidebar := C(17, 26, 41);
    Result.SidebarBorder := C(32, 45, 66);
    Result.Card := C(24, 34, 52);
    Result.CardBorder := C(42, 58, 86);
    Result.CardHover := C(30, 43, 65);
    Result.Text := C(230, 238, 250);
    Result.TextSub := C(148, 166, 194);
    Result.TextFaint := C(104, 122, 150);
    Result.Accent := C(78, 141, 255);
    Result.AccentHover := C(104, 160, 255);
    Result.AccentSoft := C(28, 48, 82);
    Result.AccentText := C(255, 255, 255);
    Result.UserBubble := C(56, 108, 214);
    Result.UserText := C(245, 249, 255);
    Result.BotBubble := C(26, 37, 57);
    Result.BotBorder := C(46, 63, 94);
    Result.CodeBg := C(13, 21, 35);
    Result.CodeBorder := C(38, 55, 82);
    Result.CodeText := C(214, 226, 244);
    Result.InlineCodeBg := C(34, 49, 76);
    Result.ChipBg := C(24, 35, 56);
    Result.ChipBorder := C(52, 73, 108);
    Result.ScrollThumb := C(66, 88, 122);
    Result.ScrollTrack := C(0, 0, 0);
    Result.Ok := C(64, 196, 142);
    Result.Err := C(248, 113, 113);
    Result.Warn := C(245, 178, 66);
    Result.SelItem := C(30, 52, 92);
    Result.HoverItem := C(26, 40, 64);
    Result.AvatarBg := C(56, 108, 214);
    Result.ThumbBg := C(20, 30, 47);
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