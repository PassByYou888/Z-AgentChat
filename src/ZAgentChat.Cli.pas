unit ZAgentChat.Cli;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }


{ Headless command line modes for Z-AgentChat (no window is shown):
    --smoke                      built-in self test, exit code 0/1
    --ask=<text> [--image=<f>]   one chat completion through the Z-AgentHub relay
    --list-models                list gateway models and vision flags
    --help / --version
  Screenshot and GUI modes are handled by the LCL main form. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

function WantsCli: Boolean;
function RunCli: Integer;

implementation

uses
  Classes, SysUtils, Graphics, fpjson,
  ZAgentChat.Types, ZAgentChat.Store, ZAgentChat.ConsoleIO, ZAgentChat.Api;

const
  AppVersion = '1.0.0';
  TinyPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

var
  GChecks: Integer = 0;
  GFail: Integer = 0;

procedure Chk(ACond: Boolean; const AName: string);
begin
  Inc(GChecks);
  if ACond then
  begin
    ConOutLn('  ok   ' + AName);
  end
  else
  begin
    Inc(GFail);
    ConOutLn('  FAIL ' + AName);
  end;
end;

function HasFlag(const AFlag: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = AFlag then
      Exit(True);
end;

function WantsCli: Boolean;
begin
  Result := HasFlag('--smoke') or HasFlag('--ask') or HasFlag('--list-models') or
    HasFlag('--help') or HasFlag('--version') or HasFlag('-h') or HasFlag('--cli-selftest');
  if Result then
    Exit;
  // --ask=... forms
  if (ParamCount > 0) and (Copy(ParamStr(1), 1, 6) = '--ask=') then
    Exit(True);
end;

function GetParamValue(const AName: string; out AValue: string): Boolean;
var
  I: Integer;
  P: string;
  L: Integer;
begin
  Result := False;
  AValue := '';
  L := Length(AName);
  for I := 1 to ParamCount do
  begin
    P := ParamStr(I);
    if Copy(P, 1, L + 1) = AName + '=' then
    begin
      AValue := Copy(P, L + 2, MaxInt);
      Exit(True);
    end;
    if (P = AName) and (I < ParamCount) then
    begin
      if Copy(ParamStr(I + 1), 1, 2) <> '--' then
      begin
        AValue := ParamStr(I + 1);
        Exit(True);
      end;
    end;
  end;
end;

function GetAllParamValues(const AName: string): TStringArray;
var
  I, N, L: Integer;
  P: string;
begin
  SetLength(Result, 0);
  N := 0;
  L := Length(AName);
  for I := 1 to ParamCount do
  begin
    P := ParamStr(I);
    if Copy(P, 1, L + 1) = AName + '=' then
    begin
      SetLength(Result, N + 1);
      Result[N] := Copy(P, L + 2, MaxInt);
      Inc(N);
    end
    else if (P = AName) and (I < ParamCount) then
      if Copy(ParamStr(I + 1), 1, 2) <> '--' then
      begin
        SetLength(Result, N + 1);
        Result[N] := ParamStr(I + 1);
        Inc(N);
      end;
  end;
end;

procedure WriteTextFileUtf8(const AFile, AText: string);
var
  FS: TFileStream;
begin
  FS := TFileStream.Create(AFile, fmCreate);
  try
    if Length(AText) > 0 then
      FS.WriteBuffer(AText[1], Length(AText));
  finally
    FS.Free;
  end;
end;

{ --------------------------------------------------------------------------- }
{ --smoke                                                                     }
{ --------------------------------------------------------------------------- }

function BuildSampleSse: string;
begin
  Result :=
    'data: {"id":"c1","object":"chat.completion.chunk","choices":[{"index":0,"delta":{"role":"assistant"},"finish_reason":null}]}' + #10 + #10 +
    'data: {"id":"c1","object":"chat.completion.chunk","choices":[{"index":0,"delta":{"content":"你好"},"finish_reason":null}]}' + #10 + #10 +
    ': keep-alive comment' + #10 +
    'data: {"id":"c1","object":"chat.completion.chunk","choices":[{"index":0,"delta":{"content":"，世界！"},"finish_reason":null}]}' + #10 + #10 +
    'data: {"id":"c1","object":"chat.completion.chunk","choices":[{"index":0,"delta":{},"finish_reason":"stop"}]}' + #10 + #10 +
    'data: [DONE]' + #10 + #10;
end;

function RunSmoke: Integer;
var
  RawBytes, DecBack: TBytes;
  S, T, E, OutText: string;
  Msg1, Msg2, Msg3: TChatMessage;
  B64: string;
  Img: TChatImage;
  Pic: TPicture;
  Sess: TChatSession;
  St: TAppSettings;
  Json: TJSONData;
  Root, Obj: TJSONObject;
  Msgs: TJSONArray;
  UserMsg, ImgObj: TJSONObject;
  Parts: TJSONArray;
  P: TSseParser;
  I, Pos1, N, SentUser: Integer;
  Models: TModelInfoArray;
  TmpSettings, TmpSess: string;
  Loaded: TChatSession;
begin
  GChecks := 0;
  GFail := 0;
  ConOutLn('Z-AgentChat smoke test v' + AppVersion);

  // 1. UTF-8 helpers
  Chk(Utf8Length('你好abc') = 5, 'utf8 length counts code points');
  Chk(Utf8Copy('你好世界', 1, 2) = '好世', 'utf8 copy by code points');
  Chk(Utf8Ellipsize('一二三四五六', 3) = '一二…', 'utf8 ellipsize');
  Chk(CollapseWhitespace('  你好  世界 ' + #10 + ' again ') = '你好 世界 again', 'collapse whitespace');
  Chk(MakeSessionTitle('请帮我看一下这张图片里有什么文字内容呢', False) <> '', 'session title from text');

  // 2. Base64
  Chk(Base64EncodeBytes(nil) = '', 'base64 empty');
  Chk(Base64EncodeString('Man') = 'TWFu', 'base64 Man');
  Chk(Base64EncodeString('Ma') = 'TWE=', 'base64 Ma');
  Chk(Base64EncodeString('M') = 'TQ==', 'base64 M');
  SetLength(RawBytes, 10);
  RawBytes[0] := 0; RawBytes[1] := 1; RawBytes[2] := 2; RawBytes[3] := 250;
  RawBytes[4] := 251; RawBytes[5] := 252; RawBytes[6] := 253; RawBytes[7] := 254;
  RawBytes[8] := 255; RawBytes[9] := 65;
  DecBack := Base64DecodeBytes(Base64EncodeBytes(RawBytes));
  Chk((Length(DecBack) = 10) and (DecBack[0] = 0) and (DecBack[3] = 250) and (DecBack[8] = 255) and (DecBack[9] = 65),
    'base64 binary round trip');

  // 3. data URL + image decode
  B64 := 'data:image/png;base64,' + TinyPngBase64;
  Chk(DataURLMime(B64) = 'image/png', 'data url mime');
  Chk(DataURLPayload(B64) = TinyPngBase64, 'data url payload');
  Img := TChatImage.Create('image/png', 'tiny.png', B64);
  Pic := Img.Picture;
  Chk((Pic <> nil) and (Pic.Graphic <> nil), 'decode png data url into picture');
  N := 0;
  if Pic <> nil then
    N := Pic.Width;
  Chk(N = 1, 'decoded png width is 1px');
  Img.Free;
  Img := TChatImage.Create('image/png', 'bad.png', 'data:image/png;base64,AAAA');
  Chk(Img.Picture = nil, 'invalid image data returns nil');
  Img.Free;

  // 4. settings round trip
  EnsureDataDirs;
  TmpSettings := IncludeTrailingPathDelimiter(AppDataDir) + 'smoke_settings.tmp';
  St := TAppSettings.Create;
  try
    St.BaseURL := 'http://127.0.0.1:19100';
    St.ApiKey := 'k-test';
    St.Model := 'local/test-model';
    St.Theme := 'dark';
    St.SystemPrompt := '你是测试助手。' + #10 + '第二行=带等号';
    St.HistoryLimit := 7;
    St.Save(TmpSettings);
    St.BaseURL := '';
    St.SystemPrompt := '';
    St.Theme := 'light';
    St.HistoryLimit := 0;
    St.Load(TmpSettings);
    Chk(St.BaseURL = 'http://127.0.0.1:19100', 'settings base url round trip');
    Chk(St.Model = 'local/test-model', 'settings model round trip');
    Chk(St.Theme = 'dark', 'settings theme round trip');
    Chk(St.SystemPrompt = '你是测试助手。' + #10 + '第二行=带等号', 'settings multiline prompt round trip');
    Chk(St.HistoryLimit = 7, 'settings history limit round trip');
  finally
    St.Free;
    if FileExists(TmpSettings) then
      DeleteFile(TmpSettings);
  end;

  // 5. request JSON build
  Sess := TChatSession.Create;
  try
    Sess.Title := 'smoke';
    Msg1 := Sess.AddMessage(crUser);
    Msg1.Text := '这是第一句 "带引号" 和换行' + #10 + '第二行';
    Msg1.AddImage(TChatImage.Create('image/png', 'tiny.png', B64));
    Msg2 := Sess.AddMessage(crAssistant);
    Msg2.Text := '收到，已经看到图片。';
    Msg3 := Sess.AddMessage(crUser);
    Msg3.Text := '那再总结一下。';
    S := BuildChatRequestJSON(Sess, '系统提示', 'local/qwen3-vl-4b-instruct', 12, True);
    Chk(Pos('"model": "local/qwen3-vl-4b-instruct"', S) > 0, 'request json has model');
    Chk(Pos('"stream": true', S) > 0, 'request json has stream flag');
    Json := nil;
    try
      Json := GetJSON(S);
    except
      Json := nil;
    end;
    Chk(Json <> nil, 'request json is valid json');
    if Json <> nil then
    begin
      Root := TJSONObject(Json);
      Msgs := Root.Get('messages', TJSONArray(nil));
      Chk((Msgs <> nil) and (Msgs.Count = 4), 'request json message count (system + 3 turns)');
      if (Msgs <> nil) and (Msgs.Count = 4) then
      begin
        Chk(TJSONObject(Msgs.Items[0]).Get('role', '') = 'system', 'first message is system');
        UserMsg := TJSONObject(Msgs.Items[1]);
        Chk(UserMsg.Get('role', '') = 'user', 'second message is user');
        Chk(UserMsg.Find('content').JSONType = jtArray, 'user message with image uses content parts');
        Parts := TJSONArray(UserMsg.Find('content'));
        Chk(Parts.Count = 2, 'user content has text + image parts');
        ImgObj := TJSONObject(TJSONObject(Parts.Items[1]).Get('image_url', TJSONObject(nil)));
        Chk((ImgObj <> nil) and (Copy(ImgObj.Get('url', ''), 1, 15) = 'data:image/png;'), 'image part carries data url');
        Chk(TJSONObject(Msgs.Items[2]).Get('role', '') = 'assistant', 'third message is assistant');
      end;
      Json.Free;
    end;
    // history limit
    S := BuildChatRequestJSON(Sess, '', 'm', 2, False);
    Json := nil;
    try
      Json := GetJSON(S);
    except
      Json := nil;
    end;
    if Json <> nil then
    begin
      Msgs := TJSONObject(Json).Get('messages', TJSONArray(nil));
      Chk((Msgs <> nil) and (Msgs.Count = 2), 'history limit keeps the latest 2 messages');
      Json.Free;
    end
    else
      Chk(False, 'history limit request json valid');
  finally
    Sess.Free;
  end;

  // 6. SSE parser across split chunks
  P := TSseParser.Create;
  try
    T := BuildSampleSse;
    S := '';
    SentUser := 5;
    I := 1;
    N := Length(T);
    while I <= N do
    begin
      Pos1 := I + 4; // 5-byte chunks split UTF-8 sequences on purpose
      if Pos1 > N then
        Pos1 := N;
      S := S + P.Feed(Copy(T, I, Pos1 - I + 1));
      I := Pos1 + 1;
    end;
    S := S + P.Finish;
    Chk(P.FullText = '你好，世界！', 'sse parser reassembles utf-8 deltas');
    Chk(S = '你好，世界！', 'sse parser feed returns accumulated deltas');
    Chk(P.Done, 'sse parser sees [DONE]');

    P.Reset;
    S := P.Feed('data: {"error":{"message":"model not found"}}' + #10);
    Chk(P.ErrorText = 'model not found', 'sse parser surfaces error event');
    Chk(S = '', 'sse error event produces no text');

    P.Reset;
    S := P.Feed('data: {"choices":[{"delta":{"content":"x"}}]}');
    S := S + P.Finish;
    Chk(P.FullText = 'x', 'sse parser flushes trailing line without newline');
  finally
    P.Free;
  end;

  // 7. non-stream response and error helpers
  Chk(ParseNonStreamResponse('{"choices":[{"message":{"role":"assistant","content":"整段回答"}}]}', T, E) and (T = '整段回答'),
    'non-stream response parse');
  Chk(ExtractApiError('{"error":{"message":"bad key"}}') = 'bad key', 'api error extraction');
  Models := ParseModelsJSON(
    '{"data":[{"id":"local/a","provider":"local","capabilities":{"vision":false,"vision_capable":false}},' +
    '{"id":"local/b","provider":"local","capabilities":{"vision":true,"vision_capable":true}},' +
    '{"id":"deepseek/c","owned_by":"deepseek","capabilities":{"vision":"auto"}}]}');
  Chk((Length(Models) = 3) and (not Models[0].Vision) and Models[1].Vision and (not Models[2].Vision),
    'models json parse with vision flags');

  // 8. session save / load round trip
  EnsureDataDirs;
  Sess := TChatSession.Create;
  try
    Sess.Title := '往返测试';
    Msg1 := Sess.AddMessage(crUser);
    Msg1.Text := '图片说明 "quoted"' + #10 + '换行';
    Msg1.AddImage(TChatImage.Create('image/png', 'tiny.png', B64));
    Msg2 := Sess.AddMessage(crAssistant);
    Msg2.Text := '```pascal' + #10 + 'WriteLn(''hi'');' + #10 + '```';
    Msg2.Model := 'local/qwen3-vl-4b-instruct';
    Chk(SaveSession(Sess), 'session save');
    TmpSess := SessionFilePath(Sess.Id);
    Loaded := LoadSession(TmpSess);
    try
      Chk((Loaded <> nil) and (Loaded.Title = '往返测试') and (Loaded.MessageCount = 2), 'session load basic fields');
      if Loaded <> nil then
      begin
        Chk(Loaded.Messages[0].Text = Msg1.Text, 'session load user text with quotes/newline');
        Chk(Loaded.Messages[0].ImageCount = 1, 'session load user image');
        Chk((Loaded.Messages[0].ImageCount = 1) and (Loaded.Messages[0].Images[0].DataURL = B64), 'session load image data url');
        Chk(Loaded.Messages[1].Text = Msg2.Text, 'session load assistant markdown');
        Chk(Loaded.Messages[1].Model = 'local/qwen3-vl-4b-instruct', 'session load assistant model');
        Chk(Loaded.Messages[0].Role = crUser, 'session roles preserved');
      end;
    finally
      Loaded.Free;
    end;
  finally
    Sess.Free;
    DeleteSessionFile(Sess.Id);
  end;

  // 9. URL helpers
  Chk(ChatEndpoint('http://127.0.0.1:19100/') = 'http://127.0.0.1:19100/v1/chat/completions', 'chat endpoint from host root');
  Chk(ChatEndpoint('http://127.0.0.1:19100/v1') = 'http://127.0.0.1:19100/v1/chat/completions', 'chat endpoint from /v1 base');
  Chk(ModelsEndpoint('127.0.0.1:19100') = 'http://127.0.0.1:19100/v1/models', 'models endpoint adds scheme');

  // 10. string compare used by header lookups (guarded against the LCL/Windows fault)
  Chk(CompareText('Content-Length', 'Content-Type') <> 0, 'ansi compare text distinguishes header names');
  Chk(CompareText('', 'a') < 0, 'ansi compare text handles empty left operand');

  ConOutLn(Format('SMOKE %s checks=%d failed=%d', ['RESULT:', GChecks, GFail]));
  if GFail = 0 then
    ConOutLn('SMOKE OK checks=' + IntToStr(GChecks) + ' failed=0')
  else
    ConOutLn('SMOKE FAILED checks=' + IntToStr(GChecks) + ' failed=' + IntToStr(GFail));
  if GFail = 0 then
    Result := 0
  else
    Result := 1;
end;

{ --------------------------------------------------------------------------- }
{ --ask / --list-models                                                       }
{ --------------------------------------------------------------------------- }

type
  TCliSink = class
  public
    Done: Boolean;
    Full: string;
    Err: string;
    Cancelled: Boolean;
    OutFile: string;
    Echo: Boolean;
    procedure OnDelta(const ADelta: string);
    procedure OnDone(const AFullText, AError: string; ACancelled: Boolean);
  end;

procedure TCliSink.OnDelta(const ADelta: string);
begin
  Full := Full + ADelta;
  if Echo then
  begin
    if OutFile <> '' then
      WriteTextFileUtf8(OutFile, Full)
    else
      ConOut(ADelta);
  end;
end;

procedure TCliSink.OnDone(const AFullText, AError: string; ACancelled: Boolean);
begin
  Full := AFullText;
  Err := AError;
  Cancelled := ACancelled;
  Done := True;
end;

function FirstModelFor(AModels: TModelInfoArray; ANeedVision: Boolean; out AId: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  AId := '';
  if ANeedVision then
    for I := 0 to High(AModels) do
      if AModels[I].Vision then
      begin
        AId := AModels[I].Id;
        Exit(True);
      end;
  if Length(AModels) > 0 then
  begin
    AId := AModels[0].Id;
    Result := True;
  end;
end;

function RunAsk: Integer;
var
  AskText, OutFile, Model, BaseURL, ApiKey, SysPrompt, Val, FullPath: string;
  Images: TStringArray;
  Sess: TChatSession;
  Msg: TChatMessage;
  I: Integer;
  St: TAppSettings;
  Models: TModelInfoArray;
  Err: string;
  AOut: string;
  UseStream: Boolean;
  Sink: TCliSink;
  Req: TChatRequest;
  ReqJson: string;
  Timeout: Integer;
begin
  Result := 0;
  if not GetParamValue('--ask', AskText) then
  begin
    ConOutLn('ERROR: --ask=<text> is required');
    Exit(2);
  end;
  Images := GetAllParamValues('--image');
  St := TAppSettings.Create;
  try
    St.Load(SettingsFile);
    BaseURL := St.BaseURL;
    ApiKey := St.ApiKey;
    Model := St.Model;
    SysPrompt := St.SystemPrompt;
    Timeout := St.TimeoutSec;
    if GetParamValue('--base-url', Val) then
      BaseURL := Val;
    if GetParamValue('--api-key', Val) then
      ApiKey := Val;
    if GetParamValue('--model', Val) then
      Model := Val;
    if GetParamValue('--system', Val) then
      SysPrompt := Val;
    if GetParamValue('--timeout', Val) then
      Timeout := StrToIntDef(Val, Timeout);
    OutFile := '';
    GetParamValue('--out', OutFile);
    UseStream := True;
    if GetParamValue('--stream', Val) then
      UseStream := (Val <> '0') and (LowerCase(Val) <> 'false');

    Sess := TChatSession.Create;
    try
      Msg := Sess.AddMessage(crUser);
      Msg.Text := AskText;
      for I := 0 to High(Images) do
      begin
        if not FileExists(Images[I]) then
        begin
          ConOutLn('ERROR: image not found: ' + Images[I]);
          Exit(2);
        end;
        Msg.AddImage(ImageFromFile(Images[I]));
      end;
      if Model = '' then
      begin
        if not FetchModels(BaseURL, ApiKey, Models, Err) then
        begin
          ConOutLn('ERROR: ' + Err);
          Exit(2);
        end;
        if not FirstModelFor(Models, Msg.ImageCount > 0, Model) then
        begin
          ConOutLn('ERROR: 网关没有可用模型');
          Exit(2);
        end;
      end;
      ConOutLn('MODEL ' + Model + ' BASE ' + NormalizeBaseURL(BaseURL) + ' IMAGES ' + IntToStr(Msg.ImageCount));
      Sink := TCliSink.Create;
      try
        Sink.OutFile := OutFile;
        Sink.Echo := True;
        if not UseStream then
        begin
          if ChatComplete(BaseURL, ApiKey, Model, Sess, SysPrompt, 12, Timeout, AOut, Err) then
          begin
            Sink.Full := AOut;
            if OutFile <> '' then
              WriteTextFileUtf8(OutFile, AOut)
            else
              ConOutLn(AOut);
          end
          else
          begin
            ConOutLn('ERROR: ' + Err);
            if OutFile <> '' then
              WriteTextFileUtf8(OutFile, '');
            Exit(2);
          end;
        end
        else
        begin
          ReqJson := BuildChatRequestJSON(Sess, SysPrompt, Model, 12, True);
          Req := TChatRequest.Create(ChatEndpoint(BaseURL), ApiKey, ReqJson, Timeout, @Sink.OnDelta, @Sink.OnDone);
          Req.Start;
          while not Sink.Done do
          begin
            CheckSynchronize(20);
            if not Sink.Done then
              Sleep(5);
          end;
          if OutFile <> '' then
            WriteTextFileUtf8(OutFile, Sink.Full);
          if Sink.Err <> '' then
          begin
            ConOutLn;
            ConOutLn('ERROR: ' + Sink.Err);
            Exit(2);
          end;
        end;
        if (OutFile <> '') then
          ConOutLn;
        ConOutLn('ASK OK chars=' + IntToStr(Length(Sink.Full)));
      finally
        // thread frees itself (FreeOnTerminate); wait until the queue is drained
        CheckSynchronize(50);
        Sink.Free;
      end;
    finally
      Sess.Free;
    end;
  finally
    St.Free;
  end;
end;

function RunListModels: Integer;
var
  St: TAppSettings;
  BaseURL, ApiKey, Val, OutFile, Line: string;
  Models: TModelInfoArray;
  Err: string;
  I: Integer;
begin
  OutFile := '';
  GetParamValue('--out', OutFile);
  St := TAppSettings.Create;
  try
    St.Load(SettingsFile);
    BaseURL := St.BaseURL;
    ApiKey := St.ApiKey;
    if GetParamValue('--base-url', Val) then
      BaseURL := Val;
    if GetParamValue('--api-key', Val) then
      ApiKey := Val;
  finally
    St.Free;
  end;
  if not FetchModels(BaseURL, ApiKey, Models, Err) then
  begin
    ConOutLn('ERROR: ' + Err);
    if OutFile <> '' then
      WriteTextFileUtf8(OutFile, '');
    Exit(2);
  end;
  Line := '';
  for I := 0 to High(Models) do
  begin
    if Models[I].Vision then
      Line := Line + Models[I].Id + #9'vision=1'#9 + Models[I].Provider + #10
    else
      Line := Line + Models[I].Id + #9'vision=0'#9 + Models[I].Provider + #10;
  end;
  if OutFile <> '' then
  begin
    WriteTextFileUtf8(OutFile, Line);
    ConOutLn('MODELS OK count=' + IntToStr(Length(Models)));
  end
  else
    ConOut(Line);
  Result := 0;
end;

function RunCli: Integer;
var
  OutFile, Val: string;
begin
  if HasFlag('--version') then
  begin
    ConOutLn('Z-AgentChat ' + AppVersion);
    Exit(0);
  end;
  if HasFlag('--help') or HasFlag('-h') then
  begin
    ConOutLn('Z-AgentChat ' + AppVersion + ' - 基于 Z-AgentHub 中转网关的桌面对话工具');
    ConOutLn('用法:');
    ConOutLn('  Z-AgentChat.exe                       启动图形界面');
    ConOutLn('  Z-AgentChat.exe --ask="你好" [--image=a.png] [--model=id] [--out=answer.txt] [--stream=0]');
    ConOutLn('  Z-AgentChat.exe --list-models [--out=models.txt]');
    ConOutLn('  Z-AgentChat.exe --smoke               内置自测（不访问网络）');
    ConOutLn('  Z-AgentChat.exe --demo-shot=out.png --theme=light|dark   生成演示界面截图');
    ConOutLn('  Z-AgentChat.exe --version');
    Exit(0);
  end;
  if HasFlag('--smoke') then
    Exit(RunSmoke);
  if HasFlag('--list-models') then
    Exit(RunListModels);
  if GetParamValue('--ask', Val) then
    Exit(RunAsk);
  Result := 0;
end;

end.