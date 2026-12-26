unit ZAgentChat.Search;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }

{ ZSearch Studio bridge:
    - decides whether a chat turn needs live web search (LLM planner with
      deterministic heuristic fallback);
    - runs ZSearch Studio's native CLI in a worker thread, aggregates and
      deduplicates results from multiple self-hosted search plugins;
    - turns the result list into numbered citations + a context block that is
      injected into the latest user turn before the streaming answer starts.
  Pure logic + worker thread; no LCL controls, safe for GUI and scripts. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, ZAgentChat.Types;

type
  TSearchMode = (smAuto, smAlways, smOff);

  TSearchSource = record
    Title: string;
    Url: string;
    Engine: string;
    Snippet: string;
    ResultType: string;
    ResultTypeLabel: string;
    Size: string;
    Magnet: string;
    Score: Double;
  end;
  TSearchSourceArray = array of TSearchSource;

  TSearchPlan = record
    NeedSearch: Boolean;
    Queries: TStringArray;
    Engines: TStringArray;
    Reason: string;
  end;

  TSearchOutcome = record
    Ok: Boolean;
    Skipped: Boolean;
    Error: string;
    Query: string;
    Note: string;
    Context: string;
    Rationale: string;
    Planner: string;
    Queries: TStringArray;
    Engines: TStringArray;
    Sources: TSearchSourceArray;
    ElapsedMs: Int64;
  end;

  TSearchJobThread = class;

  TSearchDoneEvent = procedure(AJob: TSearchJobThread) of object;

  TSearchJobThread = class(TThread)
  private
    FCancelled: Boolean;
    procedure RunJob;
  public
    BaseURL: string;
    ApiKey: string;
    Model: string;
    Mode: string;
    ExePath: string;
    EnginesOverride: string;
    Question: string;
    HistoryHint: string;
    TimeoutSec: Integer;
    Outcome: TSearchOutcome;
    OnDone: TSearchDoneEvent;
    constructor Create(const ABaseURL, AApiKey, AModel, AMode, AExePath,
      AEnginesOverride, AQuestion, AHistoryHint: string; ATimeoutSec: Integer;
      AOnDone: TSearchDoneEvent);
    procedure Execute; override;
    procedure SyncDone;
    procedure RequestCancel;
    property Cancelled: Boolean read FCancelled;
  end;

{ Mode helpers }
function SearchModeFromStr(const S: string): TSearchMode;
function SearchModeToStr(AMode: TSearchMode): string;
function SearchModeLabel(AMode: TSearchMode): string;
function SearchModeChipText(AMode: TSearchMode): string;
function SearchNextMode(AMode: TSearchMode): TSearchMode;

{ Plan helpers }
function SearchKnownEngine(const AName: string): Boolean;
function SearchHeuristicShouldSearch(const AQuestion: string): Boolean;
function SearchDefaultEngines(const AQuestion: string): TStringArray;
function SearchHeuristicPlan(const AQuestion, AEnginesOverride: string;
  AForce: Boolean): TSearchPlan;
function ParseSearchPlanJSON(const AText, ADefaultQuery: string;
  out APlan: TSearchPlan): Boolean;
function PlanSearchWithLLM(const ABaseURL, AApiKey, AModel, AQuestion,
  AHistoryHint: string; ATimeoutSec: Integer; out APlan: TSearchPlan;
  out AError: string): Boolean;

{ zWiki-LF local knowledge source bridge }
function WikiBaseFromEnv: string;
function WikiProbe(const ABase: string; out AInfo: string): Boolean;
function SearchWikiDirect(const ABase, AQuery: string; ALimit: Integer;
  out AItems: TSearchSourceArray; out AError: string): Boolean;

{ ZSearch discovery / execution / context }
function LocateZSearchExe(const AConfigured: string): string;
function RunZSearchCli(const AExePath, AQuery, AEnginesCsv, AOutJson: string;
  ATimeoutMs: Integer; var ACancelled: Boolean; out AItems: TSearchSourceArray;
  out AError: string): Boolean;
function BuildSearchContext(const AOutcome: TSearchOutcome;
  AMaxSources: Integer = 6): string;
function LaunchZSearchStudio(const AExePath, AQuery: string): Boolean;

implementation

uses
  Math, Windows, Registry, ShellApi, Process, fpjson, jsonparser, fphttpclient,
  ZAgentChat.Api;


const
  KnownEngineCount = 14;
  KnownEngines: array[0..KnownEngineCount - 1] of string = (
    'bing', 'baidu', 'so360', 'quark', 'duckduckgo', 'github', 'arxiv',
    'hackernews', 'stackoverflow', 'limetorrents', 'magnet_meta',
    'baidu_image', 'bing_image', 'baidu_shitu'
  );

  PlannerSystemPrompt =
    '你是 ZSearch Studio 的联网搜索规划器。只输出一个 JSON 对象，不要输出 markdown 代码块或解释。' + #10 +
    '判断用户当前问题是否需要联网搜索（实时信息、外部资料、下载资源、网站/文件/论文等）。' + #10 +
    '可用搜索引擎只能从以下 id 中选择：bing(必应), baidu(百度), so360(360搜索), quark(夸克), ' +
    'duckduckgo, github, arxiv, hackernews, stackoverflow, limetorrents, magnet_meta, ' +
    'baidu_image, bing_image, baidu_shitu。' + #10 +
    '普通闲聊、纯写作、纯代码解释且不依赖外部事实时 need_search=false。' + #10 +
    '需要搜索时给出 1-3 条不同角度的检索式 queries 和 3-6 个 engines。' + #10 +
    '输出示例：{"need_search":true,"queries":["开源 AI 搜索工具","open source AI search engine"],' +
    '"engines":["bing","baidu","github"],"reason":"需要查找最新开源项目"}' ;

function ReadEnvUtf8(const AName: string): string;
var
  Buf: array[0..1023] of WideChar;
  N: DWORD;
  W: WideString;
begin
  Result := '';
  FillChar(Buf, SizeOf(Buf), 0);
  N := GetEnvironmentVariableW(PWideChar(WideString(AName)), @Buf[0], Length(Buf));
  if (N > 0) and (N < DWORD(Length(Buf))) then
  begin
    SetLength(W, N);
    Move(Buf[0], W[1], N * SizeOf(WideChar));
    Result := UTF8Encode(W);
  end;
end;

function TrimQuotes(const S: string): string;
begin
  Result := Trim(S);
  if (Length(Result) >= 2) and (Result[1] = '"') and (Result[Length(Result)] = '"') then
    Result := Copy(Result, 2, Length(Result) - 2);
end;

function JsonObjStr(AObj: TJSONObject; const AKey: string;
  const ADefault: string = ''): string;
var
  D: TJSONData;
begin
  Result := ADefault;
  if AObj = nil then Exit;
  D := AObj.Find(AKey);
  if (D = nil) or (D.JSONType <> jtString) then Exit;
  try
    Result := UTF8Encode(D.AsString);
  except
    Result := ADefault;
  end;
end;

function JsonObjBool(AObj: TJSONObject; const AKey: string; ADefault: Boolean = False): Boolean;
var
  D: TJSONData;
begin
  Result := ADefault;
  if AObj = nil then Exit;
  D := AObj.Find(AKey);
  if (D = nil) or (D.JSONType <> jtBoolean) then Exit;
  try
    Result := D.AsBoolean;
  except
    Result := ADefault;
  end;
end;

function JsonObjNum(AObj: TJSONObject; const AKey: string; ADefault: Double = 0): Double;
var
  D: TJSONData;
begin
  Result := ADefault;
  if AObj = nil then Exit;
  D := AObj.Find(AKey);
  if (D = nil) or (D.JSONType <> jtNumber) then Exit;
  try
    Result := D.AsFloat;
  except
    Result := ADefault;
  end;
end;

{ --------------------------------------------------------------------------- }
{ Mode helpers                                                                }
{ --------------------------------------------------------------------------- }

function SearchModeFromStr(const S: string): TSearchMode;
begin
  if LowerCase(Trim(S)) = 'always' then
    Result := smAlways
  else if LowerCase(Trim(S)) = 'off' then
    Result := smOff
  else
    Result := smAuto;
end;

function SearchModeToStr(AMode: TSearchMode): string;
begin
  case AMode of
    smAlways: Result := 'always';
    smOff: Result := 'off';
  else
    Result := 'auto';
  end;
end;

function SearchModeLabel(AMode: TSearchMode): string;
begin
  case AMode of
    smAlways: Result := '总是联网';
    smOff: Result := '关闭联网';
  else
    Result := '自动判断';
  end;
end;

function SearchModeChipText(AMode: TSearchMode): string;
begin
  case AMode of
    smAlways: Result := '联网·总是';
    smOff: Result := '联网·关闭';
  else
    Result := '联网·自动';
  end;
end;

function SearchNextMode(AMode: TSearchMode): TSearchMode;
begin
  case AMode of
    smAuto: Result := smAlways;
    smAlways: Result := smOff;
  else
    Result := smAuto;
  end;
end;

{ --------------------------------------------------------------------------- }
{ Engine / plan helpers                                                       }
{ --------------------------------------------------------------------------- }

function SearchKnownEngine(const AName: string): Boolean;
var
  I: Integer;
  S: string;
begin
  Result := False;
  S := LowerCase(Trim(AName));
  for I := 0 to KnownEngineCount - 1 do
    if KnownEngines[I] = S then
      Exit(True);
end;

function SplitCsv(const S: string): TStringArray;
var
  SL: TStringList;
  I: Integer;
begin
  SetLength(Result, 0);
  SL := TStringList.Create;
  try
    SL.StrictDelimiter := True;
    SL.Delimiter := ',';
    SL.DelimitedText := S;
    for I := 0 to SL.Count - 1 do
      if Trim(SL[I]) <> '' then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Trim(SL[I]);
      end;
  finally
    SL.Free;
  end;
end;

procedure AddEngineUnique(var AList: TStringArray; const AName: string; AMax: Integer);
var
  I: Integer;
  E: string;
begin
  E := LowerCase(Trim(AName));
  if (E = '') or (not SearchKnownEngine(E)) then Exit;
  for I := 0 to High(AList) do
    if AList[I] = E then Exit;
  if Length(AList) >= AMax then Exit;
  SetLength(AList, Length(AList) + 1);
  AList[High(AList)] := E;
end;

function CleanQueryText(const S: string): string;
var
  I: Integer;
  Ch: Char;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if (Ch = #13) or (Ch = #10) or (Ch = #9) then
      Result := Result + ' '
    else if Ord(Ch) >= 32 then
      Result := Result + Ch;
  end;
  Result := CollapseWhitespace(Result);
  if Utf8Length(Result) > 140 then
    Result := Utf8Copy(Result, 0, 140);
end;

function ContainsAny(const AText: string; const ANeedles: array of string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := Low(ANeedles) to High(ANeedles) do
    if Pos(ANeedles[I], AText) > 0 then
      Exit(True);
end;

function SearchHeuristicShouldSearch(const AQuestion: string): Boolean;
var
  Q: string;
begin
  Result := False;
  Q := LowerCase(Trim(AQuestion));
  if Q = '' then Exit;
  if ContainsAny(Q, ['http://', 'https://', '.com', '.org', '.net', '.cn', '.io',
    'www.', '官网', '网址', '链接', '网站']) then Exit(True);
  if ContainsAny(Q, ['搜索', '搜一下', '搜下', '搜搜', '查一下', '查一查', '查查',
    '联网', '上网搜', '百度', '谷歌', 'google', 'bing', '必应', '最新', '今天',
    '最近', '现在', '实时', '当前', '价格', '多少钱', '汇率', '天气', '新闻',
    '发布', '更新', '版本', '下载', '种子', '磁力', 'torrent', 'magnet', '4k',
    '电影', '资源', 'github', '论文', 'arxiv', '文献', '招聘', '评测', '评价',
    'latest', 'news', 'price', 'weather', 'download', 'release', 'who is',
    'what is', '哪一年', '哪年', '什么时候', '几点', '是谁', '在哪里']) then Exit(True);
end;

function SearchDefaultEngines(const AQuestion: string): TStringArray;
var
  Q: string;
  IsImage, IsCode, IsPaper, IsResource, IsNews: Boolean;
begin
  SetLength(Result, 0);
  Q := LowerCase(AQuestion);
  IsImage := ContainsAny(Q, ['图片', '壁纸', '照片', '海报', '配图', 'logo', '表情包',
    'image', 'photo', 'wallpaper', 'picture', 'poster', '找图']);
  IsCode := ContainsAny(Q, ['代码', '源码', '开源', 'github', '编程', '函数', '库',
    'sdk', 'api', 'python', 'pascal', 'delphi', 'c++', 'javascript', 'typescript',
    'rust', 'golang', 'repo', 'repository']);
  IsPaper := ContainsAny(Q, ['论文', 'paper', 'arxiv', '文献', '研究', 'thesis', 'doi']);
  IsResource := ContainsAny(Q, ['磁力', '种子', 'torrent', 'magnet', '4k', '电影',
    '美剧', '番剧', '下载', '资源', '蓝光', '高清', 'remux']);
  IsNews := ContainsAny(Q, ['新闻', '资讯', ' hacker news', 'hackernews', '新品', '发布']);

  AddEngineUnique(Result, 'bing', 7);
  AddEngineUnique(Result, 'baidu', 7);
  if IsImage then
  begin
    AddEngineUnique(Result, 'bing_image', 7);
    AddEngineUnique(Result, 'baidu_image', 7);
  end;
  AddEngineUnique(Result, 'so360', 7);
  if IsCode then
  begin
    AddEngineUnique(Result, 'github', 7);
    AddEngineUnique(Result, 'stackoverflow', 7);
  end;
  if IsPaper then
  begin
    AddEngineUnique(Result, 'arxiv', 7);
    AddEngineUnique(Result, 'github', 7);
  end;
  if IsResource then
  begin
    AddEngineUnique(Result, 'limetorrents', 7);
    AddEngineUnique(Result, 'magnet_meta', 7);
  end;
  if IsNews then
    AddEngineUnique(Result, 'hackernews', 7);
  if Length(Result) < 3 then
  begin
    AddEngineUnique(Result, 'bing', 7);
    AddEngineUnique(Result, 'baidu', 7);
    AddEngineUnique(Result, 'so360', 7);
  end;
end;

function SearchHeuristicPlan(const AQuestion, AEnginesOverride: string;
  AForce: Boolean): TSearchPlan;
var
  Q: string;
  OverrideList: TStringArray;
  I: Integer;
begin
  Result := Default(TSearchPlan);
  Q := CleanQueryText(AQuestion);
  if AForce then
    Result.NeedSearch := True
  else
    Result.NeedSearch := SearchHeuristicShouldSearch(Q);
  if Q <> '' then
  begin
    SetLength(Result.Queries, 1);
    Result.Queries[0] := Q;
  end;
  OverrideList := SplitCsv(AEnginesOverride);
  if Length(OverrideList) > 0 then
  begin
    for I := 0 to High(OverrideList) do
      AddEngineUnique(Result.Engines, OverrideList[I], 14);
  end;
  if Length(Result.Engines) = 0 then
    Result.Engines := SearchDefaultEngines(Q);
  Result.Reason := '规则型判断';
end;

function ParseSearchPlanJSON(const AText, ADefaultQuery: string;
  out APlan: TSearchPlan): Boolean;
var
  S, Cleaned, Q: string;
  P1, P2, I, J: Integer;
  Root: TJSONData;
  Obj: TJSONObject;
  D: TJSONData;
  Arr: TJSONArray;
  Need: Boolean;
  Eng: string;
begin
  Result := False;
  APlan := Default(TSearchPlan);
  S := Trim(AText);
  if S = '' then Exit;
  // Strip common markdown code fences.
  if Copy(S, 1, 3) = '```' then
  begin
    P1 := Pos(#10, S);
    if P1 > 0 then S := Copy(S, P1 + 1, MaxInt);
    P2 := LastDelimiter('`', S);
    if P2 > 3 then S := Copy(S, 1, P2 - 1);
    S := Trim(S);
  end;
  P1 := Pos('{', S);
  P2 := LastDelimiter('}', S);
  if (P1 <= 0) or (P2 <= P1) then Exit;
  S := Copy(S, P1, P2 - P1 + 1);
  try
    Root := GetJSON(S);
  except
    Exit;
  end;
  try
    if (Root = nil) or (Root.JSONType <> jtObject) then Exit;
    Obj := TJSONObject(Root);
    if Obj.Find('need_search') <> nil then
      Need := JsonObjBool(Obj, 'need_search', False)
    else
      Need := JsonObjBool(Obj, 'needSearch', False);
    APlan.NeedSearch := Need;
    APlan.Reason := JsonObjStr(Obj, 'reason', '');
    D := Obj.Find('queries');
    if (D <> nil) and (D.JSONType = jtArray) then
    begin
      Arr := TJSONArray(D);
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType <> jtString then Continue;
        Q := CleanQueryText(UTF8Encode(Arr.Items[I].AsString));
        if (Q = '') then Continue;
        // skip duplicates and keep at most 3 queries
        for J := 0 to High(APlan.Queries) do
          if APlan.Queries[J] = Q then begin Q := ''; Break; end;
        if (Q = '') or (Length(APlan.Queries) >= 3) then Continue;
        SetLength(APlan.Queries, Length(APlan.Queries) + 1);
        APlan.Queries[High(APlan.Queries)] := Q;
      end;
    end;
    D := Obj.Find('engines');
    if (D <> nil) and (D.JSONType = jtArray) then
    begin
      Arr := TJSONArray(D);
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType <> jtString then Continue;
        Eng := LowerCase(Trim(UTF8Encode(Arr.Items[I].AsString)));
        AddEngineUnique(APlan.Engines, Eng, 8);
      end;
    end;
    if APlan.NeedSearch and (Length(APlan.Queries) = 0) then
    begin
      Q := CleanQueryText(ADefaultQuery);
      if Q <> '' then
      begin
        SetLength(APlan.Queries, 1);
        APlan.Queries[0] := Q;
      end;
    end;
    Result := True;
  finally
    Root.Free;
  end;
end;

function PlanSearchWithLLM(const ABaseURL, AApiKey, AModel, AQuestion,
  AHistoryHint: string; ATimeoutSec: Integer; out APlan: TSearchPlan;
  out AError: string): Boolean;
var
  S: TChatSession;
  M: TChatMessage;
  Prompt, Text: string;
begin
  Result := False;
  APlan := Default(TSearchPlan);
  AError := '';
  if Trim(AQuestion) = '' then
  begin
    AError := '问题为空';
    Exit;
  end;
  if Trim(AModel) = '' then
  begin
    AError := '未选择模型';
    Exit;
  end;
  S := TChatSession.Create;
  try
    M := S.AddMessage(crUser);
    Prompt := '当前日期：' + FormatDateTime('yyyy-mm-dd', Now) + #10 +
      '用户问题：' + AQuestion;
    if Trim(AHistoryHint) <> '' then
      Prompt := Prompt + #10 + #10 + '最近对话上下文（仅供理解指代，不要搜索这些旧问题）：' + #10 +
        Copy(AHistoryHint, 1, 1800);
    M.Text := Prompt;
    if not ChatComplete(ABaseURL, AApiKey, AModel, S, PlannerSystemPrompt, 0,
      Max(8, Min(ATimeoutSec, 40)), Text, AError) then
      Exit;
    if not ParseSearchPlanJSON(Text, AQuestion, APlan) then
    begin
      AError := '模型没有返回可解析的搜索计划';
      Exit;
    end;
    Result := True;
  finally
    S.Free;
  end;
end;

{ --------------------------------------------------------------------------- }
{ ZSearch discovery                                                           }
{ --------------------------------------------------------------------------- }

function ExeInZSearchDir(const ADir: string): string;
var
  Base, P: string;
begin
  Result := '';
  Base := TrimQuotes(ADir);
  if Base = '' then Exit;
  Base := IncludeTrailingPathDelimiter(Base);
  P := Base + 'app\zsearch.exe';
  if FileExists(P) then Exit(P);
  P := Base + 'bin\zsearch.exe';
  if FileExists(P) then Exit(P);
  P := Base + 'zsearch.exe';
  if FileExists(P) then Exit(P);
end;

function LocateZSearchExe(const AConfigured: string): string;
var
  Env, ExeDir, Local, Dir: string;
  Reg: TRegistry;
  Names: TStringList;
  I: Integer;
  Cand: array[0..9] of string;
begin
  Result := '';
  Env := TrimQuotes(ReadEnvUtf8('ZSEARCH_EXE'));
  if Env <> '' then
  begin
    if FileExists(Env) then Exit(Env);
    Result := ExeInZSearchDir(Env);
    if Result <> '' then Exit;
  end;
  if Trim(AConfigured) <> '' then
  begin
    Dir := TrimQuotes(AConfigured);
    if FileExists(Dir) then Exit(ExpandFileName(Dir));
    Result := ExeInZSearchDir(Dir);
    if Result <> '' then Exit;
  end;
  ExeDir := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  Cand[0] := ExeDir + 'zsearch\app\zsearch.exe';
  Cand[1] := ExeDir + 'zsearch\bin\zsearch.exe';
  Cand[2] := ExeDir + 'zsearch\zsearch.exe';
  Cand[3] := ExeDir + '..\ZSearch Studio\app\zsearch.exe';
  Cand[4] := ExeDir + '..\ZSearch-Studio\bin\zsearch.exe';
  Cand[5] := ExeDir + '..\..\ZSearch-Studio\bin\zsearch.exe';
  Cand[6] := ExeDir + '..\..\ZSearch Studio\app\zsearch.exe';
  Cand[7] := ExeDir + '..\..\ZSearch-Studio\bin\zsearch.exe';
  Cand[8] := ExeDir + '..\..\ZSearch-Studio\app\zsearch.exe';
  Cand[9] := ExeDir + 'zsearch.exe';
  for I := Low(Cand) to High(Cand) do
    if FileExists(Cand[I]) then Exit(ExpandFileName(Cand[I]));

  Local := ReadEnvUtf8('LOCALAPPDATA');
  if Local <> '' then
  begin
    Result := ExeInZSearchDir(Local + '\Programs\ZSearch Studio');
    if Result <> '' then Exit;
    Result := ExeInZSearchDir(Local + '\Programs\Z-AgentChat\zsearch');
    if Result <> '' then Exit;
  end;

  // Registry: explicit ZSearchStudio uninstall key, then enumerate per-user entries.
  Reg := TRegistry.Create(KEY_READ);
  Names := TStringList.Create;
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKeyReadOnly('Software\Microsoft\Windows\CurrentVersion\Uninstall\ZSearchStudio') then
    begin
      try
        if Reg.ValueExists('InstallLocation') then
        begin
          Result := ExeInZSearchDir(Reg.ReadString('InstallLocation'));
          if Result <> '' then Exit;
        end;
        if Reg.ValueExists('DisplayIcon') then
        begin
          Dir := Reg.ReadString('DisplayIcon');
          I := Pos(',', Dir);
          if I > 0 then Dir := Copy(Dir, 1, I - 1);
          Dir := TrimQuotes(Dir);
          if FileExists(Dir) then
          begin
            if Pos('zsearch.exe', LowerCase(Dir)) > 0 then Exit(Dir);
            Result := ExeInZSearchDir(ExtractFileDir(Dir));
            if Result <> '' then Exit;
          end;
        end;
      finally
        Reg.CloseKey;
      end;
    end;
    if Reg.OpenKeyReadOnly('Software\Microsoft\Windows\CurrentVersion\Uninstall') then
    begin
      Reg.GetKeyNames(Names);
      Reg.CloseKey;
      for I := 0 to Names.Count - 1 do
      begin
        Dir := 'Software\Microsoft\Windows\CurrentVersion\Uninstall\' + Names[I];
        if not Reg.OpenKeyReadOnly(Dir) then Continue;
        try
          if (Pos('ZSEARCH', UpperCase(Reg.ReadString('DisplayName'))) = 0) and
             (Names[I] <> 'ZSearchStudio') then Continue;
          if Reg.ValueExists('InstallLocation') then
          begin
            Result := ExeInZSearchDir(Reg.ReadString('InstallLocation'));
            if Result <> '' then Exit;
          end;
        finally
          Reg.CloseKey;
        end;
      end;
    end;
  finally
    Reg.Free;
    Names.Free;
  end;
end;

function LaunchZSearchStudio(const AExePath, AQuery: string): Boolean;
var
  Q, Args: string;
  WArgs: WideString;
  R: HINST;
begin
  Result := False;
  if (Trim(AExePath) = '') or (not FileExists(AExePath)) then Exit;
  Q := Trim(AQuery);
  Args := '';
  if Q <> '' then
  begin
    Q := StringReplace(Q, '"', '''', [rfReplaceAll]);
    Args := '--live="' + Q + '"';
  end;
  WArgs := UTF8Decode(Args);
  R := ShellExecuteW(0, 'open', PWideChar(WideString(AExePath)),
    PWideChar(WArgs), PWideChar(WideString(ExtractFileDir(AExePath))), SW_SHOWNORMAL);
  Result := R > 32;
end;

{ --------------------------------------------------------------------------- }
{ zWiki-LF local knowledge source (auto-probed, first priority)               }
{ --------------------------------------------------------------------------- }

function WikiBaseFromEnv: string;
begin
  Result := Trim(ReadEnvUtf8('ZWIKI_URL'));
  if Result = '' then Result := 'http://127.0.0.1:8790';
  while (Length(Result) > 0) and (Result[Length(Result)] = '/') do
    Delete(Result, Length(Result), 1);
end;

function WikiUrlEncode(const S: string): string;
const
  HEX: array[0..15] of Char = '0123456789ABCDEF';
var
  I: Integer;
  B: Byte;
  C: Char;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    C := S[I];
    if C in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.', '~'] then
      Result := Result + C
    else
    begin
      B := Ord(C);
      Result := Result + '%' + HEX[B shr 4] + HEX[B and $0F];
    end;
  end;
end;

function HttpGetUtf8(const Url: string; TimeoutMs: Integer; out Body: string;
  out Err: string): Boolean;
var
  C: TFPHTTPClient;
begin
  Result := False;
  Body := '';
  Err := '';
  C := TFPHTTPClient.Create(nil);
  try
    try
      C.ConnectTimeout := Min(1500, TimeoutMs);
      C.IOTimeout := TimeoutMs;
      C.AllowRedirect := True;
      Body := C.Get(Url);
      if (C.ResponseStatusCode < 200) or (C.ResponseStatusCode >= 300) then
      begin
        Err := 'HTTP ' + IntToStr(C.ResponseStatusCode);
        Exit;
      end;
      Result := True;
    except
      on E: Exception do
      begin
        Err := E.Message;
        Result := False;
      end;
    end;
  finally
    C.Free;
  end;
end;

function WikiProbe(const ABase: string; out AInfo: string): Boolean;
var
  Body, Err, Ver: string;
  Root, Data: TJSONObject;
  D: TJSONData;
  Pages, Docs: Integer;
begin
  Result := False;
  AInfo := '';
  if Trim(ABase) = '' then Exit;
  if not HttpGetUtf8(ABase + '/api/health', 1800, Body, Err) then Exit;
  D := nil;
  try
    try
      D := GetJSON(Body);
    except
      Exit;
    end;
    if (D = nil) or (D.JSONType <> jtObject) then Exit;
    Root := TJSONObject(D);
    if not JsonObjBool(Root, 'ok', False) then Exit;
    Ver := '';
    Pages := -1;
    Docs := -1;
    if Root.Find('data') <> nil then
    begin
      if Root.Find('data').JSONType <> jtObject then Exit;
      Data := TJSONObject(Root.Find('data'));
      Ver := JsonObjStr(Data, 'version', '');
      if Data.Find('pages') <> nil then
        if Data.Find('pages').JSONType = jtNumber then Pages := Data.Find('pages').AsInteger;
      if Data.Find('documents_imported') <> nil then
      begin
        if Data.Find('documents_imported').JSONType = jtNumber then
          Docs := Data.Find('documents_imported').AsInteger;
      end
      else if Data.Find('documents') <> nil then
        if Data.Find('documents').JSONType = jtNumber then Docs := Data.Find('documents').AsInteger;
    end;
    AInfo := 'zWiki-LF';
    if Ver <> '' then AInfo := AInfo + ' v' + Ver;
    if Pages >= 0 then AInfo := AInfo + '，页面 ' + IntToStr(Pages);
    if Docs >= 0 then AInfo := AInfo + '，已导入文档 ' + IntToStr(Docs);
    Result := True;
  finally
    D.Free;
  end;
end;

function SearchWikiDirect(const ABase, AQuery: string; ALimit: Integer;
  out AItems: TSearchSourceArray; out AError: string): Boolean;
var
  Url, Body, Err, U, Slug, TagStr: string;
  D: TJSONData;
  Root, Data, Obj: TJSONObject;
  Arr, Tags: TJSONArray;
  I, N, T: Integer;
  Src: TSearchSource;
begin
  Result := False;
  SetLength(AItems, 0);
  AError := '';
  if Trim(ABase) = '' then
  begin
    AError := '未配置 Wiki 地址';
    Exit;
  end;
  if ALimit < 1 then ALimit := 6;
  Url := ABase + '/api/search?q=' + WikiUrlEncode(Trim(AQuery)) + '&limit=' + IntToStr(ALimit);
  if not HttpGetUtf8(Url, 4000, Body, Err) then
  begin
    AError := 'Wiki 不可达：' + Err;
    Exit;
  end;
  D := nil;
  try
    try
      D := GetJSON(Body);
    except
      on E: Exception do
      begin
        AError := 'Wiki 返回非 JSON：' + E.Message;
        Exit;
      end;
    end;
    if (D = nil) or (D.JSONType <> jtObject) then
    begin
      AError := 'Wiki 返回格式异常';
      Exit;
    end;
    Root := TJSONObject(D);
    if not JsonObjBool(Root, 'ok', False) then
    begin
      AError := 'Wiki 返回 ok=false';
      Exit;
    end;
    Data := Root;
    if Root.Find('data') <> nil then
      if Root.Find('data').JSONType = jtObject then
        Data := TJSONObject(Root.Find('data'));
    if (Data.Find('results') = nil) or (Data.Find('results').JSONType <> jtArray) then
    begin
      AError := 'Wiki 响应缺少 results';
      Exit;
    end;
    Arr := TJSONArray(Data.Find('results'));
    N := 0;
    for I := 0 to Arr.Count - 1 do
    begin
      if N >= ALimit then Break;
      if Arr.Items[I].JSONType <> jtObject then Continue;
      Obj := TJSONObject(Arr.Items[I]);
      U := Trim(JsonObjStr(Obj, 'url', ''));
      Slug := Trim(JsonObjStr(Obj, 'slug', ''));
      if (U <> '') and (Copy(U, 1, 4) <> 'http') then
      begin
        if Copy(U, 1, 1) <> '/' then U := '/' + U;
        U := ABase + U;
      end;
      if (U = '') and (Slug <> '') then U := ABase + '/wiki/' + Slug;
      if U = '' then Continue;
      Src := Default(TSearchSource);
      Src.Title := CollapseWhitespace(JsonObjStr(Obj, 'title', ''));
      if Src.Title = '' then Src.Title := Slug;
      if Src.Title = '' then Src.Title := U;
      Src.Url := U;
      Src.Engine := '本地 Wiki';
      Src.Snippet := CollapseWhitespace(JsonObjStr(Obj, 'snippet', ''));
      TagStr := '';
      if Obj.Find('tags') <> nil then
        if Obj.Find('tags').JSONType = jtArray then
        begin
          Tags := TJSONArray(Obj.Find('tags'));
          for T := 0 to Tags.Count - 1 do
            if Tags.Items[T].JSONType = jtString then
            begin
              if TagStr <> '' then TagStr := TagStr + ' · ';
              TagStr := TagStr + UTF8Encode(Tags.Items[T].AsString);
            end;
        end;
      if TagStr <> '' then
      begin
        if Src.Snippet <> '' then Src.Snippet := Src.Snippet + '  '
        else Src.Snippet := '';
        Src.Snippet := Src.Snippet + '标签：' + TagStr;
      end;
      Src.ResultType := 'document';
      Src.ResultTypeLabel := '本地 Wiki 文档';
      Src.Score := 1.0 - 0.02 * N;
      Inc(N);
      SetLength(AItems, N);
      AItems[N - 1] := Src;
    end;
    Result := True;
  finally
    D.Free;
  end;
end;

{ --------------------------------------------------------------------------- }
{ CLI execution                                                               }
{ --------------------------------------------------------------------------- }

function RunZSearchCli(const AExePath, AQuery, AEnginesCsv, AOutJson: string;
  ATimeoutMs: Integer; var ACancelled: Boolean; out AItems: TSearchSourceArray;
  out AError: string): Boolean;
var
  P: TProcess;
  T0: QWord;
  ExitCode: Integer;
  FS: TFileStream;
  Root: TJSONData;
  Obj: TJSONObject;
  Arr: TJSONArray;
  ItemObj: TJSONObject;
  I: Integer;
  Src: TSearchSource;
  Matched: Boolean;
  Snippet, Url: string;
begin
  Result := False;
  SetLength(AItems, 0);
  AError := '';
  if not FileExists(AExePath) then
  begin
    AError := '找不到 zsearch.exe';
    Exit;
  end;
  try
    if FileExists(AOutJson) then SysUtils.DeleteFile(AOutJson);
  except
  end;
  P := TProcess.Create(nil);
  try
    P.Executable := AExePath;
    P.CurrentDirectory := ExtractFileDir(AExePath);
    P.Parameters.Add('--cli');
    P.Parameters.Add('--query=' + AQuery);
    P.Parameters.Add('--out=' + AOutJson);
    P.Parameters.Add('--provider=off');
    P.Parameters.Add('--manual');
    P.Parameters.Add('--fetch-topn=1');
    P.Parameters.Add('--max-per-engine=4');
    P.Parameters.Add('--min-score=0.05');
    P.Parameters.Add('--timeout=10');
    P.Parameters.Add('--no-ai-filter');
    P.Parameters.Add('--no-feedback');
    if Trim(AEnginesCsv) <> '' then
      P.Parameters.Add('--engines=' + AEnginesCsv);
    P.Options := [poNoConsole];
    try
      P.Execute;
    except
      on E: Exception do
      begin
        AError := '无法启动 ZSearch：' + E.Message;
        Exit;
      end;
    end;
    T0 := GetTickCount64;
    while P.Running do
    begin
      if ACancelled then
      begin
        try
          P.Terminate(0);
        except
        end;
        AError := '已取消';
        Exit;
      end;
      if GetTickCount64 - T0 > QWord(Max(5000, ATimeoutMs)) then
      begin
        try
          P.Terminate(0);
        except
        end;
        AError := '搜索超时';
        Exit;
      end;
      Sleep(60);
    end;
    ExitCode := P.ExitStatus;
    if ExitCode <> 0 then
    begin
      AError := 'ZSearch 退出码 ' + IntToStr(ExitCode);
      Exit;
    end;
  finally
    P.Free;
  end;

  if not FileExists(AOutJson) then
  begin
    AError := 'ZSearch 没有写出结果文件';
    Exit;
  end;
  Root := nil;
  FS := TFileStream.Create(AOutJson, fmOpenRead or fmShareDenyNone);
  try
    try
      Root := GetJSON(FS);
    except
      Root := nil;
    end;
  finally
    FS.Free;
  end;
  try
    try
      if (Root = nil) or (Root.JSONType <> jtObject) then
      begin
        AError := 'ZSearch 结果不是有效 JSON';
        Exit;
      end;
      Obj := TJSONObject(Root);
      if not JsonObjBool(Obj, 'ok', False) then
      begin
        AError := JsonObjStr(Obj, 'error', '搜索失败');
        if AError = '' then AError := '搜索失败';
        Exit;
      end;
      Arr := Obj.Get('items', TJSONArray(nil));
      if Arr = nil then
        Exit(True);
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType <> jtObject then Continue;
        ItemObj := TJSONObject(Arr.Items[I]);
        Matched := JsonObjBool(ItemObj, 'matched', True);
        if not Matched then Continue;
        Url := Trim(JsonObjStr(ItemObj, 'url', ''));
        if Url = '' then Continue;
        Src := Default(TSearchSource);
        Src.Title := CollapseWhitespace(JsonObjStr(ItemObj, 'title', ''));
        if Src.Title = '' then Src.Title := Url;
        Src.Url := Url;
        Src.Engine := JsonObjStr(ItemObj, 'engine', '');
        Snippet := JsonObjStr(ItemObj, 'snippet', '');
        if Trim(Snippet) = '' then
          Snippet := JsonObjStr(ItemObj, 'excerpt', '');
        if Trim(Snippet) = '' then
          Snippet := JsonObjStr(ItemObj, 'page_title', '');
        Src.Snippet := CollapseWhitespace(Snippet);
        Src.ResultType := JsonObjStr(ItemObj, 'result_type', '');
        Src.ResultTypeLabel := JsonObjStr(ItemObj, 'result_type_label', '');
        if Src.ResultTypeLabel = '' then Src.ResultTypeLabel := '网页';
        Src.Size := JsonObjStr(ItemObj, 'size', '');
        Src.Magnet := JsonObjStr(ItemObj, 'magnet', '');
        Src.Score := JsonObjNum(ItemObj, 'score', 0);
        SetLength(AItems, Length(AItems) + 1);
        AItems[High(AItems)] := Src;
      end;
      Result := True;
    except
      on E: Exception do
      begin
        AError := '解析结果失败：' + E.Message;
        Result := False;
      end;
    end;
  finally
    Root.Free;
    try
      if FileExists(AOutJson) then SysUtils.DeleteFile(AOutJson);
    except
    end;
  end;
end;

function BuildSearchContext(const AOutcome: TSearchOutcome;
  AMaxSources: Integer): string;
var
  I, N, WikiN: Integer;
  S: TSearchSource;
  Lines: TStringList;
  Snippet: string;
begin
  Result := '';
  Lines := TStringList.Create;
  try
    N := Length(AOutcome.Sources);
    WikiN := 0;
    for I := 0 to High(AOutcome.Sources) do
      if (AOutcome.Sources[I].Engine = '本地 Wiki') or
         (AOutcome.Sources[I].ResultTypeLabel = '本地 Wiki 文档') then
        Inc(WikiN);
    if AMaxSources > 0 then
      N := Min(N, AMaxSources);
    if N = 0 then Exit('');
    if WikiN > 0 then
    begin
      if WikiN >= Length(AOutcome.Sources) then
        Lines.Add('【本机 zWiki-LF 知识库检索结果 · 共 ' + IntToStr(N) + ' 条】')
      else
        Lines.Add('【本机 zWiki-LF 知识库 + 联网搜索结果 · ZSearch Studio 聚合 · 共 ' + IntToStr(N) + ' 条】');
    end
    else
      Lines.Add('【联网搜索结果 · ZSearch Studio 多引擎聚合 · 共 ' + IntToStr(N) + ' 条】');
    for I := 0 to N - 1 do
    begin
      S := AOutcome.Sources[I];
      Lines.Add('[' + IntToStr(I + 1) + '] ' + S.Title);
      Lines.Add('    来源：' + S.Engine + ' · ' + S.ResultTypeLabel);
      Lines.Add('    链接：' + S.Url);
      if S.Size <> '' then
        Lines.Add('    大小：' + S.Size);
      if S.Magnet <> '' then
        Lines.Add('    磁力：' + S.Magnet);
      Snippet := S.Snippet;
      if Utf8Length(Snippet) > 420 then
        Snippet := Utf8Copy(Snippet, 0, 420) + '…';
      if Snippet <> '' then
        Lines.Add('    摘要：' + Snippet);
    end;
    Lines.Add('');
    if (WikiN > 0) and (WikiN >= Length(AOutcome.Sources)) then
      Lines.Add('请优先依据以上本机知识库资料回答用户问题；引用这些资料时在相关句末标注对应编号（如 [1]）。' +
        '若结果与问题无关或明显不足，请明确说明，不要编造。')
    else
      Lines.Add('请优先依据以上搜索结果回答用户问题；引用这些资料时在相关句末标注对应编号（如 [1]）。' +
        '若结果与问题无关或明显不足，请明确说明，不要编造。');
    Result := Lines.Text;
  finally
    Lines.Free;
  end;
end;

{ --------------------------------------------------------------------------- }
{ Worker thread                                                               }
{ --------------------------------------------------------------------------- }

constructor TSearchJobThread.Create(const ABaseURL, AApiKey, AModel, AMode,
  AExePath, AEnginesOverride, AQuestion, AHistoryHint: string;
  ATimeoutSec: Integer; AOnDone: TSearchDoneEvent);
begin
  inherited Create(True);
  FreeOnTerminate := True;
  BaseURL := ABaseURL;
  ApiKey := AApiKey;
  Model := AModel;
  Mode := AMode;
  ExePath := AExePath;
  EnginesOverride := AEnginesOverride;
  Question := AQuestion;
  HistoryHint := AHistoryHint;
  TimeoutSec := ATimeoutSec;
  OnDone := AOnDone;
  FCancelled := False;
  Outcome := Default(TSearchOutcome);
end;

procedure TSearchJobThread.RequestCancel;
begin
  FCancelled := True;
end;

procedure TSearchJobThread.SyncDone;
begin
  if Assigned(OnDone) then
    OnDone(Self);
end;

procedure TSearchJobThread.RunJob;
var
  M: TSearchMode;
  Plan, FallbackPlan: TSearchPlan;
  LLMError, EnginesCsv, ErrText, Query, OutJson: string;
  UseLLM: Boolean;
  I, QIdx, MaxQ, N: Integer;
  QueryList: TStringArray;
  Items, Accumulated, WikiItems: TSearchSourceArray;
  T0: QWord;
  PerTimeoutMs: Integer;
  WikiCode, WikiInfo, WikiErr: string;
  WikiOnline: Boolean;
  WikiCount, WebCount: Integer;

  function HasUrl(const AUrl: string): Boolean;
  var
    J: Integer;
  begin
    for J := 0 to High(Accumulated) do
      if SameText(Accumulated[J].Url, AUrl) then Exit(True);
    Result := False;
  end;

  procedure AddSources(const ASrc: TSearchSourceArray);
  var
    J: Integer;
  begin
    for J := 0 to High(ASrc) do
    begin
      if HasUrl(ASrc[J].Url) then Continue;
      if Length(Accumulated) >= 10 then Break;
      SetLength(Accumulated, Length(Accumulated) + 1);
      Accumulated[High(Accumulated)] := ASrc[J];
    end;
  end;

begin
  T0 := GetTickCount64;
  Outcome := Default(TSearchOutcome);
  Outcome.Query := Question;
  M := SearchModeFromStr(Mode);
  if M = smOff then
  begin
    Outcome.Ok := True;
    Outcome.Skipped := True;
    Exit;
  end;
  if FCancelled then
  begin
    Outcome.Error := '已取消';
    Exit;
  end;

  Plan := Default(TSearchPlan);
  UseLLM := False;
  LLMError := '';
  if (Trim(Model) <> '') and (not FCancelled) then
    UseLLM := PlanSearchWithLLM(BaseURL, ApiKey, Model, Question, HistoryHint,
      TimeoutSec, Plan, LLMError);
  if UseLLM then
  begin
    Outcome.Planner := 'LLM 决策';
    if M = smAlways then
    begin
      if not Plan.NeedSearch then
      begin
        Plan := SearchHeuristicPlan(Question, EnginesOverride, True);
        Plan.Reason := '总是联网：规则补全检索式';
      end;
    end;
  end
  else
  begin
    FallbackPlan := SearchHeuristicPlan(Question, EnginesOverride, M = smAlways);
    if LLMError <> '' then
      FallbackPlan.Reason := '规则兜底（模型规划未完成：' + LLMError + '）';
    Plan := FallbackPlan;
    Outcome.Planner := '规则兜底';
  end;
  if M = smAlways then
    Plan.NeedSearch := True;
  Outcome.Rationale := Plan.Reason;

  if not Plan.NeedSearch then
  begin
    Outcome.Ok := True;
    Outcome.Skipped := True;
    Exit;
  end;
  Outcome.Queries := Plan.Queries;

  // Engine override from settings always wins when it contains valid engines.
  if Trim(EnginesOverride) <> '' then
  begin
    QueryList := SplitCsv(EnginesOverride);
    Plan.Engines := nil;
    for I := 0 to High(QueryList) do
      AddEngineUnique(Plan.Engines, QueryList[I], 14);
  end;
  if Length(Plan.Engines) = 0 then
    Plan.Engines := SearchDefaultEngines(Question);
  Outcome.Engines := Plan.Engines;

  { Local zWiki-LF knowledge source: auto-probe and query first. Even when
    ZSearch Studio is missing, an online Wiki alone can satisfy the turn. }
  SetLength(Accumulated, 0);
  WikiCode := WikiBaseFromEnv;
  WikiOnline := WikiProbe(WikiCode, WikiInfo);
  if WikiOnline and (Length(Plan.Queries) > 0) then
  begin
    MaxQ := Min(Length(Plan.Queries), 2);
    for I := 0 to MaxQ - 1 do
    begin
      if FCancelled then
      begin
        Outcome.Error := '已取消';
        Exit;
      end;
      if SearchWikiDirect(WikiCode, Plan.Queries[I], 6, WikiItems, WikiErr) then
        AddSources(WikiItems);
    end;
    if Length(Accumulated) > 0 then
      Outcome.Rationale := Outcome.Rationale + '；本机 zWiki-LF 在线（' + WikiInfo + '），优先检索本地知识库';
  end;

  if Trim(ExePath) = '' then
  begin
    if Length(Accumulated) > 0 then
    begin
      Outcome.Ok := True;
      Outcome.Sources := Accumulated;
      N := Min(Length(Accumulated), 6);
      Outcome.Note := '本机 zWiki-LF 知识检索 · ' + IntToStr(N) + ' 条来源';
      Outcome.Context := BuildSearchContext(Outcome, 6);
      Outcome.ElapsedMs := GetTickCount64 - T0;
      Exit;
    end;
    if WikiOnline then
      Outcome.Error := '未找到 ZSearch Studio；本机 zWiki-LF 在线但没有命中相关页面'
    else
      Outcome.Error := '未找到 ZSearch Studio，本机 zWiki-LF 也未在线';
    Exit;
  end;
  if (Length(Plan.Queries) = 0) or (Length(Plan.Engines) = 0) then
  begin
    if Length(Accumulated) > 0 then
    begin
      Outcome.Ok := True;
      Outcome.Sources := Accumulated;
      N := Min(Length(Accumulated), 6);
      Outcome.Note := '本机 zWiki-LF 知识检索 · ' + IntToStr(N) + ' 条来源';
      Outcome.Context := BuildSearchContext(Outcome, 6);
      Outcome.ElapsedMs := GetTickCount64 - T0;
      Exit;
    end;
    Outcome.Error := '没有可执行的检索式或搜索引擎';
    Exit;
  end;

  EnginesCsv := '';
  for I := 0 to High(Plan.Engines) do
  begin
    if EnginesCsv <> '' then EnginesCsv := EnginesCsv + ',';
    EnginesCsv := EnginesCsv + Plan.Engines[I];
  end;

  MaxQ := Min(Length(Plan.Queries), 2);
  PerTimeoutMs := Max(15000, (TimeoutSec * 1000) div Max(1, MaxQ));
  ErrText := '';
  for QIdx := 0 to MaxQ - 1 do
  begin
    if FCancelled then
    begin
      Outcome.Error := '已取消';
      Exit;
    end;
    Query := Plan.Queries[QIdx];
    OutJson := IncludeTrailingPathDelimiter(GetTempDir) + 'zsearch_chat_' +
      IntToStr(GetCurrentProcessId) + '_' + IntToStr(QIdx) + '_' +
      IntToStr(GetTickCount64) + '.json';
    Items := nil;
    if RunZSearchCli(ExePath, Query, EnginesCsv, OutJson, PerTimeoutMs,
      FCancelled, Items, ErrText) then
    begin
      AddSources(Items);
    end
    else if ErrText = '已取消' then
    begin
      Outcome.Error := '已取消';
      Exit;
    end;
    // If the first query already yielded enough good sources, skip follow-ups.
    if (QIdx = 0) and (Length(Accumulated) >= 4) then
      Break;
  end;

  if FCancelled then
  begin
    Outcome.Error := '已取消';
    Exit;
  end;
  if Length(Accumulated) = 0 then
  begin
    if ErrText <> '' then
      Outcome.Error := ErrText
    else
      Outcome.Error := '没有搜到可用结果';
    Exit;
  end;
  Outcome.Ok := True;
  Outcome.Sources := Accumulated;
  N := Min(Length(Accumulated), 6);
  WikiCount := 0;
  WebCount := 0;
  for I := 0 to High(Accumulated) do
    if Accumulated[I].Engine = '本地 Wiki' then Inc(WikiCount)
    else Inc(WebCount);
  if (WikiCount > 0) and (WebCount > 0) then
    Outcome.Note := '已检索本机 Wiki + 联网搜索 · ' + IntToStr(N) + ' 条来源'
  else if WikiCount > 0 then
    Outcome.Note := '本机 zWiki-LF 知识检索 · ' + IntToStr(N) + ' 条来源'
  else
    Outcome.Note := '已联网搜索 · ' + IntToStr(N) + ' 条来源';
  Outcome.Context := BuildSearchContext(Outcome, 6);
  Outcome.ElapsedMs := GetTickCount64 - T0;
end;

procedure TSearchJobThread.Execute;
var
  TStartMs: QWord;
begin
  TStartMs := GetTickCount64;
  try
    RunJob;
  except
    on E: Exception do
    begin
      Outcome.Ok := False;
      Outcome.Error := E.ClassName + ': ' + E.Message;
    end;
  end;
  if Outcome.ElapsedMs <= 0 then
    Outcome.ElapsedMs := Int64(GetTickCount64 - TStartMs);
  if not Terminated then
    Synchronize(@SyncDone);
end;

end.
