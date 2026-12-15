# Windows launcher of the Morphix MCP server. Same behavior as the sh
# launcher next to it: Dart >= 3.11 (downloaded and checked by SHA-256 when
# missing), morphix_mcp in its own pub cache, project from MORPHIX_ROOT.
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File morphix-mcp.ps1 [--check] [--update]
$ErrorActionPreference = 'Stop'

$DartVersion = '3.14.3'
$DartSha256 = 'a8928d3f81fe5cb6eb5ef6769a9576b944f5ae0d5a25245d31c1e53dde58c12a'
$Ref = if ($env:MORPHIX_MCP_REF) { $env:MORPHIX_MCP_REF } else { 'main' }
$RepoUrl = 'https://github.com/pablostefan/morphix'

function Log($msg) { [Console]::Error.WriteLine("morphix-mcp: $msg") }

$Data = @($env:MORPHIX_DATA, $env:PLUGIN_DATA, $env:CLAUDE_PLUGIN_DATA, $env:COPILOT_PLUGIN_DATA) |
  Where-Object { $_ } | Select-Object -First 1
if (-not $Data) { $Data = Join-Path $env:LOCALAPPDATA 'Morphix' }
New-Item -ItemType Directory -Force -Path $Data | Out-Null

$Check = $args -contains '--check'
$Update = $args -contains '--update'
$Extra = @($args | Where-Object { $_ -ne '--check' -and $_ -ne '--update' })

function Test-Dart($exe) {
  if (-not $exe) { return $false }
  try { $v = & $exe --version 2>&1 | Out-String } catch { return $false }
  if ($v -match 'version: (\d+)\.(\d+)') {
    $major = [int]$Matches[1]; $minor = [int]$Matches[2]
    return ($major -gt 3) -or ($major -eq 3 -and $minor -ge 11)
  }
  return $false
}

function Find-Dart {
  if ($env:MORPHIX_TOOL_DART) {
    if (Test-Dart $env:MORPHIX_TOOL_DART) { return $env:MORPHIX_TOOL_DART }
    throw "MORPHIX_TOOL_DART ($env:MORPHIX_TOOL_DART) nao e um Dart >= 3.11."
  }
  $cached = Join-Path $Data 'dart-sdk\bin\dart.exe'
  if (Test-Dart $cached) { return $cached }
  $onPath = (Get-Command dart -ErrorAction SilentlyContinue).Source
  if (Test-Dart $onPath) { return $onPath }
  $url = "https://storage.googleapis.com/dart-archive/channels/stable/release/$DartVersion/sdk/dartsdk-windows-x64-release.zip"
  $zip = Join-Path $Data 'dart-download.zip'
  Log "baixando o Dart SDK $DartVersion para $Data\dart-sdk..."
  Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing
  $got = (Get-FileHash -Algorithm SHA256 $zip).Hash.ToLowerInvariant()
  if ($got -ne $DartSha256) {
    Remove-Item $zip -Force
    throw "SHA-256 do Dart SDK nao confere (esperado $DartSha256, veio $got)."
  }
  $out = Join-Path $Data 'dart-unzip'
  Remove-Item -Recurse -Force (Join-Path $Data 'dart-sdk'), $out -ErrorAction SilentlyContinue
  Expand-Archive -Path $zip -DestinationPath $out
  Move-Item (Join-Path $out 'dart-sdk') (Join-Path $Data 'dart-sdk')
  Remove-Item -Recurse -Force $out, $zip
  return $cached
}

$Root = @($env:MORPHIX_ROOT, $env:CLAUDE_PROJECT_DIR, (Get-Location).Path) | Where-Object { $_ } | Select-Object -First 1
$dir = (Resolve-Path -LiteralPath $Root).Path
while ($dir -and -not (Test-Path (Join-Path $dir 'morphix.yaml'))) {
  $parent = Split-Path $dir -Parent
  if ($parent -eq $dir) { $dir = $null } else { $dir = $parent }
}
if ($dir) { $Root = $dir }

if (-not (Test-Path (Join-Path $Root 'morphix.yaml'))) {
  Log "nenhum morphix.yaml em $Root ou acima; o servidor do Morphix nao inicia neste projeto."
  exit 65
}

$Dart = Find-Dart
$env:PUB_CACHE = Join-Path $Data 'pub-cache'
$Stamp = Join-Path $Data 'morphix_mcp.ref'

if (-not $env:MORPHIX_MCP_SOURCE) {
  $current = if (Test-Path $Stamp) { Get-Content $Stamp -Raw } else { '' }
  if ($Update -or $current -ne $Ref) {
    Log "ativando morphix_mcp ($Ref)..."
    & $Dart pub global activate --source git $RepoUrl --git-path packages/morphix_mcp --git-ref $Ref 2>&1 |
      ForEach-Object { [Console]::Error.WriteLine($_) }
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Set-Content -Path $Stamp -Value $Ref -NoNewline
  }
}

$Token = @($env:MORPHIX_GITHUB_TOKEN, $env:GITHUB_TOKEN, $env:GH_TOKEN) | Where-Object { $_ } | Select-Object -First 1
if (-not $Token -and (Get-Command gh -ErrorAction SilentlyContinue)) {
  try { $Token = (& gh auth token 2>$null) } catch { $Token = $null }
}
$ToolProfile = if ($env:MORPHIX_PROFILE) { $env:MORPHIX_PROFILE } else { 'all' }

if ($Check) {
  "Dart: $Dart ($((& $Dart --version 2>&1 | Out-String).Trim()))"
  "Projeto: $Root"
  "morphix.yaml: $(if (Test-Path (Join-Path $Root 'morphix.yaml')) { 'encontrado' } else { 'NAO encontrado (rode dart run morphix init)' })"
  "Token do GitHub: $(if ($Token) { 'presente' } else { 'ausente' })"
  "Perfil: $ToolProfile"
  "Cache: $Data"
  exit 0
}

if ($Token) { $env:GITHUB_TOKEN = $Token }
Remove-Item Env:MORPHIX_GITHUB_TOKEN -ErrorAction SilentlyContinue

if ($env:MORPHIX_MCP_SOURCE) {
  & $Dart run (Join-Path $env:MORPHIX_MCP_SOURCE 'bin\morphix_mcp.dart') --root $Root --catalog --profile $ToolProfile @Extra
} else {
  & $Dart pub global run morphix_mcp --root $Root --catalog --profile $ToolProfile @Extra
}
exit $LASTEXITCODE
