# dotfiles

My config files for git, zsh, vim, byobu, Claude Code and other coding agents. They work on macOS and Ubuntu.

## Set up a new machine

1. **Install the basics.**
   - macOS: `xcode-select --install`, then install [Homebrew](https://brew.sh).
   - Ubuntu: `sudo apt install -y zsh git curl build-essential byobu xbindkeys vim gnupg`, then install [Homebrew](https://brew.sh). Make zsh your shell with `chsh -s $(which zsh)`.
2. **Install oh-my-zsh and the two plugins `.zshrc` uses.**
   ```sh
   sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended --keep-zshrc
   git clone https://github.com/zsh-users/zsh-autosuggestions ~/.oh-my-zsh/custom/plugins/zsh-autosuggestions
   git clone https://github.com/zsh-users/zsh-syntax-highlighting ~/.oh-my-zsh/custom/plugins/zsh-syntax-highlighting
   ```
3. **Clone this repo and install the tools.**
   ```sh
   git clone https://github.com/palewire/dotfiles ~/Code/dotfiles
   cd ~/Code/dotfiles
   make brew
   ```
4. **Check, then install.** `make dry-run` shows what will happen. `make install` does it. Anything already in your home folder is renamed to `NAME.bak`, never deleted.
5. **Add the private values** to `~/.zshrc.local` (see below), then run `make install` again so Claude Code gets them.
6. **Sign in:** `gh auth login`, and import your GPG key so signed commits work.

## What the installer does

- Links each tracked file into your home folder, using the same path it has in the repo. A new file you commit is picked up automatically.
- Skips `.xbindkeysrc` on a Mac, because it is for Linux desktops.
- Builds `~/.claude/settings.json` from `.claude/settings.json` plus the `ANTHROPIC_*` lines in `~/.zshrc.local`, filling in your home folder path.
- `make pull-settings` copies your live Claude settings back into the repo, with the private block removed, so you can review and commit changes.

Codex, Copilot and generic agents read short files that point back to `.claude/CLAUDE.md`, so global instructions are written once.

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

- `make lint` runs the secret scan, shell script checks and a `.zshrc` syntax check.
- `make help` lists everything.
