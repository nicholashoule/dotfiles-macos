#!/usr/bin/env bash
# Set up VS Code: hide extension recommendations, turn its telemetry off, make Ctrl+C copy and Ctrl+V paste in its
# terminal, and stop the Python extension from asking to relaunch it.
# Author: Nicholas Houle (https://github.com/nicholashoule)
#
# Usage: init-vscode.sh [--dry-run]
#
# Adds to settings.json what hides recommendations: the pop-ups, the Extensions view's Recommended section, and the
# suggestions in the remote menu. It also turns off the Python extension's shell integration, which changes the
# environment of terminals already open each time the extension starts, so VS Code asks to relaunch them. A ruler marks
# column 120, the line length here, which Prettier wraps at too where no project says otherwise. Adds to
# keybindings.json Ctrl+C, which copies the selection and clears it, and with nothing selected still reaches the program
# as an interrupt, and Ctrl+V, which pastes, as on the other systems; Cmd+C and Cmd+V still work. It covers VS Code, VS
# Code Insiders, and VSCodium, and each profile of theirs, wherever one is in use, or VS Code alone when none is. VS
# Code writes these files, so they are changed here instead of linked. What a file already sets, even in a comment,
# stays as it is, and the old file is kept as FILE.bak.DATE-TIME. A file must open with a line holding only { or [, as
# VS Code writes it. --dry-run only reports what would happen.
# Exit status: 0 when everything is set, 1 on failure, 2 for usage errors.
# Runs on the macOS system Bash 3.2.
# https://code.visualstudio.com/docs/configure/settings
set -euo pipefail

# Global variables
readonly COPY='workbench.action.terminal.copyAndClearSelection'
readonly PASTE='workbench.action.terminal.paste'
# VS Code calls showRecommendationsOnlyOnDemand deprecated, but nothing else in a settings file hides the Recommended
# section.
readonly SETTINGS=(telemetry.telemetryLevel extensions.ignoreRecommendations
    extensions.showRecommendationsOnlyOnDemand workbench.remoteIndicator.showExtensionRecommendations
    python.terminal.shellIntegration.enabled editor.rulers prettier.printWidth)
# Written out, because Bash 3.2 expands braces here before it assigns, and fails.
readonly USER_DIRS=("$HOME/Library/Application Support/Code/User"
    "$HOME/Library/Application Support/Code - Insiders/User"
    "$HOME/Library/Application Support/VSCodium/User")

# die prints an error message and exits with status 1.
die() {
    printf 'init-vscode.sh: %s\n' "$1" >&2
    exit 1
}

# usage prints how to run the helper.
usage() {
    printf 'Usage: init-vscode.sh [--dry-run]\n'
    printf 'Hides extension recommendations in VS Code, turns its telemetry off, and makes\n'
    printf 'Ctrl+C copy and Ctrl+V paste in its terminal, keeping what you set yourself.\n'
}

# usage_error MESSAGE prints MESSAGE and the usage, and exits with status 2.
usage_error() {
    printf 'init-vscode.sh: %s\n' "$1" >&2
    usage >&2
    exit 2
}

# entry NAME prints the lines that set NAME, a setting or a command to bind, without a final comma.
entry() {
    case $1 in
        "$COPY")
            printf '    { "key": "ctrl+c", "command": "%s",\n' "$COPY"
            printf '      "when": "terminalFocus && terminalTextSelected || terminalTextSelectedInFocused" }'
            ;;
        "$PASTE") printf '    { "key": "ctrl+v", "command": "%s", "when": "terminalFocus" }' "$PASTE" ;;
        telemetry.telemetryLevel) printf '    "%s": "off"' "$1" ;;
        editor.rulers) printf '    "%s": [120]' "$1" ;;
        prettier.printWidth) printf '    "%s": 120' "$1" ;;
        workbench.remoteIndicator.* | python.terminal.*) printf '    "%s": false' "$1" ;;
        *) printf '    "%s": true' "$1" ;;
    esac
}

# add_entries TEXT OPEN NAME... prints TEXT, a JSON file, with each NAME's entry first after the line holding only OPEN,
# where your own later ones win, and fails when there is no such line.
add_entries() {
    local text=$1 open=$2 line rest='' added='' name separator='' found=false before=''
    shift 2
    while IFS= read -r line; do
        if [[ $found == true ]]; then
            rest+="$line"$'\n'
        else
            before+="$line"$'\n'
            [[ ! $line =~ ^[[:space:]]*"$open"[[:space:]]*$ ]] || found=true
        fi
    done <<<"$text"
    [[ $found == true ]] || return 1
    for name in "$@"; do
        added+="$separator$(entry "$name")"
        separator=$',\n'
    done
    # A file with no entries takes no comma after its last new one.
    [[ $rest =~ ^[[:space:]]*[]}] ]] || added+=,
    printf '%s%s\n%s' "$before" "$added" "$rest"
}

# update_file DRY_RUN FILE OPEN CLOSE NAME... adds the NAMEs FILE lacks, creating it when there is none, and fails,
# leaving it alone, when it is not as VS Code writes it.
update_file() {
    local dry_run=$1 file=$2 open=$3 close=$4 text='' new backup='' name names
    local -a missing=()
    shift 4
    if [[ -s $file ]]; then
        text=$(<"$file")
        backup="$file.bak.$(date +%Y%m%d-%H%M%S)"
    fi
    [[ -n $text && $text != "$open$close" ]] || text="$open"$'\n'"$close"
    for name in "$@"; do
        [[ $text == *"\"$name\""* ]] || missing+=("$name")
    done
    if [[ ${#missing[@]} -eq 0 ]]; then
        printf 'Already set: %s\n' "$file"
        return 0
    fi
    if ! new=$(add_entries "$text" "$open" "${missing[@]}"); then
        printf 'init-vscode.sh: %s has no line holding only %s; add these yourself:\n' "$file" "$open" >&2
        for name in "${missing[@]}"; do
            entry "$name" >&2
            printf ',\n' >&2
        done
        return 1
    fi
    printf -v names '%s, ' "${missing[@]}"
    names=${names//$COPY/Ctrl+C}
    names=${names//$PASTE/Ctrl+V}
    if [[ $dry_run == true ]]; then
        printf 'Would add to %s: %s\n' "$file" "${names%, }"
        return 0
    fi
    mkdir -p -- "$(dirname -- "$file")" || return
    if [[ -n $backup ]]; then
        [[ ! -e $backup ]] || die "$backup exists; try again in a second"
        cp -p -- "$file" "$backup" || return
    fi
    printf '%s\n' "$new" >"$file" || return
    printf 'Added to %s: %s\n' "$file" "${names%, }"
}

# settings_dirs prints the directory of each VS Code in use and of each of its profiles, or VS Code's alone when none is
# in use.
settings_dirs() {
    local dir profile file found=false
    for dir in "${USER_DIRS[@]}"; do
        [[ -d $dir ]] || continue
        found=true
        printf '%s\n' "$dir"
        # A profile's directory holds its settings; others there hold none.
        for profile in "$dir"/profiles/*/; do
            for file in "$profile"*.json; do
                [[ ! -f $file ]] || { printf '%s\n' "${profile%/}"; break; }
            done
        done
    done
    [[ $found == true ]] || printf '%s\n' "${USER_DIRS[0]}"
}

# main updates both files of every VS Code, and fails if any could not be.
main() {
    local dry_run=false dir dirs status=0
    while [[ $# -gt 0 ]]; do
        case $1 in
            -h | --help)
                usage
                return 0
                ;;
            --dry-run) dry_run=true ;;
            *) usage_error "unexpected argument $1" ;;
        esac
        shift
    done
    dirs=$(settings_dirs)
    while IFS= read -r dir; do
        update_file "$dry_run" "$dir/settings.json" '{' '}' "${SETTINGS[@]}" || status=1
        update_file "$dry_run" "$dir/keybindings.json" '[' ']' "$COPY" "$PASTE" || status=1
    done <<<"$dirs"
    return "$status"
}
# Execute the main function with all command-line arguments.
main "$@"
