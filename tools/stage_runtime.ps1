# Z-AgentChat 3.0 安装包运行时装配脚本
# 用法：pwsh -File tools\stage_runtime.ps1 [-BinDir <构建目录>] [-StageDir <暂存目录>]
# 说明：内置运行时（Python 嵌入版、llama.cpp llama-server、Z-AgentHub 运行时快照）
#       为第三方组件，不随源码仓库分发，仅由本脚本装配进安装包。
param(
  [string]$BinDir = '',
  [string]$StageDir = '',
  [string]$ZSearchPayload = ''
)
$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrEmpty($BinDir)) { $BinDir = Join-Path $RepoRoot 'bin' }
if ([string]::IsNullOrEmpty($StageDir)) { $StageDir = Join-Path $RepoRoot 'dist\stage' }

$exe = Join-Path $BinDir 'zagentchat.exe'
$runtimeSrc = Join-Path $BinDir 'runtime'
if (-not (Test-Path -LiteralPath $exe)) { throw "missing build output: $exe" }
if (-not (Test-Path -LiteralPath $runtimeSrc)) { throw "missing runtime directory: $runtimeSrc" }

if (Test-Path -LiteralPath $StageDir) { Remove-Item -LiteralPath $StageDir -Recurse -Force }
New-Item -ItemType Directory -Path $StageDir -Force | Out-Null
$stageRuntime = Join-Path $StageDir 'runtime'
New-Item -ItemType Directory -Path $stageRuntime -Force | Out-Null

Copy-Item -LiteralPath $exe -Destination (Join-Path $StageDir 'zagentchat.exe') -Force

# Application icon and brand asset (window icon + installer + shortcuts)
$assetsDst = Join-Path $StageDir 'assets'
New-Item -ItemType Directory -Path $assetsDst -Force | Out-Null
foreach ($asset in 'zagentchat.ico', 'zagentchat-256.png') {
  $assetSrc = Join-Path $RepoRoot ('assets\' + $asset)
  if (-not (Test-Path -LiteralPath $assetSrc)) { throw "missing icon asset: $assetSrc" }
  Copy-Item -LiteralPath $assetSrc -Destination (Join-Path $assetsDst $asset) -Force
}

foreach ($part in 'python', 'llama') {
  $src = Join-Path $runtimeSrc $part
  $dst = Join-Path $stageRuntime $part
  if (-not (Test-Path -LiteralPath $src)) { throw "missing runtime component: $src" }
  Copy-Item -LiteralPath $src -Destination $dst -Recurse -Force
}

# Z-AgentHub runtime snapshot: source tree + default config only (no caches, no runtime state)
$hubDst = Join-Path $stageRuntime 'Z-AgentHub'
$hubSrc = Join-Path $runtimeSrc 'Z-AgentHub'
New-Item -ItemType Directory -Path $hubDst -Force | Out-Null
if (Test-Path -LiteralPath (Join-Path $hubSrc 'src')) {
  $srcDir = Join-Path $hubSrc 'src'
} else {
  throw "missing Z-AgentHub src snapshot: $hubSrc"
}
Get-ChildItem -LiteralPath $srcDir -Force | ForEach-Object {
  if ($_.PSIsContainer) {
    if ($_.Name -ne '__pycache__') {
      Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $hubDst ('src\' + $_.Name)) -Recurse -Force
    }
  } elseif ($_.Extension -ne '.pyc') {
    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $hubDst 'src') -Force
  }
}
Get-ChildItem -LiteralPath $hubDst -Recurse -Force -Directory -Filter '__pycache__' | Remove-Item -Recurse -Force
Get-ChildItem -LiteralPath $hubDst -Recurse -Force -File -Filter '*.pyc' | Remove-Item -Force

Copy-Item -LiteralPath (Join-Path $RepoRoot 'runtime_files\z_agenthub.json') -Destination (Join-Path $hubDst 'z_agenthub.json') -Force
Copy-Item -LiteralPath (Join-Path $RepoRoot 'runtime_files\zagentchat_dl.py') -Destination (Join-Path $stageRuntime 'zagentchat_dl.py') -Force

foreach ($doc in 'README.md', 'README_en.md', 'llms.txt', 'LICENSE', 'THIRD_PARTY_NOTICES.md') {
  $p = Join-Path $RepoRoot $doc
  if (Test-Path -LiteralPath $p) { Copy-Item -LiteralPath $p -Destination (Join-Path $StageDir $doc) -Force }
}

# ZSearch Studio payload (installed under zsearch\; the main app locates zsearch\app\zsearch.exe)
if ([string]::IsNullOrEmpty($ZSearchPayload)) {
  $candidates = @(
    (Join-Path $RepoRoot 'dist\zsearch-payload'),
    (Join-Path (Split-Path -Parent $RepoRoot) 'ZSearch-Studio\dist\stage'),
    (Join-Path (Split-Path -Parent $RepoRoot) 'ZSearch-Studio\dist\stage\payload'),
    $env:ZSEARCH_PAYLOAD
  )
  $ZSearchPayload = $candidates | Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_ 'app\zsearch.exe')) } | Select-Object -First 1
}
if ([string]::IsNullOrEmpty($ZSearchPayload) -or -not (Test-Path -LiteralPath (Join-Path $ZSearchPayload 'app\zsearch.exe'))) {
  throw 'missing ZSearch Studio payload: run ZSearch Studio build_installer.ps1 first or pass -ZSearchPayload <payload dir>'
}
$zsearchDst = Join-Path $StageDir 'zsearch'
Copy-Item -LiteralPath $ZSearchPayload -Destination $zsearchDst -Recurse -Force
Write-Output ("staged ZSearch payload from {0}" -f $ZSearchPayload)

$total = (Get-ChildItem -LiteralPath $StageDir -Recurse -File | Measure-Object -Property Length -Sum).Sum
Write-Output ("staged: {0} ({1:N1} MB)" -f $StageDir, ($total / 1MB))