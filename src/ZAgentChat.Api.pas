unit ZAgentChat.Api;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }


{ Z-AgentHub relay gateway client (OpenAI compatible):
  - /v1/models            -> model list with vision capability flags
  - /v1/chat/completions  -> streaming (SSE) and non-streaming chat, multimodal
  Streaming runs in a worker thread; parsed text deltas are delivered to the UI
  through Synchronize so the LCL main thread can paint them. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, fpjson, fphttpclient, ZAgentChat.Types;

type
  TChunkEvent = procedure(const AData: string) of object;
  TModelInfo = record
    Id: string;
    Provider: string;
    Vision: Boolean;
  end;
  TModelInfoArray = array of TModelInfo;

  TDeltaProc = procedure(const ADelta: string) of object;
  TDoneProc = procedure(const AFullText, AError: string; ACancelled: Boolean) of object;

  { TSseParser - incremental parser for OpenAI style "data: {...}" streams }

  TSseParser = class
  private
    FBuf: string;
    FDelta: string;
    FFull: string;
    FDone: Boolean;
    FError: string;
    procedure ProcessDataLine(const APayload: string);
  public
    procedure Reset;
    { Feed raw bytes-as-string; returns newly produced assistant text (UTF-8). }
    function Feed(const AChunk: string): string;
    { Flush a trailing line without newline. Returns any remaining text. }
    function Finish: string;
    property FullText: string read FFull;
    property Done: Boolean read FDone;
    property ErrorText: string read FError;
  end;

  { TChatRequest - worker thread performing one streaming chat completion }

  TChatRequest = class(TThread)
  private
    FURL: string;
    FAPIKey: string;
    FBody: string;
    FTimeoutSec: Integer;
    FOnDelta: TDeltaProc;
    FOnDone: TDoneProc;
    FParser: TSseParser;
    FClient: TFPHTTPClient;
    FCancelled: Boolean;
    FFinished: Boolean;
    FFinalText: string;
    FFinalError: string;
    FPendingDelta: string;
    procedure HandleChunk(const AData: string);
    procedure DoNotifyDelta;
    procedure DoNotifyDone;
    procedure EmitDelta(const ADelta: string);
  protected
    procedure Execute; override;
  public
    constructor Create(const AURL, AAPIKey, ABody: string; ATimeoutSec: Integer;
      ADelta: TDeltaProc; ADone: TDoneProc);
    destructor Destroy; override;
    procedure RequestCancel;
    property Finished: Boolean read FFinished;
    property Cancelled: Boolean read FCancelled;
    property FinalText: string read FFinalText;
    property FinalError: string read FFinalError;
  end;

{ URL helpers }
function NormalizeBaseURL(const S: string): string;
function ChatEndpoint(const ABase: string): string;
function ModelsEndpoint(const ABase: string): string;

{ Request / response helpers }
function BuildChatRequestJSON(ASession: TChatSession; const ASystemPrompt, AModel: string;
  AHistoryLimit: Integer; AStream: Boolean; AAgentMode: Boolean = False;
  AMaxSteps: Integer = 8): string;
function ParseModelsJSON(const AJson: string): TModelInfoArray;
function ExtractApiError(const AJson: string): string;
function ParseNonStreamResponse(const AJson: string; out AText, AError: string): Boolean;
function FriendlyHttpError(const AMsg: string): string;

{ Synchronous helpers (used by the CLI mode and the GUI's model refresh) }
function FetchModels(const ABase, AAPIKey: string; out AModels: TModelInfoArray; out AError: string): Boolean;
function ChatComplete(const ABase, AAPIKey, AModel: string; ASession: TChatSession;
  const ASystemPrompt: string; AHistoryLimit, ATimeoutSec: Integer;
  out AText, AError: string): Boolean;

implementation

uses
  opensslsockets;

type
  ERequestAborted = class(Exception);

  { TSseStream - response body stream that forwards every received chunk }

  TSseStream = class(TMemoryStream)
  public
    OnChunk: TChunkEvent;
    function Write(const Buffer; Count: Longint): Longint; override;
  end;

function TSseStream.Write(const Buffer; Count: Longint): Longint;
var
  S: string;
begin
  Result := inherited Write(Buffer, Count);
  if Assigned(OnChunk) and (Count > 0) then
  begin
    SetLength(S, Count);
    Move(Buffer, S[1], Count);
    OnChunk(S);
  end;
end;

{ --------------------------------------------------------------------------- }
{ URL helpers                                                                 }
{ --------------------------------------------------------------------------- }

function NormalizeBaseURL(const S: string): string;
begin
  Result := Trim(S);
  while (Length(Result) > 0) and (Result[Length(Result)] = '/') do
    SetLength(Result, Length(Result) - 1);
  if Result = '' then
    Result := 'http://127.0.0.1:19100';
  if (Length(Result) < 7) or ((Copy(Result, 1, 7) <> 'http://') and (Copy(Result, 1, 8) <> 'https://')) then
    Result := 'http://' + Result;
end;

function ApiRoot(const ABase: string): string;
var
  B: string;
begin
  B := NormalizeBaseURL(ABase);
  if (Length(B) >= 3) and (LowerCase(Copy(B, Length(B) - 2, 3)) = '/v1') then
    Result := B
  else
    Result := B + '/v1';
end;

function ChatEndpoint(const ABase: string): string;
begin
  Result := ApiRoot(ABase) + '/chat/completions';
end;

function ModelsEndpoint(const ABase: string): string;
begin
  Result := ApiRoot(ABase) + '/models';
end;

{ --------------------------------------------------------------------------- }
{ JSON helpers                                                                }
{ --------------------------------------------------------------------------- }

function JsonStr(AObj: TJSONObject; const AKey: string; const ADef: string = ''): string;
var
  D: TJSONData;
begin
  Result := ADef;
  if AObj = nil then
    Exit;
  D := AObj.Find(AKey);
  if (D = nil) or (D.JSONType <> jtString) then
    Exit;
  try
    Result := UTF8Encode(D.AsString);
  except
    Result := ADef;
  end;
end;

function JsonBool(AObj: TJSONObject; const AKey: string; ADef: Boolean = False): Boolean;
var
  D: TJSONData;
begin
  Result := ADef;
  if AObj = nil then
    Exit;
  D := AObj.Find(AKey);
  if (D = nil) or (D.JSONType <> jtBoolean) then
    Exit;
  try
    Result := D.AsBoolean;
  except
    Result := ADef;
  end;
end;

function ExtractErrorString(AData: TJSONData): string;
begin
  Result := '';
  if AData = nil then
    Exit;
  if AData.JSONType = jtString then
    Result := UTF8Encode(AData.AsString)
  else if AData.JSONType = jtObject then
  begin
    Result := JsonStr(TJSONObject(AData), 'message');
    if Result = '' then
      Result := JsonStr(TJSONObject(AData), 'detail');
    if Result = '' then
      Result := JsonStr(TJSONObject(AData), 'error');
  end
  else if AData.JSONType = jtArray then
  begin
    if TJSONArray(AData).Count > 0 then
      Result := ExtractErrorString(TJSONArray(AData).Items[0]);
  end;
  if Result = '' then
    try
      Result := AData.AsString;
    except
      Result := '';
    end;
end;

function ExtractApiError(const AJson: string): string;
var
  D: TJSONData;
  Obj: TJSONObject;
begin
  Result := '';
  if Trim(AJson) = '' then
    Exit;
  try
    D := GetJSON(AJson);
  except
    Exit;
  end;
  try
    if D.JSONType = jtObject then
    begin
      Obj := TJSONObject(D);
      if Obj.Find('error') <> nil then
        Result := ExtractErrorString(Obj.Find('error'));
      if Result = '' then
        Result := JsonStr(Obj, 'message');
    end;
  finally
    D.Free;
  end;
  if Result = '' then
    Result := Trim(AJson);
  if Length(Result) > 400 then
    Result := Copy(Result, 1, 400) + '…';
end;

function FriendlyHttpError(const AMsg: string): string;
var
  M: string;
begin
  M := AMsg;
  if (Pos('Connect to', M) > 0) or (Pos('Connection refused', M) > 0) or
     (Pos('connect', LowerCase(M)) > 0) or (Pos('Socket', M) > 0) then
    Result := '无法连接 Z-AgentHub 网关，请确认中转网关已启动并在设置中检查地址。（' + M + '）'
  else if Pos('Unexpected response code', M) > 0 then
    Result := '网关返回异常响应（' + M + '）'
  else if Pos('Timeout', M) > 0 then
    Result := '请求超时，请检查网关或网络后重试。（' + M + '）'
  else
    Result := M;
end;

{ --------------------------------------------------------------------------- }
{ Request building                                                            }
{ --------------------------------------------------------------------------- }

function JsonEscapeStr(const S: string): string;
var
  I: Integer;
  Ch: Char;
begin
  Result := '"';
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    case Ch of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #8: Result := Result + '\b';
      #9: Result := Result + '\t';
      #10: Result := Result + '\n';
      #12: Result := Result + '\f';
      #13: Result := Result + '\r';
    else
      if Ord(Ch) < 32 then
        Result := Result + '\u' + LowerCase(IntToHex(Ord(Ch), 4))
      else
        Result := Result + Ch;
    end;
  end;
  Result := Result + '"';
end;

function FenceFor(const AContent: string): string;
begin
  Result := '```';
  while Pos(Result, AContent) > 0 do
    Result := Result + '`';
end;

function BuildUserContentText(AMsg: TChatMessage): string;
var
  I: Integer;
  F: TChatFile;
  Fence, Lang, Head, Sep, FilesPart, RagPart, SearchPart: string;
  TotalChars: Integer;
begin
  if Trim(AMsg.RagContext) <> '' then
    RagPart := Trim(AMsg.RagContext) + #10 + #10
  else
    RagPart := '';
  if Trim(AMsg.SearchContext) <> '' then
    SearchPart := Trim(AMsg.SearchContext) + #10 + #10
  else
    SearchPart := '';
  RagPart := RagPart + SearchPart;
  if AMsg.FileCount = 0 then
  begin
    if RagPart = '' then
      Result := AMsg.Text
    else
      Result := RagPart + '用户问题：' + AMsg.Text;
    Exit;
  end;
  Sep := '';
  TotalChars := 0;
  FilesPart := '';
  for I := 0 to AMsg.FileCount - 1 do
  begin
    F := AMsg.Files[I];
    Fence := FenceFor(F.Content);
    Lang := F.Lang;
    Head := '[附加文件 ' + IntToStr(I + 1) + '/' + IntToStr(AMsg.FileCount) + ']' + #10 +
      '文件名：' + F.Name + #10 +
      '大小：' + IntToStr(F.SizeBytes) + ' 字节' + #10;
    if F.Lang <> '' then
      Head := Head + '语言：' + F.Lang + #10;
    if F.Truncated then
      Head := Head + '说明：文件较长，以下仅包含前面的内容（已截断）' + #10;
    Head := Head + Fence + Lang + #10 + F.Content + #10 + Fence + #10 + '[文件结束]';
    if (TotalChars > 0) and (TotalChars + Length(Head) > 90000) then
      Break;
    FilesPart := FilesPart + Sep + Head;
    Sep := #10 + #10;
    Inc(TotalChars, Length(Head));
  end;
  if Trim(AMsg.Text) = '' then
    Result := FilesPart + #10 + #10 + '请阅读以上附加文件，概括内容并指出重点或值得改进的地方。'
  else
    Result := FilesPart + #10 + #10 + '用户问题：' + AMsg.Text;
  Result := RagPart + TrimLeft(Result);
end;

function MessageToJson(AMsg: TChatMessage): string;
var
  I: Integer;
  Img: TChatImage;
  Parts: string;
  BodyText: string;
begin
  if AMsg.Role = crUser then
  begin
    BodyText := BuildUserContentText(AMsg);
    if AMsg.ImageCount = 0 then
      Result := '{"role":"user","content":' + JsonEscapeStr(BodyText) + '}'
    else
    begin
      Parts := '{"role":"user","content":[';
      Parts := Parts + '{"type":"text","text":' + JsonEscapeStr(BodyText) + '}';
      for I := 0 to AMsg.ImageCount - 1 do
      begin
        Img := AMsg.Images[I];
        Parts := Parts + ',{"type":"image_url","image_url":{"url":' + JsonEscapeStr(Img.DataURL) + '}}';
      end;
      Parts := Parts + ']}';
      Result := Parts;
    end;
  end
  else
    Result := '{"role":"assistant","content":' + JsonEscapeStr(AMsg.Text) + '}';
end;

function MessageUsable(AMsg: TChatMessage): Boolean;
begin
  if AMsg.Role = crUser then
    Result := (Trim(AMsg.Text) <> '') or (AMsg.ImageCount > 0) or (AMsg.FileCount > 0)
  else
    Result := (not AMsg.IsError) and (Trim(AMsg.Text) <> '');
end;

function BuildChatRequestJSON(ASession: TChatSession; const ASystemPrompt, AModel: string;
  AHistoryLimit: Integer; AStream: Boolean; AAgentMode: Boolean;
  AMaxSteps: Integer): string;
var
  SL, Msgs: TStringList;
  I, First, N, LastUser: Integer;
  Msg: TChatMessage;
  StreamText, SavedCtx, SavedSearchCtx: string;
begin
  Msgs := TStringList.Create;
  try
    N := ASession.MessageCount;
    First := 0;
    if (AHistoryLimit > 0) and (N > AHistoryLimit) then
      First := N - AHistoryLimit;
    LastUser := -1;
    for I := First to N - 1 do
      if MessageUsable(ASession.Messages[I]) and (ASession.Messages[I].Role = crUser) then
        LastUser := I;
    for I := First to N - 1 do
    begin
      Msg := ASession.Messages[I];
      if MessageUsable(Msg) then
      begin
        // Retrieved context is injected for the latest user turn only; older turns
        // keep their original question so the history stays compact.
        if (Msg.Role = crUser) and (I <> LastUser) and
          ((Trim(Msg.RagContext) <> '') or (Trim(Msg.SearchContext) <> '')) then
        begin
          SavedCtx := Msg.RagContext;
          SavedSearchCtx := Msg.SearchContext;
          Msg.RagContext := '';
          Msg.SearchContext := '';
          try
            Msgs.Add(MessageToJson(Msg));
          finally
            Msg.RagContext := SavedCtx;
            Msg.SearchContext := SavedSearchCtx;
          end;
        end
        else
          Msgs.Add(MessageToJson(Msg));
      end;
    end;

    SL := TStringList.Create;
    try
      if AStream then
        StreamText := 'true'
      else
        StreamText := 'false';
      SL.Add('{');
      SL.Add('  "model": ' + JsonEscapeStr(AModel) + ',');
      SL.Add('  "stream": ' + StreamText + ',');
      SL.Add('  "temperature": 0.7,');
      if AAgentMode then
      begin
        if AMaxSteps < 1 then
          AMaxSteps := 8;
        if AMaxSteps > 32 then
          AMaxSteps := 32;
        SL.Add('  "z_agenthub_mcp": true,');
        SL.Add('  "z_agenthub_agent_loop": true,');
        SL.Add('  "z_agenthub_max_steps": ' + IntToStr(AMaxSteps) + ',');
      end
      else
        SL.Add('  "z_agenthub_mcp": false,');
      SL.Add('  "messages": [');
      if Trim(ASystemPrompt) <> '' then
      begin
        SL.Add('    {"role":"system","content":' + JsonEscapeStr(Trim(ASystemPrompt)) + '}');
        if Msgs.Count > 0 then
          SL.Add('    ,');
      end;
      for I := 0 to Msgs.Count - 1 do
      begin
        if I < Msgs.Count - 1 then
          SL.Add('    ' + Msgs[I] + ',')
        else
          SL.Add('    ' + Msgs[I]);
      end;
      SL.Add('  ]');
      SL.Add('}');
      SL.LineBreak := #10;
      Result := SL.Text;
    finally
      SL.Free;
    end;
  finally
    Msgs.Free;
  end;
end;

{ --------------------------------------------------------------------------- }
{ Models                                                                      }
{ --------------------------------------------------------------------------- }

function ParseModelsJSON(const AJson: string): TModelInfoArray;
var
  D: TJSONData;
  Arr: TJSONArray;
  I, N: Integer;
  Item, Cap: TJSONObject;
  CapD: TJSONData;
  M: TModelInfo;
begin
  SetLength(Result, 0);
  try
    D := GetJSON(AJson);
  except
    Exit;
  end;
  try
    if D.JSONType <> jtObject then
      Exit;
    Arr := TJSONObject(D).Get('data', TJSONArray(nil));
    if Arr = nil then
      Exit;
    SetLength(Result, Arr.Count);
    N := 0;
    for I := 0 to Arr.Count - 1 do
    begin
      if Arr.Items[I].JSONType <> jtObject then
        Continue;
      Item := TJSONObject(Arr.Items[I]);
      M.Id := JsonStr(Item, 'id');
      if M.Id = '' then
        Continue;
      M.Provider := JsonStr(Item, 'provider');
      if M.Provider = '' then
        M.Provider := JsonStr(Item, 'owned_by');
      M.Vision := False;
      CapD := Item.Find('capabilities');
      if (CapD <> nil) and (CapD.JSONType = jtObject) then
      begin
        Cap := TJSONObject(CapD);
        if JsonBool(Cap, 'vision_capable') or JsonBool(Cap, 'vision') then
          M.Vision := True;
      end;
      Result[N] := M;
      Inc(N);
    end;
    SetLength(Result, N);
  finally
    D.Free;
  end;
end;

function FetchModels(const ABase, AAPIKey: string; out AModels: TModelInfoArray; out AError: string): Boolean;
var
  C: TFPHTTPClient;
  S: string;
  Code: Integer;
begin
  Result := False;
  SetLength(AModels, 0);
  AError := '';
  C := TFPHTTPClient.Create(nil);
  try
    C.ConnectTimeout := 4000;
    C.IOTimeout := 15000;
    C.AllowRedirect := True;
    try
      if AAPIKey <> '' then
        C.AddHeader('Authorization', 'Bearer ' + AAPIKey);
      S := C.Get(ModelsEndpoint(ABase));
      Code := C.ResponseStatusCode;
      if (Code >= 200) and (Code < 300) then
      begin
        AModels := ParseModelsJSON(S);
        Result := True;
        if Length(AModels) = 0 then
        begin
          Result := False;
          AError := '网关未返回任何可用模型';
        end;
      end
      else
        AError := '网关返回 HTTP ' + IntToStr(Code);
    except
      on E: Exception do
        AError := FriendlyHttpError(E.Message);
    end;
  finally
    C.Free;
  end;
end;

{ --------------------------------------------------------------------------- }
{ Non-streaming completion                                                    }
{ --------------------------------------------------------------------------- }

function ParseNonStreamResponse(const AJson: string; out AText, AError: string): Boolean;
var
  D: TJSONData;
  Obj, Choice: TJSONObject;
  Choices: TJSONArray;
  D1: TJSONData;
begin
  Result := False;
  AText := '';
  AError := '';
  try
    D := GetJSON(AJson);
  except
    AError := '响应不是有效的 JSON';
    Exit;
  end;
  try
    if D.JSONType <> jtObject then
    begin
      AError := '响应格式异常';
      Exit;
    end;
    Obj := TJSONObject(D);
    if Obj.Find('error') <> nil then
    begin
      AError := ExtractErrorString(Obj.Find('error'));
      if AError = '' then
        AError := '网关返回错误';
      Exit;
    end;
    Choices := Obj.Get('choices', TJSONArray(nil));
    if (Choices = nil) or (Choices.Count = 0) then
    begin
      AError := '网关响应中没有 choices';
      Exit;
    end;
    if Choices.Items[0].JSONType <> jtObject then
    begin
      AError := '网关响应格式异常';
      Exit;
    end;
    Choice := TJSONObject(Choices.Items[0]);
    D1 := Choice.Find('message');
    if (D1 <> nil) and (D1.JSONType = jtObject) then
    begin
      AText := JsonStr(TJSONObject(D1), 'content');
      Result := True;
    end
    else
    begin
      D1 := Choice.Find('text');
      if (D1 <> nil) and (D1.JSONType = jtString) then
      begin
        AText := UTF8Encode(D1.AsString);
        Result := True;
      end
      else
        AError := '网关响应中没有 message 内容';
    end;
  finally
    D.Free;
  end;
end;

function ChatComplete(const ABase, AAPIKey, AModel: string; ASession: TChatSession;
  const ASystemPrompt: string; AHistoryLimit, ATimeoutSec: Integer;
  out AText, AError: string): Boolean;
var
  C: TFPHTTPClient;
  Body, RespStream: TMemoryStream;
  ReqJson, Resp, ErrText: string;
  Code: Integer;
begin
  Result := False;
  AText := '';
  AError := '';
  ReqJson := BuildChatRequestJSON(ASession, ASystemPrompt, AModel, AHistoryLimit, False);
  C := TFPHTTPClient.Create(nil);
  Body := TMemoryStream.Create;
  RespStream := TMemoryStream.Create;
  try
    C.ConnectTimeout := 8000;
    C.IOTimeout := ATimeoutSec * 1000;
    C.AllowRedirect := True;
    try
      if AAPIKey <> '' then
        C.AddHeader('Authorization', 'Bearer ' + AAPIKey);
      C.AddHeader('Content-Type', 'application/json');
      if Length(ReqJson) > 0 then
        Body.WriteBuffer(ReqJson[1], Length(ReqJson));
      Body.Position := 0;
      // fphttpclient 3.2.2 sends the body through the RequestBody property;
      // the stream passed to HTTPMethod only receives the response.
      C.RequestBody := Body;
      try
        C.HTTPMethod('POST', ChatEndpoint(ABase), RespStream,
          [200, 201, 400, 401, 403, 404, 409, 413, 422, 429, 500, 502, 503, 504]);
        Code := C.ResponseStatusCode;
      except
        on E: Exception do
        begin
          AError := FriendlyHttpError(E.Message);
          Exit;
        end;
      end;
      C.RequestBody := nil;
      SetLength(Resp, RespStream.Size);
      if RespStream.Size > 0 then
        Move(RespStream.Memory^, Resp[1], RespStream.Size);
      if Code <> 200 then
      begin
        ErrText := ExtractApiError(Resp);
        if ErrText = '' then
          ErrText := '网关返回 HTTP ' + IntToStr(Code);
        AError := ErrText;
        Exit;
      end;
      Result := ParseNonStreamResponse(Resp, AText, AError);
    except
      on E: Exception do
      begin
        AError := FriendlyHttpError(E.Message);
        Result := False;
      end;
    end;
  finally
    RespStream.Free;
    Body.Free;
    C.Free;
  end;
end;

{ --------------------------------------------------------------------------- }
{ TSseParser                                                                  }
{ --------------------------------------------------------------------------- }

procedure TSseParser.Reset;
begin
  FBuf := '';
  FDelta := '';
  FFull := '';
  FDone := False;
  FError := '';
end;

procedure TSseParser.ProcessDataLine(const APayload: string);
var
  D: TJSONData;
  Obj, Choice, DeltaObj, MsgObj: TJSONObject;
  Choices: TJSONArray;
  D1: TJSONData;
begin
  if APayload = '' then
    Exit;
  if APayload = '[DONE]' then
  begin
    FDone := True;
    Exit;
  end;
  try
    D := GetJSON(APayload);
  except
    Exit;
  end;
  try
    if D.JSONType <> jtObject then
      Exit;
    Obj := TJSONObject(D);
    D1 := Obj.Find('error');
    if D1 <> nil then
    begin
      FError := ExtractErrorString(D1);
      if FError = '' then
        FError := '网关返回错误';
      FDone := True;
      Exit;
    end;
    Choices := Obj.Get('choices', TJSONArray(nil));
    if (Choices = nil) or (Choices.Count = 0) then
      Exit;
    if Choices.Items[0].JSONType <> jtObject then
      Exit;
    Choice := TJSONObject(Choices.Items[0]);
    D1 := Choice.Find('delta');
    if (D1 <> nil) and (D1.JSONType = jtObject) then
    begin
      DeltaObj := TJSONObject(D1);
      if DeltaObj.Find('content') <> nil then
        FDelta := FDelta + JsonStr(DeltaObj, 'content');
    end
    else
    begin
      D1 := Choice.Find('message');
      if (D1 <> nil) and (D1.JSONType = jtObject) then
      begin
        MsgObj := TJSONObject(D1);
        if MsgObj.Find('content') <> nil then
          FDelta := FDelta + JsonStr(MsgObj, 'content');
      end;
    end;
  finally
    D.Free;
  end;
end;

function TSseParser.Feed(const AChunk: string): string;
var
  P: Integer;
  Line, Payload: string;
begin
  FDelta := '';
  FBuf := FBuf + AChunk;
  while True do
  begin
    P := Pos(#10, FBuf);
    if P = 0 then
      Break;
    Line := Copy(FBuf, 1, P - 1);
    Delete(FBuf, 1, P);
    if (Length(Line) > 0) and (Line[Length(Line)] = #13) then
      SetLength(Line, Length(Line) - 1);
    if (Length(Line) >= 3) and (Ord(Line[1]) = $EF) and (Ord(Line[2]) = $BB) and (Ord(Line[3]) = $BF) then
      Delete(Line, 1, 3);
    if Copy(Line, 1, 5) = 'data:' then
    begin
      Payload := Trim(Copy(Line, 6, MaxInt));
      ProcessDataLine(Payload);
    end;
  end;
  FFull := FFull + FDelta;
  Result := FDelta;
  FDelta := '';
end;

function TSseParser.Finish: string;
begin
  if FBuf <> '' then
    Result := Feed(#10)
  else
    Result := '';
  FBuf := '';
end;

{ --------------------------------------------------------------------------- }
{ TChatRequest                                                                }
{ --------------------------------------------------------------------------- }

procedure TChatRequest.EmitDelta(const ADelta: string);
begin
  if (ADelta = '') or (not Assigned(FOnDelta)) then
    Exit;
  FPendingDelta := ADelta;
  Synchronize(@DoNotifyDelta);
end;

procedure TChatRequest.DoNotifyDelta;
begin
  if Assigned(FOnDelta) then
    FOnDelta(FPendingDelta);
end;

procedure TChatRequest.DoNotifyDone;
begin
  if Assigned(FOnDone) then
    FOnDone(FFinalText, FFinalError, FCancelled);
end;

constructor TChatRequest.Create(const AURL, AAPIKey, ABody: string; ATimeoutSec: Integer;
  ADelta: TDeltaProc; ADone: TDoneProc);
begin
  inherited Create(True);
  FreeOnTerminate := True;
  FURL := AURL;
  FAPIKey := AAPIKey;
  FBody := ABody;
  FTimeoutSec := ATimeoutSec;
  FOnDelta := ADelta;
  FOnDone := ADone;
  FParser := TSseParser.Create;
end;

destructor TChatRequest.Destroy;
begin
  FParser.Free;
  inherited Destroy;
end;

procedure TChatRequest.RequestCancel;
begin
  FCancelled := True;
  try
    if FClient <> nil then
      FClient.Terminate;
  except
    // ignore race with worker teardown
  end;
end;

procedure TChatRequest.HandleChunk(const AData: string);
var
  Delta: string;
begin
  if FCancelled then
    raise ERequestAborted.Create('cancelled by user');
  Delta := FParser.Feed(AData);
  if Delta <> '' then
    EmitDelta(Delta);
  if FCancelled then
    raise ERequestAborted.Create('cancelled by user');
end;

procedure TChatRequest.Execute;
var
  ReqStream: TMemoryStream;
  Status: Integer;
  Tail, Raw, ErrText, Text2: string;
  Stream2: TSseStream;
begin
  FFinished := False;
  FFinalError := '';
  FFinalText := '';
  Status := 0;
  FParser.Reset;
  Stream2 := TSseStream.Create;
  Stream2.OnChunk := @HandleChunk;
  FClient := TFPHTTPClient.Create(nil);
  try
    ReqStream := TMemoryStream.Create;
    try
      if Length(FBody) > 0 then
        ReqStream.WriteBuffer(FBody[1], Length(FBody));
      ReqStream.Position := 0;
      try
        FClient.ConnectTimeout := 8000;
        FClient.IOTimeout := FTimeoutSec * 1000;
        FClient.AllowRedirect := True;
        if FAPIKey <> '' then
          FClient.AddHeader('Authorization', 'Bearer ' + FAPIKey);
        FClient.AddHeader('Content-Type', 'application/json');
        FClient.AddHeader('Accept', 'text/event-stream, application/json');
        // fphttpclient 3.2.2: the request body goes through RequestBody, and
        // the stream passed to HTTPMethod receives the (streamed) response.
        FClient.RequestBody := ReqStream;
        FClient.HTTPMethod('POST', FURL, Stream2,
          [200, 201, 400, 401, 403, 404, 409, 413, 422, 429, 500, 502, 503, 504]);
        Status := FClient.ResponseStatusCode;
        FClient.RequestBody := nil;
      except
        on E: Exception do
        begin
          if FCancelled or (E is ERequestAborted) then
            FCancelled := True
          else
            FFinalError := FriendlyHttpError(E.Message);
        end;
      end;
    finally
      ReqStream.Free;
    end;

    if not FCancelled then
    begin
      Tail := FParser.Finish;
      if Tail <> '' then
        EmitDelta(Tail);
      if FParser.ErrorText <> '' then
        FFinalError := FParser.ErrorText;
      if FFinalError = '' then
      begin
        SetLength(Raw, Stream2.Size);
        if Stream2.Size > 0 then
          Move(Stream2.Memory^, Raw[1], Stream2.Size);
        if Status <> 200 then
        begin
          ErrText := ExtractApiError(Raw);
          if ErrText = '' then
            ErrText := '网关返回 HTTP ' + IntToStr(Status);
          FFinalError := ErrText;
        end
        else if (FParser.FullText = '') and (not FParser.Done) then
        begin
          // Gateway answered with a single JSON document instead of SSE.
          if ParseNonStreamResponse(Raw, Text2, ErrText) then
          begin
            if Text2 <> '' then
            begin
              FParser.Feed('data: {"choices":[{"delta":{"content":' + JsonEscapeStr(Text2) + '}}]}' + #10);
              EmitDelta(Text2);
            end;
          end
          else if ErrText <> '' then
            FFinalError := ErrText
          else
            FFinalError := '网关返回了空响应';
        end;
      end;
    end;
    FFinalText := FParser.FullText;
  finally
    FreeAndNil(FClient);
    Stream2.Free;
  end;
  FFinished := True;
  // Last statement: the UI may release its reference here.
  Synchronize(@DoNotifyDone);
end;

end.