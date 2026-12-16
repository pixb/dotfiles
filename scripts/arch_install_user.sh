#!/usr/bin/env bash

# === Color ===
COLOR_GREEN='\033[0;32m'
COLOR_RED='\033[0;31m'
COLOR_YELLOW='\033[0;33m'
COLOR_NC='\033[0m'

# === handing failures and errors. ===
set -euo pipefail

# === XDG base dirs (script does not source profile.sh) ===
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"

# === Time ===
TIME="$(date +%Y-%m-%d_%H-%M-%S)"
# === File Variable ===
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 1
SCRIPT_FULL_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_FILE_NAME="${SCRIPT_FULL_NAME%.*}"

echo -e "${COLOR_GREEN}SCRIPT_DIR = ${SCRIPT_DIR} ${COLOR_NC}"
echo -e "${COLOR_GREEN}SCRIPT_FULL_NAME = ${SCRIPT_FULL_NAME} ${COLOR_NC}"
echo -e "${COLOR_GREEN}SCRIPT_FILE_NAME = ${SCRIPT_FILE_NAME} ${COLOR_NC}"

# res path
SCRIPT_RES_DIR="${HOME}/Downloads"
if [ ! -e ${SCRIPT_RES_DIR} ]; then
  mkdir -p ${SCRIPT_RES_DIR}
fi

# Define the methods for install Arch Linux packages.

# AUR helper: trizen is unmaintained; prefer paru/yay if available.
AUR_HELPER="$(command -v paru || command -v yay || command -v trizen || echo trizen)"

pacman_install_noconfirm() {
  sudo pacman -S "$1" --noconfirm --needed
}

aur_install_noconfirm() {
  "$AUR_HELPER" -S "$1" --noconfirm --needed
}

echo_not_found() {
  echo -e "${COLOR_YELLOW}$1 is not installed, installing...${COLOR_NC}"
}

echo_is_existed() {
  echo -e "${COLOR_GREEN}$1 is already installed.${COLOR_NC}"
}

echo_install_failed() {
  echo -e "${COLOR_RED}Failed to install $1.${COLOR_NC}" >&2
}

warn() {
  echo -e "${COLOR_YELLOW}[warn] $*${COLOR_NC}" >&2
}

die() {
  echo -e "${COLOR_RED}[fail] $*${COLOR_NC}" >&2
  exit 1
}

# Check whether a package is installed in the local pacman database.
# AUR packages installed via any helper are also tracked here.
# Returns 0 if installed, 1 otherwise.
check_install() {
  if pacman -Qi "$1" >/dev/null 2>&1; then
    echo_is_existed "$1"
    return 0
  else
    echo_not_found "$1"
    return 1
  fi
}

# Install one package from official repos if not already installed.
pacman_install() {
  for package in "$@"; do
    if ! check_install "$package"; then
      if ! pacman_install_noconfirm "$package"; then
        echo_install_failed "$package"
        return 1
      fi
    fi
  done
}

# Install one package from AUR (or any repo the helper supports) if not installed.
aur_install() {
  for package in "$@"; do
    if ! check_install "$package"; then
      if ! aur_install_noconfirm "$package"; then
        echo_install_failed "$package"
        return 1
      fi
    fi
  done
}

systemctl_enable() {
  # 未启用才 enable
  if [ "$(systemctl is-enabled $1 2>/dev/null || true)" != "enabled" ]; then
    echo -e "${COLOR_GREEN}enabling $1.${COLOR_NC}"
    sudo systemctl enable $1
  else
    echo -e "${COLOR_GREEN}$1 already enabled${COLOR_NC}"
  fi
}

systemctl_start() {
  # 未运行才 start
  if [ "$(systemctl is-active $1 2>/dev/null || true)" != "active" ]; then
    echo -e "${COLOR_GREEN}starting $1${COLOR_NC}"
    sudo systemctl start $1
  else
    echo -e "${COLOR_GREEN}$1 already running${COLOR_NC}"
  fi
}

### Install nodejs

pacman_install nodejs npm

# SpiderMonkey JS shell: Arch ships it as the versioned package js140, whose
# binary is /usr/bin/js140. Expose the conventional `js` command as a symlink.
pacman_install js140
if [ ! -e /usr/local/bin/js ] && [ ! -L /usr/local/bin/js ]; then
  sudo ln -s /usr/bin/js140 /usr/local/bin/js
fi

# JSON processor (`jq`)
pacman_install jq

if [ ! -e "${XDG_DATA_HOME}/npm-global" ]; then
  mkdir -p "${XDG_DATA_HOME}/npm-global"
fi

npm config set prefix "${XDG_DATA_HOME}/npm-global"

pacman_install neovim openssh tk fzf the_silver_searcher
pacman_install ripgrep lazygit imagemagick highlight
pacman_install p7zip rsync cifs-utils smbclient stow
pacman_install brightnessctl wob pacman-contrib
pacman_install neomutt isync eza parallel calc
# transparent encryption for private/secrets git repo (NAS Gitea)
pacman_install git-crypt go

go env -w GO111MODULE=on

# === dotfiles ===
DOTFILES_PATH=${HOME}/dotfiles

# === vimrc ===
cd ${DOTFILES_PATH}
stow -t ~ vim
stow -t ~ zsh
stow -t ~ git
stow -t ~ shell
stow -t ~ fzf
stow -t ~ go
stow -t ~ gnupg
stow -t ~ readline
stow -t ~ wget
stow -t ~ environment-d
stow -t ~ pl10k
mkdir -p "${HOME}/.local"
# --no-folding keeps ~/.local/bin and ~/.local/share real directories so tools
# that install there (uv, pip) do not write into the dotfiles repo.
stow --no-folding -t ~/.local .local
cd ${SCRIPT_DIR}

# === drop stale symlinks from the pre-XDG layout ===
# These used to point at flat files that now live in stow-managed .config packages;
# stow leaves them behind, so remove any that still dangle.
for legacy_link in \
  "${HOME}/.gitconfig" "${HOME}/.gitignore_global" "${HOME}/.gitmessage" \
  "${HOME}/.pl10krc" "${HOME}/.pl10krc2" "${HOME}/.config/ranger"; do
  if [ -L "${legacy_link}" ] && [ ! -e "${legacy_link}" ]; then
    rm -f "${legacy_link}"
    echo -e "${COLOR_GREEN}removed stale symlink: ${legacy_link}${COLOR_NC}"
  fi
done

export SDKMAN_DIR="${SDKMAN_DIR:-${HOME}/.local/share/sdkman}"
if [ -e ${SDKMAN_DIR}/bin/sdkman-init.sh ]; then
  echo -e "${COLOR_GREEN}sdkman is installed${COLOR_NC}"
  set +u
  source "${SDKMAN_DIR}/bin/sdkman-init.sh"
  set -u
else
  echo -e "${COLOR_YELLOW}sdkman not init, init...${COLOR_NC}"
  curl -s "https://get.sdkman.io" | bash
  [ -e "${HOME}/.sdkman" ] && mv "${HOME}/.sdkman" "${SDKMAN_DIR}"
fi

if command -v java &>/dev/null; then
  echo -e "${COLOR_GREEN}java is installed${COLOR_NC}"
else
  echo -e "${COLOR_YELLOW}java is not install${COLOR_NC}"
  if command -v sdk &>/dev/null; then
    echo -e "${COLOR_GREEN}sdkman is installed${COLOR_GREEN}"
    set +u
    if [ ! -e ${SDKMAN_DIR}/candidates/java/11.0.23-tem ]; then
      sdk install java 11.0.23-tem
    fi
    set -u
  else
    echo -e "${COLOR_YELLOW}sdknam is not install${COLOR_NC}"
  fi
fi

# === Create dev ===
if [ -d "${HOME}/dev" ]; then
  echo -e "${COLOR_GREEN}${HOME}/dev is exists${COLOR_NC}"
else
  echo -e "${COLOR_YELLOW}${HOME}/dev is not exists${COLOR_NC}"
  mkdir -p "${HOME}/dev"
fi

# === install trizen ===
if command -v trizen &>/dev/null; then
  echo -e "${COLOR_GREEN}trizen is installed.${COLOR_NC}"
else
  rm -rf "${SCRIPT_RES_DIR}/trizen"
  git clone https://aur.archlinux.org/trizen.git "${SCRIPT_RES_DIR}/trizen"
  cd "${SCRIPT_RES_DIR}/trizen" || exit
  makepkg -si --noconfirm
  cd ${SCRIPT_DIR}
fi

cd "${HOME}/dotfiles" || exit
stow -t ~ trizen
cd "${SCRIPT_DIR}" || exit

# === pgloader (PostgreSQL migration CLI, AUR; builds from Common Lisp source) ===
aur_install pgloader

# === psql (PostgreSQL client CLI) ===
pacman_install postgresql-libs

# ssh service start
if command -v ssh >/dev/null 2>&1; then
  echo -e "${COLOR_GREEN}openssh is installed${COLOR_NC}"

  # 未启用才 enable
  systemctl_enable sshd.service
  # 未运行才 start
  systemctl_start sshd.service
fi

# ssh-agent socket activation (SSH_AUTH_SOCK is set in profile.sh)
systemctl --user enable --now ssh-agent.socket

# load the SSH key into the socket-activated agent (key has no passphrase)
export SSH_AUTH_SOCK="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/ssh-agent.socket"
if [ -f "${HOME}/.ssh/id_rsa" ]; then
  ssh-add "${HOME}/.ssh/id_rsa"
fi

# === Python (system) + uv ===
# System Python comes from pacman; uv handles venvs/packages. No shims, no global
# python switch: use `uv run` / `uv venv` / `uv tool install` per project.
pacman_install python python-pip

if command -v uv &>/dev/null; then
  echo_is_existed "uv"
else
  echo_not_found "uv"
  UV_NO_MODIFY_PATH=1 curl -LsSf https://astral.sh/uv/install.sh | sh
  export PATH="$HOME/.local/bin:$PATH"
fi

# === lf (file manager; scope previewer deployed with the .local package) ===
pacman_install lf bat chafa catimg w3m ffmpegthumbnailer mediainfo perl-image-exiftool python-mutagen

cd ${DOTFILES_PATH}
stow -t ~ lf
cd ${SCRIPT_DIR}

aur_install fastfetch
pacman_install gdb gcc cmake meson htop btop duf usbutils rust

# rust toolchain (cargo/rustc) is installed from the official Arch repo above;
# only ensure the XDG CARGO_HOME layout exists (see shell/.config/shell/profile.sh).
mkdir -p "${XDG_DATA_HOME}/cargo/bin"

# === mechrevo JiguangX laptop (drivers + fan control) ===
if grep -qi 'MECHREVO' /sys/devices/virtual/dmi/id/sys_vendor 2>/dev/null; then
  bash "${SCRIPT_DIR}/mechrevo_jiguangx_install.sh"
fi

pacman_install bc

if command -v pkgfile &>/dev/null; then
  echo -e "${COLOR_GREEN}pkgfile is installed${COLOR_NC}"
  sudo pkgfile --update || true
else
  echo -e "${COLOR_YELLOW}pkgfile is not install${COLOR_NC}"
  sudo pacman -S pkgfile --noconfirm
fi

pacman_install openbsd-netcat
pacman_install docker
pacman_install docker-compose
pacman_install docker-buildx
if [ ! -d /etc/docker ]; then
  sudo mkdir -p /etc/docker
fi

if [ ! -e /etc/docker/daemon.json ]; then
  sudo tee -a /etc/docker/daemon.json <<EOF
{
    "registry-mirrors": [
      "https://docker.xuanyuan.me",
      "https://docker.1ms.run",
      "https://docker.m.daocloud.io",
      "https://docker.1panel.live",
      "https://registry.hub.docker.com",
      "https://docker.m.daocloud.io"
    ]
}
EOF
fi

sudo usermod -aG docker $USER
systemctl_enable docker
systemctl_start docker

# === cronie (periodic tasks for damblocks) ===
pacman_install cronie
systemctl_enable cronie
systemctl_start cronie

# === checkupdates-cron (pacman update count for damblocks) ===
# scripts managed by stow via install_river.sh (stow -t ~/.local .local)

# /etc/cron.d/checkupdates
# NOTE: cron.d requires a user field and does not expand $HOME at run time,
# so both are expanded here at install time (unquoted heredoc).
# Only rewrite when the content actually differs, so local edits survive re-runs.
CRON_CHECKUPDATES="$(
  cat <<CRON
@reboot $(id -un) ${HOME}/.local/bin/checkupdates-cron --now
*/15 * * * * $(id -un) ${HOME}/.local/bin/checkupdates-cron
CRON
)"
if [ "$(cat /etc/cron.d/checkupdates 2>/dev/null || true)" != "$CRON_CHECKUPDATES" ]; then
  printf '%s\n' "$CRON_CHECKUPDATES" | sudo tee /etc/cron.d/checkupdates >/dev/null
  sudo chmod 644 /etc/cron.d/checkupdates
fi

# initial cache (run after stow creates symlinks)
if [ -x "${HOME}/.local/bin/checkupdates-cron" ]; then
  "${HOME}/.local/bin/checkupdates-cron" --now || true
fi

# === wttr (weather report for damblocks/i3status) ===
# city file consumed by .local/bin/wttr
CITY_FILE="${HOME}/.cache/city"
if [ ! -f "$CITY_FILE" ] || [ -z "$(cat "$CITY_FILE" 2>/dev/null)" ]; then
  if [ -t 0 ]; then
    read -rp "Enter your city (for wttr script): " REPLY || REPLY=""
    [ -n "$REPLY" ] && printf '%s\n' "$REPLY" >"$CITY_FILE"
  else
    echo -e "${COLOR_YELLOW}WARNING: $CITY_FILE is not set (non-interactive); run 'wttr -e' to set your city, otherwise /etc/cron.d/wttr will keep failing${COLOR_NC}" >&2
  fi
fi

# /etc/cron.d/wttr (user field + $HOME expanded at install time,
# rewritten only when the content differs)
CRON_WTTR="$(
  cat <<CRON
@reboot $(id -un) ${HOME}/.local/bin/wttr --update
*/5 * * * * $(id -un) ${HOME}/.local/bin/wttr --cron
CRON
)"
if [ "$(cat /etc/cron.d/wttr 2>/dev/null || true)" != "$CRON_WTTR" ]; then
  printf '%s\n' "$CRON_WTTR" | sudo tee /etc/cron.d/wttr >/dev/null
  sudo chmod 644 /etc/cron.d/wttr
fi

# initial weather cache (run after stow creates symlinks)
if [ -x "${HOME}/.local/bin/wttr" ] && [ -s "${CITY_FILE}" ]; then
  "${HOME}/.local/bin/wttr" --update || true
fi

# === newsboat (RSS reader; unread count for damblocks) ===
# config managed by stow via install_ui.sh (stow -t ~ newsboat)
pacman_install newsboat

# initial local config from examples (urls/proxy.conf are local, gitignored)
NEWSBOAT_DIR="${HOME}/.config/newsboat"
if [ ! -d "$NEWSBOAT_DIR" ]; then
  mkdir -p "$NEWSBOAT_DIR"
fi
if [ ! -f "${NEWSBOAT_DIR}/proxy.conf" ] && [ -f "${DOTFILES_PATH}/newsboat/.config/newsboat/proxy.conf.example" ]; then
  cp "${DOTFILES_PATH}/newsboat/.config/newsboat/proxy.conf.example" "${NEWSBOAT_DIR}/proxy.conf"
fi
if [ ! -f "${NEWSBOAT_DIR}/urls" ] && [ -f "${DOTFILES_PATH}/newsboat/.config/newsboat/urls.example" ]; then
  cp "${DOTFILES_PATH}/newsboat/.config/newsboat/urls.example" "${NEWSBOAT_DIR}/urls"
fi

# initial unread cache (epoch mtime so the first cron run triggers an update)
NEWS_NUM="${HOME}/.cache/newsboat.num"
if [ ! -f "$NEWS_NUM" ]; then
  printf '0' >"$NEWS_NUM"
  touch --date='1970-01-01 00:00:00' "$NEWS_NUM"
fi

# /etc/cron.d/newsboat (user field + $HOME expanded at install time,
# rewritten only when the content differs; update-cron must run before
# num-cron: both throttle on the same ~/.cache/newsboat.num mtime)
CRON_NEWSBOAT="$(
  cat <<CRON
@reboot $(id -un) ${HOME}/.local/bin/newsboat-update-cron
*/15 * * * * $(id -un) ${HOME}/.local/bin/newsboat-update-cron
# status bar newsboat unread count
@reboot $(id -un) ${HOME}/.local/bin/newsboat-num-cron
*/15 * * * * $(id -un) ${HOME}/.local/bin/newsboat-num-cron
CRON
)"
if [ "$(cat /etc/cron.d/newsboat 2>/dev/null || true)" != "$CRON_NEWSBOAT" ]; then
  printf '%s\n' "$CRON_NEWSBOAT" | sudo tee /etc/cron.d/newsboat >/dev/null
  sudo chmod 644 /etc/cron.d/newsboat
fi

# initial feeds fetch + unread count (run after stow creates symlinks)
if [ -x "${HOME}/.local/bin/newsboat-update-cron" ]; then
  "${HOME}/.local/bin/newsboat-update-cron" --now || true
fi

# === mutt/neomutt email client ===
# mutt config managed by stow via install_ui.sh (stow -t ~ mutt)
# XOAUTH2 SASL plugin for Gmail OAuth2 (AUR)
if ! pacman -Qi cyrus-sasl-xoauth2-git >/dev/null 2>&1; then
  "$AUR_HELPER" -S cyrus-sasl-xoauth2-git --noconfirm --needed ||
    warn "cyrus-sasl-xoauth2-git install failed, Gmail OAuth2 will be unavailable"
fi
# create maildir structure for accounts
mkdir -p ~/Documents/mail/account-{gmail,private,public,unixchad}
# initial isyncrc if not exists
if [ ! -f "${HOME}/.config/isyncrc" ]; then
  [ -f "${DOTFILES_PATH}/mutt/.config/isyncrc.example" ] ||
    die "missing template: ${DOTFILES_PATH}/mutt/.config/isyncrc.example"
  cp "${DOTFILES_PATH}/mutt/.config/isyncrc.example" "${HOME}/.config/isyncrc"
  warn "Please edit ~/.config/isyncrc with your email accounts"
fi
# initial Gmail account config template
if [ ! -f "${HOME}/.config/mutt/account-gmail.muttrc" ]; then
  [ -f "${DOTFILES_PATH}/mutt/.config/mutt/account-gmail.muttrc.example" ] ||
    die "missing template: ${DOTFILES_PATH}/mutt/.config/mutt/account-gmail.muttrc.example"
  mkdir -p "${HOME}/.config/mutt"
  cp "${DOTFILES_PATH}/mutt/.config/mutt/account-gmail.muttrc.example" "${HOME}/.config/mutt/account-gmail.muttrc"
  warn "Please edit ~/.config/mutt/account-gmail.muttrc with your Gmail address"
fi

pacman_install pipewire
pacman_install pipewire-pulse
pacman_install pipewire-alsa
pacman_install wireplumber
systemctl --user enable --now pipewire pipewire-pulse wireplumber

pacman_install bluez
pacman_install bluez-utils
pacman_install bluetui
systemctl_enable bluetooth
systemctl_start bluetooth
pacman_install nethogs
pacman_install fd

# samba
pacman_install samba
cd "${DOTFILES_PATH}"
if [ ! -e /etc/samba/smb.conf ]; then
  sudo stow -t / samba
fi
cd "${SCRIPT_DIR}"
mkdir -p ~/work

# create samba user
sudo groupadd sambashare 2>/dev/null || true
sudo usermod -aG sambashare "$(whoami)"

# 检查用户是否已在 samba 密码数据库中，不存在时才设置
if ! sudo pdbedit -L 2>/dev/null | grep -q "^$(whoami):"; then
  echo "设置 samba 密码（将用于 Windows/macOS 访问共享）:"
  sudo smbpasswd -a "$(whoami)"
else
  echo -e "${COLOR_GREEN}$(whoami) 已存在于 samba 密码数据库，跳过设置${COLOR_NC}"
fi

systemctl_enable smb
systemctl_start smb
systemctl_enable nmb
systemctl_start nmb

cd "${DOTFILES_PATH}"
stow -t ~ herdr
cd "${SCRIPT_DIR}"

# opencode v2 is published as the scoped package @opencode/cli; the legacy
# `opencode-ai` name still exists but its `latest` is the old 1.x line, so use
# the scoped name to stay on v2. npm blocks install scripts not covered by
# allowScripts, and this package's postinstall fetches/links the native binary,
# so allow it explicitly. The old allow-list named `opencode-ai` (the wrong
# package), leaving a stub launcher that errored with
# "postinstall script was not run". The legacy `opencode-ai` also owns the
# `opencode` bin, so remove it first to avoid an EEXIST install failure.
npm uninstall -g opencode-ai >/dev/null 2>&1 || true
npm install -g --allow-scripts=@opencode/cli @opencode/cli || true

# === pi agent ===
npm install -g --ignore-scripts @earendil-works/pi-coding-agent || true

# === pglr (secure PostgreSQL CLI for AI tools) ===
npm install -g pglr || true

pacman_install inetutils
pacman_install github-cli

if ! command -v yd &>/dev/null; then
  npm install yddict -g
fi

pacman_install git-lfs
git lfs install

aur_install ast-grep
pacman_install bun

sudo cp "${DOTFILES_PATH}/etc/systemd/system/comfyui.service" /etc/systemd/system/comfyui.service
sudo systemctl daemon-reload
if systemctl is-active --quiet comfyui.service; then
  sudo systemctl restart comfyui.service
fi
