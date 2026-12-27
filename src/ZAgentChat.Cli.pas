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
  Windows, Classes, SysUtils, Graphics, fpjson,
  ZAgentChat.Types, ZAgentChat.Store, ZAgentChat.ConsoleIO, ZAgentChat.Api,
  ZAgentChat.Runtime, ZAgentChat.Models, ZAgentChat.Files, ZAgentChat.Search,
  ZAgentChat.Voice;

const
  AppVersion = '3.4.1';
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
    HasFlag('--help') or HasFlag('--version') or HasFlag('-h') or HasFlag('--cli-selftest') or
    HasFlag('--models') or HasFlag('--runtime-status');
  if Result then
    Exit;
  // --ask=... forms
  if (ParamCount > 0) and ((Copy(ParamStr(1), 1, 6) = '--ask=') or
    (Copy(ParamStr(1), 1, 17) = '--download-model=') or
    (Copy(ParamStr(1), 1, 15) = '--search-probe=') or
    (Copy(ParamStr(1), 1, 13) = '--voice-test=')) then
    Exit(True);
  if HasFlag('--download-model') or HasFlag('--search-probe') or HasFlag('--voice-test') then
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

function ArrHas(const AList: TStringArray; const AValue: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(AList) do
    if SameText(AList[I], AValue) then
      Exit(True);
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
  TmpSettings, TmpSess, TmpFile, FileContent: string;
  Loaded: TChatSession;
  FCheck: TChatFile;
  Caught: Boolean;
  Cat: TCatalogArray;
  Paths: TRuntimePaths;
  Ag: string;
  DefItem: TCatalogItem;
  Plan: TSearchPlan;
  OutFit: TSearchOutcome;
  StSearch, StSearch2: TAppSettings;
  SBuf, SFilt, SSpeakURL, SSpeakErr: string;
  SParts: TStringArray;
  SInFence: Boolean;
  SVoice1, SVoice2: TAppSettings;
  SHome, STmpHome, SOldEnv: string;
  SHomeList: TStringList;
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
    Msg1.AddFile(TChatFile.Create('demo.pas', '.pas', 'pascal',
      'program Hello;' + #10 + 'begin WriteLn(''你好''); end.', 42, False));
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
        Chk((Loaded.Messages[0].FileCount = 1) and (Loaded.Messages[0].Files[0].Name = 'demo.pas') and
          (Loaded.Messages[0].Files[0].Content = Msg1.Files[0].Content), 'session load attached file');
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

  // 11. v2 automation: settings defaults, agent request, catalog and runtime layout
  St := TAppSettings.Create;
  try
    Chk(St.AutoStart and St.AgentMode and St.AutoDownloadModel, 'v2 automation defaults enabled');
    Chk(St.LlamaPort = 18080, 'v2 default llama port is 18080');
    Chk(St.LlamaContext = 8192, 'v2 default llama context is 8192');
    Chk(St.DeepSeekModel = 'deepseek-chat', 'v2 default deepseek model');
    Chk(St.OpenAIModel = 'gpt-4o-mini', 'v2 default openai model');
    TmpSettings := IncludeTrailingPathDelimiter(AppDataDir) + 'smoke_settings_v2.tmp';
    St.AutoStart := False;
    St.AgentMode := False;
    St.AutoDownloadModel := False;
    St.LlamaPort := 18099;
    St.DeepSeekKey := 'sk-ds-test';
    St.DeepSeekModel := 'deepseek-chat';
    St.OpenAIKey := 'sk-oa-test';
    St.OpenAIBase := 'https://api.openai.com/v1';
    St.OpenAIModel := 'gpt-4o-test';
    St.UseExternalLocal := True;
    St.ExternalLocalURL := 'http://127.0.0.1:1234/v1';
    St.ModelsDir := 'models-test';
    St.Save(TmpSettings);
    St.AutoStart := True;
    St.AgentMode := True;
    St.AutoDownloadModel := True;
    St.LlamaPort := 0;
    St.DeepSeekKey := '';
    St.OpenAIKey := '';
    St.UseExternalLocal := False;
    St.ModelsDir := '';
    St.Load(TmpSettings);
    Chk((not St.AutoStart) and (not St.AgentMode) and (not St.AutoDownloadModel), 'v2 bool settings round trip');
    Chk(St.LlamaPort = 18099, 'v2 llama port round trip');
    Chk(St.DeepSeekKey = 'sk-ds-test', 'v2 deepseek key round trip');
    Chk(St.OpenAIKey = 'sk-oa-test', 'v2 openai key round trip');
    Chk(St.OpenAIModel = 'gpt-4o-test', 'v2 openai model round trip');
    Chk(St.UseExternalLocal and (St.ExternalLocalURL = 'http://127.0.0.1:1234/v1'), 'v2 external local service round trip');
    Chk(St.ModelsDir = 'models-test', 'v2 models dir round trip');
    if FileExists(TmpSettings) then
      DeleteFile(TmpSettings);
  finally
    St.Free;
  end;
  Sess := TChatSession.Create;
  try
    Msg1 := Sess.AddMessage(crUser);
    Msg1.Text := '今天天气怎么样';
    Ag := BuildChatRequestJSON(Sess, '', 'local/qwen3-0.6b', 8, True, True, 6);
    Json := nil;
    try
      Json := GetJSON(Ag);
    except
      Json := nil;
    end;
    Chk(Json <> nil, 'agent request json valid');
    if Json <> nil then
    begin
      Root := TJSONObject(Json);
      Chk(Root.Get('z_agenthub_mcp', False) = True, 'agent request enables mcp tools');
      Chk(Root.Get('z_agenthub_agent_loop', False) = True, 'agent request enables agent loop');
      Chk(Root.Get('z_agenthub_max_steps', 0) = 6, 'agent request carries max steps');
      Json.Free;
    end;
    Ag := BuildChatRequestJSON(Sess, '', 'local/qwen3-0.6b', 8, True, False, 6);
    Json := nil;
    try
      Json := GetJSON(Ag);
    except
      Json := nil;
    end;
    Chk(Json <> nil, 'plain request json valid');
    if Json <> nil then
    begin
      Root := TJSONObject(Json);
      Chk(Root.Get('z_agenthub_mcp', True) = False, 'plain request disables mcp tools');
      Chk(Root.Find('z_agenthub_agent_loop') = nil, 'plain request omits agent loop flag');
      Json.Free;
    end;
  finally
    Sess.Free;
  end;
  Cat := Catalog;
  Chk(Length(Cat) >= 6, 'v2 catalog has models');
  DefItem := DefaultCatalogItem;
  Chk(DefItem.Id = 'qwen3-0.6b', 'v2 default catalog model is qwen3-0.6b');
  Chk(CatalogIndexOfId('qwen3-vl-4b') >= 0, 'v2 catalog finds vision model');
  Chk(CatalogIndexOfId('no-such-model') < 0, 'v2 catalog unknown id returns -1');
  if Length(Cat) > 0 then
  begin
    Chk(Pos('modelscope.cn', CatalogPrimaryURL(Cat[0], False)) > 0, 'v2 catalog primary url uses modelscope');
    Chk(Pos('hf-mirror.com', CatalogFallbackURL(Cat[0], False)) > 0, 'v2 catalog fallback url uses hf mirror');
    Chk(Pos('Qwen3-0.6B-Q8_0.gguf', CatalogPrimaryURL(Cat[0], False)) > 0, 'v2 catalog primary url has file name');
  end;
  Chk(IsLocalBaseURL('http://127.0.0.1:19100'), 'v2 local base url detection');
  Chk(not IsLocalBaseURL('https://api.deepseek.com'), 'v2 remote base url detection');
  Chk(PortFromBaseURL('http://127.0.0.1:19100/v1', 0) = 19100, 'v2 port from base url');
  Chk(ModelAliasFromFile('Qwen3-0.6B-Q8_0.gguf') <> '', 'v2 alias from gguf file name');
  Paths := DetectRuntime;
  Chk(Paths.ExeDir <> '', 'v2 runtime exe dir detected');

  // 12. v2.1 attachments: LingoFuse extension whitelist, file loading and prompt injection
  Chk(IsSupportedFileName('main.pas') and IsSupportedFileName('app.py') and IsSupportedFileName('lib.rs') and
    IsSupportedFileName('README.md') and IsSupportedFileName('config.yaml') and IsSupportedFileName('build.zig') and
    IsSupportedFileName('mix.exs') and IsSupportedFileName('App.csproj') and IsSupportedFileName('Dockerfile'),
    'v2.1 code/text extension whitelist');
  Chk(not IsSupportedFileName('tool.exe') and not IsSupportedFileName('core.dll') and not IsSupportedFileName('model.gguf') and
    not IsSupportedFileName('archive.zip') and not IsSupportedFileName('Main.class') and not IsSupportedFileName('unit.o'),
    'v2.1 binary extensions rejected');
  Chk(IsImageFileName('shot.PNG') and (not IsSupportedTextName('shot.PNG')), 'v2.1 image extensions routed separately');
  Chk((FileLanguageOf('sample.pas') = 'pascal') and (FileLanguageOf('sample.py') = 'python') and
    (FileLanguageOf('sample.rs') = 'rust'), 'v2.1 file language detection');
  Chk((FileExtBadge('sample.pas') = 'PAS') and (FileExtBadge('README.md') = 'MD'), 'v2.1 file badge text');
  Chk((FormatFileSize(512) = '512 B') and (FormatFileSize(2048) = '2.0 KB'), 'v2.1 file size formatting');
  Chk((Pos('*.pas', SupportedFileDialogFilter) > 0) and (Pos('*.py', SupportedFileDialogFilter) > 0) and
    (Pos('*.png', SupportedFileDialogFilter) > 0), 'v2.1 file dialog filter covers code and images');

  EnsureDataDirs;
  TmpFile := IncludeTrailingPathDelimiter(AppDataDir) + 'smoke_sample.pas';
  FileContent := 'unit Smoke;' + #10 + 'interface' + #10 + '// 中文注释' + #10 + 'implementation' + #10 + 'end.';
  WriteTextFileUtf8(TmpFile, FileContent);
  try
    try
      FCheck := ReadChatFile(TmpFile);
      try
        Chk((FCheck.Name = 'smoke_sample.pas') and (FCheck.Lang = 'pascal') and
          (Pos('中文注释', FCheck.Content) > 0) and not FCheck.Truncated, 'v2.1 read chat text file');
      finally
        FCheck.Free;
      end;
    except
      Chk(False, 'v2.1 read chat text file');
    end;

    Sess := TChatSession.Create;
    try
      Msg1 := Sess.AddMessage(crUser);
      Msg1.Text := '请解释这个单元';
      Msg1.AddFile(TChatFile.Create('smoke_sample.pas', '.pas', 'pascal', FileContent, Length(FileContent), False));
      S := BuildChatRequestJSON(Sess, '', 'local/qwen3-0.6b', 8, True, False, 6);
      Chk((Pos('附加文件 1/1', S) > 0) and (Pos('文件名：smoke_sample.pas', S) > 0) and
        (Pos('```pascal', S) > 0) and (Pos('中文注释', S) > 0) and (Pos('用户问题：请解释这个单元', S) > 0),
        'v2.1 attached file injected into request json');
      Json := nil;
      try
        Json := GetJSON(S);
      except
        Json := nil;
      end;
      Chk(Json <> nil, 'v2.1 file request is valid json');
      if Json <> nil then
        Json.Free;
    finally
      Sess.Free;
    end;

    // a binary extension is rejected with a clear message
    TmpFile := IncludeTrailingPathDelimiter(AppDataDir) + 'smoke_bad.exe';
    WriteTextFileUtf8(TmpFile, 'not really binary');
    Caught := False;
    try
      FCheck := ReadChatFile(TmpFile);
      FCheck.Free;
    except
      on E: Exception do
        Caught := Pos('不支持的文件类型', E.Message) > 0;
    end;
    Chk(Caught, 'v2.1 unsupported extension rejected');
  finally
    DeleteFile(IncludeTrailingPathDelimiter(AppDataDir) + 'smoke_sample.pas');
    DeleteFile(IncludeTrailingPathDelimiter(AppDataDir) + 'smoke_bad.exe');
  end;
  Chk(MakeSessionTitleEx('', False, True, 'smoke_sample.pas') = 'smoke_sample.pas',
    'v2.1 file-only session title');

  // 13. v3.1 ZSearch Studio bridge: mode chips, planner parsing, context block, settings
  Chk(SearchModeFromStr('always') = smAlways, 'v3.1 search mode parse always');
  Chk(SearchModeFromStr('off') = smOff, 'v3.1 search mode parse off');
  Chk(SearchModeFromStr('auto') = smAuto, 'v3.1 search mode parse default auto');
  Chk(SearchModeToStr(smOff) = 'off', 'v3.1 search mode serialize');
  Chk(SearchNextMode(smAuto) = smAlways, 'v3.1 search chip cycles auto to always');
  Chk(SearchNextMode(smAlways) = smOff, 'v3.1 search chip cycles always to off');
  Chk(SearchNextMode(smOff) = smAuto, 'v3.1 search chip cycles off to auto');
  Chk(SearchModeChipText(smAuto) = '联网·自动', 'v3.1 search chip text');
  Chk(SearchKnownEngine('bing') and SearchKnownEngine('magnet_meta') and
    (not SearchKnownEngine('google')), 'v3.1 search engine whitelist');
  Chk(SearchHeuristicShouldSearch('帮我搜索一下最新版本的 Lazarus 发布信息'), 'v3.1 heuristic triggers on fresh info');
  Chk(SearchHeuristicShouldSearch('找一下 linux.do 链接'), 'v3.1 heuristic triggers on site lookup');
  Chk(not SearchHeuristicShouldSearch('把这段话改得更礼貌一些'), 'v3.1 heuristic skips pure rewriting');

  Plan := SearchHeuristicPlan('想下载 4K 电影磁力种子', '', False);
  Chk(Plan.NeedSearch, 'v3.1 heuristic plan needs search for resources');
  Chk((Length(Plan.Queries) = 1) and (Pos('4K', Plan.Queries[0]) > 0), 'v3.1 heuristic plan builds query');
  Chk(ArrHas(Plan.Engines, 'bing') and ArrHas(Plan.Engines, 'baidu') and
    ArrHas(Plan.Engines, 'limetorrents') and ArrHas(Plan.Engines, 'magnet_meta'),
    'v3.1 heuristic plan picks resource engines');
  Plan := SearchHeuristicPlan('随便写一句文案', 'github, invalid_engine', False);
  Chk((not Plan.NeedSearch) and (Length(Plan.Engines) = 1) and ArrHas(Plan.Engines, 'github'),
    'v3.1 engine override filters unknown ids');

  Chk(ParseSearchPlanJSON('```json' + #10 +
    '{"need_search":true,"queries":["Lazarus 3.2 release","lazarus github"],' +
    '"engines":["bing","github","unknown_engine"],"reason":"latest"}' + #10 + '```',
    'Lazarus 最新版', Plan), 'v3.1 planner JSON with fences parses');
  Chk(Plan.NeedSearch and (Length(Plan.Queries) = 2) and (Plan.Reason = 'latest') and
    ArrHas(Plan.Engines, 'bing') and ArrHas(Plan.Engines, 'github') and
    (not ArrHas(Plan.Engines, 'unknown_engine')), 'v3.1 planner JSON fields filtered');
  Chk(ParseSearchPlanJSON('{"needSearch":false,"queries":[],"engines":[]}',
    '你好', Plan) and (not Plan.NeedSearch), 'v3.1 planner can skip casual chat');
  Chk(not ParseSearchPlanJSON('not json at all', 'x', Plan), 'v3.1 planner rejects junk');

  OutFit := Default(TSearchOutcome);
  OutFit.Ok := True;
  OutFit.Query := 'Lazarus 3.2';
  OutFit.Note := '已联网搜索 · 1 条来源';
  SetLength(OutFit.Sources, 1);
  OutFit.Sources[0] := Default(TSearchSource);
  OutFit.Sources[0].Title := 'Lazarus 3.2 Release';
  OutFit.Sources[0].Url := 'https://example.org/lazarus';
  OutFit.Sources[0].Engine := 'bing';
  OutFit.Sources[0].ResultTypeLabel := '网页';
  OutFit.Sources[0].Snippet := '示例摘要';
  Ag := BuildSearchContext(OutFit, 6);
  Chk((Pos('共 1 条', Ag) > 0) and (Pos('[1] Lazarus 3.2 Release', Ag) > 0) and
    (Pos('链接：https://example.org/lazarus', Ag) > 0) and (Pos('来源：bing · 网页', Ag) > 0) and
    (Pos('标注对应编号', Ag) > 0), 'v3.1 search context carries numbered citations');

  StSearch := TAppSettings.Create;
  StSearch2 := TAppSettings.Create;
  try
    TmpSettings := IncludeTrailingPathDelimiter(AppDataDir) + 'smoke_search_cfg.tmp';
    StSearch.SearchMode := 'always';
    StSearch.SearchExe := 'app\zsearch.exe';
    StSearch.SearchEngines := 'bing,baidu,github';
    StSearch.SearchTimeoutSec := 75;
    StSearch.Save(TmpSettings);
    StSearch2.Load(TmpSettings);
    Chk((StSearch2.SearchMode = 'always') and (StSearch2.SearchExe = 'app\zsearch.exe') and
      (StSearch2.SearchEngines = 'bing,baidu,github') and (StSearch2.SearchTimeoutSec = 75),
      'v3.1 search settings round-trip');
    DeleteFile(TmpSettings);
  finally
    StSearch.Free;
    StSearch2.Free;
  end;

  // v3.4 Z Speech Studio bridge: sentence streaming, markdown/code filtering, URL parsing
  SBuf := '第一句还在生成。第二句';
  SParts := VoiceExtractSentences(SBuf, False);
  Chk((Length(SParts) = 1) and (SParts[0] = '第一句还在生成。') and (SBuf = '第二句'),
    'v3.4 streaming sentence split leaves tail buffered');
  SParts := VoiceExtractSentences(SBuf, True);
  Chk((Length(SParts) = 1) and (SParts[0] = '第二句') and (SBuf = ''),
    'v3.4 flush emits remaining speech tail');
  SBuf := '版本 3.5 很稳定。继续';
  SParts := VoiceExtractSentences(SBuf, False);
  Chk((Length(SParts) = 1) and (Pos('3.5', SParts[0]) > 0), 'v3.4 decimal dot does not split');
  SInFence := False;
  SFilt := VoiceFilterStreamCode(SInFence, '先听结论。```pascal' + #10 + 'ShowMessage(1);' + #10 + '```' + #10 + '然后继续。');
  Chk((not SInFence) and (Pos('ShowMessage', SFilt) = 0) and (Pos('先听结论', SFilt) > 0) and
    (Pos('然后继续', SFilt) > 0), 'v3.4 streaming code fences are muted');
  Chk(VoiceTextForSpeech('## 标题' + #10 + '- **要点** 和 `code` 以及 [链接](https://x.test)') =
    '标题 要点 和 code 以及 链接', 'v3.4 markdown cleaned for speech');
  Chk(VoiceParseSpeakURL('http://127.0.0.1:8780', '{"ok":true,"url":"/api/audio/a.wav"}',
    SSpeakURL, SSpeakErr) and (SSpeakURL = 'http://127.0.0.1:8780/api/audio/a.wav'),
    'v3.4 TTS audio url resolved');
  Chk(not VoiceParseSpeakURL('http://127.0.0.1:8780', '{"ok":false}', SSpeakURL, SSpeakErr),
    'v3.4 TTS missing url rejected');
  SVoice1 := TAppSettings.Create;
  SVoice2 := TAppSettings.Create;
  try
    SVoice1.TtsURL := 'http://127.0.0.1:8780';
    SVoice1.TtsVoice := 'sapi:microsoft_yaoyao';
    SVoice1.TtsEngine := 'sapi';
    SVoice1.TtsSpeed := 1.15;
    SVoice1.TtsAutoSpeak := True;
    SVoice1.AsrURL := 'http://127.0.0.1:8781';
    SVoice1.AsrTarget := 'agentchat';
    SVoice1.AsrAutoListen := True;
    TmpSettings := IncludeTrailingPathDelimiter(AppDataDir) + 'smoke_voice_cfg.tmp';
    SVoice1.Save(TmpSettings);
    SVoice2.Load(TmpSettings);
    Chk((SVoice2.TtsURL = 'http://127.0.0.1:8780') and
      (SVoice2.TtsVoice = 'sapi:microsoft_yaoyao') and (SVoice2.TtsEngine = 'sapi') and
      (Abs(SVoice2.TtsSpeed - 1.15) < 0.001) and SVoice2.TtsAutoSpeak and
      (SVoice2.AsrURL = 'http://127.0.0.1:8781') and (SVoice2.AsrTarget = 'agentchat') and
      SVoice2.AsrAutoListen, 'v3.4 voice settings round-trip');
    DeleteFile(TmpSettings);
  finally
    SVoice1.Free;
    SVoice2.Free;
  end;

  // v3.4.1 local Studio discovery from environment
  STmpHome := IncludeTrailingPathDelimiter(AppDataDir) + 'smoke_tts_home';
  ForceDirectories(STmpHome);
  SHomeList := TStringList.Create;
  try
    SHomeList.Text := 'placeholder';
    SHomeList.SaveToFile(IncludeTrailingPathDelimiter(STmpHome) + 'ztts_studio.py');
  finally
    SHomeList.Free;
  end;
  SOldEnv := GetEnvironmentVariable('ZTTS_STUDIO_HOME');
  Windows.SetEnvironmentVariableW('ZTTS_STUDIO_HOME', PWideChar(UTF8Decode(STmpHome)));
  try
    Chk(VoiceFindStudioHome('tts', SHome) and (ExpandFileName(SHome) = ExpandFileName(STmpHome)),
      'v3.4.1 local Studio home discovered from env');
  finally
    if SOldEnv = '' then
      Windows.SetEnvironmentVariableW('ZTTS_STUDIO_HOME', nil)
    else
      Windows.SetEnvironmentVariableW('ZTTS_STUDIO_HOME', PWideChar(UTF8Decode(SOldEnv)));
    DeleteFile(IncludeTrailingPathDelimiter(STmpHome) + 'ztts_studio.py');
    RemoveDir(STmpHome);
  end;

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

function YesNo(B: Boolean): string;
begin
  if B then
    Result := 'yes'
  else
    Result := 'no';
end;

function EffectiveModelsDir: string;
var
  St: TAppSettings;
begin
  St := TAppSettings.Create;
  try
    St.Load(SettingsFile);
    Result := Trim(St.ModelsDir);
  finally
    St.Free;
  end;
  if Result = '' then
    Result := DefaultModelsDir;
end;

function RunRuntimeStatus: Integer;
var
  Paths: TRuntimePaths;
  Dir: string;
  L: TLocalModelArray;
  I: Integer;
begin
  Paths := DetectRuntime;
  Dir := EffectiveModelsDir;
  L := ScanLocalModels(Dir);
  ConOutLn('Z-AgentChat ' + AppVersion + ' runtime status');
  ConOutLn('  runtime dir : ' + Paths.RuntimeDir);
  ConOutLn('  python      : ' + YesNo(Paths.HasPython));
  ConOutLn('  z_agenthub  : ' + YesNo(Paths.HasHub));
  ConOutLn('  llama       : ' + YesNo(Paths.HasLlama));
  ConOutLn('  downloader  : ' + YesNo(Paths.HasDownloader));
  ConOutLn('  models dir  : ' + Dir);
  ConOutLn('  local models: ' + IntToStr(Length(L)));
  for I := 0 to High(L) do
    ConOutLn('    - ' + L[I].FileName + ' (' + IntToStr(L[I].SizeMB) + ' MB) alias=' + L[I].Alias);
  Result := 0;
end;

function RunCatalogList: Integer;
var
  Cat: TCatalogArray;
  I: Integer;
  Flags: string;
begin
  Cat := Catalog;
  ConOutLn('Z-AgentChat ' + AppVersion + ' model catalog (' + IntToStr(Length(Cat)) + ')');
  for I := 0 to High(Cat) do
  begin
    Flags := '';
    if Cat[I].IsDefault then
      Flags := Flags + ' default';
    if Cat[I].Vision then
      Flags := Flags + ' vision';
    ConOutLn('  ' + Cat[I].Id + #9 + Cat[I].Name + #9 + IntToStr(Cat[I].SizeMB) + 'MB'#9 + Flags);
  end;
  Result := 0;
end;

type
  TCliProg = class
  public
    LastPct: Integer;
    procedure OnProgress(const AText: string; APct: Integer);
  end;

procedure TCliProg.OnProgress(const AText: string; APct: Integer);
begin
  if APct <> LastPct then
  begin
    LastPct := APct;
    ConOutLn('PROGRESS ' + IntToStr(APct) + ' ' + AText);
  end;
end;

function RunDownloadModel: Integer;
var
  Id, Dir, Err: string;
  Item: TCatalogItem;
  Paths: TRuntimePaths;
  Prog: TCliProg;
begin
  if not GetParamValue('--download-model', Id) then
  begin
    ConOutLn('ERROR: missing model id, use --download-model=<id>');
    Exit(2);
  end;
  if CatalogIndexOfId(Id) < 0 then
  begin
    ConOutLn('ERROR: unknown model id: ' + Id);
    Exit(2);
  end;
  Item := Catalog[CatalogIndexOfId(Id)];
  Paths := DetectRuntime;
  if not Paths.HasPython or not Paths.HasDownloader then
  begin
    ConOutLn('ERROR: built-in runtime downloader is missing: ' + Paths.RuntimeDir);
    Exit(3);
  end;
  Dir := EffectiveModelsDir;
  EnsureDir(Dir);
  Prog := TCliProg.Create;
  try
    Err := '';
    if DownloadCatalogFiles(Item, Paths, Dir, @Prog.OnProgress, nil, Err) then
    begin
      ConOutLn('DOWNLOAD OK ' + Item.FileName);
      Result := 0;
    end
    else
    begin
      ConOutLn('DOWNLOAD FAILED ' + Err);
      Result := 1;
    end;
  finally
    Prog.Free;
  end;
end;

type
  TSearchProbeSink = class
    procedure OnDone(AJob: TSearchJobThread);
  end;

var
  GSearchProbeDone: Boolean = False;
  GSearchProbeSink: TSearchProbeSink = nil;
  GSearchProbeOutcome: TSearchOutcome;

procedure TSearchProbeSink.OnDone(AJob: TSearchJobThread);
begin
  if AJob <> nil then
    GSearchProbeOutcome := AJob.Outcome;
  GSearchProbeDone := True;
end;

function ProbeBoolStr(AValue: Boolean): string;
begin
  if AValue then
    Result := 'true'
  else
    Result := 'false';
end;

function RunSearchProbe: Integer;
var
  Question, ExePath, ContextFile, BaseURL, ApiKey, Model, ModeStr: string;
  EnginesOverride, TmpVal: string;
  TimeoutSec, I: Integer;
  St: TAppSettings;
  Job: TSearchJobThread;
  T0: QWord;
begin
  if not GetParamValue('--search-probe', Question) or (Trim(Question) = '') then
  begin
    ConOutLn('ERROR: --search-probe requires a question');
    Exit(2);
  end;
  St := TAppSettings.Create;
  try
    St.Load(SettingsFile);
    BaseURL := St.BaseURL;
    ApiKey := St.ApiKey;
    Model := St.Model;
    ModeStr := St.SearchMode;
    EnginesOverride := St.SearchEngines;
    TimeoutSec := St.SearchTimeoutSec;
    ExePath := St.SearchExe;
    GetParamValue('--base', BaseURL);
    GetParamValue('--key', ApiKey);
    GetParamValue('--model', Model);
    GetParamValue('--mode', ModeStr);
    GetParamValue('--engines', EnginesOverride);
    GetParamValue('--exe', ExePath);
    if GetParamValue('--timeout', TmpVal) then
    begin
      I := StrToIntDef(Trim(TmpVal), TimeoutSec);
      if (I >= 15) and (I <= 300) then
        TimeoutSec := I;
    end;
    ContextFile := '';
    GetParamValue('--context-out', ContextFile);
  finally
    St.Free;
  end;
  if Trim(ExePath) = '' then
    ExePath := LocateZSearchExe('');
  if (Trim(ExePath) = '') or (not FileExists(ExePath)) then
  begin
    ConOutLn('ERROR: zsearch.exe not found; pass --exe=<path> or set ZSEARCH_EXE');
    Exit(3);
  end;
  GSearchProbeDone := False;
  GSearchProbeOutcome := Default(TSearchOutcome);
  if GSearchProbeSink = nil then
    GSearchProbeSink := TSearchProbeSink.Create;
  Job := TSearchJobThread.Create(BaseURL, ApiKey, Model, ModeStr, ExePath,
    EnginesOverride, Question, '', TimeoutSec, @GSearchProbeSink.OnDone);
  Job.Start;
  T0 := GetTickCount64;
  while (not GSearchProbeDone) and (GetTickCount64 - T0 < QWord((TimeoutSec + 50) * 1000)) do
  begin
    CheckSynchronize(25);
    Sleep(10);
  end;
  if not GSearchProbeDone then
  begin
    Job.RequestCancel;
    ConOutLn('ERROR: search probe timed out in host');
    Exit(4);
  end;
  ConOutLn('PROBE ok=' + ProbeBoolStr(GSearchProbeOutcome.Ok) +
    ' skipped=' + ProbeBoolStr(GSearchProbeOutcome.Skipped) +
    ' elapsed_ms=' + IntToStr(GSearchProbeOutcome.ElapsedMs));
  ConOutLn('planner=' + GSearchProbeOutcome.Planner);
  ConOutLn('rationale=' + GSearchProbeOutcome.Rationale);
  ConOutLn('error=' + GSearchProbeOutcome.Error);
  ConOutLn('note=' + GSearchProbeOutcome.Note);
  ConOutLn('queries=' + IntToStr(Length(GSearchProbeOutcome.Queries)));
  for I := 0 to High(GSearchProbeOutcome.Queries) do
    ConOutLn('  q' + IntToStr(I + 1) + '=' + GSearchProbeOutcome.Queries[I]);
  ConOutLn('engines=' + IntToStr(Length(GSearchProbeOutcome.Engines)));
  for I := 0 to High(GSearchProbeOutcome.Engines) do
    ConOutLn('  ' + GSearchProbeOutcome.Engines[I]);
  ConOutLn('sources=' + IntToStr(Length(GSearchProbeOutcome.Sources)));
  for I := 0 to High(GSearchProbeOutcome.Sources) do
  begin
    ConOutLn('  [' + IntToStr(I + 1) + '] ' + GSearchProbeOutcome.Sources[I].Title);
    ConOutLn('      ' + GSearchProbeOutcome.Sources[I].Engine + ' | ' +
      GSearchProbeOutcome.Sources[I].ResultTypeLabel + ' | ' + GSearchProbeOutcome.Sources[I].Url);
  end;
  if (ContextFile <> '') and (GSearchProbeOutcome.Context <> '') then
    WriteTextFileUtf8(ContextFile, GSearchProbeOutcome.Context);
  if GSearchProbeOutcome.Ok then
    Result := 0
  else
    Result := 1;
end;

function RunVoiceTest: Integer;
var
  S: TAppSettings;
  Err, Val, ItemText, Tmp: string;
  Voices: TVoiceInfoArray;
  Sp: TVoiceSpeaker;
  L: TVoiceAsrListener;
  I, WaitSec, WaitMs: Integer;
  Online, HaveASR, Launched: Boolean;
  Texts: TStringArray;
  Start: QWord;
  TtsOk, AsrOk, VoiceOk, SpeakOk: Boolean;
  OutFile: string;
  Lines: TStringList;

  procedure Emit(const S1: string);
  begin
    ConOutLn(S1);
    Lines.Add(S1);
  end;

begin
  Lines := TStringList.Create;
  GetParamValue('--out', OutFile);
  S := TAppSettings.Create;
  TtsOk := False;
  AsrOk := False;
  VoiceOk := False;
  SpeakOk := False;
  HaveASR := False;
  WaitSec := 4;
  if GetParamValue('--voice-test', Val) then
  begin
    try
      WaitSec := StrToInt(Trim(Val));
    except
      WaitSec := 4;
    end;
    if WaitSec < 0 then
      WaitSec := 0;
    if WaitSec > 30 then
      WaitSec := 30;
  end;
  try
    S.Load(SettingsFile);
    Emit('VOICE TEST tts=' + S.TtsURL + ' asr=' + S.AsrURL + ' target=' + S.AsrTarget);
    TtsOk := VoiceProbe(S.TtsURL, Err);
    Emit('tts_probe=' + ProbeBoolStr(TtsOk) + ' error=' + Err);
    if not TtsOk then
    begin
      TtsOk := VoiceEnsureStudioRunning(S.TtsURL, 'tts', 30000, Launched, Err);
      Emit('tts_autostart=' + ProbeBoolStr(TtsOk) + ' launched=' + ProbeBoolStr(Launched) + ' error=' + Err);
    end;
    AsrOk := VoiceProbe(S.AsrURL, Err);
    Emit('asr_probe=' + ProbeBoolStr(AsrOk) + ' error=' + Err);
    if not AsrOk then
    begin
      AsrOk := VoiceEnsureStudioRunning(S.AsrURL, 'asr', 30000, Launched, Err);
      Emit('asr_autostart=' + ProbeBoolStr(AsrOk) + ' launched=' + ProbeBoolStr(Launched) + ' error=' + Err);
    end;
    VoiceOk := VoiceGetVoices(S.TtsURL, Voices, Err);
    Emit('voices=' + IntToStr(Length(Voices)) + ' ok=' + ProbeBoolStr(VoiceOk) + ' error=' + Err);
    if VoiceOk then
      for I := 0 to High(Voices) do
        Emit('  voice=' + Voices[I].Id + ' | ' + Voices[I].Name + ' | ' + Voices[I].Provider);
    if TtsOk then
    begin
      Sp := TVoiceSpeaker.Create(S.TtsURL, S.TtsVoice, S.TtsEngine, S.TtsSpeed);
      try
        Sp.Enqueue('Z Agent Chat 语音播报联动测试。');
        Start := GetTickCount64;
        while (not Sp.IsIdle) and (GetTickCount64 - Start < 20000) do
          Sleep(100);
        if Sp.TakeError(Err) then
          Emit('speak_ok=0 error=' + Err)
        else if not Sp.IsIdle then
          Emit('speak_ok=0 error=playback timeout')
        else
        begin
          SpeakOk := True;
          Emit('speak_ok=1 voice=' + S.TtsVoice + ' engine=' + S.TtsEngine);
        end;
      finally
        Sp.Free;
      end;
    end;
    if AsrOk then
    begin
      L := TVoiceAsrListener.Create(S.AsrURL, S.AsrTarget);
      try
        // give the first poll time to record the existing deliveries as baseline
        Sleep(900);
        Emit('asr_watch_seconds=' + IntToStr(WaitSec));
        Start := GetTickCount64;
        while GetTickCount64 - Start < QWord(WaitSec) * 1000 do
        begin
          if L.TakeState(Online, Err) then
            Emit('asr_state=' + ProbeBoolStr(Online) + ' detail=' + Err);
          Texts := L.DrainTexts;
          for I := 0 to High(Texts) do
          begin
            HaveASR := True;
            Emit('asr_text=' + Texts[I]);
          end;
          Sleep(100);
        end;
      finally
        L.Free;
      end;
    end;
    Tmp := '';
    ItemText := '';
    if (not HaveASR) and (WaitSec = 0) then
      Emit('asr_text_note=not waited');
    if TtsOk and AsrOk and VoiceOk and SpeakOk then
    begin
      Emit('VOICE TEST OK');
      Result := 0;
    end
    else
    begin
      Emit('VOICE TEST FAILED');
      Result := 1;
    end;
    WaitMs := 0;
    if (Tmp = '') and (ItemText = '') and (WaitMs = 0) then ;
  finally
    if OutFile <> '' then
    begin
      try
        Lines.SaveToFile(OutFile);
      except
      end;
    end;
    Lines.Free;
    S.Free;
  end;
end;

function RunCli: Integer;
var
  Val: string;
begin
  if HasFlag('--version') then
  begin
    ConOutLn('Z-AgentChat ' + AppVersion);
    Exit(0);
  end;
  if HasFlag('--help') or HasFlag('-h') then
  begin
    ConOutLn('Z-AgentChat ' + AppVersion + ' - 基于 Z-AgentHub 智能体运行的桌面对话工具（本地模型开箱即用）');
    ConOutLn('用法:');
    ConOutLn('  Z-AgentChat.exe                       启动图形界面（自动准备运行时与本地模型）');
    ConOutLn('  Z-AgentChat.exe --ask="你好" [--image=a.png] [--model=id] [--out=answer.txt] [--stream=0]');
    ConOutLn('  Z-AgentChat.exe --list-models [--out=models.txt]');
    ConOutLn('  Z-AgentChat.exe --models              列出内置模型目录');
    ConOutLn('  Z-AgentChat.exe --download-model=<id> 下载目录中的模型到数据目录');
    ConOutLn('  Z-AgentChat.exe --runtime-status      查看内置运行时与本地模型状态');
    ConOutLn('  Z-AgentChat.exe --smoke               内置自测（不访问网络）');
    ConOutLn('  Z-AgentChat.exe --voice-test[=秒]     诊断 zTTS/zASR 连接、音色、播报与听写通道');
    ConOutLn('  Z-AgentChat.exe --search-probe="问题"  调用 ZSearch Studio 引擎池做一次联网搜索诊断');
    ConOutLn('  Z-AgentChat.exe --demo-shot=out.png --theme=light|dark   生成演示界面截图（加 --demo-voice 截语音设置窗）');
    ConOutLn('  Z-AgentChat.exe --version');
    Exit(0);
  end;
  if HasFlag('--smoke') then
    Exit(RunSmoke);
  if HasFlag('--list-models') then
    Exit(RunListModels);
  if HasFlag('--models') then
    Exit(RunCatalogList);
  if HasFlag('--runtime-status') then
    Exit(RunRuntimeStatus);
  if HasFlag('--download-model') or GetParamValue('--download-model', Val) then
    Exit(RunDownloadModel);
  if HasFlag('--search-probe') or GetParamValue('--search-probe', Val) then
    Exit(RunSearchProbe);
  if HasFlag('--voice-test') or GetParamValue('--voice-test', Val) then
    Exit(RunVoiceTest);
  if GetParamValue('--ask', Val) then
    Exit(RunAsk);
  Result := 0;
end;

end.
