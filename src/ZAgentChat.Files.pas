unit ZAgentChat.Files;

{ Z-AgentChat - desktop chat client for the Z-AgentHub relay gateway.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }

{ Supported attachment formats and safe text-file loading.

  The extension whitelist is derived from the real language projects under
  the LingoFuse workspace (Pascal / C / C++ / C# / Rust / Go / Zig / Odin /
  Swift / Dart / Java / Kotlin / Scala / Erlang / Elixir / Haskell / OCaml /
  F# / Lean / Julia / R / Fortran / Lua / Ruby / PHP / Perl / Tcl / JS / TS
  and their build, config and documentation formats). Binary artifacts,
  compiler caches, images handled by the image pipeline and executable
  formats are intentionally excluded. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, ZAgentChat.Types;

const
  MAX_ATTACH_FILES = 8;
  MAX_ATTACH_IMAGES = 4;
  MAX_FILE_CHARS = 32000;
  MAX_TOTAL_FILE_CHARS = 72000;
  MAX_READ_BYTES = 256 * 1024;
  MAX_FILE_SIZE = 16 * 1024 * 1024;

  { Extension categories returned by FileCategoryOf }
  FC_CODE = 0;
  FC_DATA = 1;
  FC_DOC = 2;
  FC_CONFIG = 3;
  FC_IMAGE = 4;
  FC_OTHER = 5;

function IsImageFileName(const AFileName: string): Boolean;
function IsSupportedFileName(const AFileName: string): Boolean;
function IsSupportedTextName(const AFileName: string): Boolean;
function FileCategoryOf(const AFileName: string): Integer;
function FileExtBadge(const AFileName: string): string;
function FileLanguageOf(const AFileName: string): string;
function FormatFileSize(ABytes: Int64): string;
function SupportedFileDialogFilter: string;
function ReadChatFile(const AFileName: string): TChatFile;

implementation

{$IFDEF MSWINDOWS}
uses Windows;
{$ENDIF}

const
  { Extensions observed across the LingoFuse language repositories. }
  CodeExts: array[0..111] of string = (
    '.pas', '.dpr', '.dpk', '.lpr', '.lpi', '.lpk', '.dfm', '.lfm', '.inc', '.pp',
    '.c', '.h', '.cpp', '.cc', '.cxx', '.hpp', '.hh', '.hxx', '.inl', '.m', '.mm',
    '.cs', '.csx', '.vb', '.fs', '.fsi', '.fsx',
    '.java', '.kt', '.kts', '.scala', '.sc', '.groovy',
    '.go', '.rs', '.zig', '.zon', '.odin', '.d', '.v', '.nim',
    '.swift', '.dart', '.mbt', '.c3', '.cr', '.cj', '.bf',
    '.py', '.pyw', '.rb', '.php', '.pl', '.pm', '.lua', '.tcl',
    '.ex', '.exs', '.erl', '.hrl', '.gleam', '.kk', '.lean', '.hs', '.lhs', '.ml', '.mli',
    '.jl', '.r', '.f90', '.f95', '.f', '.for',
    '.js', '.mjs', '.cjs', '.jsx', '.ts', '.tsx', '.mts', '.cts',
    '.html', '.htm', '.css', '.scss', '.sass', '.less', '.vue', '.svelte', '.astro',
    '.sql', '.graphql', '.gql', '.proto', '.wgsl', '.glsl', '.hlsl', '.vert', '.frag',
    '.sh', '.bash', '.zsh', '.fish', '.ps1', '.psm1', '.bat', '.cmd', '.vbs',
    '.as', '.asm', '.s', '.rsx'
  );

  DataExts: array[0..22] of string = (
    '.json', '.jsonl', '.ndjson', '.yaml', '.yml', '.toml', '.xml', '.csv', '.tsv',
    '.ini', '.cfg', '.conf', '.properties', '.env', '.mod', '.sum', '.lock',
    '.diff', '.patch', '.xd', '.proto3', '.avsc', '.graphqls'
  );

  DocExts: array[0..12] of string = (
    '.md', '.markdown', '.txt', '.rst', '.adoc', '.org', '.tex', '.log',
    '.text', '.readme', '.license', '.changelog', '.authors'
  );

  ConfigExts: array[0..33] of string = (
    '.cmake', '.mk', '.make', '.recipe', '.gradle', '.sbt', '.cabal', '.gemspec',
    '.csproj', '.vbproj', '.fsproj', '.vcxproj', '.sln', '.dproj', '.groupproj',
    '.props', '.targets', '.filters', '.pkg', '.priors', '.config', '.user',
    '.editorconfig', '.gitignore', '.gitattributes', '.dockerignore', '.npmrc',
    '.userconfig', '.bazel', '.bzl', '.nuspec', '.podspec', '.app', '.styl'
  );

  SpecialNames: array[0..17] of string = (
    'dockerfile', 'containerfile', 'makefile', 'gnumakefile', 'cmakelists.txt',
    'justfile', 'rakefile', 'gemfile', 'vagrantfile', 'procfile', 'brewfile',
    'license', 'licence', 'readme', 'changelog', 'authors', 'jenkinsfile', 'meson.build'
  );

function IsExtIn(const AExt: string; const AList: array of string): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(AList) do
    if AList[I] = AExt then
      Exit(True);
  Result := False;
end;

function BaseNameLower(const AFileName: string): string;
begin
  Result := LowerCase(ExtractFileName(AFileName));
end;

function IsSpecialName(const AFileName: string): Boolean;
var
  N: string;
  I: Integer;
begin
  N := BaseNameLower(AFileName);
  for I := 0 to High(SpecialNames) do
    if (N = SpecialNames[I]) or (Copy(N, 1, Length(SpecialNames[I]) + 1) = SpecialNames[I] + '.') then
      Exit(True);
  Result := False;
end;

function IsImageExt(const AExt: string): Boolean;
begin
  Result := (AExt = '.png') or (AExt = '.jpg') or (AExt = '.jpeg') or
    (AExt = '.gif') or (AExt = '.bmp') or (AExt = '.webp');
end;

function IsImageFileName(const AFileName: string): Boolean;
begin
  Result := IsImageExt(LowerCase(ExtractFileExt(AFileName)));
end;

function IsSupportedTextName(const AFileName: string): Boolean;
var
  E: string;
begin
  if IsImageFileName(AFileName) then
    Exit(False);
  E := LowerCase(ExtractFileExt(AFileName));
  if (E <> '') and (IsExtIn(E, CodeExts) or IsExtIn(E, DataExts) or
    IsExtIn(E, DocExts) or IsExtIn(E, ConfigExts)) then
    Exit(True);
  if IsSpecialName(AFileName) then
    Exit(True);
  // dotfiles such as .gitignore have an empty extension on some systems
  if (E = '') and (Pos('.', BaseNameLower(AFileName)) > 0) then
    Result := IsExtIn('.' + Copy(BaseNameLower(AFileName), Pos('.', BaseNameLower(AFileName)) + 1, MaxInt), ConfigExts) or
      IsExtIn('.' + Copy(BaseNameLower(AFileName), Pos('.', BaseNameLower(AFileName)) + 1, MaxInt), DataExts)
  else
    Result := False;
end;

function IsSupportedFileName(const AFileName: string): Boolean;
begin
  Result := IsImageFileName(AFileName) or IsSupportedTextName(AFileName);
end;

function FileCategoryOf(const AFileName: string): Integer;
var
  E: string;
begin
  if IsImageFileName(AFileName) then
    Exit(FC_IMAGE);
  E := LowerCase(ExtractFileExt(AFileName));
  if IsExtIn(E, CodeExts) or IsExtIn(E, ConfigExts) then
    Exit(FC_CODE)
  else if IsExtIn(E, DataExts) then
    Exit(FC_DATA)
  else if IsExtIn(E, DocExts) or IsSpecialName(AFileName) then
    Exit(FC_DOC)
  else
    Result := FC_OTHER;
end;

function FileExtBadge(const AFileName: string): string;
var
  E, N: string;
begin
  E := LowerCase(ExtractFileExt(AFileName));
  if (E <> '') and (E <> '.') then
  begin
    Result := UpperCase(Copy(E, 2, 4));
    if Result = '' then
      Result := 'FILE';
    Exit;
  end;
  N := UpperCase(BaseNameLower(AFileName));
  if N = '' then
    Exit('FILE');
  if Length(N) > 4 then
    Result := Copy(N, 1, 4)
  else
    Result := N;
end;

function FileLanguageOf(const AFileName: string): string;
var
  E: string;
begin
  E := LowerCase(ExtractFileExt(AFileName));
  if E = '' then
  begin
    if BaseNameLower(AFileName) = 'dockerfile' then
      Exit('dockerfile');
    Exit('');
  end;
  // Pascal family
  if (E = '.pas') or (E = '.dpr') or (E = '.dpk') or (E = '.lpr') or (E = '.lpi') or
     (E = '.lpk') or (E = '.dfm') or (E = '.lfm') or (E = '.inc') or (E = '.pp') then
    Exit('pascal');
  if (E = '.c') or (E = '.h') then Exit('c');
  if (E = '.cpp') or (E = '.cc') or (E = '.cxx') or (E = '.hpp') or (E = '.hh') or
     (E = '.hxx') or (E = '.inl') then Exit('cpp');
  if (E = '.cs') or (E = '.csx') then Exit('csharp');
  if (E = '.vb') then Exit('vb');
  if (E = '.fs') or (E = '.fsi') or (E = '.fsx') then Exit('fsharp');
  if E = '.java' then Exit('java');
  if (E = '.kt') or (E = '.kts') then Exit('kotlin');
  if (E = '.scala') or (E = '.sc') then Exit('scala');
  if E = '.groovy' then Exit('groovy');
  if E = '.go' then Exit('go');
  if E = '.rs' then Exit('rust');
  if (E = '.zig') or (E = '.zon') then Exit('zig');
  if E = '.odin' then Exit('odin');
  if E = '.d' then Exit('d');
  if E = '.v' then Exit('v');
  if E = '.nim' then Exit('nim');
  if E = '.swift' then Exit('swift');
  if E = '.dart' then Exit('dart');
  if E = '.mbt' then Exit('moonbit');
  if E = '.c3' then Exit('c3');
  if E = '.cr' then Exit('crystal');
  if E = '.cj' then Exit('cangjie');
  if (E = '.py') or (E = '.pyw') then Exit('python');
  if E = '.rb' then Exit('ruby');
  if E = '.php' then Exit('php');
  if E = '.pl' then Exit('perl');
  if E = '.pm' then Exit('perl');
  if E = '.lua' then Exit('lua');
  if E = '.tcl' then Exit('tcl');
  if (E = '.ex') or (E = '.exs') then Exit('elixir');
  if E = '.erl' then Exit('erlang');
  if E = '.gleam' then Exit('gleam');
  if E = '.kk' then Exit('koka');
  if E = '.lean' then Exit('lean');
  if (E = '.hs') or (E = '.lhs') then Exit('haskell');
  if (E = '.ml') or (E = '.mli') then Exit('ocaml');
  if E = '.jl' then Exit('julia');
  if E = '.r' then Exit('r');
  if (E = '.f90') or (E = '.f95') or (E = '.f') or (E = '.for') then Exit('fortran');
  if (E = '.js') or (E = '.mjs') or (E = '.cjs') or (E = '.jsx') then Exit('javascript');
  if (E = '.ts') or (E = '.tsx') or (E = '.mts') or (E = '.cts') then Exit('typescript');
  if (E = '.html') or (E = '.htm') then Exit('html');
  if (E = '.css') or (E = '.scss') or (E = '.sass') or (E = '.less') then Exit('css');
  if E = '.vue' then Exit('vue');
  if E = '.svelte' then Exit('svelte');
  if E = '.sql' then Exit('sql');
  if (E = '.graphql') or (E = '.gql') then Exit('graphql');
  if E = '.proto' then Exit('protobuf');
  if (E = '.sh') or (E = '.bash') or (E = '.zsh') then Exit('bash');
  if (E = '.ps1') or (E = '.psm1') then Exit('powershell');
  if (E = '.bat') or (E = '.cmd') then Exit('bat');
  if (E = '.json') or (E = '.jsonl') or (E = '.ndjson') then Exit('json');
  if (E = '.yaml') or (E = '.yml') then Exit('yaml');
  if E = '.toml' then Exit('toml');
  if E = '.xml' then Exit('xml');
  if (E = '.md') or (E = '.markdown') then Exit('markdown');
  if E = '.tex' then Exit('latex');
  if (E = '.ini') or (E = '.cfg') or (E = '.conf') or (E = '.properties') then Exit('ini');
  if E = '.cmake' then Exit('cmake');
  if (E = '.diff') or (E = '.patch') then Exit('diff');
  if (E = '.csv') or (E = '.tsv') then Exit('');
  Result := '';
end;

function FormatFileSize(ABytes: Int64): string;
begin
  if ABytes < 1024 then
    Result := IntToStr(ABytes) + ' B'
  else if ABytes < 1024 * 1024 then
    Result := FormatFloat('0.0', ABytes / 1024) + ' KB'
  else
    Result := FormatFloat('0.0', ABytes / (1024 * 1024)) + ' MB';
end;

function SupportedFileDialogFilter: string;
var
  All, Code, DataDoc: string;
  I: Integer;
begin
  All := '';
  Code := '';
  DataDoc := '';
  for I := 0 to High(CodeExts) do
  begin
    if Code <> '' then Code := Code + ';';
    Code := Code + '*' + CodeExts[I];
  end;
  for I := 0 to High(DataExts) do
  begin
    if DataDoc <> '' then DataDoc := DataDoc + ';';
    DataDoc := DataDoc + '*' + DataExts[I];
  end;
  for I := 0 to High(DocExts) do
    DataDoc := DataDoc + ';*' + DocExts[I];
  for I := 0 to High(ConfigExts) do
    Code := Code + ';*' + ConfigExts[I];
  All := Code + ';' + DataDoc + ';*.png;*.jpg;*.jpeg;*.gif;*.bmp;*.webp';
  Result := '支持的文件（代码 / 文本 / 配置 / 图片）|' + All + '|' +
    '图片 (*.png;*.jpg;*.jpeg;*.gif;*.bmp;*.webp)|*.png;*.jpg;*.jpeg;*.gif;*.bmp;*.webp|' +
    '所有文件 (*.*)|*.*';
end;

function Utf8IsValid(const S: string): Boolean;
var
  I, N, Need, J: Integer;
  B: Byte;
begin
  I := 1;
  N := Length(S);
  while I <= N do
  begin
    B := Ord(S[I]);
    if B < $80 then
    begin
      Inc(I);
      Continue;
    end;
    if (B and $E0) = $C0 then
    begin
      Need := 1;
      if B < $C2 then Exit(False);
    end
    else if (B and $F0) = $E0 then
      Need := 2
    else if (B and $F8) = $F0 then
    begin
      Need := 3;
      if B > $F4 then Exit(False);
    end
    else
      Exit(False);
    if I + Need > N then
      Exit(False);
    for J := 1 to Need do
    begin
      B := Ord(S[I + J]);
      if (B and $C0) <> $80 then
        Exit(False);
    end;
    Inc(I, Need + 1);
  end;
  Result := True;
end;

function LooksBinary(const S: string): Boolean;
var
  I, N, Ctrl: Integer;
  B: Byte;
begin
  N := Length(S);
  if N = 0 then
    Exit(False);
  Ctrl := 0;
  for I := 1 to N do
  begin
    B := Ord(S[I]);
    if B = 0 then
      Exit(True);
    if (B < 32) and (B <> 9) and (B <> 10) and (B <> 13) and (B <> 12) and (B <> 8) then
      Inc(Ctrl);
  end;
  Result := Ctrl * 50 > N;
end;

{$IFDEF MSWINDOWS}
function GbkToUtf8(const S: string): string;
var
  W: UnicodeString;
  N: Integer;
begin
  if S = '' then
    Exit('');
  N := MultiByteToWideChar(936, 0, PAnsiChar(S), Length(S), nil, 0);
  if N <= 0 then
    Exit(S);
  SetLength(W, N);
  MultiByteToWideChar(936, 0, PAnsiChar(S), Length(S), PWideChar(W), N);
  Result := UTF8Encode(W);
end;
{$ENDIF}

function ReadChatFile(const AFileName: string): TChatFile;
var
  FS: TFileStream;
  Raw: string;
  Size: Int64;
  ToRead: Integer;
  Ext, Lang, Name: string;
  Full, Clipped: string;
  Truncated: Boolean;
  Chars: Integer;
begin
  if not FileExists(AFileName) then
    raise Exception.Create('文件不存在：' + ExtractFileName(AFileName));
  if not IsSupportedTextName(AFileName) then
  begin
    if IsImageFileName(AFileName) then
      raise Exception.Create('图片请作为图片附件添加：' + ExtractFileName(AFileName));
    Ext := LowerCase(ExtractFileExt(AFileName));
    if Ext = '' then
      Ext := '无扩展名';
    raise Exception.Create('不支持的文件类型：' + Ext + '（' + ExtractFileName(AFileName) + '）');
  end;

  FS := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try
    Size := FS.Size;
    if Size > MAX_FILE_SIZE then
      raise Exception.Create('文件过大（上限 16 MB）：' + ExtractFileName(AFileName));
    ToRead := Size;
    if ToRead > MAX_READ_BYTES then
      ToRead := MAX_READ_BYTES;
    SetLength(Raw, ToRead);
    if ToRead > 0 then
      FS.ReadBuffer(Raw[1], ToRead);
  finally
    FS.Free;
  end;

  // UTF-8 BOM
  if (Length(Raw) >= 3) and (Ord(Raw[1]) = $EF) and (Ord(Raw[2]) = $BB) and (Ord(Raw[3]) = $BF) then
    Delete(Raw, 1, 3);

  if LooksBinary(Raw) then
    raise Exception.Create('这是二进制文件，暂不支持直接读取：' + ExtractFileName(AFileName));

  Full := Raw;
  if (Full <> '') and (not Utf8IsValid(Full)) then
  begin
    {$IFDEF MSWINDOWS}
    Full := GbkToUtf8(Full);
    {$ENDIF}
  end;

  Truncated := Size > ToRead;
  Chars := Utf8Length(Full);
  if Chars > MAX_FILE_CHARS then
  begin
    Full := Utf8Copy(Full, 0, MAX_FILE_CHARS);
    Truncated := True;
  end;
  Clipped := Full;

  Name := ExtractFileName(AFileName);
  Ext := LowerCase(ExtractFileExt(AFileName));
  Lang := FileLanguageOf(AFileName);
  Result := TChatFile.Create(Name, Ext, Lang, Clipped, Size, Truncated);
end;

end.