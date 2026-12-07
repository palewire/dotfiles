#!/usr/bin/env bash
# Install the current Cloudflare and Vercel CLIs with pnpm and fnm's latest LTS.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if (($# > 1)); then echo "Unexpected arguments." >&2; exit 1; fi
case "${1:-}" in
  --dry-run)
    echo "  would install the latest LTS Node with fnm and update cf and vercel with pnpm"
    exit 0 ;;
  "") ;;
  *) echo "Unknown option: $1" >&2; exit 1 ;;
esac
"$repo/scripts/check-worktree.sh"

case "$(uname -s)" in
  Darwin) export PNPM_HOME="$HOME/Library/pnpm" ;;
  Linux) export PNPM_HOME="$HOME/.local/share/pnpm" ;;
  *) echo "Only macOS and Ubuntu are supported." >&2; exit 1 ;;
esac

for tool in brew fnm; do
  command -v "$tool" >/dev/null || {
    echo "$tool is missing; install the Brewfile tools first with make brew." >&2
    exit 1
  }
done
pnpm_prefix="$(brew --prefix pnpm)" || {
  echo "Could not find Homebrew's pnpm; install the Brewfile tools first with make brew." >&2
  exit 1
}
pnpm_bin="$pnpm_prefix/bin/pnpm"
if [[ ! -x "$pnpm_bin" ]]; then
  echo "Homebrew's pnpm is missing; install the Brewfile tools first with make brew." >&2
  exit 1
fi
mkdir -p "$PNPM_HOME"
export PATH="$PNPM_HOME:$PATH"

# Avoid an inherited fnm setting enabling Corepack, which recent Node releases
# no longer bundle. Keep any existing default Node version unchanged.
if ! env FNM_COREPACK_ENABLED=false fnm install --lts; then
  echo "Could not install the latest LTS Node; check the network and retry make deployment-tools." >&2
  exit 1
fi
if ! env FNM_COREPACK_ENABLED=false fnm exec --using=lts-latest "$pnpm_bin" \
  --config.engine-strict=true --config.global-bin-dir="$PNPM_HOME" \
  add --global --allow-build=workerd cf@latest vercel@latest; then
  echo "Could not install cf and vercel; check Node requirements and the network, then retry make deployment-tools." >&2
  exit 1
fi
echo "Cloudflare and Vercel CLIs installed or updated in $PNPM_HOME."
echo "Only Cloudflare's workerd build was approved; see README."
