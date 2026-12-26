unit ZAgentChat.Markdown;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }


{ Small Markdown subset parser used by the chat bubble renderer:
  block level : paragraphs / fenced code blocks / bullets / headings
  inline level: **bold** and `inline code` spans (UTF-8 aware) }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, ZAgentChat.Types;

type
  TBlockKind = (bkParagraph, bkCode, bkBullet, bkHeading);

  TBlock = record
    Kind: TBlockKind;
    Text: string;
    Lang: string;
  end;
  TBlockArray = array of TBlock;

  TRun = record
    Text: string;
    Bold: Boolean;
    Code: Boolean;
  end;
  TRunArray = array of TRun;

function ParseMarkdown(const AText: string): TBlockArray;
function ParseInlineRuns(const ALine: string): TRunArray;

implementation

procedure AddBlock(var ABlocks: TBlockArray; AKind: TBlockKind; const AText, ALang: string);
var
  N: Integer;
begin
  N := Length(ABlocks);
  SetLength(ABlocks, N + 1);
  ABlocks[N].Kind := AKind;
  ABlocks[N].Text := AText;
  ABlocks[N].Lang := ALang;
end;

function NormalizeNewlines(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] = #13 then
    begin
      Result := Result + #10;
      if (I < Length(S)) and (S[I + 1] = #10) then
        Inc(I);
    end
    else
      Result := Result + S[I];
    Inc(I);
  end;
end;

function TrimTrailingLf(const S: string): string;
begin
  Result := S;
  while (Length(Result) > 0) and (Result[Length(Result)] = #10) do
    SetLength(Result, Length(Result) - 1);
end;

function IsFence(const ALine: string): Boolean;
begin
  Result := Copy(Trim(ALine), 1, 3) = '```';
end;

function StripHeading(const ALine: string): string;
var
  I: Integer;
begin
  I := 1;
  while (I <= Length(ALine)) and ((ALine[I] = '#') or (ALine[I] = ' ')) do
    Inc(I);
  Result := Copy(ALine, I, MaxInt);
end;

function ParseMarkdown(const AText: string): TBlockArray;
var
  S, T, Line, Rest: string;
  Lines: array of string;
  N, I, P: Integer;
  InCode, InFence: Boolean;
  CodeBuf, CodeLang: string;

  procedure PushLine(const L: string);
  begin
    SetLength(Lines, N + 1);
    Lines[N] := L;
    Inc(N);
  end;

begin
  SetLength(Result, 0);
  S := NormalizeNewlines(AText);
  N := 0;
  P := 1;
  while P <= Length(S) do
  begin
    I := P;
    while (I <= Length(S)) and (S[I] <> #10) do
      Inc(I);
    PushLine(Copy(S, P, I - P));
    P := I + 1;
  end;
  if (Length(S) > 0) and (S[Length(S)] = #10) then
    PushLine('');

  InCode := False;
  InFence := False;
  CodeBuf := '';
  CodeLang := '';
  for I := 0 to N - 1 do
  begin
    Line := Lines[I];
    T := Trim(Line);
    if InCode then
    begin
      if IsFence(Line) then
      begin
        AddBlock(Result, bkCode, TrimTrailingLf(CodeBuf), CodeLang);
        InCode := False;
        CodeBuf := '';
      end
      else
        CodeBuf := CodeBuf + Line + #10;
      Continue;
    end;
    if IsFence(Line) then
    begin
      InCode := True;
      CodeLang := Trim(Copy(T, 4, MaxInt));
      CodeBuf := '';
    end
    else if T = '' then
      Continue
    else if T[1] = '#' then
      AddBlock(Result, bkHeading, StripHeading(T), '')
    else if (Copy(T, 1, 2) = '- ') or (Copy(T, 1, 2) = '* ') or (Copy(T, 1, 2) = '• ') then
    begin
      Rest := Trim(Copy(T, 3, MaxInt));
      AddBlock(Result, bkBullet, Rest, '');
    end
    else
      AddBlock(Result, bkParagraph, Line, '');
  end;
  if InCode and (CodeBuf <> '') then
    AddBlock(Result, bkCode, TrimTrailingLf(CodeBuf), CodeLang);
  if InFence then ;
end;

procedure AddRun(var ARuns: TRunArray; const AText: string; ABold, ACode: Boolean);
var
  N: Integer;
begin
  if AText = '' then
    Exit;
  N := Length(ARuns);
  SetLength(ARuns, N + 1);
  ARuns[N].Text := AText;
  ARuns[N].Bold := ABold;
  ARuns[N].Code := ACode;
end;

function ParseInlineRuns(const ALine: string): TRunArray;
var
  I, N: Integer;
  Bold, Code: Boolean;
  Cur, Ch: string;
begin
  SetLength(Result, 0);
  Bold := False;
  Code := False;
  Cur := '';
  I := 1;
  N := Length(ALine);
  while I <= N do
  begin
    if (not Code) and (I + 1 <= N) and (ALine[I] = '*') and (ALine[I + 1] = '*') then
    begin
      AddRun(Result, Cur, Bold, Code);
      Cur := '';
      Bold := not Bold;
      Inc(I, 2);
      Continue;
    end;
    if ALine[I] = '`' then
    begin
      AddRun(Result, Cur, Bold, Code);
      Cur := '';
      Code := not Code;
      Inc(I);
      Continue;
    end;
    Ch := Utf8NextChar(ALine, I);
    Cur := Cur + Ch;
  end;
  AddRun(Result, Cur, Bold, Code);
end;

end.