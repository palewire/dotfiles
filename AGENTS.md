# Agent instructions for this repo

This repo holds Ben's personal config files. It is **public**.

## Rules

- Never commit tokens, passwords, API keys or private URLs. Private values live in one untracked file, `~/.zshrc.local`. Shell tokens are `export` lines. Claude Code values are plain `ANTHROPIC_...=value` lines (not exported).
- `.gitconfig` is the one file that is not linked: `~/.gitconfig` is a private file that includes the repo's copy, so `git config --global` can't write into this public repo. Do not turn it back into a link.
- Dotfiles in this repo mirror their path under `~`. `.zshrc` here is `~/.zshrc`, `.claude/CLAUDE.md` is `~/.claude/CLAUDE.md`. Internal setup helpers belong in `scripts/` and are never linked into `~`.
- Keep it working on both macOS and Ubuntu: no hard-coded `/home/...` paths, and use `__HOME__` in `.claude/settings.json`. `.zshrc` finds Homebrew itself.
- `install.sh` links tracked dotfiles into `~`, renaming anything already there to `NAME.bak`. It never deletes. It excludes `scripts/` and other non-dotfiles. Run `./install.sh --dry-run` first to see what it would do.
- Ghostty config has extra checks: resolve conflicting native macOS or XDG config files and existing Ghostty backups before installing; see README.
- The `linux/` folder holds the Ubuntu desktop key settings (`gnome-keys.dconf` and `keyd.conf`). They are copied into place by `scripts/linux-keys.sh`, not linked, and `make capture-keys` saves the live settings back. `install.sh` skips them.
- `.claude/settings.json` is the one file that is copied, not linked, because the live file needs the private `env` block. `./install.sh` builds the live file from the repo copy plus the `ANTHROPIC_*` lines in `~/.zshrc.local`. `./install.sh --pull-settings` copies the live file back into the repo with `env` removed.
- `.claude/CLAUDE.md` is the single source for global agent instructions. `.codex/AGENTS.md` points to it, and `.copilot/copilot-instructions.md` and `.agents/AGENTS.md` are symlinks to it. Edit `CLAUDE.md`, not the others.

## Rotating private values

`./secrets.sh list` shows names, last-changed dates and ages (never values). `./secrets.sh set NAME` swaps in a new value. Never print, log or commit a value. Do not ask Ben to paste one into chat.

## Setting up a new machine

`make bootstrap` (`./bootstrap.sh`) does the whole setup on macOS or Ubuntu. `make update` refreshes an existing machine. New skills go in `.claude/skills/NAME/`. The installer shares them with Codex and other agents by itself.

## Adding a file

Put dotfiles in the repo at the same path they have under `~` and commit them. `install.sh` finds them by itself. Internal setup helpers belong in `scripts/`; other files that should not be linked go in the `SKIP` list at the top of `install.sh`.

## Checks

Run `make scan-history` after any change to how secrets are handled. Run `make lint` (or `uvx pre-commit run --all-files`). A GitHub Action runs the same checks on Ubuntu and macOS. It scans for secrets with gitleaks, runs shellcheck and fixes whitespace.

## Changelog and releases

Add a line under `Unreleased` in `CHANGELOG.md` for any change someone using these dotfiles would notice. Skip internal tidying. Follow `RELEASING.md` to cut a release. Do not create tags or GitHub Releases without Ben's explicit approval.
