#!/usr/bin/env bash
set -Eeuo pipefail

if ((EUID == 0)); then
  chown -R --no-dereference coder:coder \
    "$HOME/.orca" "$HOME/.local/bin" "$HOME/.codex" "$HOME/.claude" \
    "$HOME/.config/orca" "$HOME/.config/git" "$HOME/.cache" "$HOME/.local/share" \
    "$HOME/.ssh" \
    "$ORCA_PROJECT_ROOT" \
    2>/dev/null || true
fi

case "$ORCA_PAIRING_ADDRESS" in
  0.0.0.0|::|'*')
    echo "ORCA_PAIRING_ADDRESS must be a reachable host, not a wildcard listener address" >&2
    exit 64
    ;;
esac

if [[ ! "$ORCA_PORT" =~ ^[0-9]+$ ]] || ((ORCA_PORT < 1 || ORCA_PORT > 65535)); then
  echo "ORCA_PORT must be an integer between 1 and 65535" >&2
  exit 64
fi

toml_string() {
  local value="${1-}"
  value=${value//\\/\\\\}
  value=${value//\"/\\\"}
  printf '"%s"' "$value"
}

write_codex_auth() {
  local auth_file="$CODEX_HOME/auth.json"
  if [[ -z "${OPENAI_API_KEY:-}" ]]; then
    return
  fi

  # Codex and Orca's account discovery use this file for API-key auth. Keep it
  # in the writable persistent volume and never bake it into the image.
  local tmp_file
  tmp_file=$(mktemp)
  jq -n --arg key "$OPENAI_API_KEY" '{OPENAI_API_KEY: $key, auth_mode: "apikey"}' >"$tmp_file"
  mv "$tmp_file" "$auth_file"
  chmod 0600 "$auth_file"
}

sync_ssh_config() {
  local source_dir=/mnt/host-config/ssh
  local target_dir="$HOME/.ssh"
  [[ -d "$source_dir" ]] || return

  mkdir -p "$target_dir"
  # Import only standard SSH client material. The source is an explicit,
  # read-only user-provided mount and is never copied into the image.
  for name in known_hosts config id_rsa id_ecdsa id_ed25519 id_dsa; do
    if [[ -f "$source_dir/$name" ]]; then
      cp "$source_dir/$name" "$target_dir/$name"
    fi
  done
  for public_key in "$source_dir"/*.pub; do
    [[ -f "$public_key" ]] || continue
    cp "$public_key" "$target_dir/$(basename "$public_key")"
  done
  chmod 0700 "$target_dir"
  find "$target_dir" -maxdepth 1 -type f -name 'id_*' ! -name '*.pub' -exec chmod 0600 {} +
  find "$target_dir" -maxdepth 1 -type f -name '*.pub' -exec chmod 0644 {} +
  [[ ! -f "$target_dir/known_hosts" ]] || chmod 0644 "$target_dir/known_hosts"
  [[ ! -f "$target_dir/config" ]] || chmod 0600 "$target_dir/config"
}

write_codex_config() {
  # Keep the generated file Linux-native. Host config.toml may contain Windows
  # paths and commands that cannot run in this container.
  if [[ -z "${CODEX_MODEL:-}" && -z "${CODEX_BASE_URL:-}" ]]; then
    return
  fi

  local provider="${CODEX_MODEL_PROVIDER:-custom}"
  local config_file="$CODEX_HOME/config.toml"
  {
    [[ -n "${CODEX_MODEL:-}" ]] && printf 'model = %s\n' "$(toml_string "$CODEX_MODEL")"
    printf 'model_provider = %s\n' "$(toml_string "$provider")"
    [[ -n "${CODEX_MODEL_REASONING_EFFORT:-}" ]] && printf 'model_reasoning_effort = %s\n' "$(toml_string "$CODEX_MODEL_REASONING_EFFORT")"
    if [[ -n "${CODEX_BASE_URL:-}" ]]; then
      printf '\n[model_providers.%s]\n' "$provider"
      printf 'name = %s\n' "$(toml_string "$provider")"
      printf 'wire_api = %s\n' "$(toml_string "${CODEX_WIRE_API:-responses}")"
      printf 'requires_openai_auth = %s\n' "${CODEX_REQUIRES_OPENAI_AUTH:-true}"
      printf 'base_url = %s\n' "$(toml_string "$CODEX_BASE_URL")"
    fi
  } >"$config_file"
}

write_claude_settings() {
  local settings_file="$CLAUDE_CONFIG_DIR/settings.json"
  if [[ ! -f "$settings_file" ]]; then
    return
  fi

  # Keep user settings, but make model/API values from Compose authoritative.
  # This also updates an already-initialized persistent Claude volume.
  local tmp_file
  tmp_file=$(mktemp)
  if jq \
    --arg api_key "${ANTHROPIC_API_KEY:-}" \
    --arg auth_token "${ANTHROPIC_AUTH_TOKEN:-}" \
    --arg base_url "${ANTHROPIC_BASE_URL:-}" \
    --arg model "${ANTHROPIC_MODEL:-}" \
    --arg sonnet "${ANTHROPIC_DEFAULT_SONNET_MODEL:-}" \
    --arg sonnet_name "${ANTHROPIC_DEFAULT_SONNET_MODEL_NAME:-}" \
    --arg opus "${ANTHROPIC_DEFAULT_OPUS_MODEL:-}" \
    --arg opus_name "${ANTHROPIC_DEFAULT_OPUS_MODEL_NAME:-}" \
    --arg haiku "${ANTHROPIC_DEFAULT_HAIKU_MODEL:-}" \
    --arg haiku_name "${ANTHROPIC_DEFAULT_HAIKU_MODEL_NAME:-}" \
    --arg fable "${ANTHROPIC_DEFAULT_FABLE_MODEL:-}" \
    --arg fable_name "${ANTHROPIC_DEFAULT_FABLE_MODEL_NAME:-}" \
    '.env = ((.env // {})
      + (if $api_key != "" then {ANTHROPIC_API_KEY: $api_key} else {} end)
      + (if $auth_token != "" then {ANTHROPIC_AUTH_TOKEN: $auth_token} else {} end)
      + (if $base_url != "" then {ANTHROPIC_BASE_URL: $base_url} else {} end)
      + (if $model != "" then {ANTHROPIC_MODEL: $model} else {} end)
      + (if $sonnet != "" then {ANTHROPIC_DEFAULT_SONNET_MODEL: $sonnet} else {} end)
      + (if $sonnet_name != "" then {ANTHROPIC_DEFAULT_SONNET_MODEL_NAME: $sonnet_name} else {} end)
      + (if $opus != "" then {ANTHROPIC_DEFAULT_OPUS_MODEL: $opus} else {} end)
      + (if $opus_name != "" then {ANTHROPIC_DEFAULT_OPUS_MODEL_NAME: $opus_name} else {} end)
      + (if $haiku != "" then {ANTHROPIC_DEFAULT_HAIKU_MODEL: $haiku} else {} end)
      + (if $haiku_name != "" then {ANTHROPIC_DEFAULT_HAIKU_MODEL_NAME: $haiku_name} else {} end)
      + (if $fable != "" then {ANTHROPIC_DEFAULT_FABLE_MODEL: $fable} else {} end)
      + (if $fable_name != "" then {ANTHROPIC_DEFAULT_FABLE_MODEL_NAME: $fable_name} else {} end))' \
    "$settings_file" >"$tmp_file"; then
    mv "$tmp_file" "$settings_file"
  else
    rm -f "$tmp_file"
  fi
}

mkdir -p "$HOME/.orca" "$HOME/.local/bin" "$HOME/.codex" "$HOME/.claude" "$ORCA_PROJECT_ROOT" "$(dirname "$GIT_CONFIG_GLOBAL")"
# Import only portable auth/settings files. Model configuration is generated
# below from environment variables, so Windows-only host paths are excluded.
if [[ -f /mnt/host-config/codex/auth.json && ! -e "$CODEX_HOME/auth.json" ]]; then
  cp /mnt/host-config/codex/auth.json "$CODEX_HOME/auth.json"
fi
if [[ -f /mnt/host-config/claude/settings.json && ! -e "$CLAUDE_CONFIG_DIR/settings.json" ]]; then
  cp /mnt/host-config/claude/settings.json "$CLAUDE_CONFIG_DIR/settings.json"
fi
sync_ssh_config
write_codex_auth
write_codex_config
write_claude_settings

# Git refuses repositories owned by a different host UID. Root development
# mode intentionally permits repositories from any host/container UID.
if ((EUID == 0)); then
  git config --global --replace-all safe.directory '*' >/dev/null 2>&1 || true
else
  git config --global --add safe.directory "$ORCA_PROJECT_ROOT" >/dev/null 2>&1 || true
fi
if [[ -n "${GIT_USER_NAME:-}" ]]; then
  git config --global user.name "$GIT_USER_NAME"
fi
if [[ -n "${GIT_USER_EMAIL:-}" ]]; then
  git config --global user.email "$GIT_USER_EMAIL"
fi

exec /opt/orca/squashfs-root/AppRun \
  --no-sandbox \
  serve \
  --json \
  --port "$ORCA_PORT" \
  --pairing-address "$ORCA_PAIRING_ADDRESS" \
  --project-root "$ORCA_PROJECT_ROOT" \
  "$@"
