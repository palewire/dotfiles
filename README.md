# dotfiles

My config files for git, zsh, vim, byobu, Claude Code and other coding agents. They work on macOS and Ubuntu.

## Set up a new machine

```sh
git clone https://github.com/palewire/dotfiles ~/Code/dotfiles
cd ~/Code/dotfiles
make bootstrap
```

`make bootstrap` works on macOS and Ubuntu and is safe to run again. It installs the basic packages, Homebrew, oh-my-zsh and its two plugins, the tools in the `Brewfile`, the Cloudflare and Vercel CLIs, and Claude Code, OpenAI Codex CLI and GitHub Copilot CLI. It then runs the dotfiles installer and sets up the desktop apps described below. If app installation fails, it reports the problem after attempting the other apps and finishing the core setup. Run `./bootstrap.sh --dry-run` first to see what it would do. Existing files are normally renamed to `NAME.bak`; see the Ghostty section below for extra safety checks.

When it finishes it lists the few things left to do by hand: make zsh your login shell, create `~/.zshrc.local` (see below), sign in with `gh auth login`, choose when to sign in to the coding-agent CLIs and desktop apps, and import your GPG key. Setup does not start apps, sign in, join a Tailscale network, or copy app profiles for you.

Run `make gateway-check` to test the company AI gateway on its own. It reads the address from `~/.zshrc.local` (and never prints it), asks the address for its front page without sending any sign-in, and prints one verdict line. If it fails it says why, for example that the gateway's name cannot be found. That name usually exists only on company DNS or inside Zscaler's private tunnel (ZPA), so away from the office the usual fix is to open Zscaler, finish any "Reauthenticate" sign-in, and wait a few minutes after waking the computer. It also lists each DNS server the computer uses and what it answers for the gateway, so you can see which path can find it. On a Mac it also shows what Zscaler last logged for its ZIA and ZPA paths, in local time.

If the check says the name could not be found, yet the list shows Zscaler's resolver answering, the usual cause is Tailscale's DNS. When "Use Tailscale DNS" is on, macOS asks Tailscale's resolver before Zscaler's. Away from the office, Tailscale passes the question to the home router or phone network, which has no address for the internal name. It says "no address", macOS takes that as final, and Zscaler is never asked, even though its tunnel is healthy. The check prints the fix when it sees this: `tailscale set --accept-dns=false` on that computer, which makes macOS ask Zscaler. The cost is that the computer no longer looks up other Tailscale devices by name (their addresses still work). Undo it with `tailscale set --accept-dns=true`.

Run `make doctor` for a read-only, local check of representative tools, Git signing, sign-in information and custom certificate settings. It does not show private values, sign in, contact services, or check every tool. `FAIL` means a checked tool or setting is broken or missing and makes the command exit unsuccessfully. `NOT CONFIGURED` means a checked setting was not found; `NOT VERIFIED` means it could not be confirmed without further checks. Neither proves a sign-in, signing key or certificate works. A custom certificate is optional; the check does not inspect system trust.

## Keeping up to date

`make update` pulls the latest repo, updates the tools, agent CLIs and desktop apps, relinks the files and shows which private values are due for rotation. Desktop-app update errors are reported after the other update steps finish. If Ubuntu's apt index refresh fails, apt-managed apps and the GitHub Copilot, Zoom and Discord `.deb` packages are skipped rather than installed against stale package information; independent Snap and AppImage updates are still attempted. Retry with `make desktop-apps`.

## Desktop apps

On macOS, [Brewfile.mac](Brewfile.mac) includes Slack, Signal, Telegram, Claude Desktop, the official GitHub Copilot app, Obsidian, Tailscale, Firefox, Zoom, Discord, Google Chrome, Raspberry Pi Imager and QGIS, among other apps; see the file for the complete Mac-only list. It also includes OpenAI's current ChatGPT desktop app. The separate Codex desktop app cask is deprecated; the current ChatGPT app includes a Codex mode, so use that app when you want Codex on a Mac. These are vendor casks, not third-party wrappers. Homebrew updates them through `make update` or `make desktop-apps`.

On Ubuntu, `make bootstrap` installs official packages where available. `make update` refreshes packages from apt repositories and snaps and downloads current direct-release packages:

| App | Ubuntu setup |
| --- | --- |
| Slack | [Verified Slack Snap](https://snapcraft.io/slack). Slack labels its Linux app beta. |
| Signal | [Signal's signed apt repository](https://signal.org/download/linux/) on amd64 only. |
| Telegram | [Telegram's verified Snap](https://snapcraft.io/telegram-desktop) on amd64. |
| Claude Desktop | [Anthropic's signed apt repository](https://code.claude.com/docs/en/desktop-linux) on Ubuntu 22.04+ amd64 or arm64. Linux support is beta. Cowork needs optional QEMU/KVM packages and hardware virtualization; setup does not add or enable those. |
| GitHub Copilot app | GitHub's [official latest `.deb` release](https://github.com/github/app/releases/latest) for amd64 or arm64 (amd64 maps to GitHub's `x64` asset). It has no apt repository or built-in update route verified here; `make update` downloads and installs the latest release package. See [GitHub's app setup guide](https://docs.github.com/en/copilot/get-started/quickstart-copilot-app). |
| Obsidian | Official x64 or arm64 [AppImage](https://obsidian.md/download), installed under `~/.local/share/dotfiles-desktop-apps/` with an applications-menu launcher. `make update` checks that the release link belongs to [Obsidian's official release repository](https://github.com/obsidianmd/obsidian-releases/releases/latest) and only replaces files marked as managed by this setup. |
| Tailscale | Tailscale's [signed Ubuntu apt repository](https://tailscale.com/docs/install/linux) on amd64 or arm64. The client is installed but is not activated; run `sudo tailscale up` yourself only when ready to join a tailnet. |
| Firefox | Mozilla's [verified Snap](https://snapcraft.io/firefox) on amd64 or arm64. |
| Zoom | Zoom's [latest Ubuntu `.deb`](https://zoom.us/client/latest/zoom_amd64.deb) on amd64. Skipped during installation if already installed; downloaded again for updates. A Discord Snap that is already installed is kept as a Snap and refreshed instead. |
| Discord | Discord's [latest Linux `.deb`](https://discord.com/api/download?platform=linux&format=deb) on amd64. Skipped during installation if already installed; downloaded again for updates. |
| Google Chrome | Google's [signed apt repository](https://www.google.com/linuxrepositories/) on amd64 or arm64. Chrome's package maintains its own `google-chrome.sources` and signing key. Different existing Chrome source files, keys or competing stable sources require manual review rather than replacement. |
| Raspberry Pi Imager | Ubuntu's [`rpi-imager`](https://packages.ubuntu.com/noble/rpi-imager) package on amd64 or arm64. Enable Ubuntu's Universe repository if needed; the Ubuntu release may be older than Raspberry Pi's latest release. |
| QGIS | Ubuntu's [`qgis`](https://packages.ubuntu.com/noble/qgis) package on amd64 or arm64. Enable Ubuntu's Universe repository if needed. Availability and version depend on the Ubuntu release; Ubuntu's package may be older than the latest QGIS release. Optional recommended packages, such as the GRASS plugin, are not installed automatically. |

Slack, Telegram, Zoom and Discord are not installed automatically on Ubuntu arm64 because their official Ubuntu packages were not verified here. Check the vendors' download pages for current support. Zoom's attempted arm64 latest URL did not provide an available package. Zoom and Discord downloads use HTTPS and are checked for the expected package name and architecture, but this setup does not verify a separate signature or checksum for those downloads. Ubuntu installations without a graphical session skip desktop apps and Tailscale setup and say so; run `make desktop-apps` from a desktop session to retry. If Ubuntu's Snap service is unavailable, the Snap apps fail visibly while apt and direct-download apps are still attempted. Setup reports failures and exits nonzero rather than claiming that missing apps were installed.

The shared `Brewfile` installs and updates [Syncthing](https://syncthing.net/) on macOS and Ubuntu, including headless machines. On Ubuntu it skips Homebrew's copy when Ubuntu's own `syncthing` package is already installed. It does not start Syncthing or configure its service, devices or folders. Follow the [Syncthing getting-started guide](https://docs.syncthing.net/intro/getting-started.html) when ready; manage any existing configuration yourself.

OpenAI's current ChatGPT desktop app includes a Codex mode, according to [OpenAI's desktop quickstart](https://developers.openai.com/codex/app/); Homebrew recommends the `chatgpt` cask instead of the deprecated `codex-app` cask. OpenAI's current download page calls out macOS Apple Silicon, so check the vendor's current support before relying on Codex on an Intel Mac. This setup does not claim that a Linux Codex desktop app is available: no official Linux desktop package was verified. The GitHub Copilot app is a separate product from Microsoft Copilot and from GitHub Copilot CLI; this setup installs GitHub's official desktop app, not Microsoft Copilot.

Zoom, the GitHub Copilot app and Obsidian are large downloads, so setup first reads the latest version from the vendor's download link (or Obsidian's latest release) and skips the download when that version is already installed. Obsidian's installed version is remembered in a `.installed-version` file in its folder; the first update after upgrading these dotfiles downloads it once to create that file. If a version cannot be read, setup downloads as it always did.

If Ubuntu's background updater is using the package lock, apt installs wait up to ten minutes for it. A Snap app that is open, such as Firefox, cannot be refreshed right then; the setup says so and carries on, and snapd refreshes it later by itself.

Vendor apt sources (Signal, Tailscale, Claude Desktop and Google Chrome) are kept in order on every `make desktop-apps` or `make update`. Each vendor gets one file in `/etc/apt/sources.list.d/` in the `.sources` format. An Ubuntu release upgrade switches third-party sources off (`Enabled: no`), which stops those apps from receiving updates. When a switched-off file names the vendor's own repository, the setup saves a copy next to it (a name ending in `.save`, which apt ignores) and writes the current source, using your release's name where the vendor needs it. It never replaces a source that is switched on but different, a file that names some other repository, or a Chrome file that conflicts; those are reported for you to review. An older active one-line `.list` file for the same vendor is left alone, so apt never sees a repository twice. Other third-party sources that an upgrade switched off, such as 1Password, VS Code or Cursor, are not managed here; re-enable those yourself.

App sign-ins and data remain yours to manage. Setup never logs in, copies browser/app profiles, deletes apps or app data, or activates a VPN. On Mac, Homebrew can stop when an existing app conflicts with a cask or needs a manual migration; read its message and review that app yourself instead of deleting or replacing it blindly. Ubuntu apt repository files that already exist but differ from the vendor's documented entries also require manual review. Obsidian files without this setup's marker or exact launcher entry are left untouched and reported as conflicts.

For the one-time update that moves internal helpers into `scripts/`, pull the change before running the update target:

```sh
git pull --ff-only
make update
```

The old `make update` reads its current Makefile, pulls the new files, then tries to run helpers from their old paths and stops. If you already saw an error that an old helper path could not be found, the pull likely succeeded; run `make update` again in that checkout to finish. If the pull itself failed, resolve that first, then run the two commands above.

Bootstrap installs the latest LTS Node with fnm for the deployment CLIs. To make that version the default, run `fnm default lts-latest`, then open a new zsh shell. Its `node` should come from fnm, even if Homebrew also has Node installed. Project version files can select a different Node version.

### Deployment tools

Homebrew installs Fly.io's `flyctl` (also available as `fly`) on both systems. An older `~/.fly/bin` installation is left in place but comes after Homebrew on PATH. Open a new shell and use `type -a flyctl fly` to check which copies are selected; `~/.zshrc.local` or other shell settings can change that order.

Bootstrap and `make update` install or update Cloudflare's official `cf` package and the `vercel` package globally with Homebrew's pnpm. Run `make deployment-tools` to retry just these two after `make brew`. The script downloads the latest LTS Node via fnm and installs with that Node, without changing an existing fnm default. It stops on download, package, or Node compatibility errors; fix the reported problem and retry. It uses `~/Library/pnpm` on macOS or `~/.local/share/pnpm` on Ubuntu for the commands, without running `pnpm setup` or changing saved pnpm settings or shell profiles. Open a new shell after installing the dotfiles.

pnpm 12 asks before it runs a dependency's build script. Setup approves exactly one: Cloudflare's own `workerd`, the local Workers runtime that `cf` depends on, by passing `--allow-build=workerd` to the install. Nothing else is approved, so a build script from any other package is still held back and pnpm will ask about it. To review or change this later, see [pnpm's approval documentation](https://pnpm.io/cli/approve-builds) and `pnpm approve-builds --global`. Do not use `--all` without reviewing every pending build.

The global pnpm tools remain available when fnm switches Node versions, but they run using the current Node. Cloudflare supports recent Node LTS releases and Vercel requires Node 20 or newer. A project may select an older version; use `fnm exec --using=lts-latest cf --version` or `fnm exec --using=lts-latest vercel --version` to run a command with the installed LTS instead. Check the [Cloudflare requirements](https://developers.cloudflare.com/cf/get-started/) and [Vercel CLI documentation](https://vercel.com/docs/cli) for current requirements. If another `cf` command takes precedence, Cloudflare also provides `cloudflare`; use `type -a cf cloudflare vercel` to check.

Cloudflare's `cf` 1.0 is a release candidate. It does not read Wrangler project configuration for development or deployment and does not reuse Wrangler's sign-in. Keep using Wrangler for existing unmigrated projects, including legacy Pages projects, as needed; it is not installed automatically here. Do not run `cf dev`, `cf build`, or `cf deploy` in an unmigrated Wrangler project: they can change files or produce the wrong result. Review Cloudflare's [Wrangler guide](https://developers.cloudflare.com/cf/wrangler/) and [migration guide](https://developers.cloudflare.com/cf/wrangler/migrate/) before changing a project. This setup never migrates or deploys anything.

Sign in separately when needed with `fly auth login`, `cf auth login`, or `vercel login`. Keep tokens and credentials out of this public repo; never paste them into tracked files.

## Coding-agent CLIs

`make bootstrap` installs the official standalone versions of Claude Code, Codex CLI and Copilot CLI on macOS and Linux. These installs do not use Node or npm, so switching Node versions does not hide the commands. `make update` runs the vendors' installers again to refresh them; you can also run `./scripts/agent-cli.sh update` without updating the rest of the machine. To see the installer commands without running them, use `./scripts/agent-cli.sh install --dry-run`.

The installers download and run scripts from the vendors' official addresses: [Anthropic](https://claude.ai/install.sh), [OpenAI](https://chatgpt.com/codex/install.sh) and [GitHub](https://gh.io/copilot-install). Review those vendors' instructions and your organization's policies before installing or using an agent. Bootstrap does not sign in or start an agent session.

After setup, start each CLI yourself (`claude`, `codex` or `copilot`) and follow its sign-in instructions; Copilot CLI uses `/login`. Use accounts and subscriptions approved for you. Sign-in can save credentials or session data on the machine, so do not copy agent sign-in folders, tokens or browser sessions into this public repo or another machine. Keep company gateway addresses and keys in private local configuration as described below, and follow your employer's rules about which agents may access work code. If Claude Code uses a company gateway, keep using the private `claude()` wrapper described in [Work settings](#work-settings-not-in-the-repo); never put the gateway URL or token in this repo.

For Codex, bootstrap installs the CLI, and `./install.sh` creates `~/.codex/config.toml` from the shared settings in `scripts/codex-config.toml` plus the company gateway address from a `CODEX_BASE_URL=...` line in `~/.zshrc.local` (see [Private values](#private-values-not-in-the-repo)). It builds the file only when none exists, because Codex writes its own entries into it, and without that line it skips the file and says so. The gateway token stays in `TR_GATEWAY_TOKEN` in `~/.zshrc.local`. Codex gets it by running `scripts/gateway-token.sh` (the `[model_providers.tr.auth]` block), not from an environment variable, because the Codex desktop app is started from the Dock and never sees what your shell loads. An existing `~/.codex/config.toml` is not rewritten, so on a machine that already has one, replace its `env_key = "TR_GATEWAY_TOKEN"` line with that block (see `scripts/codex-config.toml`). Sign in using your company's approved method. See [Codex configuration](https://developers.openai.com/codex/config-basic/).

## Developing safely

Live links created by this dotfiles repo should point to a normal checkout that will stay in place, not a temporary Git worktree. This repo's `make install`, `make bootstrap`, `make update` and `make desktop-apps` refuse linked worktrees before changing anything; this restriction does not prohibit project-specific setup in other repositories. Dry runs are allowed; `make pull-settings` only copies settings into the checkout. Use the normal checkout to install the finished changes.

To try a real install safely, create a **separate clone**, set `HOME` to a new empty directory reserved for the test, and run `./install.sh` there. Do not remove that clone until you are finished inspecting the test home: its links point to the clone. Never run a real bootstrap in a test home; it also installs system packages. `make test` runs isolated tests without touching your live configuration.

### Weekly setup check

GitHub runs [Weekly setup](.github/workflows/weekly-setup.yml) every Monday at 09:23 UTC and can also run it from the Actions tab with **Run workflow** after the workflow is on the default branch. Each job has a 45-minute limit and uses a disposable GitHub-hosted Ubuntu or macOS runner. The existing pull request checks still run separately.

The check uses an empty home and the normal checkout's actual `install.sh` twice, including real downloads of oh-my-zsh and its two plugins. It installs or reuses Homebrew's jq, fnm and pnpm, then runs the actual deployment-tools script to download the latest LTS Node and install Cloudflare's `cf` and Vercel CLIs, checking their versions without signing in. The runner must already have Homebrew; a missing installation is an explicit failure. Existing runner packages may be reused, so this is not a fresh-machine package test.

This is **not** a full bootstrap: it does not install all Brewfile tools, run the agent CLI installers, install desktop apps or test a graphical session, authenticate, configure credentials, or exercise the Homebrew or oh-my-zsh bootstrap installers. Ubuntu runners are headless; macOS casks and vendor downloads can have platform, licensing or GUI requirements that this check does not cover. Network, vendor or package changes can cause failures. To validate a workflow change end to end, after it is available on the default branch, run it manually from Actions, inspect both jobs and their install/version checks, and investigate failures before relying on the weekly schedule. Do not run these installation steps on your own machine as a substitute.

To exercise actual Byobu and tmux as well, set `TEST_REAL_OMZ` to a clean checkout of [oh-my-zsh](https://github.com/ohmyzsh/ohmyzsh), then run `make test-terminal-real`. It uses a private test home, a pseudo-terminal and its own tmux socket; it never attaches to the default socket. It blocks Byobu's name-based process cleanup and its old global screen-flag cleanup, and disables the background package-update indicator in the test. If Ghostty is installed, set `TEST_GHOSTTY_RESOURCES` to its `ghostty` resources directory to check the real zsh integration too. The test needs `byobu-tmux`, `tmux`, Python 3 and zsh.

## What the installer does

- Links each tracked dotfile into your home folder, using the same path it has in the repo. A new dotfile you commit is picked up automatically.
- Keeps internal setup helpers in `scripts/` and never links that directory into your home folder.
- Keeps the Ubuntu desktop key settings in `linux/` and never links them into your home folder; `scripts/linux-keys.sh` copies them into place (see Desktop keys).
- Links Ghostty's shared config and startup script after checking for conflicting config files and existing backups.
- Builds `~/.claude/settings.json` from `.claude/settings.json` plus the `ANTHROPIC_*` lines in `~/.zshrc.local`, filling in your home folder path.
- `make pull-settings` copies your live Claude settings back into the repo, with the private block removed, so you can review and commit changes.

Codex, Copilot and generic agents read short files that point back to `.claude/CLAUDE.md`, so global instructions are written once. Skills in `.claude/skills/` are linked into `~/.agents/skills` and `~/.codex/skills` too, one folder at a time so Codex keeps its own. After linking, the installer checks that every pointer still resolves.

## Desktop keys (Ubuntu with GNOME)

The custom keys on the Ubuntu desktop live in two places, and both are saved in this repo under `linux/`:

| Key | What it does | Set in |
|---|---|---|
| Right Alt | Compose key | GNOME (`compose:ralt`) |
| Scroll Lock | Opens Calculator | GNOME custom shortcut |
| Menu | Turns Myna dictation on and off | GNOME custom shortcut |
| Pause | Opens Settings | GNOME custom shortcut |
| Super+K | Runs `~/Code/ask-kip/ask-kip.sh` | GNOME custom shortcut |
| F9, F10, F11, F12 | Play, mute, volume down, volume up | GNOME media keys |
| Right Super | Becomes F13 | the `keyd` background service |

- `linux/gnome-keys.dconf` holds the GNOME settings. Your home folder is written as `__HOME__` and filled in when applied.
- `linux/keyd.conf` is the `keyd` config. It is copied to `/etc/keyd/default.conf`.
- `make keys` applies both, and `make update` and `make bootstrap` do it for you. It only asks for your password when the `keyd` config or package has to change. The GNOME settings you had before are saved in `~/.local/share/dotfiles-linux-keys/` first, and the old `keyd` config is saved next to it as a `.bak` file.
- A desktop that is not GNOME, a headless machine and a Mac are skipped.
- To change a key, change it in GNOME Settings (or edit `/etc/keyd/default.conf`), run `make capture-keys`, and commit the result. The repo is the source of truth: `make keys` puts back anything in these GNOME settings that differs from the saved file.
- Why not `.xbindkeysrc`? It cannot catch global key presses on Wayland, so it was retired. If an old `~/.xbindkeysrc` link is still there, remove it, and run `sudo apt remove xbindkeys` if you want the program gone too.

## Desktop keys (Mac)

A Mac gets the same feel as the Ubuntu desktop from the free Karabiner-Elements app (installed by `Brewfile.mac`) and a Cocoa key bindings file. Both are saved under `mac/` and copied into place by `scripts/mac-keys.sh`:

| Key | What it does |
|---|---|
| Ctrl+A, B, C, D, F, G, I, L, N, O, P, Q, R, S, T, U, V, W, X, Z, comma, plus, minus, 0 to 9 | Act like Cmd, so Ctrl+Q quits an app and Ctrl+W closes a window or tab. Ctrl+Y is redo |
| Ctrl+Enter | Acts like Cmd+Enter, to force a send in browsers and chat apps (not in terminals) |
| Ctrl+Left, Right, Backspace | Move or delete by whole word |
| Ctrl+V, Ctrl+Shift+C and V in Ghostty | Paste, copy and paste. Selected text is also copied by itself, and Ctrl+C still stops a running command |
| Tap Cmd alone | Opens Spotlight |
| Alt+Tab, Alt+F4 | Switch apps, close the window |
| F9, F10, F11, F12 | Play or pause, mute, volume down, volume up (not on the SONiX desk keyboard, where F1 to F12 stay plain function keys) |
| Tap Right Cmd alone | Opens Ghostty, or brings it to the front if it is already open |
| Right Option | Compose key |
| Print Screen | Opens the screenshot toolbar (Cmd+Shift+5) |
| Scroll Lock | Opens Calculator |
| Pause | Opens System Settings |
| Menu | Starts and stops Handy dictation (Myna on Ubuntu) |
| Cmd+Up, Cmd+Down | Mission Control and App Exposé (window management belongs to the Cmd key, as on GNOME) |
| Cmd+Page Up, Page Down | Switch Spaces |
| Ctrl+Up, Ctrl+Down | Left free for apps. In Teams, Ctrl+Up presses the Up arrow, which edits your last message from an empty message box |
| Any screenshot | Saved to `~/Pictures/Screenshots` and also copied to the clipboard, so Ctrl+V pastes it (like GNOME). A small launchd job, `com.palewire.screenshot-clipboard`, does the copying. If a screenshot still lands on the Desktop, the Screenshot toolbar kept its old folder: press Cmd+Shift+5, choose Options > Save to > Other Location, and pick `~/Pictures/Screenshots` once |
| F5 in a browser | Reloads the page (Ctrl+F5 and Shift+F5 reload without the cache) |
| Delete in Finder | Moves the selected files to the Trash |
| Mouse wheel | Scrolls like Ubuntu (natural scrolling off; the trackpad changes too) |

- The SONiX USB keyboard on the desk (vendor 3141, product 30354 in `mac/karabiner.json`) sends F1 to F12 as plain function keys, so Byobu's F2, F3, F4 and F12 work without holding Fn. The MacBook's own keyboard keeps brightness and volume on its top row. For a different external keyboard, add another entry under `devices` with its own IDs (Karabiner-Elements > Devices shows them).
- The Ctrl remaps are switched off in Ghostty, Terminal and iTerm2, so Ctrl+C keeps meaning "interrupt" there.
- macOS has no Compose key, so Right Option is built from two parts. Karabiner turns Right Option into a spare key, and the keyboard layout `mac/US-Compose.keylayout` (the normal US layout plus about 100 Compose sequences) turns that key into a Compose key. Tap Right Option, let go, then type the sequence one key at a time: `'` then `e` gives é, `-` `-` `-` gives an em dash, `o` `c` gives ©. Because it is a keyboard layout, it works in every app, including terminals and Chrome-based apps such as Claude and Slack. Add the layout once in System Settings > Keyboard > Input Sources > Edit > + > Others > US Compose (log out and back in if it is not listed), then pick it from the input menu. Edit the sequences with the free Ukelele app.
- `make keys` applies the Karabiner rules and the layout. Whatever was there before is saved in `~/.local/share/dotfiles-mac-keys/`. The first time, open Karabiner-Elements and approve its system permissions in System Settings (Privacy & Security, Input Monitoring) and Login Items.
- To change a key, change it in Karabiner-Elements, run `make capture-keys`, and commit the result.
- Print Screen, Scroll Lock and Pause only work on a keyboard that has those keys. The Menu key needs Handy (`brew install --cask handy`, in `Brewfile.mac`). In Handy's settings, click the shortcut field and press Menu once; it records Fn+F18. Handy runs the Parakeet model on the Mac, so nothing is sent out. Turn macOS Dictation off in System Settings > Keyboard > Dictation so the two don't both listen.

## Ghostty and Byobu

The shared Ghostty config uses IBM Plex Mono and a dark Catppuccin theme and window regardless of the system appearance. It keeps the existing notification preferences. Its scrollback limit is 100,000,000 **bytes** (about 95 MiB), not lines. The other shared defaults match the Ubuntu desktop: 14 point font, 90% window opacity, no cursor blink, and mouse scrolling at twice the normal speed. Byobu keeps its own history separately; use its copy mode to scroll through it.

On macOS, the Brewfile installs Ghostty, Byobu and the font. On Ubuntu, bootstrap installs zsh and Byobu and, when available, the `fonts-ibm-plex` apt package (in Ubuntu's multiverse repository). Enable multiverse and install that package if bootstrap reports it unavailable. Bootstrap installs oh-my-zsh on both systems. Ubuntu Ghostty is a separate step: Ubuntu 26.04 and later offer `sudo apt install ghostty`; for older releases consult [Ghostty's installation guide](https://ghostty.org/docs/install/binary) for a community package or [build from source](https://ghostty.org/docs/install/build). Community packages are not official Ghostty binaries. Verify the font with `ghostty +list-fonts` and the config with `ghostty +validate-config`.

Settings that belong to one machine, such as a different font size for one screen, go in `~/.config/ghostty/local`. That file is not tracked. The shared config loads it last, so it wins, and a missing file is ignored. Shift+Enter (a new line in Claude Code) is in the shared config.

Ghostty reads `~/.config/ghostty/config.ghostty`, then `~/.config/ghostty/config`. On macOS it also reads both `~/Library/Application Support/com.mitchellh.ghostty/config.ghostty` and `config` afterward, so those can override the shared settings. Before making **any** install changes, the installer stops if either native macOS file or `~/.config/ghostty/config.ghostty` exists. Move each one to a safe location of your choosing, review it, and rerun the installer. The shared `config` and `start` are linked under `~/.config/ghostty`; existing files there are moved to `.bak` only if that backup name is free. The same backup check applies to `~/.byobu/.tmux.conf`; review its backup for any settings you want to keep. The shared Byobu file has the common settings (mouse, history, extended keys for Shift+Enter, clipboard). Settings for one machine go in `~/.byobu/local.tmux`, which is not tracked and loads last. The installer refuses a custom `XDG_CONFIG_HOME` rather than linking a config Ghostty would not read: unset it or set it to `~/.config` consistently for both installation and Ghostty. See [Ghostty's config lookup documentation](https://ghostty.org/docs/config).

Each new Ghostty surface starts Byobu's tmux backend, unless already inside tmux, screen or an SSH session. Byobu retains its existing status bar and F12 bindings. New Byobu windows start `/bin/zsh` as a login shell, even if the account's default shell differs; `.zshrc` loads oh-my-zsh. Restart an existing Byobu server to pick up the changed profile and shell settings, after saving any work in its windows. If Byobu fails or is missing, Ghostty reports the problem and starts a login zsh instead. If zsh itself is missing, it reports that and tries the account's `SHELL`, then `/bin/sh`. Missing oh-my-zsh is reported without stopping zsh. Install the missing tools and open a new surface.

Ghostty cannot automatically inject its shell integration into a Byobu command, so `.zshrc` loads Ghostty's integration explicitly when its resources are available locally. This also covers new Byobu zsh windows when the server has that environment; existing servers may need restarting. Some features such as prompt navigation and command-finished notifications depend on Ghostty integration and tmux passing the relevant terminal sequences, so they may not all work inside Byobu. SSH does not automatically start another Byobu or load local Ghostty integration on the remote host. For remote terminal compatibility, see [Ghostty's terminfo and SSH guidance](https://ghostty.org/docs/help/terminfo#ssh); Byobu may instead use its own tmux terminal type. Check the remote host's terminfo for the actual `TERM`.

## Work settings (not in the repo)

The repo holds a personal setup. Work-only settings live in two untracked files in your home folder. Both are loaded if they exist, and a machine without them still works.

`~/.gitconfig` is not a link into this repo. The installer makes it a small private file that loads the repo's `.gitconfig`. That way anything that runs `git config --global` writes to your private file, and your work email can't end up in this public repo by accident.

The shared Git config provides `git ap` for interactive patch staging, shows the diff in the commit message editor, and lists recently committed branches first. Private or repository-specific Git settings can override these defaults.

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

`smimesign` is installed by `Brewfile.mac`. On a Mac with the company certificates in the system keychain, `make certs` builds a bundle you can use for `sslCAInfo` (`~/.company-ca/ca-bundle.pem`), so you do not need to find one by hand.

**`~/.zshrc.local`** holds the company AI gateway address and token (see "Private values" below). Claude Code reads the address, token and default model from plain `ANTHROPIC_*` lines there, which `./install.sh` copies into `~/.claude/settings.json`. Add a small `claude()` function as a guard, so Claude Code refuses to start without the token instead of falling back to a personal sign-in:

```zsh
claude() {
  if [[ -z "${TR_GATEWAY_TOKEN:-}" ]]; then
    print -u2 -- "TR_GATEWAY_TOKEN is not set; refusing to start Claude Code."
    return 1
  fi
  command "$HOME/.local/bin/claude" "$@"
}
```

The function carries no address or token of its own. Both live in the lines under "Private values" below, so each value exists in exactly one place.

### Claude Code plugins

`.claude/settings.json` lists the plugins to turn on and the two places they come from (Anthropic's official marketplace and `palewire/datawrapper-mcp`). Claude Code installs them the first time it starts. The language server programs the Python and TypeScript plugins use (`pyright` and `typescript-language-server`) come from the `Brewfile`. The company code-scanning server, `tr-code-scan-mcp`, is not in this repo. Set it up by hand from the company's instructions on each work Mac.

### AWS and 1Password

`.aws/config` is tracked. It only holds a region, retry settings and file upload tuning. The access keys live in `~/.aws/credentials`, which is never tracked. On a new Mac, either copy that file by hand, or better, make fresh keys and revoke the old ones. Check with `aws sts get-caller-identity --profile NAME`. Be careful with `aws configure`: it writes to `.aws/config`, which is a link into this repo, so look at `git status` afterward.

`Brewfile.mac` installs the 1Password app and its command-line tool. Open the app, sign in, then turn on "Integrate with 1Password CLI" in Settings, Developer. Run `op account list` to confirm. The command-line sign-in file, `~/.config/op/config`, is not tracked.

### SSH over Tailscale

Tailscale connects devices on a private network; it is not the same thing as optional [Tailscale SSH](https://tailscale.com/kb/1193/tailscale-ssh). With [MagicDNS](https://tailscale.com/kb/1081/magicdns) enabled, ordinary SSH can use a device's MagicDNS name. Both devices need to be connected to the appropriate tailnet, and its access rules and the destination's ordinary SSH service must allow the connection. Tailscale SSH is a separate choice: the destination must support and enable it, and the tailnet's SSH access rules must permit it.

On macOS or Ubuntu, you can add a host entry to your **private** `~/.ssh/config`. This is an example only, not a file installed by this repo. Every name below is invented; the `.invalid` address cannot be used as a real destination:

```sshconfig
Host invented-shortcut
    HostName invented-device.example.invalid
    User invented-user
```

Replace the example values in your private file with your own alias, destination MagicDNS name and remote login user, then connect with `ssh invented-shortcut` using your chosen alias. Keep real names, addresses, users, keys and Tailscale account details out of this public repo. Preserve existing entries and any custom `Port` or other settings your destination needs; review their order because SSH generally uses the first value it finds for a setting. A machine-wide SSH config and security-weakening settings are not needed. Keep your SSH directory and private config private:

```sh
chmod 700 ~/.ssh
chmod 600 ~/.ssh/config
```

Before accepting a first-connection host key, obtain the destination's SSH host-key fingerprint through a separate trusted channel, such as your administrator or an authenticated console, and compare it with the fingerprint SSH displays. An unknown key is not automatically safe just because the connection uses Tailscale. If it differs, or SSH warns that a saved host key changed, stop and investigate with the administrator before proceeding. Do not disable host-key checking.

When moving to a new computer:

- [ ] Sign in to Tailscale on the new device using the approved process; do not copy account sessions.
- [ ] Prefer issuing a new SSH key and registering its public key through the destination's approved process. If an existing key must move, use an approved, trusted transfer method; follow organization rules and never put private keys in this repo.
- [ ] Recreate needed host entries privately without overwriting existing settings. Verify each destination's host fingerprint through a trusted channel before accepting it, then test access.
- [ ] Keep the old device until the new one works, then revoke unneeded old keys and device access according to your organization's process.

### Moving to a new Mac

- [ ] Before moving, inventory work in every project: branches, stashes, untracked and ignored files, local datasets and notebooks. Back up needed files, databases and Docker volumes, and check that the backups can be opened or restored.
- [ ] List apps and paid licenses. Export browser bookmarks and settings with the browser's own tools; on the new Mac, sign in and restore them. Don't copy browser profiles, cookies or active sessions.
- [ ] Ask IT to confirm company device enrollment, VPN, SSO, MFA and approved developer tools for the new Mac.
- [ ] Clone this repo and run `make bootstrap` to install the tools, coding-agent CLIs and apps in `Brewfile.mac`.
- [ ] Create `~/.gitconfig.local` and `~/.zshrc.local` by hand. Keep secrets out of this public repo; get fresh credentials where practical rather than blindly copying them. Store private values in your password manager and `~/.zshrc.local`.
- [ ] If using Codex with the company gateway, put `CODEX_BASE_URL=...` in `~/.zshrc.local` and run `./install.sh` to build `~/.codex/config.toml`, then sign in using the company's approved method. Keep the gateway address and credentials out of this repo.
- [ ] Run the company's certificate tool on the new Mac (on Reuters Macs, "Zscaler SSL Automation" from Self Service), which puts the company certificates in the system keychain. Then run `make certs` (`./install.sh` does it too). It builds `~/.company-ca/ca-bundle.pem` from the Mac's trusted roots plus the Zscaler and Thomson Reuters certificates, and `.zshrc` points `NODE_EXTRA_CA_CERTS`, `REQUESTS_CA_BUNDLE` and `SSL_CERT_FILE` at it, so Node, Python and uv trust the proxy. Don't copy certificate lines from the old Mac.
- [ ] Review `~/.ssh`, `~/.gnupg`, `~/.aws` and project `.env` files. Reissue keys and credentials where practical. If transferring a project `.env` to the new Mac, follow workplace rules and use an approved method and trusted destination. Keep it outside this repo. Follow the [SSH over Tailscale checklist](#ssh-over-tailscale) for SSH. For AWS, check access with `aws sts get-caller-identity --profile NAME`.
- [ ] Set the Node default with `fnm default lts-latest`. For Ruby, run `mise settings add idiomatic_version_file_enable_tools ruby` and `mise use --global ruby@4.0`. Run the coding-agent CLIs only after reviewing the sign-in and work-account guidance above, then run `make install`.
- [ ] Sign in to GitHub with `gh auth login` and 1Password; turn on “Integrate with 1Password CLI” in Settings, Developer, then check `op account list`.
- [ ] Test your work, apps, sign-ins, network access and developer tools on the new Mac. Keep the old Mac until everything you need works; then erase or return it using company instructions.

## Private values (not in the repo)

This repo is public. Secrets stay out of it. They all live in one file, `~/.zshrc.local`, which `.zshrc` loads if it exists:

```sh
export TR_GATEWAY_TOKEN=...          # the one gateway token: use export
ANTHROPIC_BASE_URL=https://...       # Claude Code values: plain lines, no export
ANTHROPIC_AUTH_TOKEN="$TR_GATEWAY_TOKEN"   # points at the token above, so it is stored once
ANTHROPIC_DEFAULT_SONNET_MODEL=...   # the default model on the gateway
CODEX_BASE_URL=https://...           # Codex gateway address: plain line, used by install.sh
```

`install.sh` copies the `ANTHROPIC_*` lines into the `env` block of `~/.claude/settings.json`, and uses `CODEX_BASE_URL` to build `~/.codex/config.toml` when it does not exist yet. Keep the file private with `chmod 600 ~/.zshrc.local`.

### Project `.env` files, uv and agents

This zsh configuration does not set `UV_ENV_FILE` automatically. This avoids silently loading a project file into every uv command and passing that setting to child processes. When Ghostty starts an interactive zsh, commands and agents started from it inherit its exported variables; Ghostty can also be configured to use another shell. Agents started another way may have a different environment. Restart an existing shell after updating these dotfiles, since it may still have an older exported `UV_ENV_FILE`.

The installed `.gitconfig` uses this repo's `.gitignore` as a global Git excludes file. It ignores `.env` and `.env.*` across repositories, except `.env.example`. Existing tracked files stay tracked, and per-repository rules can differ. Some `.env.*` files are intended as tracked, non-secret configuration; `.env.example` remains available for examples, but review files for secrets before adding them.

Ignored files do not appear in new Git worktrees. An existing real `.env` may be copied or symlinked between local worktrees of the same project without separate approval for each copy, including through project setup such as the template's bootstrap symlink. Do not overwrite an existing destination. Agents may transfer it to another machine or service only with the user's explicit approval and a trusted destination; use an approved method and follow workplace rules. For a command that should use a trusted project's file, run uv with an explicit path:

```sh
cd /path/to/trusted/project
env -u UV_ENV_FILE uv run --env-file "$PWD/.env" -- python app.py
```

Use the project's absolute `.env` path when running from a nested directory or with `uv --directory`. uv reports an error if the requested file is missing. The file is passed to that command; it is not loaded into the shell. Do not `source` it as shell code. Values already exported in the process take precedence over values in the file. An absolute path selects which file uv reads, but does not restrict the command's access to other files.

Agents should use synthetic values for tests and treat inherited variables as private. They must not inspect, print, log, summarize, or commit real `.env` contents or inherited environment values. Copying or linking is not permission to read or use those values: only load a real `.env` into a command when the user explicitly authorizes it and identifies the worktree as trusted. Do not `source` it as shell code.

### Rotating a key

- `make secrets` lists each private value with the date it was last changed and flags any older than 90 days. It never shows the values.
- `make rotate NAME=TR_GATEWAY_TOKEN` asks for the new value (hidden as you type), swaps it into `~/.zshrc.local`, stamps today's date and, for `ANTHROPIC_*` values and `TR_GATEWAY_TOKEN`, rebuilds `~/.claude/settings.json`, which holds a copy. Then revoke the old key where it was issued, and open a new terminal.

A secret scanner runs on every commit (`uvx pre-commit install` turns it on) and on every pull request.

## Other commands

- `make scan-history` scans every commit in the repo for leaked secrets.
- `make lint` runs the secret scan, shell script checks and a `.zshrc` syntax check.
- `make help` lists everything.
