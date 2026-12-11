<#
.SYNOPSIS
  Syncs tealkit.exe, sqlite3.dll, starter skills, and the shared cli.vscode WebView UI
  into cli.vs/Resources/ before building the Visual Studio VSIX.
#>
$ErrorActionPreference = 'Stop'

$vsRoot      = Split-Path $PSScriptRoot -Parent
$repoRoot    = Split-Path $vsRoot -Parent
$resRoot     = Join-Path $vsRoot 'Resources'
$binDir      = Join-Path $resRoot 'bin'
$libDir      = Join-Path $resRoot 'lib'
$skillsDir   = Join-Path $resRoot 'skills'
$webviewDir  = Join-Path $resRoot 'webview'

foreach ($d in @($resRoot, $binDir, $libDir, $skillsDir, $webviewDir)) {
    if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
}

# 1. Copy tealkit.exe
$exeCandidates = @(
    (Join-Path $repoRoot 'cli\build\cli\bundle\bin\tealkit.exe'),
    (Join-Path $repoRoot 'cli\tealkit.exe')
)
$exeSrc = $exeCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $exeSrc) {
    throw "tealkit.exe not found. Build TealKit CLI first (cli\deploy.ps1 or dart build cli)."
}
Copy-Item -Path $exeSrc -Destination (Join-Path $binDir 'tealkit.exe') -Force
$exeMb = [math]::Round((Get-Item $exeSrc).Length / 1MB, 2)
Write-Host "[prepare-bundle] Bundled Resources/bin/tealkit.exe ($exeMb MB)" -ForegroundColor Green

# 2. Copy sqlite3.dll
$sqliteCandidates = @(
    (Join-Path $repoRoot 'cli\build\cli\bundle\lib\sqlite3.dll'),
    (Join-Path $repoRoot 'cli.vscode\bin\sqlite3.dll')
)
$sqliteSrc = $sqliteCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($sqliteSrc) {
    Copy-Item -Path $sqliteSrc -Destination (Join-Path $libDir 'sqlite3.dll') -Force
    Write-Host "[prepare-bundle] Bundled Resources/lib/sqlite3.dll" -ForegroundColor Green
}

# 3. Copy starter skills
$cliSkills = Join-Path $repoRoot 'cli\skills'
if (Test-Path $cliSkills) {
    Get-ChildItem -Path $cliSkills -Filter '*.md' -File | ForEach-Object {
        Copy-Item -Path $_.FullName -Destination (Join-Path $skillsDir $_.Name) -Force
    }
    Write-Host "[prepare-bundle] Synced starter skills" -ForegroundColor Green
}

# 4. Copy shared WebView media (chat.js, chat.css, ideBridge.js, icon.png, etc.)
$vscodeMedia = Join-Path $repoRoot 'cli.vscode\media'
Copy-Item -Path (Join-Path $vscodeMedia '*') -Destination $webviewDir -Recurse -Force
$iconSrc = Join-Path $vscodeMedia 'icon.png'
if (Test-Path $iconSrc) {
    Copy-Item -Path $iconSrc -Destination (Join-Path $resRoot 'icon.png') -Force
}

# 5. Generate Resources/webview/index.html directly from cli.vscode/src/chatViewProvider.ts
$providerFile = Join-Path $repoRoot 'cli.vscode\src\chatViewProvider.ts'
$tsContent = [System.IO.File]::ReadAllText($providerFile, [System.Text.Encoding]::UTF8)
$startIdx = $tsContent.IndexOf('<!DOCTYPE html>')
$endIdx   = $tsContent.LastIndexOf('</html>')
if ($startIdx -lt 0 -or $endIdx -lt 0) {
    throw "Could not locate HTML template inside $providerFile"
}
$html = $tsContent.Substring($startIdx, ($endIdx + 7) - $startIdx)
# Remove VS Code CSP meta tag (WebView2 virtual host serves local assets directly)
$html = [System.Text.RegularExpressions.Regex]::Replace($html, '<meta http-equiv="Content-Security-Policy"[^>]*>', '')
$html = $html.Replace('${styleUri}', 'chat.css')
$html = $html.Replace('${iconUri}', 'icon.png')
$html = $html.Replace('in VS Code Editor', 'in Visual Studio Editor')
$html = $html.Replace('in VS Code', 'in Visual Studio')
$html = $html.Replace('<script src="${scriptUri}"></script>', "<script src=`"ideBridge.js`"></script>`r`n  <script src=`"chat.js`"></script>")

[System.IO.File]::WriteAllText((Join-Path $webviewDir 'index.html'), $html, [System.Text.UTF8Encoding]::new($false))
Write-Host "[prepare-bundle] Generated Resources/webview/index.html from shared cli.vscode template" -ForegroundColor Green
