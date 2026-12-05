#!/usr/bin/env bash
# Refuse operations that could point a home folder at a removable worktree.
set -euo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
git_dir="$(git -C "$repo" rev-parse --absolute-git-dir 2>/dev/null)" || {
  echo "Cannot check the Git checkout; nothing was changed." >&2
  exit 1
}
common_dir="$(git -C "$repo" rev-parse --git-common-dir 2>/dev/null)" || {
  echo "Cannot check the Git checkout; nothing was changed." >&2
  exit 1
}
common_dir="$(cd "$repo" && cd "$common_dir" && pwd -P)" || exit 1
git_dir="$(cd "$git_dir" && pwd -P)" || exit 1
if [[ "$git_dir" != "$common_dir" ]]; then
  echo "Refusing to install or update from a linked Git worktree; nothing was changed." >&2
  echo "Use a normal checkout, or test in a separate clone with an isolated HOME. Dry runs are allowed." >&2
  exit 1
fi
