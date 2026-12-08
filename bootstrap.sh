#!/usr/bin/env bash
# Set up a brand-new Mac or Ubuntu machine with one command.
# Safe to run again: every step checks first and skips what is already done.
#
# Usage:
#   ./bootstrap.sh            do everything
#   ./bootstrap.sh --dry-run  say what would happen, change nothing
#
# Steps: basic packages, Homebrew, oh-my-zsh, the tools in
# the Brewfile, the coding-agent and deployment CLIs, ./install.sh, then Mac apps.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
dry_run=false
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done
if ! $dry_run; then "$repo/scripts/check-worktree.sh"; fi

step_number=0
step() { step_number=$((step_number + 1)); echo; echo "==> Step $step_number of $step_total: $*"; }
run() { if $dry_run; then echo "  would run: $*"; else "$@"; fi; }

case "$(uname -s)" in
  Darwin) os=mac ;;
  Linux) os=linux ;;
  *) echo "Only macOS and Ubuntu are supported." >&2; exit 1 ;;
esac
if [[ $os == mac ]]; then step_total=9; else step_total=10; fi

# Several steps need administrator access. Ask for the password once now and keep it
# unlocked, so a prompt does not pop up in the middle of a long install and look like a hang.
if ! $dry_run; then
  echo "Setup needs administrator access. Enter your password if asked. Your account must be an administrator."
  sudo -v || { echo "Could not get administrator access. Use an admin account, then rerun make bootstrap." >&2; exit 1; }
  ( while kill -0 "$$" 2>/dev/null; do sudo -n true; sleep 50; done ) >/dev/null 2>&1 &
fi

step "Basic packages"
if [[ $os == mac ]]; then
  if xcode-select -p >/dev/null 2>&1; then echo "Command line tools already installed."
  else run xcode-select --install; echo "Finish the installer window that opens, then run this script again."; $dry_run || exit 0; fi
else
  pkgs=(zsh git curl build-essential procps file byobu vim gnupg jq)
  missing=()
  for p in "${pkgs[@]}"; do dpkg -s "$p" >/dev/null 2>&1 || missing+=("$p"); done
  if ((${#missing[@]})); then run sudo apt-get install -y "${missing[@]}"
  else echo "All apt packages already installed."; fi
  if dpkg -s fonts-ibm-plex >/dev/null 2>&1; then
    echo "IBM Plex fonts already installed."
  elif apt-cache show fonts-ibm-plex >/dev/null 2>&1; then
    run sudo apt-get install -y fonts-ibm-plex
  else
    echo "IBM Plex fonts unavailable in apt; enable Ubuntu's multiverse repository or install the font manually (see README)." >&2
  fi
fi

step "Homebrew"
brew_bin=""
for b in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
  [[ -x $b ]] && { brew_bin=$b; break; }
done
if [[ -n $brew_bin ]]; then echo "Already installed at $brew_bin"
else
  if $dry_run; then echo "  would run: the official Homebrew installer (https://brew.sh)"
  else
    NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    for b in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
      [[ -x $b ]] && { brew_bin=$b; break; }
    done
  fi
fi
if [[ -n $brew_bin ]] && ! $dry_run; then eval "$("$brew_bin" shellenv)"; fi

step "oh-my-zsh"
if [[ -d $HOME/.oh-my-zsh ]]; then echo "oh-my-zsh already installed."
elif $dry_run; then echo "  would run: the official oh-my-zsh installer"
else run env RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended --keep-zshrc; fi

step "Tools from the Brewfile"
if [[ -n $brew_bin ]]; then
  run brew bundle --verbose --file="$repo/Brewfile"
else echo "Homebrew not available (dry run), skipping."; fi

step "Coding-agent CLIs"
if $dry_run; then "$repo/scripts/agent-cli.sh" install --dry-run
else "$repo/scripts/agent-cli.sh" install; fi

step "Cloudflare and Vercel command-line tools"
if $dry_run; then "$repo/scripts/deployment-tools.sh" --dry-run; else "$repo/scripts/deployment-tools.sh"; fi

step "Link the dotfiles and install the zsh plugins"
if $dry_run; then "$repo/install.sh" --dry-run | sed 's/^/  /'; else "$repo/install.sh"; fi

apps_failed=false
if [[ $os == mac ]]; then
  step "Mac apps from the Brewfile"
  if [[ -n $brew_bin ]]; then
    if ! run brew bundle --verbose --file="$repo/Brewfile.mac"; then
      apps_failed=true
      echo "Mac app installation failed. Check Homebrew's errors for existing apps or permission problems, resolve them, then rerun make bootstrap." >&2
    fi
  else echo "Homebrew not available (dry run), skipping."; fi
else
  step "Desktop apps from official Ubuntu sources"
  if $dry_run; then
    "$repo/scripts/desktop-apps.sh" install --dry-run
  elif ! "$repo/scripts/desktop-apps.sh" install; then
    apps_failed=true
    echo "Some Ubuntu desktop apps could not be installed. Review the messages above and rerun make desktop-apps." >&2
  fi
  step "Desktop keys (GNOME shortcuts and keyd)"
  if $dry_run; then
    "$repo/scripts/linux-keys.sh" install --dry-run
  elif ! "$repo/scripts/linux-keys.sh" install; then
    apps_failed=true
    echo "Some desktop key settings could not be applied. Review the messages above and rerun make keys." >&2
  fi
fi

step "Still to do by hand"
echo "  1. Make zsh your login shell:      chsh -s \$(which zsh)"
echo "  2. Create ~/.zshrc.local and ~/.gitconfig.local with your private and work values (see README), then: make install"
echo "  2b. To use the latest LTS Node by default: fnm default lts-latest"
echo "  2c. Install Ruby with mise: mise settings add idiomatic_version_file_enable_tools ruby && mise use --global ruby@4.0"
echo "  3. Sign in to GitHub:              gh auth login"
echo "  3b. Sign in to the coding-agent CLIs when ready (see README); setup does not sign in."
echo "  4. Import your GPG key so signed commits work"
echo "  5. Turn on the commit checks:      cd $repo && uvx pre-commit install"
if [[ $os == linux ]]; then
  echo "  6. Install Ghostty separately; see the Ubuntu instructions in README.md."
fi
if $apps_failed; then exit 1; fi
