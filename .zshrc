# Keep Powerlevel10k's instant prompt near the top of the file.

# Put large temporary/cache directories on the external storage used by 42.
if [[ -d "/goinfre/$USER" ]]; then
  export XDG_CACHE_HOME="/goinfre/$USER/.cache"
  export TMPDIR="/goinfre/$USER/tmp"
  export UV_PROJECT_ENVIRONMENT="/goinfre/$USER/venv-callme"
else
  export XDG_CACHE_HOME="$HOME/.cache"
  export TMPDIR="/tmp"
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
alias whatsapp='snap run whatsapp-linux-app'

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
