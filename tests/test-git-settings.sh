#!/bin/sh
set -eu

repo_root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
scratch="$repo_root/tests/.git-settings-check-$$"
mkdir "$scratch"
trap 'rm -rf "$scratch"' EXIT HUP INT TERM
mkdir "$scratch/home" "$scratch/repo"

# Only synthetic Git configuration is loaded; the shared config is included as on a real machine.
export HOME="$scratch/home" XDG_CONFIG_HOME="$scratch/home/xdg" GIT_CONFIG_NOSYSTEM=1
unset GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_DIR GIT_WORK_TREE
git config --file "$HOME/.gitconfig" include.path "$repo_root/.gitconfig"
cd "$scratch/repo"
git init -q

test "$(git config --get alias.ap)" = 'add --patch'
test "$(git config --bool --get commit.verbose)" = true
test "$(git config --get branch.sort)" = '-committerdate'

# The private work settings included by the shared config can override defaults.
git config --file "$HOME/.gitconfig.local" alias.ap 'add --all'
test "$(git config --get alias.ap)" = 'add --all'

# Later private global settings and repository settings can also override defaults.
git config --global commit.verbose false
git config --local branch.sort refname
test "$(git config --bool --get commit.verbose)" = false
test "$(git config --get branch.sort)" = refname

echo "Git settings checks passed."
