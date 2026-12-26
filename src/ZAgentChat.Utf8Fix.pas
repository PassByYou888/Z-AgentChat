unit ZAgentChat.Utf8Fix;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }


{ Runtime hardening for a Windows + LCL + FPC 3.2.2 corner case.

  The LCL LazUTF8 unit replaces widestringmanager.CompareTextAnsiStringProc
  with UTF8CompareText so that AnsiCompareText understands UTF-8. On Windows
  that path ends in CompareStringW, and in some situations the call fails with
  ERROR_INVALID_HANDLE (6), which surfaces as an EOSError. A single failed
  string comparison inside a TStringList header lookup (for example while
  fphttpclient builds its request headers) aborts the whole HTTP request.

  InstallUtf8CompareTextGuard wraps the installed routine: everything is
  forwarded to the original UTF-8 aware implementation, and only if that
  raises an exception do we fall back to a small UTF-8 byte-order compare
  (case-insensitive for ASCII letters). HTTP header handling and other LCL
  list lookups then keep working. }

{$mode objfpc}{$H+}

interface

procedure InstallUtf8CompareTextGuard;

implementation

uses
  SysUtils;

{$IFDEF WINDOWS}

type
  TCompareTextProc = function(const S1, S2: AnsiString): PtrInt;

var
  GOrigCompareText: TCompareTextProc = nil;

{ Pure Pascal fallback: case-insensitive for ASCII letters, byte order for
  everything else (UTF-8 byte order matches code point order). }
function FallbackCompareText(const S1, S2: AnsiString): PtrInt;
var
  I, N, C1, C2: Integer;
begin
  N := Length(S1);
  if Length(S2) < N then
    N := Length(S2);
  for I := 1 to N do
  begin
    C1 := Ord(S1[I]);
    C2 := Ord(S2[I]);
    if (C1 >= Ord('A')) and (C1 <= Ord('Z')) then
      Inc(C1, 32);
    if (C2 >= Ord('A')) and (C2 <= Ord('Z')) then
      Inc(C2, 32);
    if C1 <> C2 then
    begin
      if C1 < C2 then
        Result := -1
      else
        Result := 1;
      Exit;
    end;
  end;
  if Length(S1) = Length(S2) then
    Result := 0
  else if Length(S1) < Length(S2) then
    Result := -1
  else
    Result := 1;
end;

function GuardedCompareText(const S1, S2: AnsiString): PtrInt;
begin
  if S1 = '' then
  begin
    if S2 = '' then
      Result := 0
    else
      Result := -1;
    Exit;
  end;
  if S2 = '' then
  begin
    Result := 1;
    Exit;
  end;
  if Assigned(GOrigCompareText) then
  begin
    try
      Result := GOrigCompareText(S1, S2);
    except
      on E: Exception do
        Result := FallbackCompareText(S1, S2);
    end;
  end
  else
    Result := FallbackCompareText(S1, S2);
end;

procedure InstallUtf8CompareTextGuard;
begin
  if not Assigned(widestringmanager.CompareTextAnsiStringProc) then
    Exit;
  if TCompareTextProc(widestringmanager.CompareTextAnsiStringProc) = @GuardedCompareText then
    Exit;
  GOrigCompareText := TCompareTextProc(widestringmanager.CompareTextAnsiStringProc);
  widestringmanager.CompareTextAnsiStringProc := @GuardedCompareText;
end;

{$ELSE}

procedure InstallUtf8CompareTextGuard;
begin
  // Non-Windows targets keep the default UTF-8 compare implementation.
end;

{$ENDIF}

end.