# AgentRouter GPT-6.2 Astra setup for Codex on Windows.
# Run from the repository folder:
#   powershell -ExecutionPolicy Bypass -File .\scripts\install-windows.ps1
$ErrorActionPreference = 'Stop'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$CodexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' }
$ConfigPath = Join-Path $CodexHome 'config.toml'
$KeyFile = Join-Path $CodexHome 'agentrouter-key.dpapi'

if ($env:OS -ne 'Windows_NT') {
    Write-Host 'This installer is for Windows. On macOS use ./scripts/install-macos.sh.'
    exit 1
}

function Get-Python {
    # Returns the command (plus launcher flag) for Python 3.11+, or $null.
    foreach ($candidate in @(@('py', '-3'), @('python'), @('python3'))) {
        if (Get-Command $candidate[0] -ErrorAction SilentlyContinue) {
            $pyArgs = @($candidate | Select-Object -Skip 1) + @('-c', 'import sys; raise SystemExit(sys.version_info < (3, 11))')
            & $candidate[0] @pyArgs 2>$null
            if ($LASTEXITCODE -eq 0) { return , $candidate }
        }
    }
    return $null
}

$Python = Get-Python
if (-not $Python) {
    Write-Host 'Python 3.11 or newer is required. Install it from python.org and tick "Add python.exe to PATH".'
    exit 1
}
if (-not (Get-Command codex -ErrorAction SilentlyContinue)) {
    Write-Host 'Codex was not found. Install or update the ChatGPT desktop app / Codex CLI first.'
    exit 1
}

Write-Host 'AgentRouter GPT-6.2 Astra setup for Codex (Windows)'
Write-Host "Configuration: $ConfigPath"
Write-Host ''
Write-Host 'Your existing configuration will be validated and backed up before editing.'
Write-Host 'Your API key will be encrypted for your Windows user only (DPAPI) and will not be displayed.'
Write-Host ''
$answer = Read-Host 'Continue? [y/N]'
if ($answer -notmatch '^(y|yes)$') {
    Write-Host 'Cancelled.'
    exit 0
}

$pyCmd = $Python[0]
$pyPre = @($Python | Select-Object -Skip 1)
& $pyCmd @pyPre (Join-Path $ScriptDir 'merge_config.py') --config $ConfigPath --auth dpapi --key-file $KeyFile
if ($LASTEXITCODE -ne 0) {
    Write-Host 'The configuration merge failed, so nothing else was changed.'
    exit 1
}

Write-Host ''
$secure = Read-Host 'Paste your AgentRouter API key (it stays hidden), then press Enter' -AsSecureString
if ($secure.Length -eq 0) {
    Write-Host 'No key was entered. Run the installer again to add it.'
    exit 1
}
New-Item -ItemType Directory -Force -Path $CodexHome | Out-Null
ConvertFrom-SecureString $secure | Set-Content -LiteralPath $KeyFile -Encoding ASCII

Write-Host ''
Write-Host "Setup complete. The key is encrypted at $KeyFile and only your Windows user can decrypt it."
Write-Host 'Run .\scripts\status-windows.ps1, then .\scripts\test-windows.ps1.'
Write-Host 'Fully quit and reopen the ChatGPT desktop app before starting a new Codex task.'
