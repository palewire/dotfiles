#!/usr/bin/env bash
# Link the files in this repo into your home folder.
# Anything already there is moved aside to NAME.bak, never deleted.
#
# Usage:
#   ./install.sh                  link everything and build the Claude settings file
#   ./install.sh --dry-run        show what would happen, change nothing
#   ./install.sh --pull-settings  copy ~/.claude/settings.json back into the repo,
#                                 with the private "env" block removed
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
settings=".claude/settings.json"
local_file="$HOME/.zshrc.local"

# Tracked files that are not linked into the home folder.
SKIP=(README.md LICENSE AGENTS.md install.sh secrets.sh Makefile Brewfile .pre-commit-config.yaml .github/workflows/check.yml "$settings")
# Files that only make sense on Linux (a Mac skips them).
[[ "$(uname -s)" == "Linux" ]] || SKIP+=(.xbindkeysrc)

command -v jq >/dev/null || { echo "jq is needed. Install it with: brew install jq (or sudo apt install jq)" >&2; exit 1; }

dry_run=false
pull_settings=false
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    --pull-settings) pull_settings=true ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

# Run a command, or only say what it would do when --dry-run is on.
run() {
  if $dry_run; then echo "  would run: $*"; else "$@"; fi
}

link() {
  local src="$repo/$1" dest="$HOME/$1"
  if [[ -L "$dest" && "$(readlink "$dest")" == "$src" ]]; then
    echo "already linked: $1"
    return
  fi
  run mkdir -p "$(dirname "$dest")"
  if [[ -e "$dest" || -L "$dest" ]]; then
    run mv "$dest" "$dest.bak"
    echo "moved aside:    $1 -> $1.bak"
  fi
  run ln -s "$src" "$dest"
  echo "linked:         $1"
}

# Read the ANTHROPIC_* values out of ~/.zshrc.local and print them as a JSON object.
# Starts from an empty environment so values from the current shell are ignored.
env_from_local() {
  [[ -f "$local_file" ]] || return 0
  # shellcheck disable=SC2016  # the single quotes are on purpose: bash -c expands them
  env -i HOME="$HOME" PATH="$PATH" bash -c '
    source "$1" >/dev/null 2>&1 || true
    for n in $(compgen -v ANTHROPIC_); do
      jq -n --arg k "$n" --arg v "${!n}" "{(\$k): \$v}"
    done | jq -s "add // empty"
  ' _ "$local_file"
}

# Build ~/.claude/settings.json from the repo copy plus the private env block.
build_settings() {
  local live="$HOME/$settings" env_json="" merged
  env_json="$(env_from_local)"
  if [[ -z "$env_json" && -f "$live" ]] && jq -e '.env' "$live" >/dev/null 2>&1; then
    env_json="$(jq '.env' "$live")"
    echo "note: no ANTHROPIC_ values in $local_file, so keeping the env block from the live settings."
    echo "      Add them there as plain lines like ANTHROPIC_BASE_URL=... to keep everything in one file."
  fi
  merged="$(sed "s|__HOME__|$HOME|g" "$repo/$settings")"
  if [[ -n "$env_json" ]]; then
    merged="$(jq --argjson e "$env_json" '. + {env: $e}' <<<"$merged")"
  else
    echo "note: no env block found, so the settings file will have none"
  fi
  if [[ -f "$live" ]] && [[ "$(jq -S . "$live")" == "$(jq -S . <<<"$merged")" ]]; then
    echo "settings up to date: $settings"
    return
  fi
  if [[ -e "$live" ]]; then
    run cp -p "$live" "$live.bak"
    echo "moved aside:    $settings -> $settings.bak"
  fi
  if ! $dry_run; then
    mkdir -p "$(dirname "$live")"
    (umask 077; printf '%s\n' "$merged" > "$live")
  fi
  echo "built:          $settings"
}

pull_settings_back() {
  jq 'del(.env)' "$HOME/$settings" | sed "s|$HOME|__HOME__|g" > "$repo/$settings"
  echo "copied live settings into the repo (env removed). Review with: git diff $settings"
}

if $pull_settings; then
  pull_settings_back
  exit 0
fi

cd "$repo"
while IFS= read -r f; do
  skip=false
  for s in "${SKIP[@]}"; do [[ "$f" == "$s" ]] && skip=true; done
  $skip || link "$f"
done < <(git ls-files)

build_settings

echo
echo "Not tracked, create by hand if you need them:"
echo "  ~/.zshrc.local    all private values: shell tokens, plus ANTHROPIC_* lines for Claude Code"
$dry_run && echo && echo "(dry run: nothing was changed)"
exit 0
