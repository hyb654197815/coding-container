#!/usr/bin/env bash
set -Eeuo pipefail

command -v jq >/dev/null || {
  echo 'jq is required. Install it with apt/brew before running this script.' >&2
  exit 127
}

line=$(docker compose logs --no-color --tail=300 orca-coding 2>/dev/null | grep 'orca_server_ready' | tail -n 1 || true)
[[ -n "$line" ]] || {
  echo 'No orca_server_ready event found. Run docker compose up -d first.' >&2
  exit 1
}

json=${line#*| }
[[ "$(jq -r '.pairing.available' <<<"$json")" == true ]] || {
  echo "Pairing is unavailable: $(jq -r '.pairing.reason // "unknown"' <<<"$json")" >&2
  exit 1
}
jq -r '"Pairing URL: " + .pairing.url, "Web URL:     " + .pairing.webClientUrl, "Endpoint:    " + .pairing.endpoint' <<<"$json"
