# Copy the latest Windows app configurations into keymaps/, then commit and push
# if anything changed. Apps that are not installed are skipped with a warning.
#
# Usually called through sync-config.cmd or ./sync-config (Git Bash) at the repo root.

$ErrorActionPreference = "Stop"
if (Get-Variable -Name PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue) {
    $PSNativeCommandUseErrorActionPreference = $false
}

$repoRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location -LiteralPath $repoRoot

$script:copied = 0
$script:skipped = 0

function Copy-IfExists {
    param(
        [string]$Source,
        [string]$Destination
    )
    $dest = Join-Path $repoRoot $Destination
    if ($Source -and (Test-Path -LiteralPath $Source -PathType Leaf)) {
        $destDir = Split-Path -Parent $dest
        if (-not (Test-Path -LiteralPath $destDir)) {
            New-Item -ItemType Directory -Path $destDir | Out-Null
        }
        Copy-Item -LiteralPath $Source -Destination $dest -Force
        Write-Host "  copied  $Destination"
        $script:copied++
    }
    else {
        Write-Warning "  skipped $Destination (not found: $Source)"
        $script:skipped++
    }
}

function Invoke-Git {
    & git @args
    if ($LASTEXITCODE -ne 0) {
        throw "git $($args -join ' ') failed with exit code $LASTEXITCODE."
    }
}

# Never commit to master: syncs go on a sync-config-YYYY-MM-DD branch.
# If today's branch already exists, switch to it before copying so the copies
# land on top of it (switching after copying would conflict).
$today = Get-Date -Format 'yyyy-MM-dd'
$branch = "sync-config-$today"
if ((& git rev-parse --abbrev-ref HEAD).Trim() -ne $branch) {
    & git show-ref --verify --quiet "refs/heads/$branch"
    if ($LASTEXITCODE -eq 0) {
        Invoke-Git switch $branch
    }
}

Write-Host "Syncing Windows configs into $repoRoot\keymaps"

Write-Host "Cursor"
Copy-IfExists "$env:APPDATA\Cursor\User\keybindings.json" "keymaps\cursor\keybindings_windows.json"
Copy-IfExists "$env:APPDATA\Cursor\User\settings.json"    "keymaps\cursor\setting-vscode-windows.json"
# Export to a temp file first so a failed export never wipes the committed list.
$extTmp = [System.IO.Path]::GetTempFileName()
try {
    & (Join-Path $repoRoot "keymaps\cursor\export-extensions.ps1") -OutputPath $extTmp | Out-Null
    if ((Get-Item -LiteralPath $extTmp).Length -eq 0) { throw "no extensions returned" }
    Move-Item -LiteralPath $extTmp -Destination (Join-Path $repoRoot "keymaps\cursor\extensions.txt") -Force
    Write-Host "  copied  keymaps\cursor\extensions.txt"
    $script:copied++
}
catch {
    Remove-Item -LiteralPath $extTmp -ErrorAction SilentlyContinue
    Write-Warning "  skipped keymaps\cursor\extensions.txt (Cursor CLI export failed: $_)"
    $script:skipped++
}

Write-Host "Visual Studio Code"
Copy-IfExists "$env:APPDATA\Code\User\keybindings.json" "keymaps\visual-studio-code\keybindings-windows.json"
Copy-IfExists "$env:APPDATA\Code\User\settings.json"    "keymaps\visual-studio-code\settings-windows.json"

Write-Host "Sublime Text 4"
Copy-IfExists "$env:APPDATA\Sublime Text\Packages\User\Default (Windows).sublime-keymap" "keymaps\sublime-4\keymap-windows.json"
Copy-IfExists "$env:APPDATA\Sublime Text\Packages\User\Preferences.sublime-settings"      "keymaps\sublime-4\settings-windows.json"

Write-Host "ReSharper"
Copy-IfExists "$env:APPDATA\JetBrains\Shared\vAny\GlobalSettingsStorage.DotSettings" "keymaps\resharper\Resharper.DotSettings"

Write-Host "Visual Studio"
# Visual Studio auto-saves to Documents\Visual Studio <version>\Settings\CurrentSettings.vssettings.
$documents = [Environment]::GetFolderPath("MyDocuments")
$vsSettings = Get-ChildItem -Path $documents -Directory -Filter "Visual Studio *" -ErrorAction SilentlyContinue |
    ForEach-Object { Join-Path $_.FullName "Settings\CurrentSettings.vssettings" } |
    Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
    Sort-Object { (Get-Item -LiteralPath $_).LastWriteTime } -Descending |
    Select-Object -First 1
if (-not $vsSettings) {
    $vsSettings = Join-Path $documents "Visual Studio 2022\Settings\CurrentSettings.vssettings"
}
Copy-IfExists $vsSettings "keymaps\visual-studio\CurrentSettings.vssettings"

Write-Host "CCleaner"
Copy-IfExists "$env:ProgramFiles\CCleaner\ccleaner.ini" "keymaps\ccleaner\ccleaner.ini"

Write-Host "Done: $script:copied copied, $script:skipped skipped."

# Commit and push if keymaps/ changed.
$changes = & git status --porcelain -- keymaps
if (-not $changes) {
    Write-Host "No config changes."
    exit 0
}

Invoke-Git status --short -- keymaps

# Create today's branch from the current branch (local changes carry over).
if ((& git rev-parse --abbrev-ref HEAD).Trim() -ne $branch) {
    Invoke-Git switch -c $branch
}

Invoke-Git add -- keymaps
Invoke-Git commit -m "Sync configs from windows $today"
Invoke-Git push -u origin $branch
Write-Host "Pushed config changes to $branch."
