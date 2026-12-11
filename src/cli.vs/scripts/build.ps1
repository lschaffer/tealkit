<#
.SYNOPSIS
  Prepares bundled assets and builds TealKit.VisualStudio.vsix using Visual Studio 2026/2022 MSBuild.
#>
param(
    [ValidateSet('Debug', 'Release')]
    [string]$Configuration = 'Release',
    [switch]$SkipBundle
)

$ErrorActionPreference = 'Stop'
$vsRoot = Split-Path $PSScriptRoot -Parent

if (-not $SkipBundle) {
    & (Join-Path $PSScriptRoot 'prepare-bundle.ps1')
}

# Locate MSBuild via vswhere (prefers VS 2026, falls back to VS 2022)
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$msbuild = $null
if (Test-Path $vswhere) {
    $msbuild = & $vswhere -latest -prerelease -requires Microsoft.Component.MSBuild -find 'MSBuild\**\Bin\MSBuild.exe' | Select-Object -First 1
}
if (-not $msbuild -or -not (Test-Path $msbuild)) {
    throw "MSBuild.exe not found. Install Visual Studio 2022 or Visual Studio 2026."
}

Write-Host "Using MSBuild: $msbuild" -ForegroundColor Cyan
$csproj = Join-Path $vsRoot 'TealKit.VisualStudio.csproj'

& $msbuild $csproj /t:Restore /p:Configuration=$Configuration /v:minimal
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

& $msbuild $csproj /t:Rebuild /p:Configuration=$Configuration /p:DeployExtension=false /v:minimal
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$vsix = Get-ChildItem -Path (Join-Path $vsRoot "bin\$Configuration") -Recurse -Filter '*.vsix' | Select-Object -First 1
if ($vsix) {
    $manifestPath = Join-Path $vsRoot 'source.extension.vsixmanifest'
    $ver = '0.1.0'
    if (Test-Path $manifestPath) {
        $m = Select-String -Path $manifestPath -Pattern 'Identity[^>]*Version="([^"]+)"'
        if ($m -and $m.Matches.Count -gt 0) { $ver = $m.Matches[0].Groups[1].Value }
    }
    $rootVsix = Join-Path $vsRoot "tealkit-vs-$ver.vsix"
    Copy-Item -Path $vsix.FullName -Destination $rootVsix -Force
    $mb = [math]::Round((Get-Item $rootVsix).Length / 1MB, 2)
    Write-Host ""
    Write-Host "[OK] Built VSIX: $rootVsix ($mb MB)" -ForegroundColor Green
    Write-Host "Install in Visual Studio 2026/2022 by double-clicking the .vsix or running:" -ForegroundColor Yellow
    Write-Host "  VSIXInstaller.exe `"$rootVsix`"" -ForegroundColor Yellow
} else {
    Write-Warning "Build succeeded, but no .vsix file was found under bin\$Configuration."
}
