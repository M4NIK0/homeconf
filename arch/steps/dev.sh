#!/usr/bin/env bash
# =============================================================================
#  steps/dev.sh - dev tools, docker, virt-manager (QEMU/KVM), zsh + oh-my-zsh + powerlevel10k, ~/.zshrc
#
#  Usage: ./steps/dev.sh [--confirm]
#  Links ~/.zshrc to homeconf/zsh/zshrc. Safe to re-run.
#
#  Virtual machines: libvirtd at boot, the "default" NAT network (virbr0)
#  autostarted, ufw opened for it if ufw is installed, and your user in the
#  libvirt group (no password in virt-manager).
#
#  Docker: dockerd at boot, compose and buildx plugins, and your user in the
#  docker group (no sudo; note that this group is equivalent to root).
# =============================================================================
# shellcheck source=../lib/common.sh
source "$(dirname "$(readlink -f "$0")")/../lib/common.sh"
while [ $# -gt 0 ]; do common_opt "$1" || die "Unknown option: $1 (see --help)"; shift; done

PKGS=(zsh dbeaver jetbrains-toolbox github-cli claude-code)
PKGS_DOCKER=(docker docker-compose docker-buildx)
PKGS_VIRT=(
  virt-manager libvirt qemu-desktop
  dnsmasq                      # DHCP/DNS of the NAT network
  edk2-ovmf swtpm              # UEFI firmware and TPM (Windows 11 guests)
  virtiofsd                    # folders shared with the guests
  dmidecode                    # host SMBIOS info for libvirt
)

virt_setup() {
  grep -qwE 'vmx|svm' /proc/cpuinfo || c_warn "No hardware virtualization: enable VT-x / AMD-V in the BIOS, or VMs will be very slow."

  # libvirtd itself, not only its socket: it starts the autostart networks and VMs
  sudo systemctl enable --now libvirtd.service
  sudo usermod -aG libvirt "$USER_NAME"

  # NAT network of the guests (libvirt sets up the bridge, NAT and IP forwarding)
  sudo virsh -c qemu:///system net-info default >/dev/null 2>&1 \
    || sudo virsh -c qemu:///system net-define /dev/stdin <<'XML'
<network>
  <name>default</name>
  <forward mode='nat'/>
  <bridge name='virbr0' stp='on' delay='0'/>
  <ip address='192.168.122.1' netmask='255.255.255.0'>
    <dhcp>
      <range start='192.168.122.2' end='192.168.122.254'/>
    </dhcp>
  </ip>
</network>
XML
  sudo virsh -c qemu:///system net-autostart default
  sudo virsh -c qemu:///system net-list --name | grep -qx default \
    || sudo virsh -c qemu:///system net-start default

  # ufw drops incoming and forwarded traffic by default, libvirt's own rules do
  # not override that: let guests reach the host's dnsmasq, and the outside.
  if command -v ufw >/dev/null; then
    c_info "ufw: allowing the VM network (virbr0)"
    sudo ufw allow in on virbr0 to any port 67 proto udp
    sudo ufw allow in on virbr0 to any port 53
    sudo ufw route allow in on virbr0
  fi
}

docker_setup() {
  # The service, not only its socket: containers with a restart policy start at boot
  sudo systemctl enable --now docker.service
  sudo usermod -aG docker "$USER_NAME"
}

c_step "Dev: tools and shell"
pkgs "${PKGS[@]}" "${PKGS_DOCKER[@]}" "${PKGS_VIRT[@]}"

c_info "Virtual machines: libvirt, NAT network"
virt_setup

c_info "Docker: service, docker group"
docker_setup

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
link libvirt/libvirt.conf "$CONFIG/libvirt/libvirt.conf"
c_info "Log out and back in so the libvirt and docker groups apply (virt-manager without password, docker without sudo)."
