#!/bin/bash
#
# install_deps_auto.sh
#
# This is a NON-INTERACTIVE script to provision a bare-metal Ubuntu 24.04
# machine. It is intended to be run by the Ubuntu Autoinstaller.
#
# It secures the SSH server and installs all HFT-01 dependencies.
#

# ---
# Configuration
# ---

set -euxo pipefail # Exit on error, print commands

# Set the DPDK version to download
DPDK_VERSION="24.07"

# ---
# Script Start
# ---

# No need for sudo check, this is run as root by cloud-init

echo "--- [1/7] Updating system packages ---"
apt-get update

echo "--- [2/7] Installing SSH Server ---"
# This is mostly for dependency, sshd is already installed by cloud-init
apt-get install -y openssh-server

echo "--- [3/7] Securing SSH Server (Key-Only Auth) ---"
# This policy is *also* set in user-data, but we do it here
# as well to ensure it is enforced correctly by the script.
SSHD_OVERRIDE_FILE="/etc/ssh/sshd_config.d/99-key-only-auth.conf"
{
  echo "# --- HFT-01 Setup: Enforcing Public Key Authentication ---"
  echo ""
  echo "PubkeyAuthentication yes"
  echo "PasswordAuthentication no"
  echo "ChallengeResponseAuthentication no"
  echo "UsePAM no"
  echo ""
  echo "# --- End HFT-01 Setup ---"
} > "$SSHD_OVERRIDE_FILE"

chmod 644 "$SSHD_OVERRIDE_FILE"
# We DO NOT restart sshd here. The system will reboot after late-commands.
# Restarting it here can break the autoinstall process.
echo "SSH server configuration has been written."

echo "--- [4/7] Installing Core Build & Profiling Tools (Phases 1, 3, 4) ---"
# We remove 'git' as it was already installed by the 'user-data' file
apt-get install -y \
    build-essential \
    g++-13 \
    cmake \
    curl \
    wget \
    libgtest-dev \
    libpcap-dev \
    python3-pip \
    linux-tools-common \
    linux-tools-$(uname -r) # For perf (Phase 3)

echo "--- [5/7] Installing DPDK Build Dependencies (Phase 2) ---"
apt-get install -y \
    meson \
    ninja-build \
    pkg-config \
    libnuma-dev \
    python3-pyelftools

echo "--- [6/7] Downloading and Building DPDK ${DPDK_VERSION} from source ---"
DPDK_TARBALL="dpdk-${DPDK_VERSION}.tar.xz"
DPDK_SRCDIR="/usr/src/dpdk-stable-${DPDK_VERSION}"

cd /usr/src

if [ ! -f "$DPDK_TARBALL" ]; then
    wget "https://fast.dpdk.org/rel/${DPDK_TARBALL}"
fi

if [ -d "$DPDK_SRCDIR" ]; then
    echo "DPDK source directory already exists. Skipping extraction."
else
    tar -xf "$DPDK_TARBALL"
fi

cd "$DPDK_SRCDIR"
meson build
cd build
ninja
ninja install
ldconfig

echo "--- [7/7] Setup Complete ---"
echo "All dependencies for HFT-01 have been installed."
echo "The system will now reboot into the new installation."
echo "Login as user 'dev' via SSH."
echo ""
echo "Next steps (post-reboot):"
echo "1. Login: ssh dev@hft-dev-box"
echo "2. Use pip3 to install Python libraries for Phase 4:"
echo "   pip3 install transformers torch"
echo "3. Configure hugepages for DPDK (requires reboot):"
echo "   sudo nano /etc/default/grub"
echo "   Add to GRUB_CMDLINE_LINUX: 'default_hugepagesz=1G hugepagesz=1G hugepages=16'"
echo "   Then run 'sudo update-grub' and 'sudo reboot'"
