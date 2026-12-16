#!/usr/bin/env bash
# Install a font for the current user: the Meslo Nerd Font, a Homebrew font, or your own files.
# Author: Nicholas Houle (https://github.com/nicholashoule)
#
# Usage: install-font.sh [--dry-run] [--cask NAME | FILE...]
#
# By default, installs the Meslo Nerd Font, whose icons prompts such as Oh My Posh and Starship show, from Homebrew's
# font-meslo-lg-nerd-font cask. --cask installs another font cask; `brew search --cask font-` lists them. FILE installs
# those .ttf, .otf, or .ttc files, without Homebrew. Fonts go into ~/Library/Fonts, where one already there is left
# alone, and programs see them at once. brew is found in /opt/homebrew or /usr/local even before a new shell puts it on
# PATH. --dry-run only reports.
# Exit status: 0 when the fonts are installed, 1 on failure, 2 for usage errors.
# Runs on the macOS system Bash 3.2.
# https://support.apple.com/guide/font-book/welcome/mac
set -euo pipefail

# Global variables
readonly MESLO_CASK='font-meslo-lg-nerd-font'
readonly FONT_DIR="$HOME/Library/Fonts"
readonly BREW_PATHS=(/opt/homebrew/bin/brew /usr/local/bin/brew)

# die prints an error message and exits with status 1.
die() {
    printf 'install-font.sh: %s\n' "$1" >&2
    exit 1
}

# usage prints how to run the helper.
usage() {
    printf 'Usage: install-font.sh [--dry-run] [--cask NAME | FILE...]\n'
    printf 'Installs the Meslo Nerd Font, another Homebrew font, or the font FILEs, for\n'
    printf 'this user.\n'
}

# usage_error MESSAGE prints MESSAGE and the usage, and exits with status 2.
usage_error() {
    printf 'install-font.sh: %s\n' "$1" >&2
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

# install_cask NAME DRY_RUN installs the font cask NAME with Homebrew, which leaves one that is already installed alone.
install_cask() {
    local brew
    if [[ $2 == true ]]; then
        printf 'Would run: brew install --cask %s\n' "$1"
        return 0
    fi
    brew=$(find_brew) || die "Homebrew is not installed; run install-homebrew.sh first, or name a font FILE"
    "$brew" install --cask "$1" ||
        die "Homebrew could not install $1; see its output above, or list its fonts with: brew search --cask font-"
}

# main installs the files given, or a font cask.
main() {
    local dry_run=false cask='' file added=0
    local -a files=()
    while [[ $# -gt 0 ]]; do
        case $1 in
            -h | --help)
                usage
                return 0
                ;;
            --dry-run) dry_run=true ;;
            --cask)
                [[ ${2-} == font-* ]] || usage_error "--cask needs a font cask, such as $MESLO_CASK"
                cask=$2
                shift
                ;;
            -*) usage_error "unexpected argument $1" ;;
            *.ttf | *.otf | *.ttc | *.TTF | *.OTF | *.TTC)
                [[ -f $1 ]] || die "$1 does not exist; check the path"
                files+=("$1")
                ;;
            *) usage_error "$1 is not a .ttf, .otf, or .ttc font file" ;;
        esac
        shift
    done
    if [[ ${#files[@]} -eq 0 ]]; then
        if [[ -z $cask && -f $FONT_DIR/MesloLGLNerdFont-Regular.ttf ]]; then
            printf 'The Meslo Nerd Font is already installed in %s\n' "$FONT_DIR"
            return 0
        fi
        install_cask "${cask:-$MESLO_CASK}" "$dry_run"
        return 0
    fi
    [[ -z $cask ]] || usage_error "give --cask or font files, not both"
    for file in "${files[@]}"; do
        if [[ -e $FONT_DIR/${file##*/} ]]; then
            printf '%s is already installed in %s\n' "${file##*/}" "$FONT_DIR"
        elif [[ $dry_run == true ]]; then
            printf 'Would install %s into %s\n' "${file##*/}" "$FONT_DIR"
        else
            mkdir -p -- "$FONT_DIR"
            cp -- "$file" "$FONT_DIR/${file##*/}"
            added=$((added + 1))
        fi
    done
    [[ $added -eq 0 ]] || printf 'Installed %s font files into %s\n' "$added" "$FONT_DIR"
}
# Execute the main function with all command-line arguments.
main "$@"
