#!/usr/bin/env bash

set -Eeuo pipefail

# Resolve the repository from this script so it can be run from any directory.
DOTFILES_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="$HOME/.local/bin"
OPT_DIR="$HOME/.local/opt"

echo "Setting up dotfiles from $DOTFILES_DIR..."

mkdir -p "$HOME/.config" "$BIN_DIR" "$OPT_DIR"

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
  trap 'rm -f -- "$tmp_tar"' RETURN
  curl -fL "https://github.com/neovim/neovim/releases/latest/download/$asset" -o "$tmp_tar"

  rm -rf -- "$install_dir"
  mkdir -p "$install_dir"
  tar -xzf "$tmp_tar" -C "$install_dir" --strip-components=1
  ln -sfn -- "$install_dir/bin/nvim" "$BIN_DIR/nvim"
  echo "Neovim installed to $install_dir (symlinked at $BIN_DIR/nvim)."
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

install_system_packages
install_neovim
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

echo "Dotfiles setup complete."
echo
echo "Reminders:"
echo "  - Set your terminal font to 'MesloLGS NF' for Powerlevel10k icons."
echo "  - If zsh is not your default shell, run 'chsh -s \"$(command -v zsh)\"' when permitted."
