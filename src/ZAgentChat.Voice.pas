unit ZAgentChat.Voice;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }

{ Z Speech Studio bridge (Z-AgentChat 3.4):
  - stream assistant reply text to zTTS-Studio sentence by sentence and play it;
  - receive final ASR text from zASR-Studio focus deliveries into the input box.
  Pure logic + two background workers; UI callbacks are polled by the main form
  so shutdown never blocks on Synchronize. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Windows, Classes, SysUtils, SyncObjs, fpjson, jsonparser, fphttpclient, MMSystem,
  ShellApi;

type
  TVoiceInfo = record
    Id: string;
    Name: string;
    Provider: string;
    Engine: string;
    Language: string;
  end;
  TVoiceInfoArray = array of TVoiceInfo;

function VoiceNormalizeBase(const AURL: string): string;
function VoiceTextForSpeech(const AText: string): string;
function VoiceExtractSentences(var ABuffer: string; AFlush: Boolean): TStringArray;
function VoiceFilterStreamCode(var AInFence: Boolean; const ADelta: string): string;
function VoiceProbe(const ABase: string; out AErr: string): Boolean;
function VoiceGetVoices(const ABase: string; out AVoices: TVoiceInfoArray; out AErr: string): Boolean;
function VoiceParseSpeakURL(const ABase, AJSON: string; out AFullURL, AErr: string): Boolean;
function VoiceFetchToFile(const AURL, AFile: string; ATimeoutMs: Integer; out AErr: string): Boolean;
function VoiceOpenURL(const AURL: string): Boolean;
function VoiceTempFile(const APrefix: string): string;

type
  TVoiceSpeaker = class(TThread)
  private
    FLock: TCriticalSection;
    FEvent: TEvent;
    FQueue: TStringList;
    FBase, FVoice, FEngine: string;
    FSpeed: Double;
    FLastError: string;
    FHasError: Boolean;
    FBusy: Boolean;
    function SpeakOne(const AText: string; out AErr: string): Boolean;
    procedure ClearQueueLocked;
  protected
    procedure Execute; override;
  public
    constructor Create(const ABase, AVoice, AEngine: string; ASpeed: Double);
    destructor Destroy; override;
    procedure Configure(const ABase, AVoice, AEngine: string; ASpeed: Double);
    procedure Enqueue(const AText: string);
    procedure StopAll;
    function IsIdle: Boolean;
    function TakeError(out AErr: string): Boolean;
  end;

  TVoiceAsrListener = class(TThread)
  private
    FLock: TCriticalSection;
    FBase, FTarget: string;
    FSeen: TStringList;
    FPending: TStringList;
    FOnline: Boolean;
    FStateDirty: Boolean;
    FLastError: string;
    FFirstPoll: Boolean;
    procedure SetState(AOnline: Boolean; const AErr: string);
    procedure PollOnce;
    procedure AddPending(const AText: string);
  protected
    procedure Execute; override;
  public
    constructor Create(const ABase, ATarget: string);
    destructor Destroy; override;
    function DrainTexts: TStringArray;
    function TakeState(out AOnline: Boolean; out AErr: string): Boolean;
  end;

implementation

function VoiceNormalizeBase(const AURL: string): string;
begin
  Result := Trim(AURL);
  while (Result <> '') and (Result[Length(Result)] = '/') do
    Delete(Result, Length(Result), 1);
  if Result = '' then
    Result := 'http://127.0.0.1:8780';
end;

function VoiceTempFile(const APrefix: string): string;
var
  Dir: string;
begin
  Dir := Trim(SysUtils.GetEnvironmentVariable('TEMP'));
  if Dir = '' then
    Dir := Trim(SysUtils.GetEnvironmentVariable('TMP'));
  if Dir = '' then
    Dir := '.';
  Result := IncludeTrailingPathDelimiter(Dir) + APrefix + '_' +
    IntToStr(GetCurrentProcessId) + '_' + IntToStr(GetTickCount64) + '_' +
    IntToStr(Random(MaxInt)) + '.wav';
end;

function VoiceOpenURL(const AURL: string): Boolean;
begin
  Result := ShellExecute(0, 'open', PChar(AURL), nil, nil, SW_SHOWNORMAL) > 32;
end;

{ Strip Markdown/code noise so the spoken reply stays natural. }
function VoiceTextForSpeech(const AText: string): string;
var
  Lines: TStringList;
  I, P, Q, J, K: Integer;
  Line, OutS, S, T: string;
  InCode: Boolean;
  Ch: Char;

  function CleanInline(const S1: string): string;
  var
    A, B, J: Integer;
    X: string;
  begin
    X := S1;
    // [label](url) -> label ; ![alt](url) -> alt
    A := Pos('](', X);
    while A > 0 do
    begin
      B := A - 1;
      while (B >= 1) and (X[B] <> '[') do
        Dec(B);
      if B < 1 then
        Break;
      J := A + 2;
      while (J <= Length(X)) and (X[J] <> ')') do
        Inc(J);
      if J > Length(X) then
        Break;
      if (B >= 2) and (X[B - 1] = '!') then
        X := Copy(X, 1, B - 2) + Copy(X, B + 1, A - B - 1) + Copy(X, J + 1, MaxInt)
      else
        X := Copy(X, 1, B - 1) + Copy(X, B + 1, A - B - 1) + Copy(X, J + 1, MaxInt);
      A := Pos('](', X);
    end;
    Result := '';
    for A := 1 to Length(X) do
    begin
      Ch := X[A];
      if (Ch = '`') or (Ch = '*') then
        Continue;
      if (Ch = '_') and ((A = 1) or (X[A - 1] in [' ', #9, '(', '['])) then
        Continue;
      Result := Result + Ch;
    end;
  end;

begin
  Result := '';
  if AText = '' then
    Exit;
  Lines := TStringList.Create;
  try
    S := AText;
    S := StringReplace(S, #13#10, #10, [rfReplaceAll]);
    S := StringReplace(S, #13, #10, [rfReplaceAll]);
    Lines.Text := S;
    InCode := False;
    OutS := '';
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[I]);
      if Copy(Line, 1, 3) = '```' then
      begin
        InCode := not InCode;
        Continue;
      end;
      if InCode then
        Continue;
      if Line = '' then
      begin
        if OutS <> '' then
          OutS := OutS + ' ';
        Continue;
      end;
      while (Line <> '') and (Line[1] in ['#', '>']) do
        Delete(Line, 1, 1);
      Line := Trim(Line);
      if (Copy(Line, 1, 2) = '- ') or (Copy(Line, 1, 2) = '* ') or (Copy(Line, 1, 2) = '+ ') then
        Line := Trim(Copy(Line, 3, MaxInt));
      Line := CleanInline(Line);
      if Line <> '' then
      begin
        if OutS <> '' then
          OutS := OutS + ' ';
        OutS := OutS + Line;
      end;
    end;
    Result := Trim(OutS);
  finally
    Lines.Free;
  end;
  // collapse long whitespace runs
  S := '';
  K := 0;
  for I := 1 to Length(Result) do
  begin
    Ch := Result[I];
    if Ch in [' ', #9, #10, #13] then
    begin
      if (K > 0) and (S[K] <> ' ') then
      begin
        S := S + ' ';
        Inc(K);
      end;
    end
    else
    begin
      S := S + Ch;
      Inc(K);
    end;
  end;
  if (S <> '') and (S[K] = ' ') then
    Delete(S, K, 1);
  Result := S;
  T := '';
  if T <> '' then ;
end;

function VoiceFilterStreamCode(var AInFence: Boolean; const ADelta: string): string;
var
  I: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(ADelta) do
  begin
    if Copy(ADelta, I, 3) = '```' then
    begin
      AInFence := not AInFence;
      Inc(I, 3);
      Continue;
    end;
    if not AInFence then
      Result := Result + ADelta[I];
    Inc(I);
  end;
end;

function VoiceDelimLenAt(const S: string; P: Integer): Integer;
var
  C: Char;
begin
  Result := 0;
  if (P < 1) or (P > Length(S)) then
    Exit;
  C := S[P];
  if C in ['!', '?', ';', #10, #13] then
    Exit(1);
  if C = '.' then
  begin
    if (P > 1) and (S[P - 1] in ['0'..'9']) and (P < Length(S)) and (S[P + 1] in ['0'..'9']) then
      Exit(0);
    if (P < Length(S)) and (not (S[P + 1] in [' ', #9, #10, #13])) then
      Exit(0);
    Exit(1);
  end;
  if Copy(S, P, 3) = '。' then Exit(3);
  if Copy(S, P, 3) = '！' then Exit(3);
  if Copy(S, P, 3) = '？' then Exit(3);
  if Copy(S, P, 3) = '；' then Exit(3);
  if Copy(S, P, 3) = '”' then Exit(3);
  if Copy(S, P, 3) = '」' then Exit(3);
  if Copy(S, P, 3) = '』' then Exit(3);
  if Copy(S, P, 3) = '）' then Exit(3);
end;

function VoiceExtractSentences(var ABuffer: string; AFlush: Boolean): TStringArray;
var
  I, J, L, StartPos, Count: Integer;
  Part: string;

  procedure AddPart(const S: string);
  var
    T: string;
  begin
    T := Trim(S);
    if T = '' then
      Exit;
    SetLength(Result, Count + 1);
    Result[Count] := T;
    Inc(Count);
  end;

begin
  SetLength(Result, 0);
  Count := 0;
  if ABuffer = '' then
    Exit;
  StartPos := 1;
  I := 1;
  while I <= Length(ABuffer) do
  begin
    L := VoiceDelimLenAt(ABuffer, I);
    if L > 0 then
    begin
      J := I + L - 1;
      // absorb repeated sentence punctuation and closing quotes/brackets
      while J < Length(ABuffer) do
      begin
        L := VoiceDelimLenAt(ABuffer, J + 1);
        if L = 0 then
        begin
          if (ABuffer[J + 1] in [')', '"', #39]) then
            L := 1
          else if Copy(ABuffer, J + 1, 3) = '”' then L := 3
          else if Copy(ABuffer, J + 1, 3) = '」' then L := 3
          else if Copy(ABuffer, J + 1, 3) = '』' then L := 3
          else if Copy(ABuffer, J + 1, 3) = '）' then L := 3
          else Break;
        end;
        Inc(J, L);
      end;
      Part := Copy(ABuffer, StartPos, J - StartPos + 1);
      AddPart(Part);
      StartPos := J + 1;
      I := StartPos;
      Continue;
    end;
    Inc(I);
  end;
  if AFlush then
  begin
    AddPart(Copy(ABuffer, StartPos, MaxInt));
    ABuffer := '';
  end
  else if StartPos > 1 then
    Delete(ABuffer, 1, StartPos - 1);
  SetLength(Result, Count);
end;

function HTTPReadAll(C: TFPHTTPClient; const AMethod, AURL, AReqJson: string;
  ATimeoutMs: Integer; out AStatus: Integer; out ABody: string; out AErr: string): Boolean;
var
  Req, Resp: TMemoryStream;
  Bytes: RawByteString;
begin
  Result := False;
  AStatus := 0;
  ABody := '';
  AErr := '';
  Req := TMemoryStream.Create;
  Resp := TMemoryStream.Create;
  try
    try
      C.ConnectTimeout := Min(3000, ATimeoutMs);
      C.IOTimeout := ATimeoutMs;
      C.AllowRedirect := True;
      C.AddHeader('Accept', 'application/json');
      if AMethod = 'POST' then
        C.AddHeader('Content-Type', 'application/json');
      if AReqJson <> '' then
      begin
        SetLength(Bytes, Length(AReqJson));
        if Length(Bytes) > 0 then
          Move(AReqJson[1], Bytes[1], Length(Bytes));
        Req.WriteBuffer(Bytes[1], Length(Bytes));
        Req.Position := 0;
        C.RequestBody := Req;
      end;
      if AMethod = 'POST' then
        C.HTTPMethod('POST', AURL, Resp, [200, 201, 400, 401, 403, 404, 409, 422, 429, 500, 502, 503, 504])
      else
        C.HTTPMethod('GET', AURL, Resp, [200, 201, 400, 401, 403, 404, 409, 422, 429, 500, 502, 503, 504]);
      AStatus := C.ResponseStatusCode;
      Resp.Position := 0;
      SetLength(ABody, Resp.Size);
      if Resp.Size > 0 then
        Resp.ReadBuffer(ABody[1], Resp.Size);
      if (AStatus < 200) or (AStatus >= 300) then
      begin
        AErr := 'HTTP ' + IntToStr(AStatus);
        Exit;
      end;
      Result := True;
    except
      on E: Exception do
      begin
        AErr := E.ClassName + ': ' + E.Message;
        Result := False;
      end;
    end;
  finally
    Req.Free;
    Resp.Free;
  end;
end;

function JSONArrayOf(AObj: TJSONObject; const AKey: string): TJSONArray;
var
  D: TJSONData;
begin
  Result := nil;
  if AObj = nil then
    Exit;
  D := AObj.Find(AKey);
  if (D <> nil) and (D.JSONType = jtArray) then
    Result := TJSONArray(D);
end;

function JSONObjectOf(AObj: TJSONObject; const AKey: string): TJSONObject;
var
  D: TJSONData;
begin
  Result := nil;
  if AObj = nil then
    Exit;
  D := AObj.Find(AKey);
  if (D <> nil) and (D.JSONType = jtObject) then
    Result := TJSONObject(D);
end;

function JSONStr(AObj: TJSONObject; const AKey, ADef: string): string;
var
  D: TJSONData;
begin
  Result := ADef;
  if AObj = nil then
    Exit;
  D := AObj.Find(AKey);
  if (D <> nil) and (D.JSONType = jtString) then
    Result := D.AsString;
end;

function JSONBool(AObj: TJSONObject; const AKey: string; ADef: Boolean): Boolean;
var
  D: TJSONData;
begin
  Result := ADef;
  if AObj = nil then
    Exit;
  D := AObj.Find(AKey);
  if (D <> nil) and (D.JSONType = jtBoolean) then
    Result := D.AsBoolean;
end;

function VoiceProbe(const ABase: string; out AErr: string): Boolean;
var
  C: TFPHTTPClient;
  Status: Integer;
  Body: string;
  D: TJSONData;
  Obj: TJSONObject;
begin
  Result := False;
  AErr := '';
  C := TFPHTTPClient.Create(nil);
  try
    if not HTTPReadAll(C, 'GET', VoiceNormalizeBase(ABase) + '/api/health', '',
      2500, Status, Body, AErr) then
      Exit;
    try
      D := GetJSON(Body);
      try
        if D is TJSONObject then
        begin
          Obj := TJSONObject(D);
          if Obj.Find('ok') <> nil then
            Result := JSONBool(Obj, 'ok', False)
          else
            Result := Obj.Find('service') <> nil;
        end
        else
          Result := True;
      finally
        D.Free;
      end;
    except
      on E: Exception do
      begin
        AErr := '返回不是有效 JSON：' + E.Message;
        Result := False;
      end;
    end;
  finally
    C.Free;
  end;
end;

function VoiceGetVoices(const ABase: string; out AVoices: TVoiceInfoArray; out AErr: string): Boolean;
var
  C: TFPHTTPClient;
  Status, I: Integer;
  Body: string;
  D: TJSONData;
  Root, Item: TJSONObject;
  Arr: TJSONArray;
begin
  Result := False;
  SetLength(AVoices, 0);
  AErr := '';
  C := TFPHTTPClient.Create(nil);
  try
    if not HTTPReadAll(C, 'GET', VoiceNormalizeBase(ABase) + '/api/voices?force=1', '',
      6000, Status, Body, AErr) then
      Exit;
    try
      D := GetJSON(Body);
      try
        if not (D is TJSONObject) then
        begin
          AErr := '音色列表格式无效';
          Exit;
        end;
        Root := TJSONObject(D);
        Arr := JSONArrayOf(Root, 'voices');
        if Arr = nil then
        begin
          AErr := '音色列表为空';
          Exit;
        end;
        for I := 0 to Arr.Count - 1 do
        begin
          if not (Arr.Items[I] is TJSONObject) then
            Continue;
          Item := TJSONObject(Arr.Items[I]);
          SetLength(AVoices, Length(AVoices) + 1);
          AVoices[High(AVoices)].Id := JSONStr(Item, 'id', '');
          AVoices[High(AVoices)].Name := JSONStr(Item, 'name', '');
          AVoices[High(AVoices)].Provider := JSONStr(Item, 'provider', '');
          AVoices[High(AVoices)].Engine := JSONStr(Item, 'engine', '');
          AVoices[High(AVoices)].Language := JSONStr(Item, 'language', '');
        end;
        Result := True;
      finally
        D.Free;
      end;
    except
      on E: Exception do
      begin
        AErr := '解析音色列表失败：' + E.Message;
        Result := False;
      end;
    end;
  finally
    C.Free;
  end;
end;

function VoiceParseSpeakURL(const ABase, AJSON: string; out AFullURL, AErr: string): Boolean;
var
  D: TJSONData;
  Obj: TJSONObject;
  Url: string;
begin
  Result := False;
  AFullURL := '';
  AErr := '';
  try
    D := GetJSON(AJSON);
    try
      if not (D is TJSONObject) then
      begin
        AErr := '合成返回格式无效';
        Exit;
      end;
      Obj := TJSONObject(D);
      Url := JSONStr(Obj, 'url', '');
      if Url = '' then
        Url := JSONStr(Obj, 'audio_url', '');
      if Url = '' then
      begin
        AErr := '合成结果缺少音频地址';
        Exit;
      end;
      if (Pos('http://', LowerCase(Url)) = 1) or (Pos('https://', LowerCase(Url)) = 1) then
        AFullURL := Url
      else if Url[1] = '/' then
        AFullURL := VoiceNormalizeBase(ABase) + Url
      else
        AFullURL := VoiceNormalizeBase(ABase) + '/' + Url;
      Result := True;
    finally
      D.Free;
    end;
  except
    on E: Exception do
    begin
      AErr := '解析合成结果失败：' + E.Message;
      Result := False;
    end;
  end;
end;

function VoiceFetchToFile(const AURL, AFile: string; ATimeoutMs: Integer; out AErr: string): Boolean;
var
  C: TFPHTTPClient;
  Fs: TFileStream;
begin
  Result := False;
  AErr := '';
  C := TFPHTTPClient.Create(nil);
  Fs := nil;
  try
    try
      C.ConnectTimeout := Min(3000, ATimeoutMs);
      C.IOTimeout := ATimeoutMs;
      C.AllowRedirect := True;
      Fs := TFileStream.Create(AFile, fmCreate);
      C.Get(AURL, Fs);
      if (C.ResponseStatusCode < 200) or (C.ResponseStatusCode >= 300) then
      begin
        AErr := '下载音频 HTTP ' + IntToStr(C.ResponseStatusCode);
        Exit;
      end;
      Result := True;
    except
      on E: Exception do
      begin
        AErr := E.ClassName + ': ' + E.Message;
        Result := False;
      end;
    end;
  finally
    Fs.Free;
    C.Free;
  end;
end;

{ ------------------------------------------------------------------------- }
{ TVoiceSpeaker                                                              }
{ ------------------------------------------------------------------------- }

constructor TVoiceSpeaker.Create(const ABase, AVoice, AEngine: string; ASpeed: Double);
begin
  inherited Create(False);
  FreeOnTerminate := False;
  FLock := TCriticalSection.Create;
  FEvent := TEvent.Create(nil, False, False, '');
  FQueue := TStringList.Create;
  FBase := VoiceNormalizeBase(ABase);
  FVoice := AVoice;
  FEngine := AEngine;
  FSpeed := ASpeed;
end;

destructor TVoiceSpeaker.Destroy;
begin
  Terminate;
  FEvent.SetEvent;
  PlaySound(nil, 0, 0);
  WaitFor;
  FQueue.Free;
  FEvent.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TVoiceSpeaker.Configure(const ABase, AVoice, AEngine: string; ASpeed: Double);
begin
  FLock.Enter;
  try
    FBase := VoiceNormalizeBase(ABase);
    FVoice := AVoice;
    FEngine := AEngine;
    FSpeed := ASpeed;
  finally
    FLock.Leave;
  end;
end;

procedure TVoiceSpeaker.ClearQueueLocked;
begin
  FQueue.Clear;
end;

procedure TVoiceSpeaker.Enqueue(const AText: string);
var
  S: string;
begin
  S := Trim(AText);
  if S = '' then
    Exit;
  FLock.Enter;
  try
    FQueue.Add(S);
  finally
    FLock.Leave;
  end;
  FEvent.SetEvent;
end;

procedure TVoiceSpeaker.StopAll;
begin
  FLock.Enter;
  try
    ClearQueueLocked;
  finally
    FLock.Leave;
  end;
  PlaySound(nil, 0, 0);
end;

function TVoiceSpeaker.IsIdle: Boolean;
begin
  FLock.Enter;
  try
    Result := (FQueue.Count = 0) and (not FBusy);
  finally
    FLock.Leave;
  end;
end;

function TVoiceSpeaker.TakeError(out AErr: string): Boolean;
begin
  FLock.Enter;
  try
    Result := FHasError;
    AErr := FLastError;
    FHasError := False;
    FLastError := '';
  finally
    FLock.Leave;
  end;
end;

function TVoiceSpeaker.SpeakOne(const AText: string; out AErr: string): Boolean;
var
  C: TFPHTTPClient;
  Status: Integer;
  Body, Url, UrlErr, FileName, Base, Voice, Engine, ReqJson: string;
  Obj: TJSONObject;
  Speed: Double;
begin
  Result := False;
  AErr := '';
  FileName := '';
  FLock.Enter;
  try
    Base := FBase;
    Voice := FVoice;
    Engine := FEngine;
    Speed := FSpeed;
  finally
    FLock.Leave;
  end;
  Obj := TJSONObject.Create;
  C := TFPHTTPClient.Create(nil);
  try
    try
      Obj.Add('text', AText);
      Obj.Add('voice', Voice);
      Obj.Add('engine', Engine);
      Obj.Add('speed', Speed);
      ReqJson := String(Obj.AsJSON);
      if not HTTPReadAll(C, 'POST', Base + '/api/speak', ReqJson, 180000,
        Status, Body, AErr) then
        Exit;
      if not VoiceParseSpeakURL(Base, Body, Url, UrlErr) then
      begin
        AErr := UrlErr;
        Exit;
      end;
      FileName := VoiceTempFile('zagentchat_tts');
      if not VoiceFetchToFile(Url, FileName, 30000, AErr) then
        Exit;
      if Terminated then
        Exit;
      PlaySound(PChar(FileName), 0, SND_FILENAME or SND_SYNC or SND_NODEFAULT);
      Result := True;
    finally
      if FileName <> '' then
        DeleteFile(FileName);
      C.Free;
      Obj.Free;
    end;
  except
    on E: Exception do
    begin
      AErr := E.ClassName + ': ' + E.Message;
      Result := False;
    end;
  end;
end;

procedure TVoiceSpeaker.Execute;
var
  S, Err: string;
  Ok: Boolean;
begin
  while not Terminated do
  begin
    FEvent.WaitFor(150);
    if Terminated then
      Break;
    S := '';
    FLock.Enter;
    try
      if FQueue.Count > 0 then
      begin
        S := FQueue[0];
        FQueue.Delete(0);
        if FQueue.Count = 0 then
          FEvent.ResetEvent;
      end;
    finally
      FLock.Leave;
    end;
    if S = '' then
      Continue;
    FLock.Enter;
    try
      FBusy := True;
    finally
      FLock.Leave;
    end;
    Ok := SpeakOne(S, Err);
    FLock.Enter;
    try
      FBusy := False;
    finally
      FLock.Leave;
    end;
    if Terminated then
      Break;
    if not Ok then
    begin
      FLock.Enter;
      try
        if not FHasError then
        begin
          FHasError := True;
          FLastError := Err;
        end;
        ClearQueueLocked;
        FEvent.ResetEvent;
      finally
        FLock.Leave;
      end;
    end;
  end;
end;

{ ------------------------------------------------------------------------- }
{ TVoiceAsrListener                                                          }
{ ------------------------------------------------------------------------- }

constructor TVoiceAsrListener.Create(const ABase, ATarget: string);
begin
  inherited Create(False);
  FreeOnTerminate := False;
  FLock := TCriticalSection.Create;
  FBase := VoiceNormalizeBase(ABase);
  FTarget := Trim(ATarget);
  if FTarget = '' then
    FTarget := 'agentchat';
  FSeen := TStringList.Create;
  FSeen.Sorted := True;
  FSeen.Duplicates := dupIgnore;
  FPending := TStringList.Create;
  FFirstPoll := True;
  FOnline := False;
  FStateDirty := True;
  FLastError := '正在连接 zASR-Studio…';
end;

destructor TVoiceAsrListener.Destroy;
begin
  Terminate;
  WaitFor;
  FPending.Free;
  FSeen.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TVoiceAsrListener.SetState(AOnline: Boolean; const AErr: string);
begin
  FLock.Enter;
  try
    if (FOnline <> AOnline) or (FLastError <> AErr) then
    begin
      FOnline := AOnline;
      FLastError := AErr;
      FStateDirty := True;
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TVoiceAsrListener.AddPending(const AText: string);
begin
  FLock.Enter;
  try
    FPending.Add(AText);
  finally
    FLock.Leave;
  end;
end;

function TVoiceAsrListener.DrainTexts: TStringArray;
var
  I: Integer;
begin
  FLock.Enter;
  try
    SetLength(Result, FPending.Count);
    for I := 0 to FPending.Count - 1 do
      Result[I] := FPending[I];
    FPending.Clear;
  finally
    FLock.Leave;
  end;
end;

function TVoiceAsrListener.TakeState(out AOnline: Boolean; out AErr: string): Boolean;
begin
  FLock.Enter;
  try
    Result := FStateDirty;
    AOnline := FOnline;
    AErr := FLastError;
    FStateDirty := False;
  finally
    FLock.Leave;
  end;
end;

procedure TVoiceAsrListener.PollOnce;
var
  C: TFPHTTPClient;
  Status, I: Integer;
  Body, Err, Target: string;
  D: TJSONData;
  Root, Item: TJSONObject;
  Arr: TJSONArray;
  Key, Text, ItemTarget, TimeText: string;
  NewKeys, NewTexts: TStringList;
  Already, HasItems: Boolean;
begin
  FLock.Enter;
  try
    Target := FTarget;
  finally
    FLock.Leave;
  end;
  C := TFPHTTPClient.Create(nil);
  D := nil;
  try
    if not HTTPReadAll(C, 'GET', VoiceNormalizeBase(FBase) + '/api/focus/deliveries',
      '', 2500, Status, Body, Err) then
    begin
      SetState(False, 'zASR-Studio 未连接：' + Err);
      Exit;
    end;
    try
      D := GetJSON(Body);
    except
      on E: Exception do
      begin
        SetState(False, 'zASR 返回无效 JSON：' + E.Message);
        Exit;
      end;
    end;
    if not (D is TJSONObject) then
    begin
      SetState(False, 'zASR 返回格式无效');
      Exit;
    end;
    NewKeys := TStringList.Create;
    NewTexts := TStringList.Create;
    try
      Root := TJSONObject(D);
      Arr := JSONArrayOf(Root, 'items');
      HasItems := Arr <> nil;
      if HasItems then
      begin
        for I := 0 to Arr.Count - 1 do
        begin
          if not (Arr.Items[I] is TJSONObject) then
            Continue;
          Item := TJSONObject(Arr.Items[I]);
          TimeText := JSONStr(Item, 'time', '');
          Text := JSONStr(Item, 'text', '');
          ItemTarget := JSONStr(Item, 'target', '');
          Key := ItemTarget + #1 + TimeText + #1 + Text;
          FLock.Enter;
          try
            Already := FSeen.IndexOf(Key) >= 0;
          finally
            FLock.Leave;
          end;
          if not Already then
          begin
            NewKeys.Add(Key);
            if (not FFirstPoll) and (ItemTarget = Target) and (Trim(Text) <> '') then
              NewTexts.Add(Text);
          end;
        end;
      end;
      FLock.Enter;
      try
        for I := 0 to NewKeys.Count - 1 do
          if FSeen.IndexOf(NewKeys[I]) < 0 then
            FSeen.Add(NewKeys[I]);
        while FSeen.Count > 300 do
          FSeen.Delete(0);
      finally
        FLock.Leave;
      end;
      if (not FFirstPoll) and HasItems then
        for I := NewTexts.Count - 1 downto 0 do
          AddPending(NewTexts[I]);
      FFirstPoll := False;
      SetState(True, '');
    finally
      NewKeys.Free;
      NewTexts.Free;
    end;
  finally
    D.Free;
    C.Free;
  end;
end;

procedure TVoiceAsrListener.Execute;
var
  WaitMs: Integer;
begin
  while not Terminated do
  begin
    PollOnce;
    WaitMs := 700;
    while (WaitMs > 0) and (not Terminated) do
    begin
      Sleep(100);
      Dec(WaitMs, 100);
    end;
  end;
end;

end.
