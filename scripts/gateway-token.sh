#!/usr/bin/env bash
# Print the company gateway token (TR_GATEWAY_TOKEN) and nothing else. Codex runs this
# to get its token, because the Codex desktop app is started from the Dock and never sees
# the variables a shell loads from ~/.zshrc.local. The value is read only when asked for
# and is never written anywhere else. Usage: scripts/gateway-token.sh
set -uo pipefail

local_file="${GATEWAY_TOKEN_FILE:-$HOME/.zshrc.local}"
token="${TR_GATEWAY_TOKEN:-}"
if [[ -z $token && -r $local_file ]]; then
  # shellcheck disable=SC2016  # the single quotes are on purpose: bash -c expands them
  token="$(env -i HOME="$HOME" PATH="$PATH" bash -c 'source "$1" >/dev/null 2>&1 || true; printf "%s" "${TR_GATEWAY_TOKEN:-}"' _ "$local_file" 2>/dev/null || true)"
fi
if [[ -z $token ]]; then
  echo "gateway-token: no TR_GATEWAY_TOKEN in the environment or in $local_file" >&2
  exit 1
fi
printf '%s\n' "$token"
