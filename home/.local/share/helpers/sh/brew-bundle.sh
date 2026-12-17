#!/usr/bin/env bash
# Install and upgrade everything ~/.Brewfile lists, with Homebrew Bundle.
# Author: Nicholas Houle (https://github.com/nicholashoule)
#
# Usage: brew-bundle.sh [BREW BUNDLE OPTION...]
#
# Runs `brew bundle --file ~/.Brewfile`, which installs what is missing and, by default, upgrades what is outdated;
# options pass through, for example `--no-upgrade` or `--verbose`. brew is found in /opt/homebrew or /usr/local even
# before a new shell puts it on PATH, so this can run right after install-homebrew.sh. ~/.Brewfile is linked from
# home/.Brewfile, so run `homeskillet link` first.
# Exit status: brew bundle's, or 1 when the Brewfile or Homebrew is missing.
# Runs on the macOS system Bash 3.2.
# https://docs.brew.sh/Brew-Bundle-and-Brewfile
set -euo pipefail

# Global variables
readonly BREWFILE="$HOME/.Brewfile"
readonly BREW_PATHS=(/opt/homebrew/bin/brew /usr/local/bin/brew)

# die prints an error message and exits with status 1.
die() {
    printf 'brew-bundle.sh: %s\n' "$1" >&2
    exit 1
}

# usage prints how to run the helper.
usage() {
    printf 'Usage: brew-bundle.sh [BREW BUNDLE OPTION...]\n'
    printf 'Installs and upgrades everything %s lists, with Homebrew Bundle.\n' "$BREWFILE"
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

# main checks for the Brewfile and brew, then runs brew bundle with any options.
main() {
    local brew
    if [[ ${1-} == -h || ${1-} == --help ]]; then
        usage
        return 0
    fi
    [[ -f $BREWFILE ]] || die "$BREWFILE is missing; link this repository with homeskillet first"
    brew=$(find_brew) || die "Homebrew is not installed; run install-homebrew.sh first"
    "$brew" bundle --file="$BREWFILE" "$@"
}
# Execute the main function with all command-line arguments.
main "$@"
