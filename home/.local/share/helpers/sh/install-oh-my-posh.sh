#!/usr/bin/env bash
# Install Oh My Posh with Homebrew and turn on its config auto-reload.
# Author: Nicholas Houle (https://github.com/nicholashoule)
#
# Usage: install-oh-my-posh.sh
#
# Installs the jandedobbeleer/oh-my-posh/oh-my-posh formula, as the Oh My Posh documentation recommends for macOS;
# Homebrew keeps it when it is already installed. Then it turns on config auto-reload once; the setting persists, so
# shell startup does not repeat it. brew is found in /opt/homebrew or /usr/local even before a new shell puts it on
# PATH, so this can run right after install-homebrew.sh. Nothing here edits shell startup files.
# Exit status: 0 on success, 1 on failure, 2 for usage errors.
# Runs on the macOS system Bash 3.2.
# https://ohmyposh.dev/docs/installation/macos
set -euo pipefail

# Global variables
readonly FORMULA='jandedobbeleer/oh-my-posh/oh-my-posh'
readonly BREW_PATHS=(/opt/homebrew/bin/brew /usr/local/bin/brew)

# die prints an error message and exits with status 1.
die() {
    printf 'install-oh-my-posh.sh: %s\n' "$1" >&2
    exit 1
}

# usage prints how to run the helper.
usage() {
    printf 'Usage: install-oh-my-posh.sh\n'
    printf 'Installs Oh My Posh with Homebrew and turns on config auto-reload.\n'
}

# usage_error MESSAGE prints MESSAGE and the usage, and exits with status 2.
usage_error() {
    printf 'install-oh-my-posh.sh: %s\n' "$1" >&2
    usage >&2
    exit 2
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

# main installs the formula with brew and enables auto-reload with the oh-my-posh it installed.
main() {
    local brew prefix
    if [[ ${1-} == -h || ${1-} == --help ]]; then
        usage
        return 0
    fi
    [[ $# -eq 0 ]] || usage_error "unexpected argument $1"
    brew=$(find_brew) || die "Homebrew is not installed; run install-homebrew.sh first"

    "$brew" install "$FORMULA"
    prefix=$("$brew" --prefix) || die "brew --prefix failed"
    [[ -x $prefix/bin/oh-my-posh ]] || die "oh-my-posh is missing from $prefix/bin after the install"
    "$prefix/bin/oh-my-posh" enable reload
}
# Execute the main function with all command-line arguments.
main "$@"
