# dotfiles

My config files for git, zsh, vim, byobu, Claude Code and other coding agents. They work on macOS and Ubuntu.

## Set up a new machine

```sh
git clone https://github.com/palewire/dotfiles ~/Code/dotfiles
cd ~/Code/dotfiles
make bootstrap
```

`make bootstrap` works on macOS and Ubuntu and is safe to run again. It installs the basic packages, Homebrew, oh-my-zsh and its two plugins, and the tools in the `Brewfile`. Then it runs the installer. Run `./bootstrap.sh --dry-run` first to see what it would do. Anything already in your home folder is renamed to `NAME.bak`, never deleted.

When it finishes it lists the few things left to do by hand: make zsh your login shell, create `~/.zshrc.local` (see below), sign in with `gh auth login`, and import your GPG key.

## Keeping up to date

`make update` pulls the latest repo, updates the tools, relinks the files and shows which private values are due for rotation.

## What the installer does

- Links each tracked file into your home folder, using the same path it has in the repo. A new file you commit is picked up automatically.
- Skips `.xbindkeysrc` on a Mac, because it is for Linux desktops.
- Builds `~/.claude/settings.json` from `.claude/settings.json` plus the `ANTHROPIC_*` lines in `~/.zshrc.local`, filling in your home folder path.
- `make pull-settings` copies your live Claude settings back into the repo, with the private block removed, so you can review and commit changes.

Codex, Copilot and generic agents read short files that point back to `.claude/CLAUDE.md`, so global instructions are written once. Skills in `.claude/skills/` are linked into `~/.agents/skills` and `~/.codex/skills` too, one folder at a time so Codex keeps its own. After linking, the installer checks that every pointer still resolves.

## Private values (not in the repo)

This repo is public. Secrets stay out of it. They all live in one file, `~/.zshrc.local`, which `.zshrc` loads if it exists:

```sh
export TR_GATEWAY_TOKEN=...          # shell tokens: use export
ANTHROPIC_BASE_URL=...               # Claude Code values: plain lines, no export
ANTHROPIC_AUTH_TOKEN=...
```

`install.sh` copies the `ANTHROPIC_*` lines into the `env` block of `~/.claude/settings.json`. Keep the file private with `chmod 600 ~/.zshrc.local`.

### Rotating a key

- `make secrets` lists each private value with the date it was last changed and flags any older than 90 days. It never shows the values.
- `make rotate NAME=TR_GATEWAY_TOKEN` asks for the new value (hidden as you type), swaps it into `~/.zshrc.local`, stamps today's date and, for `ANTHROPIC_*` values, rebuilds `~/.claude/settings.json`. Then revoke the old key where it was issued, and open a new terminal.

A secret scanner runs on every commit (`uvx pre-commit install` turns it on) and on every pull request.

## Other commands

- `make scan-history` scans every commit in the repo for leaked secrets.
- `make lint` runs the secret scan, shell script checks and a `.zshrc` syntax check.
- `make help` lists everything.
