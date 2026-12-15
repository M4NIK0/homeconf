#!/usr/bin/env bash
# =============================================================================
#  steps/dev.sh - dev tools, zsh + oh-my-zsh + powerlevel10k, ~/.zshrc
#
#  Usage: ./steps/dev.sh [--confirm]
#  Links ~/.zshrc to homeconf/zsh/zshrc. Safe to re-run.
# =============================================================================
# shellcheck source=../lib/common.sh
source "$(dirname "$(readlink -f "$0")")/../lib/common.sh"
while [ $# -gt 0 ]; do common_opt "$1" || die "Unknown option: $1 (see --help)"; shift; done

PKGS=(zsh dbeaver jetbrains-toolbox platformio github-cli claude-code)

c_step "Dev: tools and shell"
pkgs "${PKGS[@]}"

if [ ! -d "$HOME/.oh-my-zsh" ]; then
  c_info "Installing oh-my-zsh"
  RUNZSH=no CHSH=no KEEP_ZSHRC=yes \
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
fi
p10k="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/themes/powerlevel10k"
[ -d "$p10k" ] || git clone --depth=1 https://github.com/romkatv/powerlevel10k.git "$p10k"

if [ "$(basename "$(getent passwd "$USER_NAME" | cut -d: -f7)")" != zsh ]; then
  c_info "Setting zsh as login shell"
  sudo chsh -s "$(command -v zsh)" "$USER_NAME"
fi

c_info "Configs"
link "$HOMECONF_DIR/zsh/zshrc" "$HOME/.zshrc"
