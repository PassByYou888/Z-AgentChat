unit ZAgentChat.Types;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }


{ Core data model, UTF-8 helpers, Base64 and data-URL utilities for Z-AgentChat.
  Pure logic unit: no LCL forms or platform APIs, safe for both GUI and CLI. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Graphics;

type
  TChatRole = (crUser, crAssistant);

  { TChatImage - one attached image stored as a data URL (data:<mime>;base64,<payload>) }

  TChatImage = class
  private
    FMime: string;
    FName: string;
    FDataURL: string;
    FPicture: TPicture;
    FDecodeTried: Boolean;
    FDecodeOk: Boolean;
  public
    constructor Create(const AMime, AName, ADataURL: string);
    destructor Destroy; override;
    { Lazily decodes the data URL into a TPicture. Returns nil when undecodable. }
    function Picture: TPicture;
    property Mime: string read FMime;
    property Name: string read FName;
    property DataURL: string read FDataURL;
  end;

  { TChatFile }

  TChatFile = class
  private
    FName: string;
    FExt: string;
    FLang: string;
    FContent: string;
    FSizeBytes: Int64;
    FTruncated: Boolean;
  public
    constructor Create(const AName, AExt, ALang, AContent: string;
      ASizeBytes: Int64; ATruncated: Boolean);
    property Name: string read FName;
    property Ext: string read FExt;
    property Lang: string read FLang;
    property Content: string read FContent;
    property SizeBytes: Int64 read FSizeBytes;
    property Truncated: Boolean read FTruncated;
  end;

  { TChatMessage }

  TChatMessage = class
  private
    FRole: TChatRole;
    FText: string;
    FTime: string;
    FModel: string;
    FIsError: Boolean;
    FRagNote: string;
    FRagContext: string;
    FSearchNote: string;
    FSearchContext: string;
    FSearchQuery: string;
    FImages: TList;
    FFiles: TList;
    function GetImageCount: Integer;
    function GetImage(AIndex: Integer): TChatImage;
    function GetFileCount: Integer;
    function GetFile(AIndex: Integer): TChatFile;
  public
    constructor Create(ARole: TChatRole);
    destructor Destroy; override;
    procedure AddImage(AImage: TChatImage);
    procedure ClearImages;
    procedure AddFile(AFile: TChatFile);
    procedure ClearFiles;
    property Role: TChatRole read FRole;
    property Text: string read FText write FText;
    property TimeText: string read FTime write FTime;
    property Model: string read FModel write FModel;
    property IsError: Boolean read FIsError write FIsError;
    property RagNote: string read FRagNote write FRagNote;
    property RagContext: string read FRagContext write FRagContext;
    property SearchNote: string read FSearchNote write FSearchNote;
    property SearchContext: string read FSearchContext write FSearchContext;
    property SearchQuery: string read FSearchQuery write FSearchQuery;
    property ImageCount: Integer read GetImageCount;
    property Images[AIndex: Integer]: TChatImage read GetImage;
    property FileCount: Integer read GetFileCount;
    property Files[AIndex: Integer]: TChatFile read GetFile;
  end;

  { TChatSession }

  TChatSession = class
  private
    FId: string;
    FTitle: string;
    FCreatedAt: string;
    FUpdatedAt: string;
    FMessages: TList;
    function GetMessageCount: Integer;
    function GetMessage(AIndex: Integer): TChatMessage;
  public
    constructor Create;
    destructor Destroy; override;
    function AddMessage(ARole: TChatRole): TChatMessage;
    procedure RemoveMessage(AIndex: Integer);
    procedure ClearMessages;
    function LastAssistant: TChatMessage;
    function HasUserMessages: Boolean;
    property Id: string read FId write FId;
    property Title: string read FTitle write FTitle;
    property CreatedAt: string read FCreatedAt write FCreatedAt;
    property UpdatedAt: string read FUpdatedAt write FUpdatedAt;
    property MessageCount: Integer read GetMessageCount;
    property Messages[AIndex: Integer]: TChatMessage read GetMessage;
  end;

  TImageArray = array of TChatImage;
  TStringArray = array of string;

{ UTF-8 helpers (strings are UTF-8 byte sequences under FPC) }
function Utf8CharLen(ALeadByte: Byte): Integer;
function Utf8NextChar(const S: string; var P: Integer): string;
function Utf8Length(const S: string): Integer;
function Utf8CharAt(const S: string; AIndex: Integer): string;
function Utf8Copy(const S: string; AStart, ACount: Integer): string;
function Utf8Ellipsize(const S: string; AMaxChars: Integer): string;

{ Base64 / data URL helpers }
function Base64EncodeBytes(const AData: TBytes): string;
function Base64DecodeBytes(const AStr: string): TBytes;
function Base64EncodeString(const AData: string): string;
function DataURLFromBytes(const AMime: string; const AData: TBytes): string;
function DataURLFromFile(const AFileName: string; out AMime: string): string;
function ImageFromFile(const AFileName: string): TChatImage;
function ImageFromBitmap(ABitmap: TBitmap; const AName: string): TChatImage;
function DataURLMime(const ADataURL: string): string;
function DataURLPayload(const ADataURL: string): string;

{ Misc helpers }
function NewSessionId: string;
function NewMessageTime: string;
function IsoNow: string;
function CollapseWhitespace(const S: string): string;
function MakeSessionTitle(const AText: string; AHasImage: Boolean): string;
function MakeSessionTitleEx(const AText: string; AHasImage, AHasFile: Boolean;
  const AFirstName: string): string;

implementation

{ --------------------------------------------------------------------------- }
{ UTF-8 helpers                                                               }
{ --------------------------------------------------------------------------- }

function Utf8CharLen(ALeadByte: Byte): Integer;
begin
  if ALeadByte < $80 then
    Result := 1
  else if (ALeadByte and $E0) = $C0 then
    Result := 2
  else if (ALeadByte and $F0) = $E0 then
    Result := 3
  else if (ALeadByte and $F8) = $F0 then
    Result := 4
  else
    Result := 1;
end;

function Utf8NextChar(const S: string; var P: Integer): string;
var
  L: Integer;
begin
  if (P < 1) or (P > Length(S)) then
    Exit('');
  L := Utf8CharLen(Ord(S[P]));
  if P + L - 1 > Length(S) then
    L := 1;
  Result := Copy(S, P, L);
  Inc(P, L);
end;

function Utf8Length(const S: string): Integer;
var
  P: Integer;
begin
  Result := 0;
  P := 1;
  while P <= Length(S) do
  begin
    Inc(P, Utf8CharLen(Ord(S[P])));
    Inc(Result);
  end;
end;

function Utf8CharAt(const S: string; AIndex: Integer): string;
var
  P, I: Integer;
begin
  Result := '';
  P := 1;
  I := 0;
  while P <= Length(S) do
  begin
    Result := Utf8NextChar(S, P);
    if I = AIndex then
      Exit;
    Inc(I);
  end;
  Result := '';
end;

function Utf8Copy(const S: string; AStart, ACount: Integer): string;
var
  P, I, L: Integer;
begin
  Result := '';
  if ACount <= 0 then
    Exit;
  P := 1;
  I := 0;
  while (P <= Length(S)) and (I < AStart) do
  begin
    Inc(P, Utf8CharLen(Ord(S[P])));
    Inc(I);
  end;
  I := 0;
  while (P <= Length(S)) and (I < ACount) do
  begin
    L := Utf8CharLen(Ord(S[P]));
    if P + L - 1 > Length(S) then
      L := 1;
    Result := Result + Copy(S, P, L);
    Inc(P, L);
    Inc(I);
  end;
end;

function Utf8Ellipsize(const S: string; AMaxChars: Integer): string;
begin
  if (AMaxChars <= 0) or (Utf8Length(S) <= AMaxChars) then
    Exit(S);
  if AMaxChars <= 1 then
    Exit('…');
  Result := Utf8Copy(S, 0, AMaxChars - 1) + '…';
end;

{ --------------------------------------------------------------------------- }
{ Base64                                                                      }
{ --------------------------------------------------------------------------- }

const
  B64Chars: array[0..63] of Char =
    ('A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M',
     'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z',
     'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k', 'l', 'm',
     'n', 'o', 'p', 'q', 'r', 's', 't', 'u', 'v', 'w', 'x', 'y', 'z',
     '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', '+', '/');

function Base64EncodeBytes(const AData: TBytes): string;
var
  I, N, O: Integer;
  B0, B1, B2: Byte;
  OutLen: Integer;
begin
  N := Length(AData);
  if N = 0 then
    Exit('');
  OutLen := ((N + 2) div 3) * 4;
  SetLength(Result, OutLen);
  O := 1;
  I := 0;
  while I < N do
  begin
    B0 := AData[I];
    B1 := 0;
    B2 := 0;
    if I + 1 < N then
      B1 := AData[I + 1];
    if I + 2 < N then
      B2 := AData[I + 2];
    Result[O] := B64Chars[B0 shr 2];
    Result[O + 1] := B64Chars[((B0 and $03) shl 4) or (B1 shr 4)];
    if I + 1 < N then
      Result[O + 2] := B64Chars[((B1 and $0F) shl 2) or (B2 shr 6)]
    else
      Result[O + 2] := '=';
    if I + 2 < N then
      Result[O + 3] := B64Chars[B2 and $3F]
    else
      Result[O + 3] := '=';
    Inc(O, 4);
    Inc(I, 3);
  end;
end;

function Base64Value(C: Char): Integer;
begin
  case C of
    'A'..'Z': Result := Ord(C) - Ord('A');
    'a'..'z': Result := Ord(C) - Ord('a') + 26;
    '0'..'9': Result := Ord(C) - Ord('0') + 52;
    '+': Result := 62;
    '/': Result := 63;
  else
    Result := -1;
  end;
end;

function Base64DecodeBytes(const AStr: string): TBytes;
var
  I, N, O, V, Bits, Buf: Integer;
  C: Char;
begin
  SetLength(Result, 0);
  N := Length(AStr);
  SetLength(Result, (N div 4 + 1) * 3);
  O := 0;
  Bits := 0;
  Buf := 0;
  for I := 1 to N do
  begin
    C := AStr[I];
    if C = '=' then
      Break;
    V := Base64Value(C);
    if V < 0 then
      Continue; // skip whitespace / line breaks
    Buf := (Buf shl 6) or V;
    Inc(Bits, 6);
    if Bits >= 8 then
    begin
      Dec(Bits, 8);
      Result[O] := Byte((Buf shr Bits) and $FF);
      Inc(O);
    end;
  end;
  SetLength(Result, O);
end;

function Base64EncodeString(const AData: string): string;
var
  Bytes: TBytes;
begin
  SetLength(Bytes, Length(AData));
  if Length(AData) > 0 then
    Move(AData[1], Bytes[0], Length(AData));
  Result := Base64EncodeBytes(Bytes);
end;

function DataURLFromBytes(const AMime: string; const AData: TBytes): string;
begin
  Result := 'data:' + AMime + ';base64,' + Base64EncodeBytes(AData);
end;

function DataURLMime(const ADataURL: string): string;
var
  P, Q: Integer;
begin
  Result := '';
  if Copy(ADataURL, 1, 5) <> 'data:' then
    Exit;
  P := 6;
  Q := Pos(';', ADataURL);
  if Q > P then
    Result := Copy(ADataURL, P, Q - P)
  else
    Q := Pos(',', ADataURL);
  if (Result = '') and (Q > P) then
    Result := Copy(ADataURL, P, Q - P);
end;

function DataURLPayload(const ADataURL: string): string;
var
  P: Integer;
begin
  P := Pos(',', ADataURL);
  if P > 0 then
    Result := Copy(ADataURL, P + 1, MaxInt)
  else
    Result := '';
end;

function MimeFromFileName(const AFileName: string): string;
var
  E: string;
begin
  E := LowerCase(ExtractFileExt(AFileName));
  if (E = '.jpg') or (E = '.jpeg') then
    Result := 'image/jpeg'
  else if E = '.png' then
    Result := 'image/png'
  else if E = '.gif' then
    Result := 'image/gif'
  else if E = '.bmp' then
    Result := 'image/bmp'
  else if E = '.webp' then
    Result := 'image/webp'
  else
    Result := '';
end;

function DataURLFromFile(const AFileName: string; out AMime: string): string;
var
  FS: TFileStream;
  Data: TBytes;
begin
  Result := '';
  AMime := MimeFromFileName(AFileName);
  if AMime = '' then
    raise Exception.Create('不支持的图片格式：' + ExtractFileExt(AFileName) + '（支持 png / jpg / jpeg / gif / bmp / webp）');
  FS := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try
    if FS.Size > 16 * 1024 * 1024 then
      raise Exception.Create('图片过大（上限 16 MB）');
    SetLength(Data, FS.Size);
    if FS.Size > 0 then
      FS.ReadBuffer(Data[0], FS.Size);
  finally
    FS.Free;
  end;
  Result := DataURLFromBytes(AMime, Data);
end;

{ --------------------------------------------------------------------------- }
{ TChatImage                                                                  }
{ --------------------------------------------------------------------------- }

constructor TChatImage.Create(const AMime, AName, ADataURL: string);
begin
  inherited Create;
  FMime := AMime;
  FName := AName;
  FDataURL := ADataURL;
end;

destructor TChatImage.Destroy;
begin
  FPicture.Free;
  inherited Destroy;
end;

function TChatImage.Picture: TPicture;
var
  Bytes: TBytes;
  MS: TMemoryStream;
  Ext: string;
begin
  if FDecodeTried then
    Exit(FPicture);
  FDecodeTried := True;
  FDecodeOk := False;
  try
    Bytes := Base64DecodeBytes(DataURLPayload(FDataURL));
    if Length(Bytes) = 0 then
      Exit(nil);
    MS := TMemoryStream.Create;
    try
      MS.WriteBuffer(Bytes[0], Length(Bytes));
      MS.Position := 0;
      Ext := '.png';
      if FMime = 'image/jpeg' then
        Ext := '.jpg'
      else if FMime = 'image/gif' then
        Ext := '.gif'
      else if FMime = 'image/bmp' then
        Ext := '.bmp'
      else if FMime = 'image/webp' then
        Ext := '.webp';
      FPicture := TPicture.Create;
      try
        FPicture.LoadFromStreamWithFileExt(MS, Ext);
        FDecodeOk := (FPicture.Graphic <> nil) and (not FPicture.Graphic.Empty);
      except
        FreeAndNil(FPicture);
        FDecodeOk := False;
      end;
    finally
      MS.Free;
    end;
  except
    FDecodeOk := False;
  end;
  if FDecodeOk then
    Result := FPicture
  else
    Result := nil;
end;

function ImageFromFile(const AFileName: string): TChatImage;
var
  Mime, URL: string;
begin
  URL := DataURLFromFile(AFileName, Mime);
  Result := TChatImage.Create(Mime, ExtractFileName(AFileName), URL);
end;

function ImageFromBitmap(ABitmap: TBitmap; const AName: string): TChatImage;
var
  MS: TMemoryStream;
  PNG: TPortableNetworkGraphic;
  Data: TBytes;
begin
  PNG := TPortableNetworkGraphic.Create;
  MS := TMemoryStream.Create;
  try
    PNG.Assign(ABitmap);
    PNG.SaveToStream(MS);
    SetLength(Data, MS.Size);
    if MS.Size > 0 then
      Move(MS.Memory^, Data[0], MS.Size);
    Result := TChatImage.Create('image/png', AName, DataURLFromBytes('image/png', Data));
  finally
    MS.Free;
    PNG.Free;
  end;
end;

{ --------------------------------------------------------------------------- }
{ TChatFile                                                                   }
{ --------------------------------------------------------------------------- }

constructor TChatFile.Create(const AName, AExt, ALang, AContent: string;
  ASizeBytes: Int64; ATruncated: Boolean);
begin
  inherited Create;
  FName := AName;
  FExt := AExt;
  FLang := ALang;
  FContent := AContent;
  FSizeBytes := ASizeBytes;
  FTruncated := ATruncated;
end;

{ --------------------------------------------------------------------------- }
{ TChatMessage                                                                }
{ --------------------------------------------------------------------------- }

constructor TChatMessage.Create(ARole: TChatRole);
begin
  inherited Create;
  FRole := ARole;
  FImages := TList.Create;
  FFiles := TList.Create;
end;

destructor TChatMessage.Destroy;
begin
  ClearImages;
  ClearFiles;
  FImages.Free;
  FFiles.Free;
  inherited Destroy;
end;

function TChatMessage.GetImageCount: Integer;
begin
  Result := FImages.Count;
end;

function TChatMessage.GetImage(AIndex: Integer): TChatImage;
begin
  Result := TChatImage(FImages[AIndex]);
end;

procedure TChatMessage.AddImage(AImage: TChatImage);
begin
  FImages.Add(AImage);
end;

procedure TChatMessage.ClearImages;
var
  I: Integer;
begin
  for I := 0 to FImages.Count - 1 do
    TChatImage(FImages[I]).Free;
  FImages.Clear;
end;

function TChatMessage.GetFileCount: Integer;
begin
  Result := FFiles.Count;
end;

function TChatMessage.GetFile(AIndex: Integer): TChatFile;
begin
  Result := TChatFile(FFiles[AIndex]);
end;

procedure TChatMessage.AddFile(AFile: TChatFile);
begin
  FFiles.Add(AFile);
end;

procedure TChatMessage.ClearFiles;
var
  I: Integer;
begin
  for I := 0 to FFiles.Count - 1 do
    TChatFile(FFiles[I]).Free;
  FFiles.Clear;
end;

{ --------------------------------------------------------------------------- }
{ TChatSession                                                                }
{ --------------------------------------------------------------------------- }

constructor TChatSession.Create;
begin
  inherited Create;
  FId := NewSessionId;
  FTitle := '新对话';
  FCreatedAt := IsoNow;
  FUpdatedAt := FCreatedAt;
  FMessages := TList.Create;
end;

destructor TChatSession.Destroy;
begin
  ClearMessages;
  FMessages.Free;
  inherited Destroy;
end;

function TChatSession.GetMessageCount: Integer;
begin
  Result := FMessages.Count;
end;

function TChatSession.GetMessage(AIndex: Integer): TChatMessage;
begin
  Result := TChatMessage(FMessages[AIndex]);
end;

function TChatSession.AddMessage(ARole: TChatRole): TChatMessage;
begin
  Result := TChatMessage.Create(ARole);
  Result.TimeText := NewMessageTime;
  FMessages.Add(Result);
  FUpdatedAt := IsoNow;
end;

procedure TChatSession.RemoveMessage(AIndex: Integer);
begin
  if (AIndex >= 0) and (AIndex < FMessages.Count) then
  begin
    TChatMessage(FMessages[AIndex]).Free;
    FMessages.Delete(AIndex);
    FUpdatedAt := IsoNow;
  end;
end;

procedure TChatSession.ClearMessages;
var
  I: Integer;
begin
  for I := 0 to FMessages.Count - 1 do
    TChatMessage(FMessages[I]).Free;
  FMessages.Clear;
  FUpdatedAt := IsoNow;
end;

function TChatSession.LastAssistant: TChatMessage;
var
  I: Integer;
begin
  Result := nil;
  for I := FMessages.Count - 1 downto 0 do
    if TChatMessage(FMessages[I]).Role = crAssistant then
      Exit(TChatMessage(FMessages[I]));
end;

function TChatSession.HasUserMessages: Boolean;
var
  I: Integer;
begin
  for I := 0 to FMessages.Count - 1 do
    if TChatMessage(FMessages[I]).Role = crUser then
      Exit(True);
  Result := False;
end;

{ --------------------------------------------------------------------------- }
{ Misc                                                                        }
{ --------------------------------------------------------------------------- }

function NewSessionId: string;
begin
  Result := 's' + FormatDateTime('yymmddhhnnss', Now) + '-' +
    LowerCase(IntToHex(Random(MaxInt), 6));
end;

function NewMessageTime: string;
begin
  Result := FormatDateTime('hh:nn', Now);
end;

function IsoNow: string;
begin
  Result := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now);
end;

function CollapseWhitespace(const S: string): string;
var
  I: Integer;
  Ch: Char;
  PrevSpace: Boolean;
begin
  Result := '';
  PrevSpace := True;
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if (Ch = ' ') or (Ch = #13) or (Ch = #10) or (Ch = #9) then
    begin
      if not PrevSpace then
        Result := Result + ' ';
      PrevSpace := True;
    end
    else
    begin
      Result := Result + Ch;
      PrevSpace := False;
    end;
  end;
  Result := Trim(Result);
end;

function MakeSessionTitle(const AText: string; AHasImage: Boolean): string;
var
  T: string;
begin
  T := CollapseWhitespace(AText);
  if T = '' then
  begin
    if AHasImage then
      Result := '图片对话'
    else
      Result := '新对话';
    Exit;
  end;
  if Utf8Length(T) > 18 then
    T := Utf8Ellipsize(T, 18);
  Result := T;
end;

function MakeSessionTitleEx(const AText: string; AHasImage, AHasFile: Boolean;
  const AFirstName: string): string;
var
  T: string;
begin
  T := CollapseWhitespace(AText);
  if T = '' then
  begin
    if AHasFile and (AFirstName <> '') then
      Result := Utf8Ellipsize(AFirstName, 18)
    else if AHasImage then
      Result := '图片对话'
    else
      Result := '新对话';
    Exit;
  end;
  if Utf8Length(T) > 18 then
    T := Utf8Ellipsize(T, 18);
  Result := T;
end;

initialization
  Randomize;
end.