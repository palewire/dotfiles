# dotfiles

My config files for a Linux (Ubuntu) machine: git, zsh, vim, byobu, X11 key bindings and Claude Code.

## Install

```sh
git clone https://github.com/palewire/dotfiles ~/Code/dotfiles
~/Code/dotfiles/install.sh
```

The script links each file into your home folder. Anything already there is renamed to `NAME.bak`.

## What is not here

Codex, Copilot and generic agents read short files that point back to `.claude/CLAUDE.md`, so global instructions are written once.

Secrets stay out of the repo. Put API tokens in `~/.zshrc.local`, which `.zshrc` loads if it exists.
The `env` block of `~/.claude/settings.json` (gateway address and token) is also left out, so
`.claude/settings.json` is a copy to merge by hand rather than a link.
