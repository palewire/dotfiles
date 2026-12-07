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
  local name=$1 url=$2 interpreter=$3
  shift 3
  # Anything left over is NAME=value settings for the installer to run with.
  if $dry_run; then
    echo "  would $mode $name from $url"
  elif (($# > 0)); then
    echo "==> $mode $name"
    curl -fsSL "$url" | env "$@" "$interpreter"
  else
    echo "==> $mode $name"
    curl -fsSL "$url" | "$interpreter"
  fi
}

install_cli "Claude Code" "https://claude.ai/install.sh" bash
# Two settings for the Codex installer:
# - SHELL decides which startup file it may edit. It adds a PATH block when it
#   finds an older npm-installed Codex, even if the folder is already on PATH. A
#   plain shell sends any edit to ~/.profile, never to the tracked ~/.zshrc.
# - CODEX_NON_INTERACTIVE makes it answer no to its questions, "Start Codex now?"
#   and "Uninstall the existing Codex?", so an update never stops to ask.
install_cli "OpenAI Codex CLI" "https://chatgpt.com/codex/install.sh" sh \
  SHELL=/bin/sh CODEX_NON_INTERACTIVE=1
install_cli "GitHub Copilot CLI" "https://gh.io/copilot-install" bash
