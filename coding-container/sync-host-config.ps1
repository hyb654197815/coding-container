[CmdletBinding()]
param(
  [string]$CodexConfigPath = (Join-Path $HOME '.codex\config.toml'),
  [string]$CodexAuthPath = (Join-Path $HOME '.codex\auth.json'),
  [string]$ClaudeSettingsPath = (Join-Path $HOME '.claude\settings.json'),
  [string]$DotEnvPath = (Join-Path $PSScriptRoot '.env')
)

$ErrorActionPreference = 'Stop'

function Set-DotEnvValue {
  param([string[]]$Lines, [string]$Name, [AllowEmptyString()][string]$Value)

  # The values used by this container (URLs, model ids and API tokens) do not
  # contain whitespace. Quote unusual values so comments cannot truncate them.
  $safeValue = if ($Value -match '^[A-Za-z0-9_./,:+=@-]*$') {
    $Value
  } else {
    '"' + ($Value -replace '\\', '\\' -replace '"', '\"' -replace '\$', '$$') + '"'
  }
  $pattern = '^\s*' + [regex]::Escape($Name) + '\s*='
  $found = $false
  $updated = foreach ($line in $Lines) {
    if ($line -match $pattern) {
      $found = $true
      "$Name=$safeValue"
    } else {
      $line
    }
  }
  if (-not $found) { $updated += "$Name=$safeValue" }
  return ,$updated
}

if (-not (Test-Path -LiteralPath $DotEnvPath)) {
  Copy-Item -LiteralPath (Join-Path $PSScriptRoot '.env.example') -Destination $DotEnvPath
}
$lines = @(Get-Content -LiteralPath $DotEnvPath)

if (Test-Path -LiteralPath $CodexConfigPath) {
  $toml = Get-Content -Raw -LiteralPath $CodexConfigPath
  $match = [regex]::Match($toml, '(?m)^\s*model\s*=\s*["'']([^"'']+)["'']')
  if ($match.Success) { $lines = Set-DotEnvValue $lines 'CODEX_MODEL' $match.Groups[1].Value }
  $match = [regex]::Match($toml, '(?m)^\s*model_reasoning_effort\s*=\s*["'']([^"'']+)["'']')
  if ($match.Success) { $lines = Set-DotEnvValue $lines 'CODEX_MODEL_REASONING_EFFORT' $match.Groups[1].Value }
  $match = [regex]::Match($toml, '(?ms)\[model_providers\.([A-Za-z0-9_-]+)\].*?^\s*base_url\s*=\s*["'']([^"'']+)["'']')
  if ($match.Success) {
    $lines = Set-DotEnvValue $lines 'CODEX_MODEL_PROVIDER' $match.Groups[1].Value
    $lines = Set-DotEnvValue $lines 'CODEX_BASE_URL' $match.Groups[2].Value
    $lines = Set-DotEnvValue $lines 'OPENAI_BASE_URL' $match.Groups[2].Value
  }
  $match = [regex]::Match($toml, '(?ms)\[model_providers\.([A-Za-z0-9_-]+)\].*?^\s*wire_api\s*=\s*["'']([^"'']+)["'']')
  if ($match.Success) { $lines = Set-DotEnvValue $lines 'CODEX_WIRE_API' $match.Groups[2].Value }
  $match = [regex]::Match($toml, '(?ms)\[model_providers\.([A-Za-z0-9_-]+)\].*?^\s*requires_openai_auth\s*=\s*(true|false)')
  if ($match.Success) { $lines = Set-DotEnvValue $lines 'CODEX_REQUIRES_OPENAI_AUTH' $match.Groups[2].Value }
}

if (Test-Path -LiteralPath $CodexAuthPath) {
  $auth = Get-Content -Raw -LiteralPath $CodexAuthPath | ConvertFrom-Json
  if ($auth.OPENAI_API_KEY) { $lines = Set-DotEnvValue $lines 'OPENAI_API_KEY' ([string]$auth.OPENAI_API_KEY) }
}

if (Test-Path -LiteralPath $ClaudeSettingsPath) {
  $settings = Get-Content -Raw -LiteralPath $ClaudeSettingsPath | ConvertFrom-Json
  $env = $settings.env
  foreach ($name in @(
    'ANTHROPIC_API_KEY', 'ANTHROPIC_AUTH_TOKEN', 'ANTHROPIC_BASE_URL', 'ANTHROPIC_MODEL',
    'ANTHROPIC_DEFAULT_SONNET_MODEL', 'ANTHROPIC_DEFAULT_SONNET_MODEL_NAME',
    'ANTHROPIC_DEFAULT_OPUS_MODEL', 'ANTHROPIC_DEFAULT_OPUS_MODEL_NAME',
    'ANTHROPIC_DEFAULT_HAIKU_MODEL', 'ANTHROPIC_DEFAULT_HAIKU_MODEL_NAME',
    'ANTHROPIC_DEFAULT_FABLE_MODEL', 'ANTHROPIC_DEFAULT_FABLE_MODEL_NAME'
  )) {
    $property = $env.PSObject.Properties[$name]
    if ($property -and $null -ne $property.Value) {
      $lines = Set-DotEnvValue $lines $name ([string]$property.Value)
    }
  }
}

$lines = Set-DotEnvValue $lines 'BROWSER_USE_AVAILABLE_BACKENDS' 'chrome,iab'
# `utf8NoBOM` is not a valid Set-Content encoding name in Windows PowerShell
# 5.1. Use the .NET API so the script works in both Windows PowerShell and
# PowerShell 7 without adding a BOM that can confuse dotenv parsers.
$utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
$dotenvText = ($lines -join [Environment]::NewLine) + [Environment]::NewLine
[System.IO.File]::WriteAllText($DotEnvPath, $dotenvText, $utf8NoBom)
Write-Host "Updated $DotEnvPath from local Codex and Claude configuration. Secrets were written only to the ignored .env file."
