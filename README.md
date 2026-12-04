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

## Work settings (not in the repo)

The repo holds a personal setup. Work-only settings live in two untracked files in your home folder. Both are loaded if they exist, and a machine without them still works.

`~/.gitconfig` is not a link into this repo. The installer makes it a small private file that loads the repo's `.gitconfig`. That way anything that runs `git config --global` writes to your private file, and your work email can't end up in this public repo by accident.

**`~/.gitconfig.local`** overrides the git identity and signing. For a Reuters Mac it looks like this (use your own values):

```ini
[user]
	name = YOUR NAME
	email = YOU@thomsonreuters.com
	signingkey = YOUR_CERTIFICATE_ID
[gpg]
	format = x509
[gpg "x509"]
	program = smimesign
[http]
	sslCAInfo = /path/to/your/company-ca-bundle.pem
```

`smimesign` is installed by `Brewfile.mac`.

**`~/.zshrc.local`** holds the company AI gateway for Claude Code and its token (see "Private values" below). Add a `claude()` function that refuses to start without the token and passes the gateway address to the real program:

```zsh
export TR_AI_GATEWAY_KEY=...   # the token
claude() {
  if [[ -z "${TR_AI_GATEWAY_KEY:-}" ]]; then
    print -u2 -- "TR_AI_GATEWAY_KEY is not set; refusing to start Claude Code."
    return 1
  fi
  ANTHROPIC_BASE_URL="https://tr-developer-ai-gateway.int.thomsonreuters.com" \
  ANTHROPIC_AUTH_TOKEN="$TR_AI_GATEWAY_KEY" \
    command "$HOME/.local/bin/claude" "$@"
}
```

### Claude Code plugins

`.claude/settings.json` lists the plugins to turn on and the two places they come from (Anthropic's official marketplace and `palewire/datawrapper-mcp`). Claude Code installs them the first time it starts. The language server programs the Python and TypeScript plugins use (`pyright` and `typescript-language-server`) come from the `Brewfile`. The company code-scanning server, `tr-code-scan-mcp`, is not in this repo. Set it up by hand from the company's instructions on each work Mac.

### AWS and 1Password

`.aws/config` is tracked. It only holds a region, retry settings and file upload tuning. The access keys live in `~/.aws/credentials`, which is never tracked. On a new Mac, either copy that file by hand, or better, make fresh keys and revoke the old ones. Check with `aws sts get-caller-identity --profile NAME`. Be careful with `aws configure`: it writes to `.aws/config`, which is a link into this repo, so look at `git status` afterward.

`Brewfile.mac` installs the 1Password app and its command-line tool. Open the app, sign in, then turn on "Integrate with 1Password CLI" in Settings, Developer. Run `op account list` to confirm. The command-line sign-in file, `~/.config/op/config`, is not tracked.

### Moving to a new Mac

1. Run `make bootstrap`, which installs the tools in `Brewfile` and the apps in `Brewfile.mac`.
2. Create the two files above by hand. Move the token from your password manager. Never copy it into the repo.
3. The company certificate lines (`REQUESTS_CA_BUNDLE`, `NODE_EXTRA_CA_CERTS` and similar) are added to `~/.zprofile` by the company's certificate tool. Run that tool again on the new Mac instead of copying the file.
4. Copy by hand, outside this repo: `~/.ssh`, `~/.gnupg`, `~/.aws`, and any `.env` files in your projects.
5. Install a Node version with fnm: `fnm install --lts`, then `fnm default lts-latest`. For Ruby, run `mise settings add idiomatic_version_file_enable_tools ruby` and `mise use --global ruby@4.0`. Also install Claude Code, then run `make install`.
6. Sign in to GitHub with `gh auth login`.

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
