#!/usr/bin/env bash
# Claude Code status line, modeled on the oh-my-zsh "strug" prompt.
# Reads the session JSON on stdin and prints a single ANSI-colored line.

input=$(cat)
# One jq call, tab-separated; "-" marks absent values since read collapses empty tab fields.
IFS=$'\t' read -r cwd model used added removed worktree session repo_host repo_owner repo_name pr_num pr_url < <(
  echo "$input" | jq -r '[
    (.workspace.current_dir // .cwd // "-"),
    (.model.display_name // "-"),
    (.context_window.used_percentage // "-"),
    (.cost.total_lines_added // "-"),
    (.cost.total_lines_removed // "-"),
    (.workspace.git_worktree // .worktree.name // "-"),
    (.session_name // "-"),
    (.workspace.repo.host // "-"),
    (.workspace.repo.owner // "-"),
    (.workspace.repo.name // "-"),
    (.pr.number // "-"),
    (.pr.url // "-")
  ] | @tsv'
)
for v in model used added removed worktree session repo_host repo_owner repo_name pr_num pr_url; do
  [ "${!v}" = "-" ] && printf -v "$v" ''
done

# OSC 8 hyperlink: link URL TEXT
link() {
  if [ -n "$1" ]; then
    printf '\033]8;;%s\a%s\033]8;;\a' "$1" "$2"
  else
    printf '%s' "$2"
  fi
}

# Shorten $HOME to ~ (case instead of ${var/#pat/rep}, which differs across shells)
case "$cwd" in
  "$HOME" | "$HOME"/*) dir="~${cwd#"$HOME"}" ;;
  *) dir=$cwd ;;
esac

printf '\033[32m%s@%s \033[0m\033[33min %s \033[0m' "$(whoami)" "$(hostname -s)" "$dir"

git() { command git -C "$cwd" --no-optional-locks "$@"; }

if git rev-parse --git-dir >/dev/null 2>&1; then
  branch=$(git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --short HEAD 2>/dev/null)
  branch_url=''
  if [ -n "$repo_host" ] && [ -n "$repo_owner" ] && [ -n "$repo_name" ]; then
    branch_url="https://$repo_host/$repo_owner/$repo_name/tree/$branch"
  fi
  case "$branch" in
    main | master)
      # Protected branch: make it impossible to miss before any commit
      printf '\033[1;37;41m on '
      link "$branch_url" "$branch"
      printf ' ⚠ branch first \033[0m'
      ;;
    *)
      printf '\033[1;33mon '
      link "$branch_url" "$branch"
      printf '\033[0m'
      ;;
  esac
  if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
    printf '\033[31m ✘ \033[0m'
  else
    printf '\033[32m ✔ \033[0m'
  fi
fi

# Pull request for the current branch
if [ -n "$pr_num" ]; then
  printf '\033[35m'
  link "$pr_url" "#$pr_num"
  printf '\033[0m '
fi

# Worktree and session name
[ -n "$worktree" ] && printf '\033[35m⎇ %s\033[0m ' "$worktree"
[ -n "$session" ] && printf '\033[2m“%s”\033[0m ' "$session"

# Project signals: Python venv (with version) and Node project
if [ -f "$cwd/.venv/pyvenv.cfg" ]; then
  pyver=$(sed -n 's/^version[^=]*= *//p' "$cwd/.venv/pyvenv.cfg" | head -n1)
  printf '\033[34m🐍 %s\033[0m ' "${pyver:-venv}"
fi
[ -f "$cwd/package.json" ] && printf '\033[32m⬢ node\033[0m '

[ -n "$model" ] && printf '\033[36m[%s]\033[0m' "$model"
[ -n "$used" ] && printf ' \033[2mctx %.0f%%\033[0m' "$used"

# Lines changed this session
if [ "${added:-0}" != 0 ] || [ "${removed:-0}" != 0 ]; then
  printf ' \033[32m+%s\033[0m \033[31m-%s\033[0m' "${added:-0}" "${removed:-0}"
fi
echo
