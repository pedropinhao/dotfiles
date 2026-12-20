# Keep Powerlevel10k's instant prompt near the top of the file.

# Keep the 42 cache path available before exporting it. Avoid TMPDIR on school
# machines because goinfre is local to each machine and may be reset.
if [[ -d /sgoinfre ]]; then
  unset TMPDIR TMP TEMP
  if [[ -d "/goinfre/$USER" ]]; then
    mkdir -p "/goinfre/$USER/.cache"
    export XDG_CACHE_HOME="/goinfre/$USER/.cache"
    mkdir -p "/goinfre/$USER/venv-callme"
    export UV_PROJECT_ENVIRONMENT="/goinfre/$USER/venv-callme"
  else
    mkdir -p "$HOME/.cache"
    export XDG_CACHE_HOME="$HOME/.cache"
  fi
else
  mkdir -p "$HOME/.cache"
  export XDG_CACHE_HOME="$HOME/.cache"
  if [[ -d "/goinfre/$USER" ]]; then
    mkdir -p "/goinfre/$USER/venv-callme"
    export UV_PROJECT_ENVIRONMENT="/goinfre/$USER/venv-callme"
  fi
  if [[ -d /tmp ]]; then
    export TMPDIR="/tmp"
  else
    unset TMPDIR
  fi
fi

# Keep Neovim's regenerable data local to each 42 machine, not in home or
# shared sgoinfre. The wrapper scopes these XDG paths to Neovim only.
if [[ -d /sgoinfre && -d "/goinfre/$USER" ]]; then
  mkdir -p "/goinfre/$USER/nvim-data" "/goinfre/$USER/nvim-state" "/goinfre/$USER/nvim-cache"
  nvim() {
    if [[ -x "$HOME/.local/bin/nvim" ]]; then
      XDG_DATA_HOME="/goinfre/$USER/nvim-data" \
        XDG_STATE_HOME="/goinfre/$USER/nvim-state" \
        XDG_CACHE_HOME="/goinfre/$USER/nvim-cache" \
        "$HOME/.local/bin/nvim" "$@"
    else
      command nvim "$@"
    fi
  }
fi

export UV_CACHE_DIR="$XDG_CACHE_HOME/uv"

if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

# User-local tools should take precedence over system binaries.
export PATH="$HOME/.local/bin:$PATH"

export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="powerlevel10k/powerlevel10k"
plugins=(git)
source "$ZSH/oh-my-zsh.sh"

# Locale and preferred command-line editor.
export LANG="en_US.UTF-8"
export LC_ALL="en_US.UTF-8"
export EDITOR="nvim"
export VISUAL="nvim"

# Update the dotfiles and restart the shell in one command.
alias setup="cd ~/dotfiles && git pull && ./install.sh && exec zsh"

# Aliases
alias whatsapp='snap run whatsapp-linux-app'
alias gdb="gdb --tui"
alias dev_session='kitty --detach --session $HOME/dotfiles/kitty/dev.session'

# Load the prompt theme configuration when it exists.
[[ -f ~/.p10k.zsh ]] && source ~/.p10k.zsh

# Show useful colors in directory listings and completion menus.
export LS_COLORS='di=1;36:fi=0:ln=1;35:ex=1;32:or=1;31:mi=0;31:pi=1;33:so=1;33:bd=1;33:cd=1;33'
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}

# Add Go tools only when Go is installed.
if command -v go >/dev/null 2>&1; then
  export PATH="/usr/local/go/bin:$PATH"
  export PATH="$(go env GOPATH)/bin:$PATH"
fi
