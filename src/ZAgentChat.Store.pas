unit ZAgentChat.Store;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }


{ Local persistence for Z-AgentChat: one JSON file per session plus a small
  UTF-8 key=value settings file. No database, no external dependency. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, ZAgentChat.Types;

type
  { TAppSettings }

  TAppSettings = class
  public
    BaseURL: string;          // Z-AgentHub relay gateway, OpenAI compatible
    ApiKey: string;           // optional bearer token for the gateway
    Model: string;            // selected model id, empty = first available
    Theme: string;            // 'light' or 'dark'
    SystemPrompt: string;
    HistoryLimit: Integer;    // how many previous messages are sent as context
    TimeoutSec: Integer;      // HTTP connect/read timeout for streaming
    { --- automation / runtime (Z-AgentChat 2.0) --- }
    AutoStart: Boolean;          // auto start bundled runtime + local model
    AgentMode: Boolean;          // send z_agenthub_mcp so relay runs the agent loop
    RagAuto: Boolean;            // auto-retrieve Z-AgentHub RAG hits for chat questions
    AutoDownloadModel: Boolean;  // download the default lightweight model when missing
    LocalModelFile: string;      // file name inside ModelsDir selected for llama-server
    LlamaPort: Integer;          // built-in llama-server port
    LlamaContext: Integer;       // context size for llama-server
    UseExternalLocal: Boolean;   // use an existing local service (LM Studio/Ollama)
    ExternalLocalURL: string;    // e.g. http://127.0.0.1:1234/v1
    ModelsDir: string;           // empty = <exe>/data/models
    DeepSeekKey: string;
    DeepSeekModel: string;
    OpenAIKey: string;
    OpenAIBase: string;
    OpenAIModel: string;
    { --- ZSearch Studio bridge (Z-AgentChat 3.1) --- }
    SearchMode: string;          // 'auto' | 'always' | 'off'
    SearchExe: string;           // optional explicit zsearch.exe path
    SearchEngines: string;       // optional csv override, empty = planner decides
    SearchTimeoutSec: Integer;   // overall budget for one search job
    { --- Z Speech Studio bridge (Z-AgentChat 3.4) --- }
    TtsURL: string;              // zTTS-Studio base URL
    TtsVoice: string;            // voice id (sapi:* or clone_*)
    TtsEngine: string;           // 'auto' | 'sapi' | 'voxcpm2'
    TtsSpeed: Double;            // speech rate, 1.0 normal
    TtsAutoSpeak: Boolean;       // stream assistant replies to zTTS-Studio
    AsrURL: string;              // zASR-Studio base URL
    AsrTarget: string;           // focus target id (agentchat)
    AsrAutoListen: Boolean;      // start listening on app launch
    constructor Create;
    procedure Load(const AFile: string);
    procedure Save(const AFile: string);
  end;

function DefaultBaseURL: string;
function AppDataDir: string;
function SessionsDir: string;
function SettingsFile: string;
function EnsureDataDirs: Boolean;
function SessionFilePath(const AId: string): string;
function LoadSession(const AFile: string): TChatSession;
function SaveSession(ASession: TChatSession): Boolean;
function ListSessionFiles: TStringArray;
procedure DeleteSessionFile(const AId: string);
function FindSession(ASessions: TList; const AId: string): TChatSession;
function LoadAllSessions(ASessions: TList): Integer;

implementation

uses
  fpjson, jsonparser;

const
  SettingsFileName = 'settings.ini';
  SessionsFolderName = 'sessions';

function DefaultBaseURL: string;
begin
  Result := 'http://127.0.0.1:19100';
end;

function AppDataDir: string;
begin
  Result := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + 'data';
end;

function SessionsDir: string;
begin
  Result := IncludeTrailingPathDelimiter(AppDataDir) + SessionsFolderName;
end;

function SettingsFile: string;
begin
  Result := IncludeTrailingPathDelimiter(AppDataDir) + SettingsFileName;
end;

function EnsureDataDirs: Boolean;
begin
  Result := True;
  if not DirectoryExists(AppDataDir) then
    Result := ForceDirectories(AppDataDir);
  if Result and (not DirectoryExists(SessionsDir)) then
    Result := ForceDirectories(SessionsDir);
end;

function SessionFilePath(const AId: string): string;
begin
  Result := IncludeTrailingPathDelimiter(SessionsDir) + AId + '.json';
end;

{ --------------------------------------------------------------------------- }
{ TAppSettings                                                                }
{ --------------------------------------------------------------------------- }

constructor TAppSettings.Create;
begin
  inherited Create;
  BaseURL := DefaultBaseURL;
  ApiKey := '';
  Model := '';
  Theme := 'light';
  SystemPrompt := '你是 Z-AgentChat 的智能助手，回答准确、简洁、友好，默认使用用户所用的语言回复。';
  HistoryLimit := 12;
  TimeoutSec := 180;
  AutoStart := True;
  AgentMode := True;
  RagAuto := True;
  AutoDownloadModel := True;
  LocalModelFile := '';
  LlamaPort := 18080;
  LlamaContext := 8192;
  UseExternalLocal := False;
  ExternalLocalURL := 'http://127.0.0.1:1234/v1';
  ModelsDir := '';
  DeepSeekKey := '';
  DeepSeekModel := 'deepseek-chat';
  OpenAIKey := '';
  OpenAIBase := '';
  OpenAIModel := 'gpt-4o-mini';
  SearchMode := 'auto';
  SearchExe := '';
  SearchEngines := '';
  SearchTimeoutSec := 60;
  TtsURL := 'http://127.0.0.1:8780';
  TtsVoice := 'sapi:microsoft_kangkang';
  TtsEngine := 'auto';
  TtsSpeed := 1.05;
  TtsAutoSpeak := False;
  AsrURL := 'http://127.0.0.1:8781';
  AsrTarget := 'agentchat';
  AsrAutoListen := False;
end;

function UnescapeSetting(const S: string): string;
var
  I: Integer;
  Ch: Char;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    Ch := S[I];
    if (Ch = '\') and (I < Length(S)) then
    begin
      Inc(I);
      case S[I] of
        'n': Result := Result + #10;
        'r': Result := Result + #13;
        't': Result := Result + #9;
        '\': Result := Result + '\';
      else
        Result := Result + '\' + S[I];
      end;
    end
    else
      Result := Result + Ch;
    Inc(I);
  end;
end;

function EscapeSetting(const S: string): string;
var
  I: Integer;
  Ch: Char;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    case Ch of
      #13: if (I < Length(S)) and (S[I + 1] = #10) then
        begin
          Result := Result + '\n';
          Continue;
        end
        else
          Result := Result + '\n';
      #10: Result := Result + '\n';
      '\': Result := Result + '\\';
    else
      Result := Result + Ch;
    end;
  end;
end;

procedure TAppSettings.Load(const AFile: string);
var
  Lines: TStringList;
  I, N, P: Integer;
  D: Double;
  Line, Key, Val, SpeedText: string;
begin
  if not FileExists(AFile) then
    Exit;
  Lines := TStringList.Create;
  try
    try
      Lines.LoadFromFile(AFile);
    except
      Exit;
    end;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Lines[I];
      if (Line = '') or (Line[1] = '#') or (Line[1] = '[') then
        Continue;
      P := Pos('=', Line);
      if P <= 1 then
        Continue;
      Key := LowerCase(Trim(Copy(Line, 1, P - 1)));
      Val := UnescapeSetting(Copy(Line, P + 1, MaxInt));
      if Key = 'base_url' then
      begin
        Val := Trim(Val);
        if Val <> '' then
          BaseURL := Val;
      end
      else if Key = 'api_key' then
        ApiKey := Trim(Val)
      else if Key = 'model' then
        Model := Trim(Val)
      else if Key = 'theme' then
      begin
        Val := LowerCase(Trim(Val));
        if (Val = 'light') or (Val = 'dark') then
          Theme := Val;
      end
      else if Key = 'system_prompt' then
        SystemPrompt := Val
      else if Key = 'history_limit' then
      begin
        N := StrToIntDef(Trim(Val), HistoryLimit);
        if (N >= 0) and (N <= 200) then
          HistoryLimit := N;
      end
      else if Key = 'timeout_sec' then
      begin
        N := StrToIntDef(Trim(Val), TimeoutSec);
        if (N >= 5) and (N <= 3600) then
          TimeoutSec := N;
      end
      else if Key = 'auto_start' then
        AutoStart := Trim(Val) <> '0'
      else if Key = 'agent_mode' then
        AgentMode := Trim(Val) <> '0'
      else if Key = 'rag_auto' then
        RagAuto := Trim(Val) <> '0'
      else if Key = 'auto_download_model' then
        AutoDownloadModel := Trim(Val) <> '0'
      else if Key = 'local_model_file' then
        LocalModelFile := Trim(Val)
      else if Key = 'llama_port' then
      begin
        N := StrToIntDef(Trim(Val), LlamaPort);
        if (N >= 1024) and (N <= 65535) then
          LlamaPort := N;
      end
      else if Key = 'llama_context' then
      begin
        N := StrToIntDef(Trim(Val), LlamaContext);
        if (N >= 1024) and (N <= 131072) then
          LlamaContext := N;
      end
      else if Key = 'use_external_local' then
        UseExternalLocal := Trim(Val) <> '0'
      else if Key = 'external_local_url' then
      begin
        if Trim(Val) <> '' then
          ExternalLocalURL := Trim(Val);
      end
      else if Key = 'models_dir' then
        ModelsDir := Trim(Val)
      else if Key = 'deepseek_key' then
        DeepSeekKey := Trim(Val)
      else if Key = 'deepseek_model' then
      begin
        if Trim(Val) <> '' then
          DeepSeekModel := Trim(Val);
      end
      else if Key = 'openai_key' then
        OpenAIKey := Trim(Val)
      else if Key = 'openai_base' then
        OpenAIBase := Trim(Val)
      else if Key = 'openai_model' then
      begin
        if Trim(Val) <> '' then
          OpenAIModel := Trim(Val);
      end
      else if Key = 'zsearch_mode' then
      begin
        Val := LowerCase(Trim(Val));
        if (Val = 'auto') or (Val = 'always') or (Val = 'off') then
          SearchMode := Val;
      end
      else if Key = 'zsearch_exe' then
        SearchExe := Trim(Val)
      else if Key = 'zsearch_engines' then
        SearchEngines := Trim(Val)
      else if Key = 'zsearch_timeout' then
      begin
        N := StrToIntDef(Trim(Val), SearchTimeoutSec);
        if (N >= 15) and (N <= 300) then
          SearchTimeoutSec := N;
      end
      else if Key = 'tts_url' then
      begin
        if Trim(Val) <> '' then
          TtsURL := Trim(Val);
      end
      else if Key = 'tts_voice' then
      begin
        if Trim(Val) <> '' then
          TtsVoice := Trim(Val);
      end
      else if Key = 'tts_engine' then
      begin
        Val := LowerCase(Trim(Val));
        if (Val = 'auto') or (Val = 'sapi') or (Val = 'voxcpm2') then
          TtsEngine := Val;
      end
      else if Key = 'tts_speed' then
      begin
        try
          D := StrToFloat(Trim(Val), DefaultFormatSettings);
          if (D >= 0.5) and (D <= 2.0) then
            TtsSpeed := D;
        except
        end;
      end
      else if Key = 'tts_auto_speak' then
        TtsAutoSpeak := Trim(Val) <> '0'
      else if Key = 'asr_url' then
      begin
        if Trim(Val) <> '' then
          AsrURL := Trim(Val);
      end
      else if Key = 'asr_target' then
      begin
        if Trim(Val) <> '' then
          AsrTarget := Trim(Val);
      end
      else if Key = 'asr_auto_listen' then
        AsrAutoListen := Trim(Val) <> '0';
    end;
  finally
    Lines.Free;
  end;
  // restore loop variable I wasn't used for lines after inner use is fine
end;

function BoolToSetting(AValue: Boolean): string;
begin
  if AValue then
    Result := '1'
  else
    Result := '0';
end;

function IfStr(AValue: Boolean): string;
begin
  if AValue then
    Result := '1'
  else
    Result := '0';
end;

procedure TAppSettings.Save(const AFile: string);
var
  Lines: TStringList;
  SpeedText: string;
begin
  EnsureDataDirs;
  Lines := TStringList.Create;
  try
    Lines.Add('# Z-AgentChat settings (UTF-8, key=value)');
    Lines.Add('base_url=' + EscapeSetting(Trim(BaseURL)));
    Lines.Add('api_key=' + EscapeSetting(Trim(ApiKey)));
    Lines.Add('model=' + EscapeSetting(Trim(Model)));
    Lines.Add('theme=' + EscapeSetting(Theme));
    Lines.Add('rag_auto=' + IfStr(RagAuto));
    Lines.Add('system_prompt=' + EscapeSetting(SystemPrompt));
    Lines.Add('history_limit=' + IntToStr(HistoryLimit));
    Lines.Add('timeout_sec=' + IntToStr(TimeoutSec));
    Lines.Add('auto_start=' + BoolToSetting(AutoStart));
    Lines.Add('agent_mode=' + BoolToSetting(AgentMode));
    Lines.Add('auto_download_model=' + BoolToSetting(AutoDownloadModel));
    Lines.Add('local_model_file=' + EscapeSetting(Trim(LocalModelFile)));
    Lines.Add('llama_port=' + IntToStr(LlamaPort));
    Lines.Add('llama_context=' + IntToStr(LlamaContext));
    Lines.Add('use_external_local=' + BoolToSetting(UseExternalLocal));
    Lines.Add('external_local_url=' + EscapeSetting(Trim(ExternalLocalURL)));
    Lines.Add('models_dir=' + EscapeSetting(Trim(ModelsDir)));
    Lines.Add('deepseek_key=' + EscapeSetting(Trim(DeepSeekKey)));
    Lines.Add('deepseek_model=' + EscapeSetting(Trim(DeepSeekModel)));
    Lines.Add('openai_key=' + EscapeSetting(Trim(OpenAIKey)));
    Lines.Add('openai_base=' + EscapeSetting(Trim(OpenAIBase)));
    Lines.Add('openai_model=' + EscapeSetting(Trim(OpenAIModel)));
    Lines.Add('zsearch_mode=' + EscapeSetting(Trim(SearchMode)));
    Lines.Add('zsearch_exe=' + EscapeSetting(Trim(SearchExe)));
    Lines.Add('zsearch_engines=' + EscapeSetting(Trim(SearchEngines)));
    Lines.Add('zsearch_timeout=' + IntToStr(SearchTimeoutSec));
    Lines.Add('tts_url=' + EscapeSetting(Trim(TtsURL)));
    Lines.Add('tts_voice=' + EscapeSetting(Trim(TtsVoice)));
    Lines.Add('tts_engine=' + EscapeSetting(Trim(TtsEngine)));
    SpeedText := StringReplace(FormatFloat('0.###', TtsSpeed), ',', '.', [rfReplaceAll]);
    Lines.Add('tts_speed=' + SpeedText);
    Lines.Add('tts_auto_speak=' + BoolToSetting(TtsAutoSpeak));
    Lines.Add('asr_url=' + EscapeSetting(Trim(AsrURL)));
    Lines.Add('asr_target=' + EscapeSetting(Trim(AsrTarget)));
    Lines.Add('asr_auto_listen=' + BoolToSetting(AsrAutoListen));
    Lines.SaveToFile(AFile);
  finally
    Lines.Free;
  end;
end;

{ --------------------------------------------------------------------------- }
{ Session JSON                                                                }
{ --------------------------------------------------------------------------- }

function JsonEscape(const S: string): string;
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

function JStr(AObj: TJSONObject; const AKey: string; const ADef: string = ''): string;
var
  D: TJSONData;
begin
  Result := ADef;
  if AObj = nil then
    Exit;
  D := AObj.Find(AKey);
  if (D = nil) or (D.JSONType = jtNull) then
    Exit;
  try
    Result := UTF8Encode(D.AsString);
  except
    Result := ADef;
  end;
end;

function JBool(AObj: TJSONObject; const AKey: string; ADef: Boolean = False): Boolean;
var
  D: TJSONData;
begin
  Result := ADef;
  if AObj = nil then
    Exit;
  D := AObj.Find(AKey);
  if (D = nil) or (D.JSONType = jtNull) then
    Exit;
  try
    Result := D.AsBoolean;
  except
    Result := ADef;
  end;
end;

function LoadSession(const AFile: string): TChatSession;
var
  FS: TFileStream;
  Root: TJSONData;
  Obj, MsgObj, ImgObj, FileObj: TJSONObject;
  Msgs, Imgs, FilesArr: TJSONArray;
  I, J: Integer;
  Msg: TChatMessage;
  Img: TChatImage;
  FileItem: TChatFile;
  Role: string;
begin
  Result := nil;
  if not FileExists(AFile) then
    Exit;
  FS := TFileStream.Create(AFile, fmOpenRead or fmShareDenyNone);
  try
    try
      Root := GetJSON(FS);
    except
      Root := nil;
    end;
  finally
    FS.Free;
  end;
  if (Root = nil) or (Root.JSONType <> jtObject) then
  begin
    Root.Free;
    Exit;
  end;
  try
    Obj := TJSONObject(Root);
    Result := TChatSession.Create;
    Result.Id := JStr(Obj, 'id', ChangeFileExt(ExtractFileName(AFile), ''));
    Result.Title := JStr(Obj, 'title', '新对话');
    Result.CreatedAt := JStr(Obj, 'created_at', '');
    Result.UpdatedAt := JStr(Obj, 'updated_at', '');
    Msgs := Obj.Get('messages', TJSONArray(nil));
    if Msgs <> nil then
    begin
      for I := 0 to Msgs.Count - 1 do
      begin
        if Msgs.Items[I].JSONType <> jtObject then
          Continue;
        MsgObj := TJSONObject(Msgs.Items[I]);
        Role := JStr(MsgObj, 'role', 'assistant');
        if Role = 'user' then
          Msg := Result.AddMessage(crUser)
        else
          Msg := Result.AddMessage(crAssistant);
        Msg.Text := JStr(MsgObj, 'text', '');
        Msg.TimeText := JStr(MsgObj, 'time', '');
        Msg.Model := JStr(MsgObj, 'model', '');
        Msg.IsError := JBool(MsgObj, 'error', False);
        Msg.RagNote := JStr(MsgObj, 'rag_note', '');
        Msg.RagContext := JStr(MsgObj, 'rag_context', '');
        Msg.SearchNote := JStr(MsgObj, 'search_note', '');
        Msg.SearchContext := JStr(MsgObj, 'search_context', '');
        Msg.SearchQuery := JStr(MsgObj, 'search_query', '');
        Imgs := MsgObj.Get('images', TJSONArray(nil));
        if Imgs <> nil then
        begin
          for J := 0 to Imgs.Count - 1 do
          begin
            if Imgs.Items[J].JSONType <> jtObject then
              Continue;
            ImgObj := TJSONObject(Imgs.Items[J]);
            Img := TChatImage.Create(
              JStr(ImgObj, 'mime', 'image/png'),
              JStr(ImgObj, 'name', 'image'),
              JStr(ImgObj, 'data_url', ''));
            if Img.DataURL <> '' then
              Msg.AddImage(Img)
            else
              Img.Free;
          end;
        end;
        FilesArr := MsgObj.Get('files', TJSONArray(nil));
        if FilesArr <> nil then
        begin
          for J := 0 to FilesArr.Count - 1 do
          begin
            if FilesArr.Items[J].JSONType <> jtObject then
              Continue;
            FileObj := TJSONObject(FilesArr.Items[J]);
            FileItem := TChatFile.Create(
              JStr(FileObj, 'name', 'file'),
              JStr(FileObj, 'ext', ''),
              JStr(FileObj, 'lang', ''),
              JStr(FileObj, 'content', ''),
              FileObj.Get('size', Int64(0)),
              JBool(FileObj, 'truncated', False));
            Msg.AddFile(FileItem);
          end;
        end;
      end;
    end;
  finally
    Root.Free;
  end;
end;

function SerializeSession(ASession: TChatSession): string;
var
  SL: TStringList;
  I, J: Integer;
  Msg: TChatMessage;
  Img: TChatImage;
  FileItem: TChatFile;
begin
  SL := TStringList.Create;
  try
    SL.Add('{');
    SL.Add('  "app": "Z-AgentChat",');
    SL.Add('  "version": 1,');
    SL.Add('  "id": ' + JsonEscape(ASession.Id) + ',');
    SL.Add('  "title": ' + JsonEscape(ASession.Title) + ',');
    SL.Add('  "created_at": ' + JsonEscape(ASession.CreatedAt) + ',');
    SL.Add('  "updated_at": ' + JsonEscape(ASession.UpdatedAt) + ',');
    SL.Add('  "messages": [');
    for I := 0 to ASession.MessageCount - 1 do
    begin
      Msg := ASession.Messages[I];
      SL.Add('    {');
      if Msg.Role = crUser then
        SL.Add('      "role": "user",')
      else
        SL.Add('      "role": "assistant",');
      SL.Add('      "time": ' + JsonEscape(Msg.TimeText) + ',');
      if Msg.Role = crAssistant then
      begin
        SL.Add('      "model": ' + JsonEscape(Msg.Model) + ',');
        if Msg.IsError then
          SL.Add('      "error": true,');
      end;
      if Msg.RagNote <> '' then
        SL.Add('      "rag_note": ' + JsonEscape(Msg.RagNote) + ',');
      if Msg.RagContext <> '' then
        SL.Add('      "rag_context": ' + JsonEscape(Msg.RagContext) + ',');
      if Msg.SearchNote <> '' then
        SL.Add('      "search_note": ' + JsonEscape(Msg.SearchNote) + ',');
      if Msg.SearchContext <> '' then
        SL.Add('      "search_context": ' + JsonEscape(Msg.SearchContext) + ',');
      if Msg.SearchQuery <> '' then
        SL.Add('      "search_query": ' + JsonEscape(Msg.SearchQuery) + ',');
      SL.Add('      "text": ' + JsonEscape(Msg.Text) + ',');
      SL.Add('      "images": [');
      for J := 0 to Msg.ImageCount - 1 do
      begin
        Img := Msg.Images[J];
        SL.Add('        {');
        SL.Add('          "mime": ' + JsonEscape(Img.Mime) + ',');
        SL.Add('          "name": ' + JsonEscape(Img.Name) + ',');
        SL.Add('          "data_url": ' + JsonEscape(Img.DataURL));
        if J < Msg.ImageCount - 1 then
          SL.Add('        },')
        else
          SL.Add('        }');
      end;
      SL.Add('      ],');
      SL.Add('      "files": [');
      for J := 0 to Msg.FileCount - 1 do
      begin
        FileItem := Msg.Files[J];
        SL.Add('        {');
        SL.Add('          "name": ' + JsonEscape(FileItem.Name) + ',');
        SL.Add('          "ext": ' + JsonEscape(FileItem.Ext) + ',');
        SL.Add('          "lang": ' + JsonEscape(FileItem.Lang) + ',');
        SL.Add('          "size": ' + IntToStr(FileItem.SizeBytes) + ',');
        if FileItem.Truncated then
          SL.Add('          "truncated": true,')
        else
          SL.Add('          "truncated": false,');
        SL.Add('          "content": ' + JsonEscape(FileItem.Content));
        if J < Msg.FileCount - 1 then
          SL.Add('        },')
        else
          SL.Add('        }');
      end;
      SL.Add('      ]');
      if I < ASession.MessageCount - 1 then
        SL.Add('    },')
      else
        SL.Add('    }');
    end;
    SL.Add('  ]');
    SL.Add('}');
    SL.LineBreak := #10;
    Result := SL.Text;
  finally
    SL.Free;
  end;
end;

function SaveSession(ASession: TChatSession): Boolean;
var
  FS: TFileStream;
  Data, Tmp: string;
begin
  Result := False;
  if (ASession = nil) or (ASession.Id = '') then
    Exit;
  if not EnsureDataDirs then
    Exit;
  try
    ASession.UpdatedAt := IsoNow;
    Data := SerializeSession(ASession);
    Tmp := SessionFilePath(ASession.Id) + '.tmp';
    FS := TFileStream.Create(Tmp, fmCreate);
    try
      if Length(Data) > 0 then
        FS.WriteBuffer(Data[1], Length(Data));
    finally
      FS.Free;
    end;
    if FileExists(SessionFilePath(ASession.Id)) then
      DeleteFile(SessionFilePath(ASession.Id));
    Result := RenameFile(Tmp, SessionFilePath(ASession.Id));
  except
    Result := False;
  end;
end;

function ListSessionFiles: TStringArray;
var
  SR: TSearchRec;
  Files: TStringArray;
  Times: array of TDateTime;
  N, I, J: Integer;
  T: TDateTime;
  S: string;
begin
  SetLength(Files, 0);
  SetLength(Times, 0);
  N := 0;
  if DirectoryExists(SessionsDir) then
  begin
    if FindFirst(IncludeTrailingPathDelimiter(SessionsDir) + '*.json', faAnyFile, SR) = 0 then
    begin
      repeat
        if (SR.Attr and faDirectory) = 0 then
        begin
          SetLength(Files, N + 1);
          SetLength(Times, N + 1);
          Files[N] := SR.Name;
          Times[N] := SR.TimeStamp;
          Inc(N);
        end;
      until FindNext(SR) <> 0;
      FindClose(SR);
    end;
  end;
  // insertion sort: newest first
  for I := 1 to N - 1 do
  begin
    S := Files[I];
    T := Times[I];
    J := I - 1;
    while (J >= 0) and (Times[J] < T) do
    begin
      Files[J + 1] := Files[J];
      Times[J + 1] := Times[J];
      Dec(J);
    end;
    Files[J + 1] := S;
    Times[J + 1] := T;
  end;
  Result := Files;
end;

procedure DeleteSessionFile(const AId: string);
var
  F: string;
begin
  F := SessionFilePath(AId);
  if FileExists(F) then
    DeleteFile(F);
end;

function FindSession(ASessions: TList; const AId: string): TChatSession;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to ASessions.Count - 1 do
    if TChatSession(ASessions[I]).Id = AId then
      Exit(TChatSession(ASessions[I]));
end;

function LoadAllSessions(ASessions: TList): Integer;
var
  Files: TStringArray;
  I: Integer;
  S: TChatSession;
begin
  Result := 0;
  Files := ListSessionFiles;
  for I := 0 to High(Files) do
  begin
    S := LoadSession(IncludeTrailingPathDelimiter(SessionsDir) + Files[I]);
    if S <> nil then
    begin
      ASessions.Add(S);
      Inc(Result);
    end;
  end;
end;

end.