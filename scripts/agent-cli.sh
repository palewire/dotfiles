#!/usr/bin/env bash
# Install or refresh the standalone coding-agent CLIs.
# Usage: ./scripts/agent-cli.sh install|update [--dry-run]
set -euo pipefail

mode=install
dry_run=false
for arg in "$@"; do
  case "$arg" in
    install|update) mode=$arg ;;
    --dry-run) dry_run=true ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

case "$(uname -s)" in
  Darwin|Linux) ;;
  *) echo "Coding-agent CLIs are supported here only on macOS and Linux." >&2; exit 1 ;;
esac

install_cli() {
  local name=$1 url=$2 interpreter=$3 profile_shell=${4:-}
  if $dry_run; then
    echo "  would $mode $name from $url"
  elif [[ -n $profile_shell ]]; then
    echo "==> $mode $name"
    # SHELL decides which startup file the installer may edit. A plain shell
    # sends any edit to ~/.profile, never to the tracked ~/.zshrc.
    curl -fsSL "$url" | env SHELL="$profile_shell" "$interpreter"
  else
    echo "==> $mode $name"
    curl -fsSL "$url" | "$interpreter"
  fi
}

install_cli "Claude Code" "https://claude.ai/install.sh" bash
# The Codex installer adds a PATH block to a startup file when it finds an older
# npm-installed Codex, even if the folder is already on PATH.
install_cli "OpenAI Codex CLI" "https://chatgpt.com/codex/install.sh" sh /bin/sh
install_cli "GitHub Copilot CLI" "https://gh.io/copilot-install" bash
