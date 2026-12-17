#!/usr/bin/env bash
# Install Visual Studio Code, with Homebrew, and its extensions.
# Author: Nicholas Houle (https://github.com/nicholashoule)
#
# Usage: install-vscode.sh [--dry-run] [--no-extensions | --remove] [LIST]
#
# Installs Homebrew's visual-studio-code cask, which puts the app in /Applications and links its code command into
# Homebrew's bin. Nothing happens when code is already on PATH. When the app is already in /Applications or
# ~/Applications, installed some other way, its own code command is used instead; vscode.zsh puts that command's
# directory on PATH in new shells. brew is found in /opt/homebrew or /usr/local even before a new shell puts it on PATH.
# Then it installs the extensions LIST, ~/.config/vscode/extensions.txt by default, names, one ID per line, such as
# golang.go; blank lines and text after # are ignored. Installed ones are left alone, since VS Code updates them itself,
# and it succeeds only when VS Code lists every one afterward. --no-extensions installs VS Code alone. --remove installs
# nothing and uninstalls the extensions LIST, ~/.config/vscode/extensions-replaced.txt by default, names instead. --dry-run
# only reports.
# INSTALL_VSCODE_ROOT, empty by default, prefixes /Applications (for testing).
# Exit status: 0 on success, 1 on failure, 2 for usage errors.
# Runs on the macOS system Bash 3.2.
# https://code.visualstudio.com/docs/setup/mac
set -euo pipefail

# Global variables
# VS Code's rule for extension IDs: PUBLISHER.NAME.
readonly ID_RE='^[A-Za-z0-9][A-Za-z0-9-]*\.[A-Za-z0-9][A-Za-z0-9._-]*$'
readonly CASK='visual-studio-code'
readonly BREW_PATHS=(/opt/homebrew/bin/brew /usr/local/bin/brew)
readonly APP_CLI='Visual Studio Code.app/Contents/Resources/app/bin/code'
readonly CODE_PATHS=("${INSTALL_VSCODE_ROOT:-}/Applications/$APP_CLI" "$HOME/Applications/$APP_CLI")

# die prints an error message and exits with status 1.
die() {
    printf 'install-vscode.sh: %s\n' "$1" >&2
    exit 1
}

# usage prints how to run the helper.
usage() {
    printf 'Usage: install-vscode.sh [--dry-run] [--no-extensions | --remove] [LIST]\n'
    printf 'Installs VS Code unless it is here, then the extensions LIST\n'
    printf '(~/.config/vscode/extensions.txt) names, one ID per line, that are missing.\n'
    printf -- '--remove uninstalls those LIST (extensions-replaced.txt there) names instead.\n'
}

# usage_error MESSAGE prints MESSAGE and the usage, and exits with status 2.
usage_error() {
    printf 'install-vscode.sh: %s\n' "$1" >&2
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

# find_code prints the code command, on PATH, beside brew, or inside an installed app, and fails if there is none.
find_code() {
    local code brew
    if code=$(command -v code); then
        printf '%s\n' "$code"
        return 0
    fi
    for code in "${CODE_PATHS[@]}"; do
        if [[ -x $code ]]; then
            printf '%s\n' "$code"
            return 0
        fi
    done
    brew=$(find_brew) && code=$("$brew" --prefix)/bin/code && [[ -x $code ]] && printf '%s\n' "$code"
}

# install_app installs the cask.
install_app() {
    local brew
    brew=$(find_brew) || die "Homebrew is not installed; run install-homebrew.sh first"
    "$brew" install --cask "$CASK" || die "Homebrew could not install $CASK; see its output above"
}

# read_list LIST prints each extension LIST names, and fails, naming it, on a line that is not an extension ID.
read_list() {
    local line id
    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%%#*}
        read -r id <<<"${line%$'\r'}"
        [[ -n $id ]] || continue
        if [[ ! $id =~ $ID_RE ]]; then
            printf 'install-vscode.sh: %s names %s, which is not an extension ID such as golang.go; code --list-extensions prints yours\n' "$1" "$id" >&2
            return 1
        fi
        printf '%s\n' "$id"
    done <"$1"
}

# missing_from INSTALLED NAMES prints each of NAMES that INSTALLED lacks; both are lists of lines, and IDs compare
# without case, as VS Code compares them.
missing_from() {
    local id
    while IFS= read -r id; do
        if [[ -n $id ]] && ! grep -qixF -- "$id" <<<"$1"; then
            printf '%s\n' "$id"
        fi
    done <<<"$2"
}

# built_in OUTPUT prints each extension that VS Code's OUTPUT says is already installed: it does not list those it comes
# with, such as Copilot Chat.
built_in() {
    local line pattern="^Extension '([^']+)'.* is already installed"
    while IFS= read -r line; do
        if [[ $line =~ $pattern ]]; then
            printf '%s\n' "${BASH_REMATCH[1]}"
        fi
    done <<<"$1"
}

# install_extensions CODE LIST DRY_RUN installs the extensions LIST names that are missing, with the command CODE, and
# checks they installed.
install_extensions() {
    local code=$1 list=$2 dry_run=$3 names installed missing id output failed
    local -a install=()
    names=$(read_list "$list") || exit 1
    installed=$("$code" --list-extensions) ||
        die "code --list-extensions failed; run it yourself to see why, with VS Code closed if it is updating"
    missing=$(missing_from "$installed" "$names")
    if [[ -z $missing ]]; then
        printf 'Every listed extension is installed.\n'
        return 0
    fi
    if [[ $dry_run == true ]]; then
        printf 'Would install: %s\n' "${missing//$'\n'/ }"
        return 0
    fi
    while IFS= read -r id; do
        install+=(--install-extension "$id")
    done <<<"$missing"
    printf 'Installing: %s\n' "${missing//$'\n'/ }"
    # One failure does not stop the others, so what is installed afterward, not the exit status, says which failed.
    output=$("$code" "${install[@]}" 2>&1) || true
    installed=$("$code" --list-extensions) || die "code --list-extensions failed after the install; run it yourself to see why"
    failed=$(missing_from "$installed"$'\n'"$(built_in "$output")" "$missing")
    if [[ -n $failed ]]; then
        printf '%s\n' "$output" >&2
        die "not installed: ${failed//$'\n'/ }; see VS Code's output above, then check each ID on https://marketplace.visualstudio.com/vscode or remove it from $list"
    fi
    printf 'Installed every missing extension.\n'
}

# remove_extensions CODE LIST DRY_RUN uninstalls the extensions LIST names that are installed, with the command CODE, and
# checks they are gone.
remove_extensions() {
    local code=$1 list=$2 dry_run=$3 names installed present id output left
    local -a arguments=()
    names=$(read_list "$list") || exit 1
    installed=$("$code" --list-extensions) ||
        die "code --list-extensions failed; run it yourself to see why, with VS Code closed if it is updating"
    present=$(grep -ixF -- "$names" <<<"$installed") || true
    if [[ -z $names || -z $present ]]; then
        printf 'No replaced extension is installed.\n'
        return 0
    fi
    if [[ $dry_run == true ]]; then
        printf 'Would remove: %s\n' "${present//$'\n'/ }"
        return 0
    fi
    while IFS= read -r id; do
        arguments+=(--uninstall-extension "$id")
    done <<<"$present"
    printf 'Removing: %s\n' "${present//$'\n'/ }"
    output=$("$code" "${arguments[@]}" 2>&1) || true
    installed=$("$code" --list-extensions) || die "code --list-extensions failed after the removal; run it yourself to see why"
    left=$(grep -ixF -- "$present" <<<"$installed") || true
    if [[ -n $left ]]; then
        printf '%s\n' "$output" >&2
        die "not removed: ${left//$'\n'/ }; see VS Code's output above, and remove first any extension that needs it"
    fi
    printf 'Removed every replaced extension.\n'
}

# main installs VS Code unless it is here, then the extensions, or removes those replaced.
main() {
    local dry_run=false extensions=true remove=false list='' code
    while [[ $# -gt 0 ]]; do
        case $1 in
            -h | --help)
                usage
                return 0
                ;;
            --dry-run) dry_run=true ;;
            --no-extensions) extensions=false ;;
            --remove) remove=true ;;
            *)
                [[ $1 != -* && -z $list ]] || usage_error "unexpected argument $1"
                list=$1
                ;;
        esac
        shift
    done
    [[ $extensions == true || $remove == false ]] || usage_error "give --no-extensions or --remove, not both"
    if [[ $remove == true ]]; then
        list=${list:-$HOME/.config/vscode/extensions-replaced.txt}
    fi
    list=${list:-$HOME/.config/vscode/extensions.txt}
    [[ $extensions == false || -f $list ]] ||
        die "$list is missing; link this repository with homeskillet first, name a LIST, or pass --no-extensions"
    if [[ $remove == true ]]; then
        if code=$(find_code); then
            remove_extensions "$code" "$list" "$dry_run"
        else
            printf 'VS Code is not installed; nothing to remove.\n'
        fi
        return
    fi
    if code=$(find_code); then
        printf 'VS Code is already installed: %s\n' "$code"
    elif [[ $dry_run == true ]]; then
        printf 'Would install VS Code, then the extensions\n'
        return 0
    else
        install_app
        code=$(find_code) || die "the code command is not available after the install"
        "$code" --version >/dev/null || die "the code command is not available after the install: $code does not run"
        printf 'Installed VS Code: %s\n' "$code"
    fi
    [[ $extensions == false ]] || install_extensions "$code" "$list" "$dry_run"
}
# Execute the main function with all command-line arguments.
main "$@"
