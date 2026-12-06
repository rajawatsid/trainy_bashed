#!/usr/bin/env bash

set -Eeuo pipefail

REPO="rajawatsid/trainy_bashed"
BRANCH="main"
INSTALL_DIR="$HOME/.local/bin"
INSTALL_FILE="$INSTALL_DIR/trainy"
RAW_URL="https://raw.githubusercontent.com/$REPO/$BRANCH/trainy.sh"

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[0;33m'
CYAN='\033[0;36m'
RESET='\033[0m'

if [[ ! -t 1 ]]; then
    GREEN=""
    RED=""
    YELLOW=""
    CYAN=""
    RESET=""
fi

step() {
    printf "${CYAN}[*]${RESET} %s\n" "$1"
}

success() {
    printf "${GREEN}[+]${RESET} %s\n" "$1"
}

error() {
    printf "${RED}[!]${RESET} %s\n" "$1" >&2
    exit 1
}

if [[ "${1:-}" == "--uninstall" ]]; then
    step "Uninstalling Trainy..."

    if [[ -f "$INSTALL_FILE" ]]; then
        rm -f "$INSTALL_FILE"
        success "Trainy has been uninstalled."
    else
        error "Trainy is not installed."
    fi

    exit 0
fi

if [[ "${1:-}" == "--help" ]]; then
    printf "Usage: install.sh [--uninstall] [--help]\n"
    exit 0
fi

case "$(uname -s)" in
    Linux|Darwin)
        success "Supported operating system detected..."
        ;;
    *)
        error "Trainy only supports Linux and macOS :("
        ;;
esac

command -v bash >/dev/null 2>&1 || error "Bash is required."
command -v curl >/dev/null 2>&1 || error "curl is required."

step "Preparing installation directory..."
mkdir -p "$INSTALL_DIR"

step "Downloading Trainy..."
TMP_FILE="$(mktemp "${TMPDIR:-/tmp}/trainy.XXXXXX")"
trap 'rm -f "$TMP_FILE"' EXIT

curl -fL --progress-bar "$RAW_URL" -o "$TMP_FILE" || error "Download failed."

step "Checking downloaded script..."
[[ -s "$TMP_FILE" ]] || error "Downloaded file is empty."
bash -n "$TMP_FILE" || error "Downloaded script contains syntax errors."

step "Installing Trainy..."
chmod 755 "$TMP_FILE"
mv -f "$TMP_FILE" "$INSTALL_FILE"

success "Trainy installed successfully!"

printf "\n"
printf "${YELLOW}Run Trainy using:${RESET}\n"
printf "    trainy\n\n"

if [[ ":$PATH:" != *":$INSTALL_DIR:"* ]]; then
    printf "${YELLOW}Add ~/.local/bin to your PATH:${RESET}\n"
    printf '    echo '\''export PATH="$HOME/.local/bin:$PATH"'\'' >> ~/.bashrc\n'
    printf "    source ~/.bashrc\n\n"
    printf "If you use Zsh, add that line to ~/.zshrc instead.\n\n"
fi

printf "${CYAN}To uninstall:${RESET}\n"
printf "    curl -fsSL https://raw.githubusercontent.com/$REPO/$BRANCH/install.sh | bash -s -- --uninstall\n\n"
printf "${CYAN}Or:${RESET}\n"
printf "    trainy --uninstall"

success "All done. Choo choo!"