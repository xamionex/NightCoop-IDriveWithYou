param(
    [string]$BuildDir = "build",
    [string]$Config = "Release"
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot

cmake -S $Root -B (Join-Path $Root $BuildDir) -A x64
cmake --build (Join-Path $Root $BuildDir) --config $Config --parallel

Write-Host "Plugin DLL: $(Join-Path $Root "$BuildDir\bin\NightCoopIDriveWithYou.dll")"
