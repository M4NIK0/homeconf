#!/bin/bash

sudo pacman -Syu
sudo pacman -Sy git btop librewolf pavucontrol waybar swaync vlc obs-studio ffmpeg vlc-plugin-ffmpeg joystick evtest bleachbit linux-zen linux-zen-headers nvidia-utils nvidia-settings zsh lxappearance qt6ct breeze papirus-icon-theme openvpn networkmanager-openvpn dbeaver gwenview kimageformats qt5-imageformats imlib2 prismlauncher gparted
yay -Syu hyprmod dconf-editor steam protonup-qt solidcraft-bin bambu-studio jetbrains-toolbox papirus-folders platformio

echo "AddKeysToAgent yes" > ~/.ssh/config
systemctl --user enable ssh-agent.socket --now

sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
git clone --depth=1 https://github.com/romkatv/powerlevel10k.git "${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/themes/powerlevel10k"
cp ../zsh/zshrc ~/.zshrc
