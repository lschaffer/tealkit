<#
.SYNOPSIS
  Builds Release TealKit.VisualStudio.vsix and optionally installs it locally into VS 2026/2022
  or publishes to Visual Studio Marketplace via VsixPublisher.exe.
#>
param(
    [switch]$InstallLocal,
    [switch]$PublishMarketplace,
    [string]$PersonalAccessToken = $env:VS_MARKETPLACE_PAT
)

$ErrorActionPreference = 'Stop'
$vsRoot = Split-Path $PSScriptRoot -Parent

& (Join-Path $PSScriptRoot 'build.ps1') -Configuration Release

$vsix = Get-ChildItem -Path $vsRoot -Filter 'tealkit-vs-*.vsix' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (-not $vsix) {
    $vsix = Get-ChildItem -Path (Join-Path $vsRoot 'bin\Release') -Recurse -Filter '*.vsix' | Select-Object -First 1
}
if (-not $vsix) {
    throw "tealkit-vs-*.vsix not found in $vsRoot."
}

if ($InstallLocal) {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $vsInstall = & $vswhere -latest -prerelease -property installationPath | Select-Object -First 1
    $installer = Join-Path $vsInstall 'Common7\IDE\VSIXInstaller.exe'
    if (-not (Test-Path $installer)) {
        throw "VSIXInstaller.exe not found at $installer"
    }
    Write-Host "Launching VSIXInstaller for $($vsix.FullName)..." -ForegroundColor Cyan
    & $installer $vsix.FullName
}

if ($PublishMarketplace) {
    if (-not $PersonalAccessToken) {
        throw "Set -PersonalAccessToken or env VS_MARKETPLACE_PAT to publish to Visual Studio Marketplace."
    }
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $vsInstall = & $vswhere -latest -prerelease -property installationPath | Select-Object -First 1
    $publisher = Join-Path $vsInstall 'VSSDK\VisualStudioIntegration\Tools\Bin\VsixPublisher.exe'
    if (-not (Test-Path $publisher)) {
        throw "VsixPublisher.exe not found. Install the Visual Studio Extension Development workload or upload $($vsix.FullName) manually at https://marketplace.visualstudio.com/manage."
    }
    $manifest = Join-Path $vsRoot 'publishManifest.json'
    if (-not (Test-Path $manifest)) {
        throw "Create publishManifest.json in $vsRoot before running -PublishMarketplace."
    }
    & $publisher publish -payload $vsix.FullName -publishManifest $manifest -personalAccessToken $PersonalAccessToken
}
