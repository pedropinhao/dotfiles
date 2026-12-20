#!/usr/bin/env bash

set -Eeuo pipefail

# Resolve the repository from this script so it can be run from any directory.
DOTFILES_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="$HOME/.local/bin"
OPT_DIR="$HOME/.local/opt"
IS_42=0
SGOINFRE_DIR=""
GOINFRE_DIR=""
TREE_SITTER_MIN_VERSION="0.26.1"
TREE_SITTER_APT_PACKAGE_OK=0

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

apt_tree_sitter_candidate_is_recent() {
  local candidate
  candidate="$(apt-cache policy tree-sitter-cli 2>/dev/null | sed -n 's/^[[:space:]]*Candidate: //p')"
  [[ -n "$candidate" && "$candidate" != "(none)" ]] &&
    dpkg --compare-versions "$candidate" ge "$TREE_SITTER_MIN_VERSION"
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
      if apt_tree_sitter_candidate_is_recent; then
        packages+=(tree-sitter-cli)
        TREE_SITTER_APT_PACKAGE_OK=1
      else
        echo "The apt tree-sitter-cli candidate is older than $TREE_SITTER_MIN_VERSION or unavailable; using a user-local fallback."
      fi
      if apt-cache show ghostty >/dev/null 2>&1; then
        packages+=(ghostty)
      else
        echo "Ghostty is not available in the configured Debian repositories; skipping its package."
      fi
      ;;
  esac

  local -a missing=()
  local package installed_version
  for package in "${packages[@]}"; do
    case "$PACKAGE_MANAGER" in
      dnf)
        rpm -q "$package" >/dev/null 2>&1 || missing+=("$package")
        ;;
      apt-get)
        if [[ "$package" == "tree-sitter-cli" ]]; then
          installed_version="$(dpkg-query -W -f='${Version}' "$package" 2>/dev/null || true)"
          if [[ -z "$installed_version" ]] ||
            ! dpkg --compare-versions "$installed_version" ge "$TREE_SITTER_MIN_VERSION"; then
            missing+=("$package")
          fi
        else
          dpkg-query -W -f='${Status}' "$package" 2>/dev/null | grep -q "install ok installed" || missing+=("$package")
        fi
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
  local install_dir="$SGOINFRE_DIR/kitty"
  local kitty_app="$install_dir/kitty.app"
  local kitty_binary="$kitty_app/bin/kitty"
  local kitten_binary="$kitty_app/bin/kitten"
  if [[ ! -x "$kitty_binary" ]]; then
    if [[ -z "${DISPLAY:-}" && -z "${WAYLAND_DISPLAY:-}" ]]; then
      echo "Skipping Kitty installation: no X11 or Wayland display is available in this session."
      return
    fi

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
  if [[ ! -x "$kitten_binary" ]]; then
    echo "Kitty installation is missing its bundled kitten executable: $kitten_binary" >&2
    return 1
  fi

  ln -sfn -- "$kitty_binary" "$BIN_DIR/kitty"
  ln -sfn -- "$kitten_binary" "$BIN_DIR/kitten"

  local applications_dir="$HOME/.local/share/applications"
  local desktop_source="$kitty_app/share/applications/kitty.desktop"
  local desktop_target="$applications_dir/kitty.desktop"
  local icon="$kitty_app/share/icons/hicolor/256x256/apps/kitty.png"
  if [[ ! -f "$desktop_source" || ! -f "$icon" ]]; then
    echo "Kitty installation is missing its desktop entry or icon under $kitty_app." >&2
    return 1
  fi
  mkdir -p "$applications_dir"
  sed \
    -e "s|^TryExec=kitty$|TryExec=$kitty_binary|" \
    -e "s|^Exec=kitty$|Exec=$kitty_binary|" \
    -e "s|^Icon=kitty$|Icon=$icon|" \
    "$desktop_source" > "$desktop_target"
  echo "Linked kitty and kitten in $BIN_DIR and installed the Kitty desktop entry."
}

tree_sitter_cli_version() {
  local output
  if ! output="$("$1" --version 2>&1)"; then
    echo "tree-sitter --version failed: $output" >&2
    return 1
  fi

  if [[ "$output" =~ ([0-9]+\.[0-9]+\.[0-9]+) ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  else
    echo "Could not read a version number from tree-sitter output: $output" >&2
    return 1
  fi
}

install_tree_sitter_cli_fallback() {
  local npm_prefix="$1"
  local cargo_root="$2"
  local candidate

  if command -v node >/dev/null 2>&1 && command -v npm >/dev/null 2>&1; then
    echo "Trying npm to install tree-sitter-cli under $npm_prefix..."
    if npm install -g tree-sitter-cli --prefix "$npm_prefix"; then
      candidate="$npm_prefix/bin/tree-sitter"
      if [[ -x "$candidate" ]] && tree_sitter_cli_version "$candidate" >/dev/null; then
        ln -sfn -- "$candidate" "$BIN_DIR/tree-sitter"
        return 0
      fi
      echo "The npm-installed tree-sitter-cli could not run; trying cargo." >&2
    else
      echo "npm could not install tree-sitter-cli; trying cargo." >&2
    fi
  else
    echo "Node.js/npm is unavailable; skipping the npm tree-sitter-cli fallback." >&2
  fi

  if command -v cargo >/dev/null 2>&1; then
    echo "Trying cargo to install tree-sitter-cli under $cargo_root..."
    mkdir -p "$cargo_root"
    if ((IS_42)); then
      if CARGO_HOME="$cargo_root" cargo install --root "$cargo_root" tree-sitter-cli; then
        candidate="$cargo_root/bin/tree-sitter"
      else
        candidate=""
      fi
    elif cargo install --root "$cargo_root" tree-sitter-cli; then
      candidate="$cargo_root/bin/tree-sitter"
    else
      candidate=""
    fi

    if [[ -n "$candidate" && -x "$candidate" ]] &&
      tree_sitter_cli_version "$candidate" >/dev/null; then
      ln -sfn -- "$candidate" "$BIN_DIR/tree-sitter"
      return 0
    fi
    echo "The cargo-installed tree-sitter-cli could not be installed or run." >&2
  else
    echo "Cargo is unavailable; skipping the cargo tree-sitter-cli fallback." >&2
  fi

  echo "WARNING: tree-sitter-cli could not be installed with npm or cargo; continuing setup." >&2
  return 0
}

install_tree_sitter_cli_42() {
  local install_dir="$SGOINFRE_DIR/tree-sitter"
  local binary="$install_dir/tree-sitter"
  local asset="tree-sitter-linux-x64.gz"
  local release_info tmp_gz http_status
  local asset_available=0

  mkdir -p "$install_dir"
  if [[ -x "$binary" ]] && tree_sitter_cli_version "$binary" >/dev/null; then
    echo "tree-sitter-cli already installed and runnable; skipping download."
    ln -sfn -- "$binary" "$BIN_DIR/tree-sitter"
    return
  fi

  release_info="$(mktemp)"
  if curl -fsSL -o "$release_info" https://api.github.com/repos/tree-sitter/tree-sitter/releases/latest; then
    if grep -Fq "\"name\": \"$asset\"" "$release_info"; then
      asset_available=1
    else
      echo "The latest tree-sitter release does not list '$asset'; its asset name may have changed." >&2
    fi
  else
    echo "Could not check the latest tree-sitter release assets; trying the expected asset URL."
    asset_available=1
  fi
  rm -f -- "$release_info"

  if ((asset_available)); then
    tmp_gz="$(mktemp)"
    local url="https://github.com/tree-sitter/tree-sitter/releases/latest/download/$asset"
    if http_status="$(curl -sSL -o "$tmp_gz" -w '%{http_code}' "$url")"; then
      if [[ "$http_status" == "404" ]]; then
        echo "GitHub returned 404 for '$asset'; the release asset name probably changed." >&2
      elif [[ "$http_status" != "200" ]]; then
        echo "Could not download '$asset' (HTTP $http_status)." >&2
      else
        rm -f -- "$binary"
        if gzip -dc "$tmp_gz" > "$binary" && chmod +x "$binary"; then
          if tree_sitter_cli_version "$binary" >/dev/null; then
            ln -sfn -- "$binary" "$BIN_DIR/tree-sitter"
            rm -f -- "$tmp_gz"
            return
          fi
          echo "The official tree-sitter binary could not run; trying npm/cargo fallback." >&2
        else
          echo "Could not decompress or make the official tree-sitter binary executable." >&2
        fi
      fi
    else
      echo "Could not download '$asset'; trying npm/cargo fallback." >&2
    fi
    rm -f -- "$tmp_gz"
  fi

  install_tree_sitter_cli_fallback "$SGOINFRE_DIR/npm" "$SGOINFRE_DIR/cargo"
}

install_tree_sitter_cli_personal() {
  if [[ "$PACKAGE_MANAGER" != "apt-get" ]]; then
    return
  fi

  local version
  if command -v tree-sitter >/dev/null 2>&1 &&
    version="$(tree_sitter_cli_version "$(command -v tree-sitter)")" &&
    dpkg --compare-versions "$version" ge "$TREE_SITTER_MIN_VERSION"; then
    return
  fi

  if ((TREE_SITTER_APT_PACKAGE_OK)); then
    echo "The installed tree-sitter-cli is not runnable or is older than $TREE_SITTER_MIN_VERSION; using a user-local fallback."
  else
    echo "The apt tree-sitter-cli package is not recent enough; using a user-local fallback."
  fi
  install_tree_sitter_cli_fallback "$HOME/.local" "$HOME/.cargo"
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
  install_tree_sitter_cli_42
else
  install_tree_sitter_cli_personal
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

if command -v tree-sitter >/dev/null 2>&1; then
  if ! tree-sitter --version; then
    echo "WARNING: tree-sitter is in PATH but could not run." >&2
  fi
else
  echo "WARNING: tree-sitter-cli is not found in PATH." >&2
fi

echo "Dotfiles setup complete."
echo
echo "Reminders:"
echo "  - Set your terminal font to 'MesloLGS NF' for Powerlevel10k icons."
echo "  - If zsh is not your default shell, run 'chsh -s \"$(command -v zsh)\"' when permitted."
