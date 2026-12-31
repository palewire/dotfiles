# Changelog

All notable changes to this repo are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Fixed

- When an SSH connection drops, the terminal is reset so moving the mouse no longer types junk characters.

### Changed

- On a Mac, the desk USB keyboard's F9 to F12 keys now play or pause, mute, lower the volume and raise the volume. F1 to F8 stay plain function keys.

### Removed

- The Claude settings no longer turn on the `datawrapper-mcp` plugin, which is retired. On a machine that already has it, run `claude plugin uninstall datawrapper-mcp@datawrapper-mcp`.

## [3.4.5] - 2026-12-16

### Changed

- On a Mac, the Menu key now starts and stops dictation in Handy, a free open-source app that runs NVIDIA's Parakeet speech model on the Mac, instead of Apple Dictation. `Brewfile.mac` installs Handy. After installing, set its shortcut once by pressing the Menu key in its settings ([#110]).

### Fixed

- On a Mac, the desk USB keyboard's F1 to F12 keys are plain function keys, so Byobu's F2, F3, F4 and F12 work. They were being turned into brightness and volume keys. The MacBook's own keyboard is unchanged. ([#109])

## [3.4.4] - 2026-12-15

### Added

- On a Mac, Ctrl+Enter acts like Cmd+Enter, to force a send in browsers and chat apps. It is left alone in terminals. ([#107])

### Changed

- On a Mac, the Ctrl key rules now also apply in VS Code. Only Ghostty, Terminal and iTerm2 are left alone ([#107]).

## [3.4.3] - 2026-12-15

### Fixed

- The Codex desktop app can find the company gateway token. It is started from the Dock, so it never saw `TR_GATEWAY_TOKEN` from `~/.zshrc.local` and could not sign in to the gateway. `~/.codex/config.toml` now runs `scripts/gateway-token.sh` to get the token, and `./install.sh` builds new configs that way. An existing config is not rewritten: replace its `env_key = "TR_GATEWAY_TOKEN"` line with the `[model_providers.tr.auth]` block from `scripts/codex-config.toml` ([#105]).

## [3.4.2] - 2026-12-15

### Added

- On a Mac, Ctrl+V pastes in Ghostty (Ctrl+Shift+C and V already copied and pasted). Plain Ctrl+C still stops a running command. ([#103])

## [3.4.1] - 2026-12-15

### Added

- On a Mac, the Delete key in Finder moves the selected files to the Trash, like in Ubuntu's file manager (it was Cmd+Backspace before). In Safari, Chrome, Firefox, Edge, Brave and Arc, F5 reloads the page and Ctrl+F5 or Shift+F5 reload without the cache. ([#101])

## [3.4.0] - 2026-12-15

### Added

- On a Mac, `make keys` (and `make update`) now sets up Ubuntu-style keys with Karabiner-Elements: Ctrl+C, V, X and friends work like Cmd (so Ctrl+Q quits and Ctrl+W closes) (not in terminals), tapping Cmd opens Spotlight, Alt+Tab switches apps, F9 to F12 control music and volume, tapping Right Cmd opens Ghostty (or brings it forward), and tapping Print Screen, Scroll Lock, Pause and Menu opens the screenshot toolbar, Calculator and System Settings and starts Dictation, window management moves to the Cmd key (Cmd+Up is Mission Control, Cmd+Down is App Exposé, Cmd+Page Up and Down switch Spaces) so Ctrl+Up and Down reach apps, every screenshot is saved to `~/Pictures/Screenshots` and also copied to the clipboard, the mouse wheel scrolls like Ubuntu (natural scrolling off), and Right Option is a Compose key that works in every app (through a small keyboard layout, `mac/US-Compose.keylayout`, that you add once in System Settings). The settings live in `mac/`, and `make capture-keys` saves changes back. `Brewfile.mac` installs Karabiner-Elements ([#99]).

## [3.3.0] - 2026-12-09

### Added

- `make gateway-check` tests whether the company AI gateway is reachable and says why if it is not, for example that its name cannot be found away from the office because Zscaler's private tunnel (ZPA) is not connected. It never prints the gateway address ([#94]).
- The check asks each DNS server the computer uses for the gateway's address and says what each one answers: Zscaler's private tunnel, a public address, no address, or no reply. On a Mac it shows whether Zscaler is running, its last logged ZIA and ZPA health, and the last "Reauthenticate" prompt, in local time (Zscaler's log stamps lines in UTC even though each says `(-0500)`) ([#95]).
- The check spots the usual cause of a lost gateway away from the office: Zscaler's resolver can find the name, but Tailscale's DNS is asked first and answers "no address", so macOS never asks Zscaler. It prints the fix (`tailscale set --accept-dns=false`, and how to undo it), and the README explains why it happens ([#96]).

## [3.2.0] - 2026-12-08

### Added

- On a Mac, `./install.sh` (and `make certs`) builds `~/.company-ca/ca-bundle.pem` from the Mac's trusted roots plus the Zscaler and Thomson Reuters certificates that company IT installs in the system keychain. `.zshrc` points `NODE_EXTRA_CA_CERTS`, `REQUESTS_CA_BUNDLE` and `SSL_CERT_FILE` at it, so Node and Python tools work behind the company's web proxy. It does nothing on Ubuntu or on a Mac without those certificates, and `make doctor` now also checks `SSL_CERT_FILE` ([#91]).
- `./install.sh` (and so `make bootstrap`) now creates `~/.codex/config.toml` from the shared settings in `scripts/codex-config.toml` and a private `CODEX_BASE_URL` line in `~/.zshrc.local`. An existing Codex config is never replaced, and the gateway address stays out of the repo ([#89]).

### Changed

- The company gateway token now has one name everywhere: `TR_GATEWAY_TOKEN`. The README's Claude Code example used `TR_AI_GATEWAY_KEY`, which did not match the Codex config or the `make rotate` examples. If your `~/.zshrc.local` uses the old name, rename it there ([#90]).
- The README now describes one way to set up the company gateway: plain `ANTHROPIC_*` lines (with `ANTHROPIC_AUTH_TOKEN="$TR_GATEWAY_TOKEN"`) plus a guard-only `claude()` function, instead of a function that carried its own copy of the address and token. `make rotate NAME=TR_GATEWAY_TOKEN` now rebuilds `~/.claude/settings.json`, so a rotated token does not leave a stale copy ([#92]).

### Fixed

- Vim no longer complains that it cannot find the seoul256 color scheme on a new machine. `./install.sh` now downloads vim-plug and installs the vim plugins listed in `.vim/vimrc`, and vim starts quietly if a plugin is missing ([#88]).
- Removed a `Write(...)` permission rule for `~/.claude/settings.json` that Claude Code ignored and warned about on every start. The `Edit(...)` rule already covers it ([#92]).

## [3.1.1] - 2026-12-08

### Changed

- `make bootstrap` now numbers its steps, shows each Homebrew download and install, and asks for your administrator password once at the start instead of mid-install ([#86]).

### Fixed

- Setup on a new Mac no longer fails with "Insufficient permissions to install Homebrew". It asks for your administrator password before running the Homebrew installer ([#85], [#86]).
- Setup no longer fails on the removed `wkhtmltopdf` cask, and skips Google Chrome when it is already in `/Applications`, as on many work computers ([#86]).

## [3.1.0] - 2026-12-07

### Added

- The Ubuntu desktop keys are now saved in the repo: the GNOME shortcuts and Compose key in `linux/gnome-keys.dconf` and the `keyd` remap in `linux/keyd.conf`. `make keys` applies them (it runs in `make update` and `make bootstrap` too), and `make capture-keys` saves changes back. GNOME settings are saved before they are replaced ([#75]).
- The shared Byobu config now carries the mouse, history, extended-key, focus and clipboard settings from the Ubuntu desktop, and loads an optional untracked `~/.byobu/local.tmux` last ([#65]).
- The shared Ghostty config now uses the Ubuntu desktop's settings on every machine: 14 point font, no vertical padding with balanced padding, 90% opacity, no cursor blink, double mouse scroll speed, a 100,000,000-byte scrollback and no confirm-on-close. It also adds Shift+Enter for new lines in Claude Code, and loads an optional untracked `~/.config/ghostty/local` last for settings that belong to one machine ([#65]).
- Check a subset of real setup downloads and installs weekly on disposable macOS and Ubuntu runners.
- Install and update QGIS from Ubuntu's Universe repository on supported desktop systems; QGIS is already installed on macOS through Homebrew.
- Install Zoom, Discord, Google Chrome and Raspberry Pi Imager on supported Mac and Ubuntu systems, and Syncthing through the shared Homebrew tools without starting or configuring it.
- Document private SSH connections over Tailscale and safe migration to a new computer.

### Changed

- Allow copying or linking an existing `.env` between local worktrees of the same project without per-copy approval, while keeping use of its values separately authorized; clarify that new branches start from fetched `origin/main` and that `gh stack` is for dependent pull requests.
- Add `git ap` for patch staging, show the diff in the commit message editor, and list recently committed branches first.
- Keep Chrome's apt setup compatible with Google's package-managed source and key; skip already installed Zoom and Discord during initial setup.
- Keep Ghostty's terminal and window dark regardless of the system appearance.
- Proactively suggest fixes to problems with the repository's setup for agents, worktrees, or GitHub through patches and pull requests in other sessions.
- Clarify when repository setup should use a safe dry run in a worktree and how Byobu starts in local Ghostty sessions.

### Removed

- `.xbindkeysrc` and the `xbindkeys` package from the Ubuntu setup. It could not catch global keys on Wayland and clashed with the GNOME shortcuts ([#75]). If you still have a `~/.xbindkeysrc` link, delete it.

### Fixed

- `make update` no longer downloads the 175 MB GitHub Copilot CLI again when the latest version is already installed. The version is read from the download link, and if it cannot be read the installer runs as before ([#81]).
- `make update` no longer stops at pnpm's build approval prompt for Cloudflare's `workerd`. Setup now approves that one package at install time with `--allow-build=workerd`; no other build script is approved ([#79]).
- `make update` no longer stops on the Codex installer's questions ("Start Codex now?" and whether to remove an older Codex) when run in a real terminal. The installer now runs in its non-interactive mode and answers no to both ([#77]).
- `make update` and `make desktop-apps` no longer download Zoom, the GitHub Copilot app and Obsidian again when the latest version is already installed, which was about 850 MB each time. The version is read from the vendor's download link (Zoom, Copilot) or the latest release (Obsidian). If it cannot be read, the download still happens ([#73]).
- The Ubuntu desktop apps step waits up to ten minutes for the package lock when Ubuntu's background updater is running, instead of failing every apt install at once. A Snap app that is open (Firefox, usually) is now a note, not a failure ([#71]).
- `make update` no longer lets the Codex installer add a block to the tracked `~/.zshrc`. The installer does this when an older npm-installed Codex exists; it now runs with a plain shell, so any edit goes to `~/.profile` ([#69]).
- Ubuntu setup now puts vendor apt sources (Signal, Tailscale, Claude Desktop) back in order after a release upgrade switches them off: it saves a copy of the old file and writes the current one, in the `.sources` format. A source that is still switched on but different is still never replaced. Tailscale and Claude Desktop move from `.list` to `.sources` files; an older active `.list` file is left alone ([#67]).
- On Ubuntu, a Discord Snap is no longer installed a second time from the `.deb`, and Homebrew's Syncthing is skipped when Ubuntu's own package is installed ([#65]).

## [3.0.0] - 2026-12-05

### Added

- Document private Codex gateway setup when moving to a new machine.
- Install and update Slack, Signal, Telegram, Claude Desktop, GitHub Copilot, Obsidian, Tailscale and Firefox from official sources on supported Mac and Ubuntu platforms.
- Install OpenAI's current ChatGPT desktop app on Mac, which includes Codex mode. Check OpenAI's current support before relying on Codex on an Intel Mac; no official Linux Codex desktop package was verified.
- On Ubuntu, Signal and Telegram are supported on amd64; Slack and Telegram are not automatically installed on arm64. Claude Desktop requires Ubuntu 22.04 or later on amd64 or arm64 and is in beta; Cowork also needs optional virtualization setup. GitHub Copilot, Obsidian, Tailscale and Firefox support amd64 and arm64. Desktop apps and Tailscale are skipped without a graphical session.
- Add an Obsidian applications-menu launcher and only replace its app files when the setup's ownership marker matches.
- Run the worktree safety check before desktop app installs, and include Firefox's verified Ubuntu arm64 Snap.

### Changed

- Group internal setup helpers under `scripts/`; keep user-facing setup commands at the repo root.
- On each existing machine, run `git pull --ff-only` in the dotfiles repo once **before** `make update` to pick up the new helper paths.

## [2.0.0] - 2026-12-05

### Added

- Bootstrap and updates install Fly.io, Cloudflare's `cf` and Vercel command-line tools on macOS and Ubuntu.
- `make doctor` checks representative tools and setup locally without exposing private values.
- `make bootstrap` installs the standalone Claude Code, OpenAI Codex CLI and GitHub Copilot CLI on macOS and Linux; `make update` refreshes them.

### Changed

- Ghostty starts Byobu on macOS and Ubuntu, with shared IBM Plex Mono settings and login zsh windows. Installation checks for conflicting Ghostty configs before linking.
- The Claude Code gateway example now uses a placeholder; set your company gateway address in `~/.zshrc.local`.
- Turned the new Mac setup notes into a checklist that covers work backups, company access, private credentials and verifying the new Mac before retiring the old one.
- uv no longer inherits a project `.env` setting from zsh; README and agent instructions document explicit, safer use in trusted worktrees.
- Installation and updates refuse temporary Git worktrees before making changes; dry runs still work.

### Fixed

- Cloudflare and Vercel installation now uses the pnpm command directory already on the shell's PATH.
- Mac app installation now runs after the other bootstrap steps, so app conflicts do not prevent those steps from finishing. Bootstrap still reports app installation failures.
- Installation no longer exposes private Claude settings in command arguments.
- Homebrew's Fly CLI takes precedence over an older standalone copy in new zsh shells.
- Byobu's first window now starts a login zsh, just like later windows.
- fnm's Node now takes precedence over Homebrew's Node in new zsh shells.
- `.aws/config` sets a default region of us-west-2, so plain `aws` commands work without a profile.
- fnm is the standard Node version manager again, on every machine. It is back in the `Brewfile`, `.zshrc` loads it, and nvm is gone. Ruby now comes from mise (Node stays with fnm), replacing rbenv. `mise` is in the `Brewfile` and `.zshrc` activates it.
- `./install.sh` no longer links `CHANGELOG.md` and `RELEASING.md` into the home folder.

## [1.3.0] - 2026-12-04

### Changed

- `~/.gitconfig` is now a small private file that loads the repo's `.gitconfig`, not a link to it. Tools that run `git config --global` can no longer write private settings into the public repo. `./install.sh` makes the switch by itself ([#18]).

## [1.2.0] - 2026-12-04

### Added

- `.aws/config` with the AWS region, retry and upload settings. Access keys stay out of the repo ([#16]).
- The 1Password app in `Brewfile.mac`, and a README section on signing in to AWS and 1Password on a new Mac ([#16]).

## [1.1.1] - 2026-12-04

### Added

- `pyright` and `typescript-language-server` in the `Brewfile`, for the Claude Code language plugins.
- README section on Claude Code plugins and the company code-scanning server, which is set up by hand ([#14]).

### Fixed

- The Claude settings now also turn on the `code-review`, `code-simplifier` and `datawrapper-mcp` plugins, and name both plugin marketplaces. Without them a fresh install left these off ([#14]).

## [1.1.0] - 2026-12-04

### Added

- `./install.sh` (and so `make update`) installs the two oh-my-zsh plugins, `zsh-autosuggestions` and `zsh-syntax-highlighting`, if they are missing.
- `Brewfile.mac` with Mac apps, plus more everyday tools in `Brewfile` (zoxide, atuin, git-delta, awscli and others).
- `~/.gitconfig.local` is loaded if present, for work email and signing. README explains the work settings and moving to a new Mac.
- `.zshrc` uses zoxide, atuin and eza aliases when installed.

### Changed

- `.zshrc` now matches the work Mac: lazy-loaded nvm (replacing fnm and rbenv), saved tab completions, and the company gateway moved to `~/.zshrc.local`.
- Claude instructions follow the Ghostty setup, with no Byobu or tmux.
- Byobu, `fnm` and `rbenv` are no longer installed by the Brewfile ([#12]).

## [1.0.0] - 2026-12-02

First numbered release.

### Added

- Shell, git, vim and Claude Code config files that mirror their path under
  `~` ([#2]).
- `install.sh`, which links every tracked file into `~` and renames anything
  already there to `NAME.bak`. It never deletes ([#4]).
- Support for both macOS and Ubuntu ([#4]).
- `AGENTS.md` with instructions for coding agents ([#4]).
- `make bootstrap` to set up a brand-new machine, and `make update` to refresh
  an existing one ([#8]).
- Shared skills that Codex and other agents pick up automatically ([#8]).

### Security

- Scan for leaked secrets with gitleaks on every push, and scan the whole
  history with `make scan-history` ([#4], [#8]).
- Keep all private values in one untracked file, `~/.zshrc.local`, and manage
  them with `secrets.sh` ([#6]).

[Unreleased]: https://github.com/palewire/dotfiles/compare/3.4.5...HEAD
[3.4.5]: https://github.com/palewire/dotfiles/compare/3.4.4...3.4.5
[3.4.4]: https://github.com/palewire/dotfiles/compare/3.4.3...3.4.4
[3.4.3]: https://github.com/palewire/dotfiles/compare/3.4.2...3.4.3
[3.4.2]: https://github.com/palewire/dotfiles/compare/3.4.1...3.4.2
[3.4.1]: https://github.com/palewire/dotfiles/compare/3.4.0...3.4.1
[3.4.0]: https://github.com/palewire/dotfiles/compare/3.3.0...3.4.0
[3.3.0]: https://github.com/palewire/dotfiles/compare/3.2.0...3.3.0
[3.2.0]: https://github.com/palewire/dotfiles/compare/3.1.1...3.2.0
[3.1.1]: https://github.com/palewire/dotfiles/compare/3.1.0...3.1.1
[3.1.0]: https://github.com/palewire/dotfiles/compare/3.0.0...3.1.0
[3.0.0]: https://github.com/palewire/dotfiles/compare/2.0.0...3.0.0
[2.0.0]: https://github.com/palewire/dotfiles/compare/1.3.0...2.0.0
[1.3.0]: https://github.com/palewire/dotfiles/compare/1.2.0...1.3.0
[1.2.0]: https://github.com/palewire/dotfiles/compare/1.1.1...1.2.0
[1.1.1]: https://github.com/palewire/dotfiles/compare/1.1.0...1.1.1
[1.1.0]: https://github.com/palewire/dotfiles/compare/1.0.0...1.1.0
[1.0.0]: https://github.com/palewire/dotfiles/releases/tag/1.0.0
[#2]: https://github.com/palewire/dotfiles/pull/2
[#4]: https://github.com/palewire/dotfiles/pull/4
[#6]: https://github.com/palewire/dotfiles/pull/6
[#8]: https://github.com/palewire/dotfiles/pull/8
[#12]: https://github.com/palewire/dotfiles/pull/12
[#14]: https://github.com/palewire/dotfiles/pull/14
[#16]: https://github.com/palewire/dotfiles/pull/16
[#18]: https://github.com/palewire/dotfiles/pull/18
[#65]: https://github.com/palewire/dotfiles/issues/65
[#67]: https://github.com/palewire/dotfiles/issues/67
[#69]: https://github.com/palewire/dotfiles/issues/69
[#71]: https://github.com/palewire/dotfiles/issues/71
[#73]: https://github.com/palewire/dotfiles/issues/73
[#75]: https://github.com/palewire/dotfiles/issues/75
[#77]: https://github.com/palewire/dotfiles/issues/77
[#79]: https://github.com/palewire/dotfiles/issues/79
[#81]: https://github.com/palewire/dotfiles/issues/81
[#85]: https://github.com/palewire/dotfiles/pull/85
[#86]: https://github.com/palewire/dotfiles/pull/86
[#88]: https://github.com/palewire/dotfiles/pull/88
[#89]: https://github.com/palewire/dotfiles/pull/89
[#90]: https://github.com/palewire/dotfiles/pull/90
[#91]: https://github.com/palewire/dotfiles/pull/91
[#92]: https://github.com/palewire/dotfiles/pull/92
[#93]: https://github.com/palewire/dotfiles/pull/93
[#94]: https://github.com/palewire/dotfiles/pull/94
[#95]: https://github.com/palewire/dotfiles/pull/95
[#96]: https://github.com/palewire/dotfiles/pull/96
[#99]: https://github.com/palewire/dotfiles/pull/99
[#101]: https://github.com/palewire/dotfiles/pull/101
[#103]: https://github.com/palewire/dotfiles/pull/103
[#105]: https://github.com/palewire/dotfiles/pull/105
[#107]: https://github.com/palewire/dotfiles/pull/107
[#109]: https://github.com/palewire/dotfiles/pull/109
[#110]: https://github.com/palewire/dotfiles/pull/110
