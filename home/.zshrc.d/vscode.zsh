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
