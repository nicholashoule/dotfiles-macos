# Visual Studio Code
# https://code.visualstudio.com/docs/setup/mac
# The Homebrew cask links `code` into Homebrew's bin. Otherwise the command inside
# the app bundle in /Applications or ~/Applications (~/.Brewfile's cask directory)
# joins PATH. VS Code telemetry is a setting, not an environment variable: set
# "telemetry.telemetryLevel": "off" in settings.json. There,
# "extensions.showRecommendationsOnlyOnDemand": true hides the Extensions view's
# Recommended section, and "extensions.ignoreRecommendations": true stops
# recommendation pop-ups. VS Code writes settings.json, so it is never linked.
if ! command -v code >/dev/null; then
    for vscode_bin in "/Applications/Visual Studio Code.app/Contents/Resources/app/bin" \
        "$HOME/Applications/Visual Studio Code.app/Contents/Resources/app/bin"; do
        if [[ -d $vscode_bin ]]; then
            path+=("$vscode_bin")
            break
        fi
    done
    unset vscode_bin
fi

# code_extensions_install installs the extensions listed below that are missing.
# The list is shared with dotfiles-linux, and every extension on it supports
# macOS. Edit it to match yours; `code --list-extensions` prints what is installed.
code_extensions_install() {
    local extension installed
    local -a missing
    if ! command -v code >/dev/null; then
        print -u2 'code_extensions_install: code is not installed'
        return 1
    fi
    installed=$(code --list-extensions) || return
    while IFS= read -r extension; do
        if [[ -n $extension ]] && ! grep -qixF -- "$extension" <<<"$installed"; then
            missing+=(--install-extension "$extension")
        fi
    done <<'EOF'
anthropic.claude-code
esbenp.prettier-vscode
github.github-vscode-theme
golang.go
ms-azuretools.vscode-containers
ms-azuretools.vscode-docker
ms-dotnettools.csharp
ms-dotnettools.vscode-dotnet-runtime
ms-python.debugpy
ms-python.python
ms-python.vscode-pylance
ms-python.vscode-python-envs
ms-vscode.cmake-tools
ms-vscode.cpp-devtools
ms-vscode.cpptools
ms-vscode.cpptools-extension-pack
ms-vscode.cpptools-themes
ms-vscode.makefile-tools
ms-vscode.powershell
vscode-icons-team.vscode-icons
EOF
    if (( ${#missing} == 0 )); then
        print 'All listed extensions are installed.'
        return 0
    fi
    code "${missing[@]}"
}

# code_settings_apply [SETTINGS_FILE] adds the settings below to VS Code's user
# settings.json (or SETTINGS_FILE) when missing; one already there, even
# commented out, keeps your value. The file must exist and start with a line
# holding only {, as VS Code writes it; the settings go after that line, and the
# old file is kept as SETTINGS_FILE.bak.DATE-TIME.
code_settings_apply() {
    local file line insert tmp tool
    local -a settings missing
    (( $# <= 1 )) || { print -u2 'usage: code_settings_apply [SETTINGS_FILE]'; return 2 }
    for tool in cp date grep head mktemp tail; do
        command -v $tool >/dev/null || { print -u2 "code_settings_apply: $tool is not installed"; return 127 }
    done
    file=${1:-$HOME/Library/Application Support/Code/User/settings.json}
    if [[ ! -f $file || ! $(head -n 1 $file) =~ '^\{[[:space:]]*$' ]]; then
        print -ru2 -- "code_settings_apply: $file is missing or does not start with a { line; open VS Code settings first"
        return 1
    fi
    settings=(
        '"telemetry.telemetryLevel": "off"'
        '"extensions.ignoreRecommendations": true'
        '"extensions.showRecommendationsOnlyOnDemand": true'
    )
    for line in $settings; do
        grep -qF -- ${line%%:*} $file || missing+=($line)
    done
    (( $#missing )) || { print -r -- "$file already has these settings."; return 0 }
    insert=$(printf '    %s,\n' $missing)
    # An empty object, { then }, takes no comma after its last setting.
    [[ $(head -n 2 $file | tail -n 1) =~ '^[[:space:]]*\}' ]] && insert=${insert%,}
    tmp=$(mktemp) || return
    { head -n 1 $file; print -r -- $insert; tail -n +2 $file } >$tmp
    if ! cp -p -- $file $file.bak.$(date +%Y%m%d-%H%M%S) || ! cat -- $tmp >$file; then
        rm -f -- $tmp
        print -ru2 -- "code_settings_apply: could not update $file"
        return 1
    fi
    rm -f -- $tmp
    print -r -- "Added to $file:"
    print -rl -- "    "${^missing}
}
