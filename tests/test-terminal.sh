#!/usr/bin/env bash
# Test terminal startup with a private home and fake commands, not a live Byobu.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$repo/tests/.terminal-test-$$"
mkdir -p "$scratch/home" "$scratch/bin" "$scratch/tmp"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" PATH="$scratch/bin:/usr/bin:/bin" TEST_CALLS="$scratch/calls"
export XDG_CONFIG_HOME="$HOME/.config" XDG_CACHE_HOME="$HOME/.cache" XDG_DATA_HOME="$HOME/.local/share" TMPDIR="$scratch/tmp"
unset TMUX STY SSH_CONNECTION GHOSTTY_RESOURCES_DIR ZDOTDIR
fail() { echo "FAIL: $*" >&2; exit 1; }
contains() { /usr/bin/grep -qF "$2" "$1" || fail "expected $2"; }

# Never discover a real Homebrew Byobu while testing its absence.
/usr/bin/sed "s|/opt/homebrew/bin|$scratch/no-brew-arm|g; s|/usr/local/bin|$scratch/no-brew-intel|g; s|/home/linuxbrew/.linuxbrew/bin|$scratch/no-brew-linux|g" "$repo/.config/ghostty/start" > "$scratch/start"
chmod +x "$scratch/start"
cat > "$scratch/bin/byobu-tmux" <<'EOF'
#!/bin/sh
printf 'byobu shell=%s\n' "$SHELL" >> "$TEST_CALLS"
exit "${TEST_BYOBU_EXIT:-0}"
EOF
chmod +x "$scratch/bin/byobu-tmux"
"$scratch/start" >"$scratch/out" 2>&1
contains "$TEST_CALLS" 'byobu shell=/bin/zsh'
contains "$scratch/out" 'oh-my-zsh is missing'

# Ghostty asks /bin/sh to expand HOME; a home path with spaces must work.
mkdir -p "$scratch/home with spaces/.config/ghostty"
ln -s "$scratch/start" "$scratch/home with spaces/.config/ghostty/start"
HOME="$scratch/home with spaces" /bin/sh -c '"$HOME/.config/ghostty/start"' >"$scratch/out" 2>&1
contains "$scratch/out" 'oh-my-zsh is missing'

# GUI applications may have no Homebrew directory on PATH.
mkdir -p "$scratch/no-brew-arm" "$scratch/empty"
cp "$scratch/bin/byobu-tmux" "$scratch/no-brew-arm/byobu-tmux"
: > "$TEST_CALLS"
PATH="$scratch/empty" "$scratch/start" >"$scratch/out" 2>&1
contains "$TEST_CALLS" 'byobu shell=/bin/zsh'
rm "$scratch/no-brew-arm/byobu-tmux"

# A nested tmux/screen or SSH shell must not start another Byobu.
for variable in TMUX STY SSH_CONNECTION; do
  : > "$TEST_CALLS"
  printf 'print nested-shell; exit\n' | env "$variable=synthetic" "$scratch/start" >"$scratch/out" 2>&1
  contains "$scratch/out" nested-shell
  [[ ! -s "$TEST_CALLS" ]] || fail "$variable started Byobu"
done

# Failed and missing Byobu both leave a usable login shell.
printf 'print fallback-shell; exit\n' | TEST_BYOBU_EXIT=1 "$scratch/start" >"$scratch/out" 2>&1
contains "$scratch/out" 'Byobu failed'
contains "$scratch/out" fallback-shell
rm "$scratch/bin/byobu-tmux"
printf 'print fallback-shell; exit\n' | PATH="$scratch/bin" "$scratch/start" >"$scratch/out" 2>&1
contains "$scratch/out" 'Byobu is missing'
contains "$scratch/out" fallback-shell

# Substitute a nonexistent zsh only in a test copy to exercise the fallback.
/usr/bin/sed "s|/bin/zsh|$scratch/missing-zsh|g" "$scratch/start" > "$scratch/start-no-zsh"
chmod +x "$scratch/start-no-zsh"
cat > "$scratch/bin/preferred-shell" <<'EOF'
#!/bin/sh
printf 'preferred shell %s\n' "$1"
EOF
chmod +x "$scratch/bin/preferred-shell"
SHELL="$scratch/bin/preferred-shell" "$scratch/start-no-zsh" >"$scratch/out" 2>&1
contains "$scratch/out" 'zsh is missing'
contains "$scratch/out" 'preferred shell -l'

# An interactive zsh loads both OMZ and Ghostty's integration, including in
# a Byobu window; a missing OMZ still leaves the shell running.
mkdir -p "$HOME/.oh-my-zsh" "$scratch/resources/shell-integration/zsh"
printf 'print OMZ-loaded\n' > "$HOME/.oh-my-zsh/oh-my-zsh.sh"
printf 'print integration-loaded\n' > "$scratch/resources/shell-integration/zsh/ghostty-integration"
export GHOSTTY_RESOURCES_DIR="$scratch/resources" TMUX=synthetic CLAUDECODE=1
ln -s "$repo/.zshrc" "$HOME/.zshrc"
/bin/zsh -i -l -c 'print shell-ready' >"$scratch/out" 2>&1
contains "$scratch/out" OMZ-loaded
contains "$scratch/out" integration-loaded
contains "$scratch/out" shell-ready
rm "$HOME/.oh-my-zsh/oh-my-zsh.sh"
/bin/zsh -i -l -c 'print shell-ready' >"$scratch/out" 2>&1
contains "$scratch/out" 'oh-my-zsh is missing'
contains "$scratch/out" shell-ready
echo "Terminal startup tests passed."
