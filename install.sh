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
SKIP=(README.md LICENSE CHANGELOG.md RELEASING.md AGENTS.md install.sh bootstrap.sh secrets.sh doctor.sh Makefile Brewfile Brewfile.mac .gitconfig .pre-commit-config.yaml "$settings")
SKIP+=(.config/ghostty/config .config/ghostty/start)

dry_run=false
pull_settings=false
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    --pull-settings) pull_settings=true ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

if $dry_run && $pull_settings; then
  echo "--dry-run cannot be combined with --pull-settings." >&2
  exit 1
fi
if ! $dry_run && ! $pull_settings; then "$repo/scripts/check-worktree.sh"; fi
command -v jq >/dev/null || { echo "jq is needed. Install it with: brew install jq (or sudo apt install jq)" >&2; exit 1; }

# Run a command, or only say what it would do when --dry-run is on.
run() {
  if $dry_run; then echo "  would run: $*"; else "$@"; fi
}

# Link repo path $1 to home path $2 (defaults to the same path).
link() {
  local src="$repo/$1" dest="$HOME/${2:-$1}"
  if [[ -L "$dest" && "$(readlink "$dest")" == "$src" ]]; then
    echo "already linked: ${2:-$1}"
    return
  fi
  run mkdir -p "$(dirname "$dest")"
  if [[ -e "$dest" || -L "$dest" ]]; then
    run mv "$dest" "$dest.bak"
    echo "moved aside:    ${2:-$1} -> ${2:-$1}.bak"
  fi
  run ln -s "$src" "$dest"
  echo "linked:         ${2:-$1}"
}

# Read the ANTHROPIC_* values out of ~/.zshrc.local and print them as a JSON object.
# Starts from an empty environment so values from the current shell are ignored.
# NUL-separated names and values keep multiline text out of command arguments.
env_from_local() {
  [[ -f "$local_file" ]] || return 0
  # shellcheck disable=SC2016  # the single quotes are on purpose: bash -c expands them
  env -i HOME="$HOME" PATH="$PATH" bash -o pipefail -c '
    source "$1" >/dev/null 2>&1 || true
    for n in $(compgen -v ANTHROPIC_); do
      printf "%s\0%s\0" "$n" "${!n}"
    done | jq -Rs '"'"'
      split("\u0000") | .[0:-1] | . as $items
      | reduce range(0; length; 2) as $i ({}; . + {($items[$i]): $items[$i + 1]})
      | if length == 0 then empty else . end
    '"'"'
  ' _ "$local_file"
}

# Build ~/.claude/settings.json from the repo copy plus the private env block.
build_settings() {
  local live="$HOME/$settings" env_json="" merged
  if $dry_run; then
    echo "would build:    $settings (private values are not read)"
    return
  fi
  env_json="$(env_from_local)"
  if [[ -z "$env_json" && -f "$live" ]] && jq -e '.env' "$live" >/dev/null 2>&1; then
    env_json="$(jq '.env' "$live")"
    echo "note: no ANTHROPIC_ values in $local_file, so keeping the env block from the live settings."
    echo "      Add them there as plain lines like ANTHROPIC_BASE_URL=... to keep everything in one file."
  fi
  merged="$(sed "s|__HOME__|$HOME|g" "$repo/$settings")"
  if [[ -n "$env_json" ]]; then
    merged="$(printf '%s\n%s\n' "$merged" "$env_json" | jq -s '.[0] + {env: .[1]}')"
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
# Ghostty reads macOS files after XDG files. Stop before changing anything if
# another file could add or override settings; never overwrite a backup.
check_terminal_configs() {
  local f dest src problem=false
  if [[ -n "${XDG_CONFIG_HOME:-}" && "$XDG_CONFIG_HOME" != "$HOME/.config" ]]; then
    echo "Ghostty: XDG_CONFIG_HOME is not ~/.config. Set it to ~/.config or unset it before installing." >&2
    problem=true
  fi
  f="$HOME/.config/ghostty/config.ghostty"
  if [[ -e "$f" || -L "$f" ]]; then
    echo "Ghostty: move $f aside before installing; it is also read by Ghostty." >&2
    problem=true
  fi
  if [[ "$(uname -s)" == Darwin ]]; then
    for f in "$HOME/Library/Application Support/com.mitchellh.ghostty/config" "$HOME/Library/Application Support/com.mitchellh.ghostty/config.ghostty"; do
      if [[ -e "$f" || -L "$f" ]]; then
        echo "Ghostty: move $f aside before installing; macOS reads it after the shared config." >&2
        problem=true
      fi
    done
  fi
  for f in config start; do
    dest="$HOME/.config/ghostty/$f" src="$repo/.config/ghostty/$f"
    if [[ ( -e "$dest" || -L "$dest" ) && ! ( -L "$dest" && "$(readlink "$dest")" == "$src" ) && ( -e "$dest.bak" || -L "$dest.bak" ) ]]; then
      echo "Ghostty: $dest.bak already exists; move it aside before installing." >&2
      problem=true
    fi
  done
  dest="$HOME/.byobu/.tmux.conf" src="$repo/.byobu/.tmux.conf"
  if [[ ( -e "$dest" || -L "$dest" ) && ! ( -L "$dest" && "$(readlink "$dest")" == "$src" ) && ( -e "$dest.bak" || -L "$dest.bak" ) ]]; then
    echo "Byobu: $dest.bak already exists; move it aside before installing." >&2
    problem=true
  fi
  if $problem; then
    if $dry_run; then echo "Terminal config conflicts must be resolved before a real install." >&2
    else return 1; fi
  fi
}
check_terminal_configs
link .config/ghostty/config
link .config/ghostty/start
while IFS= read -r f; do
  skip=false
  # Tests and GitHub automation belong in the repository, not the home folder.
  [[ "$f" == tests/* || "$f" == .github/* ]] && skip=true
  # Internal helpers are not dotfiles and must never be linked into HOME.
  [[ "$f" == scripts/* ]] && skip=true
  # Desktop key settings are copied into place by scripts/linux-keys.sh and
  # scripts/mac-keys.sh, not linked.
  [[ "$f" == linux/* || "$f" == mac/* ]] && skip=true
  for s in "${SKIP[@]}"; do [[ "$f" == "$s" ]] && skip=true; done
  $skip || link "$f"
done < <(git ls-files)

build_settings

# ~/.gitconfig is NOT linked to the repo. Tools that run `git config --global`
# write to that file, and this repo is public. So ~/.gitconfig is a small private
# file that loads the repo's .gitconfig, and anything those tools add stays out of git.
setup_gitconfig() {
  local dest="$HOME/.gitconfig" src="$repo/.gitconfig"
  if [[ -f "$dest" && ! -L "$dest" ]] && grep -qF "path = $src" "$dest"; then
    echo "already set up: .gitconfig loads $src"
    return
  fi
  if [[ -L "$dest" ]]; then
    # An older install linked it to the repo. Remove only the link.
    run rm "$dest"
    echo "removed link:   .gitconfig (it pointed into the repo)"
  elif [[ -e "$dest" ]]; then
    run mv "$dest" "$dest.bak"
    echo "moved aside:    .gitconfig -> .gitconfig.bak"
  fi
  if ! $dry_run; then
    (umask 077; printf '# Private. Written by the dotfiles install.sh, and safe for git config --global to edit.\n# The shared settings come from the repo file below.\n[include]\n\tpath = %s\n' "$src" > "$dest")
  fi
  echo "created:        .gitconfig (loads $src)"
}
setup_gitconfig

# oh-my-zsh plugins that .zshrc lists but oh-my-zsh does not ship. A plain git
# clone works the same on a Mac and on Ubuntu, and a plugin already there is left alone.
install_zsh_plugins() {
  local custom="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}" plugin
  if [[ ! -d "$HOME/.oh-my-zsh" ]]; then
    echo "note: oh-my-zsh is not installed, so the zsh plugins were skipped. Run ./bootstrap.sh first."
    return
  fi
  for plugin in zsh-autosuggestions zsh-syntax-highlighting; do
    if [[ -d "$custom/plugins/$plugin" ]]; then echo "already there:  $plugin"
    else
      run git clone --depth 1 "https://github.com/zsh-users/$plugin" "$custom/plugins/$plugin"
      if $dry_run; then echo "would install: $plugin"; else echo "installed:      $plugin"; fi
    fi
  done
}
install_zsh_plugins

# vim plugins that .vim/vimrc lists, including the seoul256 color scheme. vim-plug is
# the small helper that fetches them, so get it first. A copy already there is left alone.
install_vim_plugins() {
  local plug="$HOME/.vim/autoload/plug.vim"
  if ! command -v vim >/dev/null 2>&1; then
    echo "note: vim is not installed, so the vim plugins were skipped."
    return
  fi
  if [[ -d "$HOME/.vim/autoload/seoul256.vim" ]]; then echo "already there: vim plugins"; return; fi
  if [[ ! -f $plug ]]; then
    run curl -fsSLo "$plug" --create-dirs https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim || {
      echo "note: could not download vim-plug, so the vim plugins were skipped. Rerun ./install.sh when online." >&2
      return
    }
  fi
  if $dry_run; then echo "would install: vim plugins"
  elif vim -es -u "$HOME/.vim/vimrc" -i NONE -c 'PlugInstall --sync' -c 'qa!' </dev/null >/dev/null 2>&1 \
    && [[ -d "$HOME/.vim/autoload/seoul256.vim" ]]; then echo "installed:      vim plugins"
  else echo "note: the vim plugins did not install. Open vim and run :PlugInstall to see why." >&2; fi
}
install_vim_plugins

# Codex settings. The shared part is in scripts/codex-config.toml. The private gateway
# address comes from a plain CODEX_BASE_URL=... line in ~/.zshrc.local. An existing
# ~/.codex/config.toml is never touched, because Codex writes its own entries into it.
setup_codex_config() {
  local live="$HOME/.codex/config.toml" url
  if [[ -e $live ]]; then echo "already there: .codex/config.toml (left alone)"; return; fi
  if $dry_run; then echo "would build:    .codex/config.toml (private values are not read)"; return; fi
  # shellcheck disable=SC2016  # the single quotes are on purpose: bash -c expands them
  url="$(env -i HOME="$HOME" PATH="$PATH" bash -c 'source "$1" >/dev/null 2>&1 || true; printf "%s" "${CODEX_BASE_URL:-}"' _ "$local_file" 2>/dev/null || true)"
  if [[ -z $url ]]; then
    echo "note: no CODEX_BASE_URL line in $local_file, so .codex/config.toml was not created."
    echo "      Add CODEX_BASE_URL=... (the company gateway address), then run ./install.sh again."
    return
  fi
  if [[ $url != https://* || $url == *[\"$'\n'\\\|]* ]]; then
    echo "note: CODEX_BASE_URL must start with https:// and have no quote, backslash, | or line break, so .codex/config.toml was not created." >&2
    return
  fi
  mkdir -p "$(dirname "$live")"
  (umask 077; sed -e "s|__GATEWAY_URL__|${url//&/\\&}|" -e "s|__REPO__|${repo//&/\\&}|" "$repo/scripts/codex-config.toml" > "$live")
  echo "built:          .codex/config.toml"
}
setup_codex_config

# Company certificate bundle for Node, Python and similar tools (Mac only).
if $dry_run; then "$repo/scripts/company-certs.sh" --dry-run; else "$repo/scripts/company-certs.sh"; fi

# Share each skill with the other agents, one folder at a time so Codex keeps its own skills.
for skill in "$repo"/.claude/skills/*/; do
  name="$(basename "$skill")"
  link ".claude/skills/$name" ".agents/skills/$name"
  link ".claude/skills/$name" ".codex/skills/$name"
done

# Confirm the instruction files all lead back to CLAUDE.md.
check_pointers() {
  local ok=true
  for f in .copilot/copilot-instructions.md .agents/AGENTS.md; do
    if cmp -s "$HOME/.claude/CLAUDE.md" "$HOME/$f"; then echo "ok:             $f matches CLAUDE.md"
    else echo "PROBLEM:        $f does not match CLAUDE.md" >&2; ok=false; fi
  done
  if grep -q "CLAUDE.md" "$HOME/.codex/AGENTS.md" 2>/dev/null; then echo "ok:             .codex/AGENTS.md points to CLAUDE.md"
  else echo "PROBLEM:        .codex/AGENTS.md does not mention CLAUDE.md" >&2; ok=false; fi
  for skill in "$repo"/.claude/skills/*/; do
    for d in .claude .agents .codex; do
      if [[ -s "$HOME/$d/skills/$(basename "$skill")/SKILL.md" ]]; then :
      else echo "PROBLEM:        $d/skills/$(basename "$skill") is missing" >&2; ok=false; fi
    done
  done
  $ok
}
if ! $dry_run; then check_pointers || { echo "Fix the problems above and run again." >&2; exit 1; }; fi

echo
echo "Not tracked, create by hand if you need them:"
echo "  ~/.zshrc.local    all private values: shell tokens, plus ANTHROPIC_* lines for Claude Code and CODEX_BASE_URL for Codex"
$dry_run && echo && echo "(dry run: nothing was changed)"
exit 0
