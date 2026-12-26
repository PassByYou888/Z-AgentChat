# Z-AgentChat 3.2 Windows 安装程序构建脚本
# 用法：pwsh -File tools\build_installer.ps1 [-Iscc <ISCC.exe>] [-OutDir <输出目录>] [-PortableZip]
# ISCC.exe 可通过 -Iscc 参数或环境变量 INNO_SETUP_ISCC 指定；未指定时从 PATH 中查找 ISCC.exe。
param(
  [string]$Iscc = '',
  [string]$OutDir = '',
  [switch]$PortableZip
)
$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrEmpty($OutDir)) { $OutDir = Join-Path $RepoRoot 'Temp\release' }
if ([string]::IsNullOrEmpty($Iscc)) { $Iscc = $env:INNO_SETUP_ISCC }
if ([string]::IsNullOrEmpty($Iscc)) {
  $cmd = Get-Command 'ISCC.exe' -ErrorAction SilentlyContinue
  if ($cmd) { $Iscc = $cmd.Source }
}
if ([string]::IsNullOrEmpty($Iscc) -or -not (Test-Path -LiteralPath $Iscc)) {
  throw 'ISCC.exe not found: pass -Iscc <path> or set INNO_SETUP_ISCC / add Inno Setup to PATH'
}
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null

$stage = Join-Path $RepoRoot 'dist\stage'
& pwsh -NoProfile -File (Join-Path $PSScriptRoot 'stage_runtime.ps1') -StageDir $stage
if ($LASTEXITCODE -ne 0) { throw 'stage_runtime failed' }

$iss = Join-Path $RepoRoot 'installer\ZAgentChat.iss'
& $Iscc "/DStageDir=$stage" "/DOutputDir=$OutDir" $iss
if ($LASTEXITCODE -ne 0) { throw 'ISCC failed' }

$setup = Join-Path $OutDir 'ZAgentChat-Setup-3.3.0.exe'
if (-not (Test-Path -LiteralPath $setup)) { throw "installer not produced: $setup" }
Get-Item -LiteralPath $setup | Select-Object FullName, Length, LastWriteTime | Format-List

if ($PortableZip) {
  $portableRoot = Join-Path $RepoRoot 'dist\portable\Z-AgentChat'
  if (Test-Path -LiteralPath $portableRoot) { Remove-Item -LiteralPath $portableRoot -Recurse -Force }
  New-Item -ItemType Directory -Path $portableRoot -Force | Out-Null
  Copy-Item -Path (Join-Path $stage '*') -Destination $portableRoot -Recurse -Force
  New-Item -ItemType Directory -Path (Join-Path $portableRoot 'src') -Force | Out-Null
  Copy-Item -Path (Join-Path $RepoRoot 'src\*') -Destination (Join-Path $portableRoot 'src') -Recurse -Force
  $zip = Join-Path $OutDir 'zagentchat-win64-v3.3.0-portable.zip'
  if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
  Compress-Archive -Path (Join-Path $portableRoot '*') -DestinationPath $zip -CompressionLevel Optimal
  Get-Item -LiteralPath $zip | Select-Object FullName, Length, LastWriteTime | Format-List
}
