# One harmless connection test through AgentRouter on Windows.
#   powershell -ExecutionPolicy Bypass -File .\scripts\test-windows.ps1
$ErrorActionPreference = 'Continue'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

if (-not (Get-Command codex -ErrorAction SilentlyContinue)) {
    Write-Host 'Codex was not found.'
    exit 1
}

& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $ScriptDir 'status-windows.ps1')
if ($LASTEXITCODE -ne 0) {
    Write-Host 'Local setup validation failed, so the API test was not attempted.'
    exit 1
}

$testDir = Join-Path ([IO.Path]::GetTempPath()) ("agentrouter-codex-test-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $testDir | Out-Null
$outputFile = Join-Path ([IO.Path]::GetTempPath()) ("agentrouter-codex-output-" + [guid]::NewGuid() + ".txt")

try {
    Write-Host ''
    Write-Host 'Sending only a fixed confirmation prompt from an empty temporary folder...'
    $null | & codex exec `
        -c model_providers.agentrouter.request_max_retries=0 `
        -c model_providers.agentrouter.stream_max_retries=0 `
        --ephemeral `
        --skip-git-repo-check `
        --sandbox read-only `
        --ignore-rules `
        --color never `
        -C $testDir `
        'Reply with exactly: AGENTROUTER_OK' 2>&1 | Tee-Object -FilePath $outputFile
    $codexStatus = $LASTEXITCODE
    $output = Get-Content -Raw -LiteralPath $outputFile

    if ($output -match 'AGENTROUTER_OK' -and $codexStatus -eq 0) {
        Write-Host ''
        Write-Host 'SUCCESS: Codex received a GPT-6.2 Astra response through AgentRouter.'
        exit 0
    }
    if ($output -match '402|Budget pool quota has been exhausted') {
        Write-Host ''
        Write-Host 'AGENTROUTER POOL EXHAUSTED: Authentication and routing reached AgentRouter,'
        Write-Host 'but the shared resource pool currently has no capacity.'
        Write-Host 'Open https://agentrouter.org/ and check the live System Notice.'
        exit 2
    }
    if ($output -match '401|unauthorized') {
        Write-Host ''
        Write-Host 'AUTHENTICATION ERROR: Check the encrypted key and the key status on AgentRouter.'
        exit 3
    }
    Write-Host ''
    Write-Host 'TEST FAILED: Review the output above and TROUBLESHOOTING.md.'
    if ($codexStatus) { exit $codexStatus } else { exit 1 }
} finally {
    Remove-Item -Recurse -Force -LiteralPath $testDir -ErrorAction SilentlyContinue
    Remove-Item -Force -LiteralPath $outputFile -ErrorAction SilentlyContinue
}
