#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
CODEX_CONFIG_PATH=${CODEX_CONFIG_PATH:-"$HOME/.codex/config.toml"}
CODEX_AUTH_PATH=${CODEX_AUTH_PATH:-"$HOME/.codex/auth.json"}
CLAUDE_SETTINGS_PATH=${CLAUDE_SETTINGS_PATH:-"$HOME/.claude/settings.json"}
DOTENV_PATH=${DOTENV_PATH:-"$SCRIPT_DIR/.env"}

command -v jq >/dev/null || {
  echo 'jq is required. Install it with apt/brew before running this script.' >&2
  exit 127
}

if [[ ! -f "$DOTENV_PATH" ]]; then
  cp "$SCRIPT_DIR/.env.example" "$DOTENV_PATH"
fi

set_env() {
  local name="$1" value="$2" temp_file
  [[ -n "$value" ]] || return 0
  temp_file=$(mktemp)
  awk -v name="$name" -v value="$value" '
    BEGIN { replacement = name "=" value; updated = 0 }
    $0 ~ "^[[:space:]]*" name "[[:space:]]*=" {
      if (!updated) print replacement
      updated = 1
      next
    }
    { print }
    END { if (!updated) print replacement }
  ' "$DOTENV_PATH" >"$temp_file"
  mv "$temp_file" "$DOTENV_PATH"
}

toml_value() {
  local name="$1"
  sed -nE "s/^[[:space:]]*${name}[[:space:]]*=[[:space:]]*['\"]([^'\"]*)['\"].*/\1/p" "$CODEX_CONFIG_PATH" | head -n 1
}

if [[ -f "$CODEX_CONFIG_PATH" ]]; then
  set_env CODEX_MODEL "$(toml_value model)"
  set_env CODEX_MODEL_REASONING_EFFORT "$(toml_value model_reasoning_effort)"
  provider=$(sed -nE 's/^\[model_providers\.([A-Za-z0-9_-]+)\].*/\1/p' "$CODEX_CONFIG_PATH" | head -n 1)
  if [[ -n "$provider" ]]; then
    set_env CODEX_MODEL_PROVIDER "$provider"
    provider_values=$(awk -v section="[model_providers.$provider]" '
      $0 == section { in_section = 1; next }
      /^\[/ { in_section = 0 }
      in_section && $0 ~ /^[[:space:]]*(base_url|wire_api|requires_openai_auth)[[:space:]]*=/ {
        key = $0; sub(/^[[:space:]]*/, "", key); sub(/[[:space:]]*=.*/, "", key)
        value = $0; sub(/^[^=]*=[[:space:]]*"/, "", value); sub(/"[[:space:]]*$/, "", value)
        print key "=" value
      }
    ' "$CODEX_CONFIG_PATH")
    while IFS='=' read -r key value; do
      case "$key" in
        base_url) set_env CODEX_BASE_URL "$value"; set_env OPENAI_BASE_URL "$value" ;;
        wire_api) set_env CODEX_WIRE_API "$value" ;;
        requires_openai_auth) set_env CODEX_REQUIRES_OPENAI_AUTH "$value" ;;
      esac
    done <<<"$provider_values"
  fi
fi

if [[ -f "$CODEX_AUTH_PATH" ]]; then
  set_env OPENAI_API_KEY "$(jq -r '.OPENAI_API_KEY // empty' "$CODEX_AUTH_PATH")"
fi

if [[ -f "$CLAUDE_SETTINGS_PATH" ]]; then
  while IFS= read -r name; do
    value=$(jq -r --arg name "$name" '.env[$name] // empty' "$CLAUDE_SETTINGS_PATH")
    set_env "$name" "$value"
  done <<'EOF'
ANTHROPIC_API_KEY
ANTHROPIC_AUTH_TOKEN
ANTHROPIC_BASE_URL
ANTHROPIC_MODEL
ANTHROPIC_DEFAULT_SONNET_MODEL
ANTHROPIC_DEFAULT_SONNET_MODEL_NAME
ANTHROPIC_DEFAULT_OPUS_MODEL
ANTHROPIC_DEFAULT_OPUS_MODEL_NAME
ANTHROPIC_DEFAULT_HAIKU_MODEL
ANTHROPIC_DEFAULT_HAIKU_MODEL_NAME
ANTHROPIC_DEFAULT_FABLE_MODEL
ANTHROPIC_DEFAULT_FABLE_MODEL_NAME
EOF
fi

set_env BROWSER_USE_AVAILABLE_BACKENDS 'chrome,iab'
echo "Updated $DOTENV_PATH from local Codex and Claude configuration."
