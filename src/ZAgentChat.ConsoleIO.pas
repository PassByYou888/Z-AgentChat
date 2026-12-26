unit ZAgentChat.ConsoleIO;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }


{ UTF-8 text output for CLI modes that also works from a Windows GUI-subsystem
  executable. Under -WG the FPC RTL never opens Output/StdErr, so WriteLn
  raises EInOutError; writing UTF-8 bytes straight to the standard handles
  avoids that and keeps --smoke / --ask / --list-models usable in the release
  GUI build. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

procedure ConOut(const S: string);
procedure ConOutLn(const S: string = '');
procedure ConErrLn(const S: string);

implementation

uses
  {$IFDEF WINDOWS}
  Windows,
  {$ENDIF}
  SysUtils;

{$IFDEF WINDOWS}

var
  GHandlesReady: Boolean = False;
  GOutHandle: THandle = 0;
  GErrHandle: THandle = 0;

function UsableHandle(AHandle: THandle): Boolean;
begin
  Result := (AHandle <> 0) and (AHandle <> INVALID_HANDLE_VALUE) and
    (GetFileType(AHandle) <> FILE_TYPE_UNKNOWN);
end;

procedure InitHandles;
var
  H: THandle;
begin
  if GHandlesReady then
    Exit;
  GHandlesReady := True;
  GOutHandle := GetStdHandle(STD_OUTPUT_HANDLE);
  if not UsableHandle(GOutHandle) then
  begin
    // A GUI-subsystem process started from a terminal has no standard
    // handles; attach to the parent console so CLI modes still print.
    if AttachConsole(ATTACH_PARENT_PROCESS) then
      GOutHandle := GetStdHandle(STD_OUTPUT_HANDLE);
    if not UsableHandle(GOutHandle) then
    begin
      H := CreateFileW('CONOUT$', GENERIC_WRITE, FILE_SHARE_READ or FILE_SHARE_WRITE,
        nil, OPEN_EXISTING, 0, 0);
      if H <> INVALID_HANDLE_VALUE then
        GOutHandle := H;
    end;
  end;
  if UsableHandle(GOutHandle) and (GetConsoleMode(GOutHandle, @H)) then
    SetConsoleOutputCP(CP_UTF8);
  GErrHandle := GetStdHandle(STD_ERROR_HANDLE);
  if not UsableHandle(GErrHandle) then
    GErrHandle := GOutHandle;
end;

procedure RawWrite(AHandle: THandle; const S: string);
var
  Data: RawByteString;
  Written: DWORD;
  Offset: Integer;
  Chunk: DWORD;
begin
  if (S = '') or not UsableHandle(AHandle) then
    Exit;
  // S already carries UTF-8 bytes ({$codepage utf8} + CP_UTF8 at startup).
  Data := S;
  Offset := 1;
  while Offset <= Length(Data) do
  begin
    Chunk := Length(Data) - Offset + 1;
    if Chunk > 65536 then
      Chunk := 65536;
    if not WriteFile(AHandle, Data[Offset], Chunk, Written, nil) then
      Break;
    if Written = 0 then
      Break;
    Inc(Offset, Integer(Written));
  end;
end;

procedure ConOut(const S: string);
begin
  InitHandles;
  RawWrite(GOutHandle, S);
end;

procedure ConOutLn(const S: string = '');
begin
  InitHandles;
  RawWrite(GOutHandle, S + #13#10);
end;

procedure ConErrLn(const S: string);
begin
  InitHandles;
  RawWrite(GErrHandle, S + #13#10);
end;

{$ELSE}

procedure ConOut(const S: string);
begin
  Write(StdOut, S);
  Flush(StdOut);
end;

procedure ConOutLn(const S: string = '');
begin
  WriteLn(StdOut, S);
  Flush(StdOut);
end;

procedure ConErrLn(const S: string);
begin
  WriteLn(StdErr, S);
  Flush(StdErr);
end;

{$ENDIF}

end.