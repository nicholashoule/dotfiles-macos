#!/usr/bin/env bash
# Install Visual Studio Code and its code command with Homebrew.
# Author: Nicholas Houle (https://github.com/nicholashoule)
#
# Usage: install-vscode.sh
#
# Installs Homebrew's visual-studio-code cask, which puts the app in
# /Applications and links its code command into Homebrew's bin. Nothing happens
# when code is already on PATH. When the app is already in /Applications or
# ~/Applications, installed some other way, its own code command is used instead;
# vscode.zsh puts that command's directory on PATH in new shells. brew is found
# in /opt/homebrew or /usr/local even before a new shell puts it on PATH. It
# succeeds only when `code --version` runs afterward.
# INSTALL_VSCODE_ROOT, empty by default, prefixes /Applications (for testing).
# Exit status: 0 on success, 1 on failure, 2 for usage errors.
# Runs on the macOS system Bash 3.2.
# https://code.visualstudio.com/docs/setup/mac
set -euo pipefail

# Global variables
readonly CASK='visual-studio-code'
readonly BREW_PATHS=(/opt/homebrew/bin/brew /usr/local/bin/brew)
readonly APP_CLI='Visual Studio Code.app/Contents/Resources/app/bin/code'
readonly APP_DIRS=("${INSTALL_VSCODE_ROOT:-}/Applications" "$HOME/Applications")

# die prints an error message and exits with status 1.
die() {
    printf 'install-vscode.sh: %s\n' "$1" >&2
    exit 1
}

# usage prints how to run the helper.
usage() {
    printf 'Usage: install-vscode.sh\n'
    printf 'Installs VS Code and its code command with Homebrew, unless code is on PATH\n'
    printf 'or the app is already installed.\n'
}

# find_brew prints the path of an installed brew, on PATH or in a default
# prefix that a new shell has not put on PATH yet, and fails if there is none.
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

# app_cli prints the code command inside an installed VS Code app, or fails
# when there is none.
app_cli() {
    local dir
    for dir in "${APP_DIRS[@]}"; do
        if [[ -x $dir/$APP_CLI ]]; then
            printf '%s\n' "$dir/$APP_CLI"
            return 0
        fi
    done
    return 1
}

# main uses code on PATH or in an installed app, or installs the cask, and then
# checks that the code command runs.
main() {
    local brew prefix code
    if [[ ${1-} == -h || ${1-} == --help ]]; then
        usage
        return 0
    fi
    if [[ $# -gt 0 ]]; then
        usage >&2
        return 2
    fi
    if code=$(command -v code); then
        printf 'VS Code is already installed: %s\n' "$code"
        return 0
    fi
    if code=$(app_cli); then
        "$code" --version >/dev/null || die "$code does not run"
        printf 'VS Code is already installed: %s\n' "$code"
        printf 'vscode.zsh puts that directory on PATH in new shells.\n'
        return 0
    fi
    brew=$(find_brew) || die "Homebrew is not installed; run install-homebrew.sh first"

    "$brew" install --cask "$CASK"
    prefix=$("$brew" --prefix) || die "brew --prefix failed"
    code="$prefix/bin/code"
    if [[ ! -x $code ]]; then
        code=$(app_cli) || die "the code command is not available after the install"
    fi
    "$code" --version >/dev/null || die "the code command is not available after the install"
    printf 'Installed VS Code: %s\n' "$code"
}
# Execute the main function with all command-line arguments.
main "$@"
