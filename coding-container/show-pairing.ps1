[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$lines = @(docker compose logs --no-color --tail=300 orca-coding 2>$null)
$readyLine = $lines | Where-Object { $_ -match 'orca_server_ready' } | Select-Object -Last 1
if (-not $readyLine) {
  throw 'No orca_server_ready event found. Run docker compose up -d and try again.'
}

$jsonText = $readyLine -replace '^.*?\|\s*', ''
$ready = $jsonText | ConvertFrom-Json
if (-not $ready.pairing.available) {
  throw "Pairing is unavailable: $($ready.pairing.reason)"
}

Write-Host "Pairing URL: $($ready.pairing.url)"
Write-Host "Web URL:     $($ready.pairing.webClientUrl)"
Write-Host "Endpoint:    $($ready.pairing.endpoint)"
