#!/bin/bash
# Claude Code status line.
# Shows: user @ host in directory on git:branch | model | effort | time
# Reads the session JSON from standard input. Missing fields are skipped quietly.

input=$(cat)

# Pull one field out of the JSON. Prints nothing if the field is missing.
field() {
  echo "$input" | jq -r "$1 // empty" 2>/dev/null
}

cwd=$(field '.workspace.current_dir')
[ -z "$cwd" ] && cwd=$(field '.cwd')
[ -z "$cwd" ] && cwd=$PWD
dir=${cwd/#$HOME/\~}

model=$(field '.model.display_name')
effort=$(field '.effort.level')
branch=$(git -C "$cwd" --no-optional-locks branch --show-current 2>/dev/null)

printf '\033[1;34m#\033[0m \033[36m%s\033[0m \033[37m@\033[0m \033[32m%s\033[0m \033[37min\033[0m \033[1;33m%s\033[0m' \
  "$(whoami)" "$(hostname -s)" "$dir"
[ -n "$branch" ] && printf ' \033[37mon\033[0m \033[1;35mgit:%s\033[0m' "$branch"
[ -n "$model" ] && printf ' \033[37m|\033[0m \033[1;36m%s\033[0m' "$model"
[ -n "$effort" ] && printf ' \033[37m|\033[0m \033[1;31meffort:%s\033[0m' "$effort"
printf ' \033[37m[%s]\033[0m' "$(date +%H:%M:%S)"
