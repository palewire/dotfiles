# If you come from bash you might have to change your $PATH.
# export PATH=$HOME/bin:/usr/local/bin:$PATH

# Path to your oh-my-zsh installation.
export ZSH="$HOME/.oh-my-zsh"

# Set name of the theme to load --- if set to "random", it will
# load a random theme each time oh-my-zsh is loaded, in which case,
# to know which specific one was loaded, run: echo $RANDOM_THEME
# See https://github.com/ohmyzsh/ohmyzsh/wiki/Themes
# ZSH_THEME="ys"
ZSH_THEME="strug"

# Set list of themes to pick from when loading at random
# Setting this variable when ZSH_THEME=random will cause zsh to load
# a theme from this variable instead of looking in $ZSH/themes/
# If set to an empty array, this variable will have no effect.
# ZSH_THEME_RANDOM_CANDIDATES=( "robbyrussell" "agnoster" )

# Uncomment the following line to use case-sensitive completion.
# CASE_SENSITIVE="true"

# Uncomment the following line to use hyphen-insensitive completion.
# Case-sensitive completion must be off. _ and - will be interchangeable.
# HYPHEN_INSENSITIVE="true"

# Uncomment one of the following lines to change the auto-update behavior
# zstyle ':omz:update' mode disabled  # disable automatic updates
# zstyle ':omz:update' mode auto      # update automatically without asking
# zstyle ':omz:update' mode reminder  # just remind me to update when it's time

# Uncomment the following line to change how often to auto-update (in days).
# zstyle ':omz:update' frequency 13

# Uncomment the following line if pasting URLs and other text is messed up.
# DISABLE_MAGIC_FUNCTIONS="true"

# Uncomment the following line to disable colors in ls.
# DISABLE_LS_COLORS="true"

# Uncomment the following line to disable auto-setting terminal title.
# DISABLE_AUTO_TITLE="true"

# Uncomment the following line to enable command auto-correction.
# ENABLE_CORRECTION="true"

# Uncomment the following line to display red dots whilst waiting for completion.
# You can also set it to another string to have that shown instead of the default red dots.
# e.g. COMPLETION_WAITING_DOTS="%F{yellow}waiting...%f"
# Caution: this setting can cause issues with multiline prompts in zsh < 5.7.1 (see #5765)
# COMPLETION_WAITING_DOTS="true"

# Uncomment the following line if you want to disable marking untracked files
# under VCS as dirty. This makes repository status check for large repositories
# much, much faster.
# DISABLE_UNTRACKED_FILES_DIRTY="true"

# Uncomment the following line if you want to change the command execution time
# stamp shown in the history command output.
# You can set one of the optional three formats:
# "mm/dd/yyyy"|"dd.mm.yyyy"|"yyyy-mm-dd"
# or set a custom format using the strftime function format specifications,
# see 'man strftime' for details.
# HIST_STAMPS="mm/dd/yyyy"

# Would you like to use another custom folder than $ZSH/custom?
# ZSH_CUSTOM=/path/to/new-custom-folder

# Which plugins would you like to load?
# Standard plugins can be found in $ZSH/plugins/
# Custom plugins may be added to $ZSH_CUSTOM/plugins/
# Example format: plugins=(rails git textmate ruby lighthouse)
# Add wisely, as too many plugins slow down shell startup.
plugins=(git gh zsh-autosuggestions zsh-syntax-highlighting)

# History: bigger, shared between panes, no duplicates
HISTSIZE=50000
SAVEHIST=50000
setopt SHARE_HISTORY HIST_IGNORE_ALL_DUPS HIST_REDUCE_BLANKS

# Find Homebrew. It lives in a different place on an Apple Silicon Mac,
# an Intel Mac and Ubuntu. BREW_BIN_DIR stays empty if it isn't installed.
BREW_BIN_DIR=
for _brew in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
  if [[ -x $_brew ]]; then BREW_BIN_DIR=${_brew:h}; break; fi
done
unset _brew

# Homebrew's tab completions (fnm and others). This has to be added before
# oh-my-zsh builds its completion list below, but `brew shellenv` runs much
# later, so add the folder here by hand.
[[ -n $BREW_BIN_DIR ]] && fpath=(${BREW_BIN_DIR:h}/share/zsh/site-functions $fpath)

source $ZSH/oh-my-zsh.sh

# User configuration

# export MANPATH="/usr/local/man:$MANPATH"

# You may need to manually set your language environment
# export LANG=en_US.UTF-8

# Preferred editor for local and remote sessions
# if [[ -n $SSH_CONNECTION ]]; then
#   export EDITOR='vim'
# else
#   export EDITOR='mvim'
# fi

# Compilation flags
# export ARCHFLAGS="-arch x86_64"

# Set personal aliases, overriding those provided by oh-my-zsh libs,
# plugins, and themes. Aliases can be placed here, though oh-my-zsh
# users are encouraged to define aliases within the ZSH_CUSTOM folder.
# For a full list of active aliases, run `alias`.
#
# Example aliases
# alias zshconfig="mate ~/.zshrc"
# alias ohmyzsh="mate ~/.oh-my-zsh"

# fnm (Node versions): switches to the version a project pins in .nvmrc,
# .node-version or .tool-versions whenever you enter its folder (or a subfolder),
# and falls back to the default (`fnm default <version>`) everywhere else.
# Brew's PATH is added further down, so find fnm directly if it isn't there yet.
if [[ -x $BREW_BIN_DIR/fnm ]]; then
  eval "$($BREW_BIN_DIR/fnm env --use-on-cd --version-file-strategy=recursive --corepack-enabled --shell zsh)"
fi

# rbenv
# Static path instead of `eval "$(rbenv init -)"`, which cost about 90 ms per
# terminal. The only thing lost is the `rbenv shell` command. If a newly
# installed gem command is "not found", run `rbenv rehash` once.
export PATH="$HOME/.rbenv/shims:$PATH"

# Fly.io
export FLYCTL_INSTALL="$HOME/.fly"
export PATH="$FLYCTL_INSTALL/bin:$PATH"

# SQL Server command-line tools (Ubuntu only)
[[ -d /opt/mssql-tools18/bin ]] && export PATH="$PATH:/opt/mssql-tools18/bin"

# uv
# uv errors if UV_ENV_FILE points at a missing file, and has no "load it if it
# exists" option (https://github.com/astral-sh/uv/issues/16672). So set it only
# in folders that have a .env, and unset it everywhere else.
_uv_env_file() {
  if [[ -f .env ]]; then export UV_ENV_FILE=.env; else unset UV_ENV_FILE; fi
}
autoload -Uz add-zsh-hook
add-zsh-hook chpwd _uv_env_file
_uv_env_file

# No beeping from the shell (tab completion, line editing).
unsetopt BEEP

# git
export GIT_MERGE_AUTOEDIT=no
alias gp='git pull && git push'

# pnpm
if [[ $OSTYPE == darwin* ]]; then
  export PNPM_HOME="$HOME/Library/pnpm"
else
  export PNPM_HOME="$HOME/.local/share/pnpm"
fi
case ":$PATH:" in
  *":$PNPM_HOME:"*) ;;
  *) export PATH="$PNPM_HOME:$PATH" ;;
esac
# pnpm end

export PATH="$HOME/.local/bin:$PATH"

[[ -n $BREW_BIN_DIR ]] && eval "$($BREW_BIN_DIR/brew shellenv zsh)"

# fzf: Ctrl+R fuzzy history, Ctrl+T fuzzy files, Alt+C fuzzy folders
# (after brew's PATH so the command is found)
command -v fzf >/dev/null && source <(fzf --zsh)

# uv tab completion, saved to a file instead of regenerated on every terminal
# (about 100 ms). oh-my-zsh loads this folder; it is rebuilt when uv is upgraded.
if command -v uv >/dev/null; then
  _uv_completion="$ZSH_CACHE_DIR/completions/_uv"
  if [[ ! -s $_uv_completion || $commands[uv] -nt $_uv_completion ]]; then
    uv generate-shell-completion zsh > $_uv_completion
  fi
  unset _uv_completion
fi

# pnpm tab completion, saved to a file the same way. Built once; if pnpm's
# completion ever looks out of date, delete the file and open a new terminal.
if command -v pnpm >/dev/null && [[ ! -s $ZSH_CACHE_DIR/completions/_pnpm ]]; then
  pnpm completion zsh > $ZSH_CACHE_DIR/completions/_pnpm 2>/dev/null
fi

# TR Developer AI Gateway
# https://tr-developer-ai-gateway.int.thomsonreuters.com/apis
# Private settings (tokens) live in ~/.zshrc.local, which is not tracked.
[[ -f ~/.zshrc.local ]] && source ~/.zshrc.local
