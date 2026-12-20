#!/usr/bin/env bash

set -Eeuo pipefail

# Resolve the repository from this script so it can be run from any directory.
DOTFILES_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="$HOME/.local/bin"
OPT_DIR="$HOME/.local/opt"
IS_42=0
SGOINFRE_DIR=""
GOINFRE_DIR=""

echo "Setting up dotfiles from $DOTFILES_DIR..."

mkdir -p "$HOME/.config" "$BIN_DIR" "$OPT_DIR"

detect_environment() {
  if [[ ! -d /sgoinfre ]]; then
    return
  fi

  IS_42=1
  local path
  while IFS= read -r path; do
    if [[ "${path##*/}" == "$USER" && -d "$path" ]]; then
      SGOINFRE_DIR="$path"
      break
    fi
  done < <(ls -d /sgoinfre/* 2>/dev/null || true)

  if [[ -z "$SGOINFRE_DIR" ]]; then
    echo "42 machine detected, but no /sgoinfre directory for $USER was found." >&2
    return 1
  fi

  GOINFRE_DIR="/goinfre/$USER"
  if [[ ! -d "$GOINFRE_DIR" ]]; then
    echo "42 machine detected, but $GOINFRE_DIR does not exist." >&2
    return 1
  fi

  echo "42 machine detected; verified shared storage: $SGOINFRE_DIR"
}

# Replace an existing link or file with the repository-managed configuration.
link() {
  local source="$1"
  local destination="$2"

  if [[ -e "$destination" || -L "$destination" ]]; then
    rm -rf -- "$destination"
  fi

  ln -s -- "$source" "$destination"
}

detect_distribution() {
  if [[ ! -r /etc/os-release ]]; then
    echo "Cannot detect the Linux distribution (/etc/os-release is missing)." >&2
    return 1
  fi

  # shellcheck disable=SC1091
  source /etc/os-release
  case "${ID:-}" in
    fedora) PACKAGE_MANAGER="dnf" ;;
    debian|ubuntu|linuxmint) PACKAGE_MANAGER="apt-get" ;;
    *)
      echo "Unsupported distribution: ${ID:-unknown}. Supported: Fedora, Debian, Ubuntu, and Linux Mint." >&2
      return 1
      ;;
  esac
}

install_system_packages() {
  if ((IS_42)); then
    echo "Skipping system package installation on a 42 machine (no sudo used)."
    return
  fi

  detect_distribution

  local -a packages=()
  case "$PACKAGE_MANAGER" in
    dnf)
      packages=(
        zsh git curl tar gzip unzip
        gcc gcc-c++ make pkgconf-pkg-config
        ripgrep fd-find fzf tree-sitter-cli
        python3 python3-pip python3-flake8 nodejs npm wl-clipboard
      )
      if dnf list --available ghostty >/dev/null 2>&1; then
        packages+=(ghostty)
      else
        echo "Ghostty is not available in the configured Fedora repositories; skipping its package."
      fi
      ;;
    apt-get)
      packages=(
        zsh git curl tar gzip unzip
        build-essential pkg-config
        ripgrep fd-find fzf
        python3 python3-pip flake8 nodejs npm wl-clipboard
      )
      if apt-cache show ghostty >/dev/null 2>&1; then
        packages+=(ghostty)
      else
        echo "Ghostty is not available in the configured Debian repositories; skipping its package."
      fi
      ;;
  esac

  local -a missing=()
  local package
  for package in "${packages[@]}"; do
    case "$PACKAGE_MANAGER" in
      dnf)
        rpm -q "$package" >/dev/null 2>&1 || missing+=("$package")
        ;;
      apt-get)
        dpkg-query -W -f='${Status}' "$package" 2>/dev/null | grep -q "install ok installed" || missing+=("$package")
        ;;
    esac
  done

  if ((${#missing[@]} == 0)); then
    echo "System prerequisites are already installed."
    return
  fi

  if ! command -v sudo >/dev/null 2>&1; then
    echo "Missing system packages: ${missing[*]}" >&2
    echo "sudo is required to install them automatically." >&2
    return 1
  fi

  echo "Installing system prerequisites: ${missing[*]}"
  sudo "$PACKAGE_MANAGER" install -y "${missing[@]}"
}

install_neovim() {
  if ((IS_42)); then
    install_neovim_42
    return
  fi

  local install_dir="$OPT_DIR/nvim"

  if [[ -L "$BIN_DIR/nvim" && -x "$install_dir/bin/nvim" ]]; then
    echo "Neovim already installed by this script, skipping."
    return
  fi

  local arch asset
  arch="$(uname -m)"
  case "$arch" in
    x86_64) asset="nvim-linux-x86_64.tar.gz" ;;
    aarch64|arm64) asset="nvim-linux-arm64.tar.gz" ;;
    *)
      echo "Unsupported architecture ($arch) for prebuilt Neovim." >&2
      return 1
      ;;
  esac

  echo "Installing Neovim (latest stable, $arch)..."
  local tmp_tar
  tmp_tar="$(mktemp)"
  trap 'rm -f -- "$tmp_tar"; trap - RETURN' RETURN
  curl -fL "https://github.com/neovim/neovim/releases/latest/download/$asset" -o "$tmp_tar"

  rm -rf -- "$install_dir"
  mkdir -p "$install_dir"
  tar -xzf "$tmp_tar" -C "$install_dir" --strip-components=1
  ln -sfn -- "$install_dir/bin/nvim" "$BIN_DIR/nvim"
  echo "Neovim installed to $install_dir (symlinked at $BIN_DIR/nvim)."
}

install_vim_42() {
  local install_dir="$SGOINFRE_DIR/vim"
  local source_dir="$GOINFRE_DIR/src/vim"
  local vim_binary="$install_dir/bin/vim"

  if [[ -x "$vim_binary" ]] && compgen -G "$install_dir/share/vim/*/defaults.vim" >/dev/null; then
    echo "42 Vim already installed, skipping build."
  else
    echo "Building Vim with X11 clipboard support (about 100-300 MB installed; allow roughly 1 GB for local source/build files)."
    echo "Free space before download/build:"
    df -h "$GOINFRE_DIR" "$SGOINFRE_DIR"
    mkdir -p "$GOINFRE_DIR/src"
    rm -rf -- "$source_dir"
    git clone --depth 1 https://github.com/vim/vim.git "$source_dir"
    (
      cd -- "$source_dir"
      if ! ./configure --prefix="$install_dir" --with-features=huge --enable-multibyte --with-x --disable-gui >configure.log 2>&1; then
        local missing_header
        missing_header="$(grep -Eho 'fatal error: [^:]+: No such file or directory' configure.log config.log 2>/dev/null | head -n 1 | sed -E 's/fatal error: ([^:]+): No such file or directory/\1/' || true)"
        if [[ -z "$missing_header" ]]; then
          missing_header="$(grep -Eo 'checking for [^[:space:]]+\.h\.\.\. no' configure.log | tail -n 1 | sed -E 's/checking for (.*)\.\.\. no/\1/' || true)"
        fi
        if [[ -n "$missing_header" ]]; then
          echo "Vim configure failed because header '$missing_header' is missing; packages will not be installed." >&2
        else
          echo "Vim configure failed; packages will not be installed. Configure output:" >&2
          tail -n 30 configure.log >&2
        fi
        return 1
      fi
      make -j"$(nproc)"
      rm -rf -- "$install_dir"
      make install
    )
    rm -rf -- "$source_dir"
  fi

  ln -sfn -- "$vim_binary" "$BIN_DIR/vim"
  if ! "$vim_binary" --version | grep -E '\+clipboard|\+xterm_clipboard' >/dev/null; then
    echo "WARNING: built Vim is missing +clipboard or +xterm_clipboard." >&2
  fi
}

install_neovim_42() {
  local install_dir="$SGOINFRE_DIR/nvim"
  local nvim_binary="$install_dir/bin/nvim"

  if [[ -x "$nvim_binary" && -d "$install_dir/share/nvim/runtime" ]]; then
    echo "42 Neovim already installed, skipping download."
  else
    local arch asset
    arch="$(uname -m)"
    case "$arch" in
      x86_64) asset="nvim-linux-x86_64.tar.gz" ;;
      aarch64|arm64) asset="nvim-linux-arm64.tar.gz" ;;
      *)
        echo "Unsupported architecture ($arch) for prebuilt Neovim." >&2
        return 1
        ;;
    esac

    echo "Downloading Neovim (about 15 MB compressed, 50-100 MB installed)."
    echo "Free space before download:"
    df -h "$SGOINFRE_DIR"
    local tmp_tar
    tmp_tar="$(mktemp)"
    trap 'rm -f -- "$tmp_tar"; trap - RETURN' RETURN
    curl -fL "https://github.com/neovim/neovim/releases/latest/download/$asset" -o "$tmp_tar"

    rm -rf -- "$install_dir"
    mkdir -p "$install_dir"
    tar -xzf "$tmp_tar" -C "$install_dir" --strip-components=1
  fi

  ln -sfn -- "$nvim_binary" "$BIN_DIR/nvim"
  echo "Neovim installed in $install_dir (symlinked at $BIN_DIR/nvim)."
}

install_kitty_42() {
  if [[ -z "${DISPLAY:-}" && -z "${WAYLAND_DISPLAY:-}" ]]; then
    echo "Skipping Kitty: no X11 or Wayland display is available in this session."
    return
  fi

  local install_dir="$SGOINFRE_DIR/kitty"
  local kitty_binary="$install_dir/kitty.app/bin/kitty"
  if [[ ! -x "$kitty_binary" ]]; then
    echo "Installing Kitty with its official binary installer (about 45 MB download; extracted size varies)."
    echo "Free space before download:"
    df -h "$SGOINFRE_DIR"
    curl -fL https://sw.kovidgoyal.net/kitty/installer.sh |
      sh /dev/stdin dest="$install_dir" launch=n
  else
    echo "Kitty already installed, skipping download."
  fi

  if [[ ! -x "$kitty_binary" ]]; then
    echo "Kitty installer completed without creating $kitty_binary." >&2
    return 1
  fi
  ln -sfn -- "$kitty_binary" "$BIN_DIR/kitty"
}

install_oh_my_zsh() {
  if [[ -d "$HOME/.oh-my-zsh" ]]; then
    echo "Oh My Zsh already installed, skipping."
    return
  fi

  echo "Installing Oh My Zsh..."
  RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -c \
    "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
}

install_powerlevel10k() {
  local zsh_custom="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"
  local p10k_dir="$zsh_custom/themes/powerlevel10k"

  if [[ -d "$p10k_dir" ]]; then
    echo "Powerlevel10k already installed, skipping."
    return
  fi

  echo "Installing Powerlevel10k..."
  git clone --depth=1 https://github.com/romkatv/powerlevel10k.git "$p10k_dir"
}

install_nerd_font() {
  local font_dir="$HOME/.local/share/fonts"

  if command -v fc-list >/dev/null 2>&1 && fc-list 2>/dev/null | grep -qi "MesloLGS NF"; then
    echo "MesloLGS Nerd Font already installed, skipping."
    return
  fi

  echo "Installing MesloLGS Nerd Font..."
  mkdir -p "$font_dir"
  local base_url="https://github.com/romkatv/powerlevel10k-media/raw/master"
  curl -fLo "$font_dir/MesloLGS NF Regular.ttf" "$base_url/MesloLGS%20NF%20Regular.ttf"
  curl -fLo "$font_dir/MesloLGS NF Bold.ttf" "$base_url/MesloLGS%20NF%20Bold.ttf"
  curl -fLo "$font_dir/MesloLGS NF Italic.ttf" "$base_url/MesloLGS%20NF%20Italic.ttf"
  curl -fLo "$font_dir/MesloLGS NF Bold Italic.ttf" "$base_url/MesloLGS%20NF%20Bold%20Italic.ttf"

  if command -v fc-cache >/dev/null 2>&1; then
    fc-cache -f "$font_dir" >/dev/null 2>&1 || true
  fi
}

detect_environment
install_system_packages
if ((IS_42)); then
  install_vim_42
fi
install_neovim
if ((IS_42)); then
  install_kitty_42
fi
install_oh_my_zsh
install_powerlevel10k
install_nerd_font

echo "Linking shell and editor configuration..."
link "$DOTFILES_DIR/.zshrc" "$HOME/.zshrc"
link "$DOTFILES_DIR/nvim" "$HOME/.config/nvim"
link "$DOTFILES_DIR/.p10k.zsh" "$HOME/.p10k.zsh"

if command -v ghostty >/dev/null 2>&1 || [[ -d "$HOME/.config/ghostty" ]]; then
  echo "Linking Ghostty configuration..."
  link "$DOTFILES_DIR/ghostty" "$HOME/.config/ghostty"
else
  echo "Ghostty is not installed; leaving its configuration unlinked."
fi

if command -v kitty >/dev/null 2>&1 || [[ -x "$BIN_DIR/kitty" || -d "$HOME/.config/kitty" ]]; then
  echo "Linking Kitty configuration..."
  if [[ -d "$HOME/.config/kitty" && ! -L "$HOME/.config/kitty" ]]; then
    kitty_backup="$HOME/.config/kitty.backup"
    if [[ -e "$kitty_backup" || -L "$kitty_backup" ]]; then
      echo "Cannot preserve existing Kitty configuration; $kitty_backup already exists." >&2
      exit 1
    fi
    echo "Preserving existing Kitty configuration at $kitty_backup."
    mv -- "$HOME/.config/kitty" "$kitty_backup"
  fi
  link "$DOTFILES_DIR/kitty" "$HOME/.config/kitty"
else
  echo "Kitty is not installed; leaving its configuration unlinked."
fi

echo "Dotfiles setup complete."
echo
echo "Reminders:"
echo "  - Set your terminal font to 'MesloLGS NF' for Powerlevel10k icons."
echo "  - If zsh is not your default shell, run 'chsh -s \"$(command -v zsh)\"' when permitted."
