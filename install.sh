#!/usr/bin/env bash
# Link the files in this repo into your home folder.
# Anything already there is moved aside to NAME.bak, never deleted.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

link() {
  local src="$repo/$1" dest="$HOME/$1"
  mkdir -p "$(dirname "$dest")"
  if [[ -L "$dest" && "$(readlink "$dest")" == "$src" ]]; then
    echo "already linked: $1"
    return
  fi
  if [[ -e "$dest" || -L "$dest" ]]; then
    mv "$dest" "$dest.bak"
    echo "moved aside:    $1 -> $1.bak"
  fi
  ln -s "$src" "$dest"
  echo "linked:         $1"
}

for f in .gitconfig .gitignore .zshrc .vim/vimrc .xbindkeysrc \
  .byobu/keybindings.tmux .byobu/color.tmux .byobu/datetime.tmux .byobu/profile.tmux \
  .claude/CLAUDE.md .claude/keybindings.json .claude/statusline-command.sh \
  .claude/agents/ci-triager.md .claude/agents/code-explorer.md \
  .claude/skills/pr-review-replies/SKILL.md \
  .codex/AGENTS.md .copilot/copilot-instructions.md .agents/AGENTS.md; do
  link "$f"
done

echo
echo "Not tracked, create by hand if you need them:"
echo "  ~/.zshrc.local    private values such as API tokens"
echo "  ~/.claude/settings.json 'env' block (the repo copy leaves it out)"
