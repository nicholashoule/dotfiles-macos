#!/usr/bin/env bash
# Install Homebrew with its official installer.
# Author: Nicholas Houle (https://github.com/nicholashoule)
#
# Usage: install-homebrew.sh
#
# Does nothing when brew is already on PATH or in /opt/homebrew or /usr/local. Otherwise downloads Homebrew's install.sh
# to a file, checks that it is a script, and runs it with bash. The installer asks for your password and installs into
# /opt/homebrew on Apple silicon or /usr/local on Intel. ~/.zprofile already runs `brew shellenv`, so nothing here edits
# shell startup files: skip the installer's closing advice to add that line to ~/.zprofile, which would write into the
# repository through the link.
# Exit status: 0 on success, 1 on failure, 2 for usage errors.
# Runs on the macOS system Bash 3.2.
# https://docs.brew.sh/Installation
set -euo pipefail

# Global variables
readonly INSTALL_URL='https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh'
readonly BREW_PATHS=(/opt/homebrew/bin/brew /usr/local/bin/brew)
TMP_DIR=''

# die prints an error message and exits with status 1.
die() {
    printf 'install-homebrew.sh: %s\n' "$1" >&2
    exit 1
}

# usage prints how to run the helper.
usage() {
    printf 'Usage: install-homebrew.sh\n'
    printf 'Installs Homebrew with its official installer, unless it is already installed.\n'
}

# usage_error MESSAGE prints MESSAGE and the usage, and exits with status 2.
usage_error() {
    printf 'install-homebrew.sh: %s\n' "$1" >&2
    usage >&2
    exit 2
}

# cleanup removes the temporary directory if it exists.
cleanup() {
    if [[ -n $TMP_DIR && -d $TMP_DIR ]]; then
        rm -rf -- "$TMP_DIR"
    fi
}

# find_brew prints the path of an installed brew, on PATH or in a default prefix that a new shell has not put on PATH
# yet, and fails if there is none.
find_brew() {
    local brew
    if brew=$(command -v brew); then
        printf '%s\n' "$brew"
        return 0
    fi
    for brew in "${BREW_PATHS[@]}"; do
        if [[ -x $brew ]]; then
            printf '%s\n' "$brew"
            return 0
        fi
    done
    return 1
}

# main skips an existing installation, or downloads the installer to a file, checks it, and runs it.
main() {
    local brew installer
    if [[ ${1-} == -h || ${1-} == --help ]]; then
        usage
        return 0
    fi
    [[ $# -eq 0 ]] || usage_error "unexpected argument $1"
    if brew=$(find_brew); then
        printf 'Homebrew is already installed: %s\n' "$brew"
        return 0
    fi
    command -v curl >/dev/null || die "curl is required"

    trap cleanup EXIT
    TMP_DIR=$(mktemp -d)
    installer="$TMP_DIR/install.sh"
    # A file, not a pipe into bash: a failed or cut-off download stops here instead of running nothing, or half a
    # script, and reporting success.
    curl --disable --fail --silent --show-error --location --proto '=https' --tlsv1.2 \
        --retry 3 --output "$installer" "$INSTALL_URL" || die "could not download $INSTALL_URL"
    [[ $(head -c 2 "$installer") == '#!' ]] || die "the download from $INSTALL_URL is not a script"

    bash "$installer"
    printf 'install-homebrew.sh: ~/.zprofile already runs brew shellenv, so open a new terminal\n'
    printf 'instead of adding the lines the installer suggests to ~/.zprofile.\n'
}
# Execute the main function with all command-line arguments.
main "$@"
