# Restore the Codex configuration saved before AgentRouter was installed (Windows).
#   powershell -ExecutionPolicy Bypass -File .\scripts\rollback-windows.ps1 [-Backup PATH] [-RemoveKey]
param(
    [string]$Backup = '',
    [switch]$RemoveKey
)
$ErrorActionPreference = 'Stop'

$CodexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' }
$ConfigPath = Join-Path $CodexHome 'config.toml'
$BackupDir = Join-Path $CodexHome 'backups'
$KeyFile = Join-Path $CodexHome 'agentrouter-key.dpapi'

if (-not $Backup) {
    $latest = Get-ChildItem -LiteralPath $BackupDir -Filter 'config.toml.pre-agentrouter.*' -File -ErrorAction SilentlyContinue |
        Sort-Object Name | Select-Object -Last 1
    if ($latest) { $Backup = $latest.FullName }
}
if (-not $Backup -or -not (Test-Path -LiteralPath $Backup)) {
    Write-Host "No AgentRouter pre-install backup was found in $BackupDir"
    exit 1
}

$python = $null
foreach ($candidate in @(@('py', '-3'), @('python'), @('python3'))) {
    if (Get-Command $candidate[0] -ErrorAction SilentlyContinue) { $python = $candidate; break }
}
if ($python) {
    $pyPre = @($python | Select-Object -Skip 1)
    & $python[0] @pyPre -c 'import sys, tomllib; tomllib.load(open(sys.argv[1], "rb")); print("Validated backup:", sys.argv[1])' $Backup
    if ($LASTEXITCODE -ne 0) { Write-Host 'The backup is not valid TOML, so nothing was restored.'; exit 1 }
}

Write-Host "This will restore: $Backup"
Write-Host "Destination: $ConfigPath"
$answer = Read-Host 'Continue? [y/N]'
if ($answer -notmatch '^(y|yes)$') {
    Write-Host 'Cancelled.'
    exit 0
}

New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
if (Test-Path -LiteralPath $ConfigPath) {
    $recovery = Join-Path $BackupDir ('config.toml.agentrouter-state.' + (Get-Date -Format 'yyyy-MM-ddTHHmmss'))
    Copy-Item -LiteralPath $ConfigPath -Destination $recovery
    Write-Host "Saved current AgentRouter state: $recovery"
}
Copy-Item -LiteralPath $Backup -Destination $ConfigPath -Force
Write-Host 'Original Codex configuration restored.'

if ($RemoveKey) {
    if (Test-Path -LiteralPath $KeyFile) {
        Remove-Item -LiteralPath $KeyFile -Force
        Write-Host 'AgentRouter encrypted key removed.'
    } else {
        Write-Host 'No AgentRouter encrypted key was found.'
    }
}
Write-Host 'Fully quit and reopen the ChatGPT desktop app before starting a new Codex task.'
