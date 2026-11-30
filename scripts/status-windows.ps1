# Check the AgentRouter setup on Windows without making an API request. Never prints the key.
#   powershell -ExecutionPolicy Bypass -File .\scripts\status-windows.ps1
$ErrorActionPreference = 'Stop'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$CodexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' }
$ConfigPath = Join-Path $CodexHome 'config.toml'
$KeyFile = Join-Path $CodexHome 'agentrouter-key.dpapi'

if (-not (Test-Path -LiteralPath $ConfigPath)) {
    Write-Host "Configuration not found: $ConfigPath"
    exit 1
}

$python = $null
foreach ($candidate in @(@('py', '-3'), @('python'), @('python3'))) {
    if (Get-Command $candidate[0] -ErrorAction SilentlyContinue) { $python = $candidate; break }
}
if (-not $python) {
    Write-Host 'Python 3.11 or newer is required.'
    exit 1
}
$pyPre = @($python | Select-Object -Skip 1)
& $python[0] @pyPre (Join-Path $ScriptDir 'show_status.py') $ConfigPath
if ($LASTEXITCODE -ne 0) { exit 1 }

if (-not (Test-Path -LiteralPath $KeyFile)) {
    Write-Host 'Encrypted key: missing'
    exit 1
}
try {
    $secure = Get-Content -Raw -LiteralPath $KeyFile | ConvertTo-SecureString
    if ($secure.Length -gt 0) { Write-Host 'Encrypted key: present, and this Windows user can decrypt it' }
    else { Write-Host 'Encrypted key: empty'; exit 1 }
} catch {
    Write-Host 'Encrypted key: present, but this Windows user cannot decrypt it. Run the installer again.'
    exit 1
}
