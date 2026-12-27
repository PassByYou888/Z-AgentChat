unit ZAgentChat.Rag;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }

{ Z-AgentHub RAG integration: typed status / document / search models, HTTP
  calls to the relay RAG routes, and the bundled rag_cli.py bridge for
  document ingest, listing and deletion. Background jobs keep the LCL canvas
  responsive while the relay or embedded Python converts and indexes files. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Process, fpjson, jsonparser, fphttpclient, ZAgentChat.Runtime;

type
  TRagStatus = record
    Reachable: Boolean;
    Enabled: Boolean;
    StoreDir: string;
    DocCount: Integer;
    ChunkCount: Integer;
    VectorCount: Integer;
    EmbeddingMode: string;
    EmbeddingModel: string;
    EmbeddingBase: string;
    EmbeddingProbeOk: Boolean;
    MarkItDown: Boolean;
    ConverterDesc: string;
    TopK: Integer;
    Alpha: Double;
    Hybrid: Boolean;
    ChunkSize: Integer;
    ErrorMsg: string;
    { Z-AgentHub MCP tool bridge signal (from relay /health) }
    McpConnected: Boolean;
    McpToolCount: Integer;
  end;

  TRagDoc = record
    DocId: string;
    Title: string;
    Source: string;
    Converter: string;
    IngestedAt: string;
    Chars: Integer;
    ChunkCount: Integer;
  end;

  TRagDocs = array of TRagDoc;

  TRagHit = record
    ChunkId: string;
    DocId: string;
    Title: string;
    Source: string;
    Heading: string;
    Text: string;
    Chars: Integer;
    Score: Double;
    DenseScore: Double;
    BM25Score: Double;
  end;

  TRagHits = array of TRagHit;

  TRagSearchResult = record
    Ok: Boolean;
    Query: string;
    ErrorMsg: string;
    RetrievalMode: string;
    Degraded: string;
    EmbeddingModel: string;
    ElapsedMs: Double;
    Hits: TRagHits;
  end;

  TRagJobKind = (rjStatus, rjSearch, rjDocs, rjIngest, rjDelete);

  TRagJobThread = class;

  TRagDoneEvent = procedure(AJob: TRagJobThread) of object;

  TRagJobThread = class(TThread)
  public
    Kind: TRagJobKind;
    BaseURL: string;
    ApiKey: string;
    Query: string;
    TopK: Integer;
    Target: string;
    Paths: TRuntimePaths;
    Ok: Boolean;
    Output: string;
    ErrorMsg: string;
    Status: TRagStatus;
    Search: TRagSearchResult;
    Docs: TRagDocs;
    OnDone: TRagDoneEvent;
    constructor Create(AKind: TRagJobKind; const ABaseURL, AApiKey, AQuery, ATarget: string;
      ATopK: Integer; const APaths: TRuntimePaths; AOnDone: TRagDoneEvent);
    procedure Execute; override;
    procedure SyncDone;
  private
    procedure DoStatus;
    procedure DoSearch;
    procedure DoDocs;
    procedure DoIngest;
    procedure DoDelete;
  end;

function RagTrimSlash(const S: string): string;
function RagCliScript(const APaths: TRuntimePaths): string;
function RunRagCli(const APaths: TRuntimePaths; const AArgs: array of string;
  out AOut, AErr: string; out AExit: Integer; ATimeoutMs: Integer = 30000): Boolean;
function ParseRagStatusJSON(const AJson: string; out AStatus: TRagStatus; out AErr: string): Boolean;
function ParseRagSearchJSON(const AJson: string; out ARes: TRagSearchResult): Boolean;
function ParseRagDocsJSON(const AJson: string; out ADocs: TRagDocs; out AErr: string): Boolean;
function FetchRagStatus(const ABase, AAPIKey: string; out AStatus: TRagStatus; out AErr: string): Boolean;
function SearchRagHttp(const ABase, AAPIKey, AQuery: string; ATopK: Integer;
  out ARes: TRagSearchResult): Boolean;
function RagContextFromHits(const AHits: TRagHits; AMaxHits, AMaxChars: Integer): string;
function RagNoteFromHits(const AHits: TRagHits; AMaxHits: Integer): string;
function RagStatusSummary(const AStatus: TRagStatus): string;
function JsonQuoteStr(const S: string): string;

implementation

uses
  Math;

function RagTrimSlash(const S: string): string;
begin
  Result := Trim(S);
  while (Length(Result) > 0) and (Result[Length(Result)] = '/') do
    SetLength(Result, Length(Result) - 1);
  if Result = '' then
    Result := 'http://127.0.0.1:19100';
end;

function JsonQuoteStr(const S: string): string;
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

function RagCliScript(const APaths: TRuntimePaths): string;
begin
  Result := IncludeTrailingPathDelimiter(APaths.HubDir) + 'src' + PathDelim + 'rag_cli.py';
end;

{ --------------------------------------------------------------------------- }
{ JSON parsing helpers                                                        }
{ --------------------------------------------------------------------------- }

function JStr(AObj: TJSONObject; const AKey: string; const ADef: string = ''): string;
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

function JInt(AObj: TJSONObject; const AKey: string; ADef: Integer = 0): Integer;
var
  D: TJSONData;
begin
  Result := ADef;
  if AObj = nil then
    Exit;
  D := AObj.Find(AKey);
  if (D <> nil) and (D.JSONType = jtNumber) then
    Result := D.AsInteger;
end;

function JNum(AObj: TJSONObject; const AKey: string; ADef: Double = 0): Double;
var
  D: TJSONData;
begin
  Result := ADef;
  if AObj = nil then
    Exit;
  D := AObj.Find(AKey);
  if (D <> nil) and (D.JSONType = jtNumber) then
    Result := D.AsFloat;
end;

function JBool(AObj: TJSONObject; const AKey: string; ADef: Boolean = False): Boolean;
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

function JObj(AObj: TJSONObject; const AKey: string): TJSONObject;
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

function JArr(AObj: TJSONObject; const AKey: string): TJSONArray;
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

function ErrMessageOf(AObj: TJSONObject; const AFallback: string): string;
var
  E: TJSONObject;
  D: TJSONData;
begin
  Result := AFallback;
  if AObj = nil then
    Exit;
  D := AObj.Find('error');
  if (D <> nil) and (D.JSONType = jtString) then
  begin
    if D.AsString <> '' then
      Result := D.AsString;
    Exit;
  end;
  E := JObj(AObj, 'error');
  if E <> nil then
  begin
    if JStr(E, 'message') <> '' then
      Result := JStr(E, 'message')
    else if JStr(E, 'detail') <> '' then
      Result := JStr(E, 'detail');
  end
  else if JStr(AObj, 'detail') <> '' then
    Result := JStr(AObj, 'detail')
  else if JStr(AObj, 'message') <> '' then
    Result := JStr(AObj, 'message');
end;

function ParseRagStatusJSON(const AJson: string; out AStatus: TRagStatus; out AErr: string): Boolean;
var
  Data: TJSONData;
  Root, Stats, Emb, Probe, Conv, MD: TJSONObject;
begin
  AStatus := Default(TRagStatus);
  AErr := '';
  Result := False;
  Data := nil;
  try
    try
      Data := GetJSON(AJson);
    except
      on E: Exception do
      begin
        AErr := 'RAG 状态返回无法解析：' + E.Message;
        Exit;
      end;
    end;
    if (Data = nil) or (Data.JSONType <> jtObject) then
    begin
      AErr := 'RAG 状态返回格式不正确';
      Exit;
    end;
    Root := TJSONObject(Data);
    AStatus.Reachable := True;
    AStatus.Enabled := JBool(Root, 'enabled', False);
    AStatus.StoreDir := JStr(Root, 'store_dir');
    AStatus.TopK := JInt(Root, 'top_k', 5);
    AStatus.Alpha := JNum(Root, 'alpha', 0.65);
    AStatus.Hybrid := JBool(Root, 'hybrid', True);
    AStatus.ChunkSize := JInt(Root, 'chunk_size', 800);
    Stats := JObj(Root, 'stats');
    AStatus.DocCount := JInt(Stats, 'documents', 0);
    AStatus.ChunkCount := JInt(Stats, 'chunks', 0);
    AStatus.VectorCount := JInt(Stats, 'vectors', 0);
    AStatus.EmbeddingMode := JStr(Stats, 'embedding_mode');
    AStatus.EmbeddingModel := JStr(Stats, 'embedding_model');
    Emb := JObj(Root, 'embedding');
    if Emb <> nil then
    begin
      AStatus.EmbeddingBase := JStr(Emb, 'base_url');
      if AStatus.EmbeddingModel = '' then
        AStatus.EmbeddingModel := JStr(Emb, 'model');
      if AStatus.EmbeddingMode = '' then
        AStatus.EmbeddingMode := JStr(Emb, 'mode');
    end;
    Probe := JObj(Root, 'embedding_probe');
    AStatus.EmbeddingProbeOk := JBool(Probe, 'ok', False);
    Conv := JObj(Root, 'converter');
    MD := JObj(Conv, 'markitdown');
    AStatus.MarkItDown := JBool(MD, 'available', False);
    if AStatus.MarkItDown then
    begin
      if JStr(MD, 'version') <> '' then
        AStatus.ConverterDesc := 'MarkItDown ' + JStr(MD, 'version')
      else
        AStatus.ConverterDesc := 'MarkItDown';
    end
    else
      AStatus.ConverterDesc := '内置转换器';
    if not AStatus.Enabled then
      AStatus.ErrorMsg := 'RAG 未启用';
    Result := True;
  finally
    Data.Free;
  end;
end;

function ParseRagSearchJSON(const AJson: string; out ARes: TRagSearchResult): Boolean;
var
  Data: TJSONData;
  Root, HitObj: TJSONObject;
  HitsArr: TJSONArray;
  I: Integer;
  D: TJSONData;
  H: TRagHit;
begin
  ARes := Default(TRagSearchResult);
  Result := False;
  Data := nil;
  try
    try
      Data := GetJSON(AJson);
    except
      on E: Exception do
      begin
        ARes.ErrorMsg := '检索结果无法解析：' + E.Message;
        Exit;
      end;
    end;
    if (Data = nil) or (Data.JSONType <> jtObject) then
    begin
      ARes.ErrorMsg := '检索结果格式不正确';
      Exit;
    end;
    Root := TJSONObject(Data);
    ARes.Ok := JBool(Root, 'ok', False);
    ARes.Query := JStr(Root, 'query');
    ARes.RetrievalMode := JStr(Root, 'retrieval_mode');
    ARes.Degraded := JStr(Root, 'degraded');
    ARes.EmbeddingModel := JStr(Root, 'embedding_model');
    ARes.ElapsedMs := JNum(Root, 'elapsed_ms', 0);
    if not ARes.Ok then
    begin
      ARes.ErrorMsg := ErrMessageOf(Root, '检索失败');
      Exit;
    end;
    HitsArr := JArr(Root, 'hits');
    if HitsArr <> nil then
    begin
      SetLength(ARes.Hits, HitsArr.Count);
      for I := 0 to HitsArr.Count - 1 do
      begin
        D := HitsArr.Items[I];
        if (D = nil) or (D.JSONType <> jtObject) then
          Continue;
        HitObj := TJSONObject(D);
        H := Default(TRagHit);
        H.ChunkId := JStr(HitObj, 'chunk_id');
        H.DocId := JStr(HitObj, 'doc_id');
        H.Title := JStr(HitObj, 'title');
        H.Source := JStr(HitObj, 'source');
        H.Heading := JStr(HitObj, 'heading');
        H.Text := JStr(HitObj, 'text');
        H.Chars := JInt(HitObj, 'chars', Length(H.Text));
        H.Score := JNum(HitObj, 'score', 0);
        H.DenseScore := JNum(HitObj, 'dense_score', 0);
        H.BM25Score := JNum(HitObj, 'bm25_score', 0);
        ARes.Hits[I] := H;
      end;
    end;
    Result := True;
  finally
    Data.Free;
  end;
end;

function ParseRagDocsJSON(const AJson: string; out ADocs: TRagDocs; out AErr: string): Boolean;
var
  Data: TJSONData;
  Root, DocObj: TJSONObject;
  Arr: TJSONArray;
  I, N: Integer;
  D: TJSONData;
  Item: TRagDoc;
begin
  SetLength(ADocs, 0);
  AErr := '';
  Result := False;
  Data := nil;
  try
    try
      Data := GetJSON(AJson);
    except
      on E: Exception do
      begin
        AErr := '文档列表返回无法解析：' + E.Message;
        Exit;
      end;
    end;
    if (Data = nil) or (Data.JSONType <> jtObject) then
    begin
      AErr := '文档列表格式不正确';
      Exit;
    end;
    Root := TJSONObject(Data);
    if not JBool(Root, 'ok', True) then
    begin
      AErr := ErrMessageOf(Root, '读取知识库文档失败');
      Exit;
    end;
    Arr := JArr(Root, 'documents');
    if Arr <> nil then
    begin
      N := 0;
      SetLength(ADocs, Arr.Count);
      for I := 0 to Arr.Count - 1 do
      begin
        D := Arr.Items[I];
        if (D = nil) or (D.JSONType <> jtObject) then
          Continue;
        DocObj := TJSONObject(D);
        Item := Default(TRagDoc);
        Item.DocId := JStr(DocObj, 'doc_id');
        Item.Title := JStr(DocObj, 'title');
        Item.Source := JStr(DocObj, 'source');
        Item.Converter := JStr(DocObj, 'converter');
        Item.IngestedAt := JStr(DocObj, 'ingested_at');
        Item.Chars := JInt(DocObj, 'chars', 0);
        Item.ChunkCount := JInt(DocObj, 'chunk_count', 0);
        ADocs[N] := Item;
        Inc(N);
      end;
      SetLength(ADocs, N);
    end;
    Result := True;
  finally
    Data.Free;
  end;
end;

{ --------------------------------------------------------------------------- }
{ HTTP                                                                        }
{ --------------------------------------------------------------------------- }

function FetchRagStatus(const ABase, AAPIKey: string; out AStatus: TRagStatus; out AErr: string): Boolean;
var
  C: TFPHTTPClient;
  Body, HBody: string;
  URL: string;
  HD: TJSONData;
  HRoot, HMcp: TJSONObject;
  HTools: TJSONArray;
begin
  AStatus := Default(TRagStatus);
  AErr := '';
  Result := False;
  URL := RagTrimSlash(ABase) + '/v1/rag/status';
  C := TFPHTTPClient.Create(nil);
  try
    C.ConnectTimeout := 4000;
    C.IOTimeout := 8000;
    C.AllowRedirect := True;
    try
      if AAPIKey <> '' then
        C.AddHeader('Authorization', 'Bearer ' + AAPIKey);
      Body := C.Get(URL);
      if (C.ResponseStatusCode < 200) or (C.ResponseStatusCode >= 300) then
      begin
        AErr := '网关返回 HTTP ' + IntToStr(C.ResponseStatusCode);
        Exit;
      end;
      Result := ParseRagStatusJSON(Body, AStatus, AErr);
      { Relay /health reports the Z-series MCP bridge + tool count; surface it in UI. }
      try
        HBody := C.Get(RagTrimSlash(ABase) + '/health');
        if (C.ResponseStatusCode >= 200) and (C.ResponseStatusCode < 300) then
        begin
          HD := GetJSON(HBody);
          try
            if HD is TJSONObject then
            begin
              HRoot := TJSONObject(HD);
              HMcp := JObj(HRoot, 'mcp');
              if HMcp <> nil then
              begin
                AStatus.McpConnected := JBool(HMcp, 'connected', False);
                HTools := JArr(HMcp, 'tool_names');
                if HTools <> nil then
                  AStatus.McpToolCount := HTools.Count;
              end;
            end;
          finally
            HD.Free;
          end;
        end;
      except
        { health shape is optional; RAG status still succeeds without it }
      end;
    except
      on E: Exception do
      begin
        AErr := '无法连接 RAG 服务：' + E.Message;
        Result := False;
      end;
    end;
  finally
    C.Free;
  end;
end;

function SearchRagHttp(const ABase, AAPIKey, AQuery: string; ATopK: Integer;
  out ARes: TRagSearchResult): Boolean;
var
  C: TFPHTTPClient;
  Req, Resp: TMemoryStream;
  ReqJson, RespJson: string;
  Code: Integer;
begin
  ARes := Default(TRagSearchResult);
  Result := False;
  if ATopK < 1 then
    ATopK := 5;
  if ATopK > 12 then
    ATopK := 12;
  ReqJson := '{"query":' + JsonQuoteStr(AQuery) + ',"top_k":' + IntToStr(ATopK) + '}';
  C := TFPHTTPClient.Create(nil);
  Req := TMemoryStream.Create;
  Resp := TMemoryStream.Create;
  try
    C.ConnectTimeout := 4000;
    C.IOTimeout := 30000;
    C.AllowRedirect := True;
    try
      if AAPIKey <> '' then
        C.AddHeader('Authorization', 'Bearer ' + AAPIKey);
      C.AddHeader('Content-Type', 'application/json');
      if Length(ReqJson) > 0 then
        Req.WriteBuffer(ReqJson[1], Length(ReqJson));
      Req.Position := 0;
      C.RequestBody := Req;
      try
        C.HTTPMethod('POST', RagTrimSlash(ABase) + '/v1/rag/search', Resp,
          [200, 400, 401, 403, 404, 409, 429, 500, 502, 503, 504]);
        Code := C.ResponseStatusCode;
      except
        on E: Exception do
        begin
          ARes.ErrorMsg := '无法连接 RAG 服务：' + E.Message;
          Exit;
        end;
      end;
      C.RequestBody := nil;
      SetLength(RespJson, Resp.Size);
      if Resp.Size > 0 then
        Move(Resp.Memory^, RespJson[1], Resp.Size);
      if Code <> 200 then
      begin
        if not ParseRagSearchJSON(RespJson, ARes) then
          ARes.ErrorMsg := '网关返回 HTTP ' + IntToStr(Code);
        Exit;
      end;
      Result := ParseRagSearchJSON(RespJson, ARes);
    except
      on E: Exception do
      begin
        ARes.ErrorMsg := '检索请求失败：' + E.Message;
        Result := False;
      end;
    end;
  finally
    Resp.Free;
    Req.Free;
    C.Free;
  end;
end;

{ --------------------------------------------------------------------------- }
{ rag_cli.py bridge                                                          }
{ --------------------------------------------------------------------------- }

function RunRagCli(const APaths: TRuntimePaths; const AArgs: array of string;
  out AOut, AErr: string; out AExit: Integer; ATimeoutMs: Integer): Boolean;
var
  P: TProcess;
  I: Integer;
  Buf: array[0..8191] of Byte;
  N: Integer;
  OutStr, ErrStr: string;
  StartTick: QWord;
  Script: string;
begin
  Result := False;
  AOut := '';
  AErr := '';
  AExit := -1;
  Script := RagCliScript(APaths);
  if (not APaths.HasPython) or (not FileExists(Script)) then
  begin
    AErr := '未找到内置 RAG 运行时';
    Exit;
  end;
  P := TProcess.Create(nil);
  try
    P.Executable := APaths.PythonExe;
    P.CurrentDirectory := APaths.HubDir;
    P.Options := [poUsePipes, poNoConsole, poStderrToOutPut];
    P.Parameters.Add('-X');
    P.Parameters.Add('utf8');
    P.Parameters.Add(Script);
    P.Parameters.Add('--config');
    P.Parameters.Add(APaths.HubConfig);
    P.Parameters.Add('--json');
    for I := 0 to High(AArgs) do
      P.Parameters.Add(AArgs[I]);
    try
      P.Execute;
    except
      on E: Exception do
      begin
        AErr := '无法启动内置 RAG 命令：' + E.Message;
        Exit;
      end;
    end;
    OutStr := '';
    StartTick := GetTickCount64;
    while P.Running do
    begin
      while P.Output.NumBytesAvailable > 0 do
      begin
        N := P.Output.Read(Buf[0], SizeOf(Buf));
        if N <= 0 then
          Break;
        SetLength(OutStr, Length(OutStr) + N);
        Move(Buf[0], OutStr[Length(OutStr) - N + 1], N);
      end;
      if (ATimeoutMs > 0) and (GetTickCount64 - StartTick > QWord(ATimeoutMs)) then
      begin
        P.Terminate(1);
        Sleep(150);
        AErr := 'RAG 命令执行超时';
        AExit := -1;
        Result := False;
        Exit;
      end;
      Sleep(10);
    end;
    repeat
      N := P.Output.Read(Buf[0], SizeOf(Buf));
      if N > 0 then
      begin
        SetLength(OutStr, Length(OutStr) + N);
        Move(Buf[0], OutStr[Length(OutStr) - N + 1], N);
      end;
    until N <= 0;
    AExit := P.ExitStatus;
    AOut := OutStr;
    AErr := '';
    Result := True;
  finally
    P.Free;
  end;
end;

{ --------------------------------------------------------------------------- }
{ Context / citations                                                         }
{ --------------------------------------------------------------------------- }

function RagContextFromHits(const AHits: TRagHits; AMaxHits, AMaxChars: Integer): string;
var
  I, Used, Take: Integer;
  T, Body, Head: string;
begin
  Result := '';
  if Length(AHits) = 0 then
    Exit;
  if AMaxHits < 1 then
    AMaxHits := 4;
  if AMaxHits > Length(AHits) then
    AMaxHits := Length(AHits);
  if AMaxChars < 800 then
    AMaxChars := 6000;
  Body := '';
  Used := 0;
  for I := 0 to AMaxHits - 1 do
  begin
    T := Trim(AHits[I].Text);
    if T = '' then
      Continue;
    Head := '[' + IntToStr(Used + 1) + '] 标题：' + AHits[I].Title + #10;
    if Trim(AHits[I].Heading) <> '' then
      Head := Head + '章节：' + AHits[I].Heading + #10;
    if Trim(AHits[I].Source) <> '' then
      Head := Head + '来源：' + AHits[I].Source + #10;
    Head := Head + '内容：' + #10;
    Take := Length(T);
    if Used > 0 then
    begin
      if Length(Body) + Length(Head) + Take + 2 > AMaxChars then
        Take := AMaxChars - Length(Body) - Length(Head) - 2;
    end
    else if Length(Head) + Take > AMaxChars then
      Take := AMaxChars - Length(Head);
    if Take < 40 then
      Break;
    if Take < Length(T) then
      T := Copy(T, 1, Take) + '…';
    if Body <> '' then
      Body := Body + #10 + #10;
    Body := Body + Head + T;
    Inc(Used);
    if Length(Body) >= AMaxChars then
      Break;
  end;
  if Used = 0 then
    Exit;
  Result := '[知识库检索结果]' + #10 +
    '以下是从本地 Z-AgentHub 知识库检索到的资料片段，请优先依据这些资料回答。' +
    '引用资料时在相关句末标注对应编号（如 [1]）；' +
    '若资料不足以回答问题，请如实说明而不是编造。' + #10 + #10 + Body;
end;

function RagNoteFromHits(const AHits: TRagHits; AMaxHits: Integer): string;
var
  I, N: Integer;
  Seen: string;
  Title: string;
begin
  Result := '';
  N := 0;
  Seen := '';
  for I := 0 to High(AHits) do
  begin
    if (AMaxHits > 0) and (N >= AMaxHits) then
      Break;
    Title := Trim(AHits[I].Title);
    if (Title = '') or (Pos('|' + Title + '|', Seen) > 0) then
      Continue;
    Seen := Seen + '|' + Title + '|';
    if N > 0 then
      Result := Result + ' · ';
    Result := Result + '《' + Title + '》';
    Inc(N);
  end;
  if N = 0 then
    Exit('');
  Result := '已参考知识库 · ' + Result;
end;

function RagStatusSummary(const AStatus: TRagStatus): string;
begin
  if not AStatus.Reachable then
    Result := '知识库状态未知'
  else if not AStatus.Enabled then
    Result := '知识库未启用'
  else
    Result := IntToStr(AStatus.DocCount) + ' 篇文档 · ' + IntToStr(AStatus.ChunkCount) + ' 个分块';
end;

{ --------------------------------------------------------------------------- }
{ TRagJobThread                                                               }
{ --------------------------------------------------------------------------- }

constructor TRagJobThread.Create(AKind: TRagJobKind; const ABaseURL, AApiKey, AQuery, ATarget: string;
  ATopK: Integer; const APaths: TRuntimePaths; AOnDone: TRagDoneEvent);
begin
  inherited Create(True);
  FreeOnTerminate := True;
  Kind := AKind;
  BaseURL := ABaseURL;
  ApiKey := AApiKey;
  Query := AQuery;
  Target := ATarget;
  TopK := ATopK;
  Paths := APaths;
  OnDone := AOnDone;
  Ok := False;
  Output := '';
  ErrorMsg := '';
  Status := Default(TRagStatus);
  Search := Default(TRagSearchResult);
  SetLength(Docs, 0);
end;

procedure TRagJobThread.SyncDone;
begin
  if Assigned(OnDone) then
    OnDone(Self);
end;

procedure TRagJobThread.Execute;
begin
  try
    case Kind of
      rjStatus: DoStatus;
      rjSearch: DoSearch;
      rjDocs: DoDocs;
      rjIngest: DoIngest;
      rjDelete: DoDelete;
    end;
  except
    on E: Exception do
    begin
      Ok := False;
      ErrorMsg := E.ClassName + ': ' + E.Message;
    end;
  end;
  if not Terminated then
    Synchronize(@SyncDone);
end;

procedure TRagJobThread.DoStatus;
var
  CliCode: Integer;
begin
  Ok := FetchRagStatus(BaseURL, ApiKey, Status, ErrorMsg);
  if not Ok then
  begin
    // Relay offline: try direct CLI status so the workspace still tells the truth.
    if RunRagCli(Paths, ['status'], Output, ErrorMsg, CliCode, 8000) then
    begin
      if ParseRagStatusJSON(Output, Status, ErrorMsg) then
      begin
        Ok := Status.Reachable;
        Exit;
      end;
    end;
  end;
  if Ok and (not Status.Enabled) then
  begin
    Ok := False;
    ErrorMsg := 'RAG 未启用';
  end;
end;

procedure TRagJobThread.DoSearch;
var
  OutText, ErrText: string;
  CliCode: Integer;
begin
  Ok := SearchRagHttp(BaseURL, ApiKey, Query, TopK, Search);
  if Ok then
    Exit;
  // Fallback to CLI search when the relay route is unavailable.
  if RunRagCli(Paths, ['search', Query, '--top-k', IntToStr(Max(1, TopK))], OutText, ErrText, CliCode, 25000) and
     (CliCode = 0) then
  begin
    if ParseRagSearchJSON(OutText, Search) then
    begin
      Ok := Search.Ok;
      ErrorMsg := Search.ErrorMsg;
      Exit;
    end;
  end;
  if ErrText <> '' then
    ErrorMsg := ErrText;
end;

procedure TRagJobThread.DoDocs;
var
  OutText, ErrText: string;
  CliCode: Integer;
begin
  if not RunRagCli(Paths, ['docs'], OutText, ErrText, CliCode, 25000) then
  begin
    ErrorMsg := ErrText;
    Exit;
  end;
  if not ParseRagDocsJSON(OutText, Docs, ErrorMsg) then
  begin
    if (CliCode <> 0) and (Trim(OutText) <> '') then
      ErrorMsg := Trim(OutText);
    Ok := False;
    Exit;
  end;
  Ok := True;
end;

procedure TRagJobThread.DoIngest;
var
  OutText, ErrText: string;
  CliCode: Integer;
  Data: TJSONData;
  Root: TJSONObject;
  Arr: TJSONArray;
  I, Count: Integer;
begin
  if not RunRagCli(Paths, ['ingest', Target], OutText, ErrText, CliCode, 180000) then
  begin
    ErrorMsg := ErrText;
    Exit;
  end;
  Output := OutText;
  if CliCode <> 0 then
  begin
    ErrorMsg := Trim(OutText);
    if ErrorMsg = '' then
      ErrorMsg := ErrText;
    if ErrorMsg = '' then
      ErrorMsg := '文档摄取失败';
    Exit;
  end;
  Data := nil;
  try
    try
      Data := GetJSON(OutText);
    except
      on E: Exception do
      begin
        ErrorMsg := '摄取结果无法解析：' + E.Message;
        Exit;
      end;
    end;
    if (Data = nil) or (Data.JSONType <> jtObject) then
    begin
      ErrorMsg := '摄取结果格式不正确';
      Exit;
    end;
    Root := TJSONObject(Data);
    if not JBool(Root, 'ok', False) then
    begin
      ErrorMsg := ErrMessageOf(Root, '文档摄取失败');
      Arr := JArr(Root, 'errors');
      if (Arr <> nil) and (Arr.Count > 0) and (Arr.Items[0].JSONType = jtObject) then
        ErrorMsg := JStr(TJSONObject(Arr.Items[0]), 'error', ErrorMsg);
      Exit;
    end;
    Count := JInt(Root, 'count', 0);
    if Count <= 0 then
      Count := 1;
    // Build a compact human readable summary from the per-file results.
    Arr := JArr(Root, 'results');
    ErrorMsg := '';
    if Arr <> nil then
    begin
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType = jtObject then
        begin
          if ErrorMsg <> '' then
            ErrorMsg := ErrorMsg + '；';
          ErrorMsg := ErrorMsg + JStr(TJSONObject(Arr.Items[I]), 'title',
            JStr(TJSONObject(Arr.Items[I]), 'source', '文档'));
        end;
      end;
    end;
    if ErrorMsg = '' then
      ErrorMsg := '已导入 ' + IntToStr(Count) + ' 篇文档';
    Ok := True;
  finally
    Data.Free;
  end;
end;

procedure TRagJobThread.DoDelete;
var
  OutText, ErrText: string;
  CliCode: Integer;
  Data: TJSONData;
  Root: TJSONObject;
begin
  if not RunRagCli(Paths, ['delete', Target], OutText, ErrText, CliCode, 30000) then
  begin
    ErrorMsg := ErrText;
    Exit;
  end;
  Output := OutText;
  if CliCode <> 0 then
  begin
    ErrorMsg := Trim(OutText);
    if ErrorMsg = '' then
      ErrorMsg := ErrText;
    if ErrorMsg = '' then
      ErrorMsg := '删除文档失败';
    Exit;
  end;
  Data := nil;
  try
    try
      Data := GetJSON(OutText);
    except
      on E: Exception do
      begin
        ErrorMsg := '删除结果无法解析：' + E.Message;
        Exit;
      end;
    end;
    if (Data <> nil) and (Data.JSONType = jtObject) then
    begin
      Root := TJSONObject(Data);
      if not JBool(Root, 'ok', True) then
      begin
        ErrorMsg := ErrMessageOf(Root, '删除文档失败');
        Exit;
      end;
    end;
    Ok := True;
  finally
    Data.Free;
  end;
end;

end.