#!/usr/bin/env bash
set -euo pipefail

COLOR_GREEN='\033[0;32m'
COLOR_RED='\033[0;31m'
COLOR_YELLOW='\033[0;33m'
COLOR_NC='\033[0m'

for cmd in wget unzip fc-cache; do
  if ! command -v "$cmd" &>/dev/null; then
    echo -e "${COLOR_RED}Error: $cmd is not installed${COLOR_NC}"
    exit 1
  fi
done

DOWNLOADS_PATH="${HOME}/Downloads"
FONT_ROOT="/usr/share/fonts"
OTF_DIR="${FONT_ROOT}/OTF"
TTF_DIR="${FONT_ROOT}/TTF"

mkdir -p "$DOWNLOADS_PATH"

run_as_root() {
  if [ "$(id -u)" -eq 0 ] || [ -w "$FONT_ROOT" ]; then
    "$@"
  else
    sudo "$@"
  fi
}

install_font() {
  local name="$1"
  local check_file="$2"
  local zip_url="$3"
  local zip_name
  zip_name="$(basename "$zip_url")"

  if [ -f "$check_file" ]; then
    echo -e "${COLOR_GREEN}${name} is installed${COLOR_NC}"
    return
  fi

  echo -e "${COLOR_YELLOW}${name} is not installed${COLOR_NC}"

  if [ ! -f "${DOWNLOADS_PATH}/${zip_name}" ]; then
    echo -e "${COLOR_YELLOW}Downloading ${zip_name}...${COLOR_NC}"
    if ! wget -q -O "${DOWNLOADS_PATH}/${zip_name}" "$zip_url"; then
      echo -e "${COLOR_RED}Failed to download ${zip_name}${COLOR_NC}"
      return 1
    fi
  fi

  local extract_dir="${DOWNLOADS_PATH}/${name}"
  rm -rf "$extract_dir"
  mkdir -p "$extract_dir"
  unzip -q -o "${DOWNLOADS_PATH}/${zip_name}" -d "$extract_dir"

  run_as_root mkdir -p "$OTF_DIR" "$TTF_DIR"

  local moved=0
  local f
  while IFS= read -r -d '' f; do
    case "$f" in
      *.otf|*.OTF)
        run_as_root mv -f "$f" "$OTF_DIR/"
        moved=$((moved + 1))
        ;;
      *.ttf|*.TTF)
        run_as_root mv -f "$f" "$TTF_DIR/"
        moved=$((moved + 1))
        ;;
    esac
  done < <(find "$extract_dir" -type f \( -iname '*.otf' -o -iname '*.ttf' \) -print0)

  if [ "$moved" -gt 0 ]; then
    echo -e "${COLOR_GREEN}${name} installed successfully (${moved} font files)${COLOR_NC}"
  else
    echo -e "${COLOR_RED}${name} - no font files found in archive${COLOR_NC}"
    return 1
  fi

  rm -rf "$extract_dir"
}

install_font "Monaspace" \
  "/usr/share/fonts/OTF/MonaspiceArNerdFont-Bold.otf" \
  "https://github.com/ryanoasis/nerd-fonts/releases/download/v3.5.1/Monaspace.zip"

install_font "NotoSansM" \
  "/usr/share/fonts/TTF/NotoSansMNerdFontMono-Regular.ttf" \
  "https://github.com/ryanoasis/nerd-fonts/releases/download/v3.5.1/Noto.zip"

fc-cache -fv
