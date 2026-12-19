# .NET SDK
# https://learn.microsoft.com/dotnet/core/tools/dotnet-environment-variables

# Telemetry: no usage data sent to Microsoft, and no first-run banner.
export DOTNET_CLI_TELEMETRY_OPTOUT=${DOTNET_CLI_TELEMETRY_OPTOUT:-1}
export DOTNET_NOLOGO=${DOTNET_NOLOGO:-1}

# A user install from the install-dotnet.sh helper lives in ~/.dotnet and goes first on PATH, also when it is there
# already, since path_helper and brew move it back in a login shell started from another shell. The official installer
# package already puts dotnet on PATH.
dotnet_dir="$HOME/.dotnet"
if [[ -x $dotnet_dir/dotnet ]]; then
    export DOTNET_ROOT=${DOTNET_ROOT:-$dotnet_dir}
    path=("$dotnet_dir" ${path:#$dotnet_dir})
fi
# Global tools (dotnet tool install --global) live in ~/.dotnet/tools.
if [[ -d $dotnet_dir/tools ]] && (( ! ${path[(Ie)$dotnet_dir/tools]} )); then
    path+=("$dotnet_dir/tools")
fi
unset dotnet_dir

# Completion as Microsoft documents it: dotnet answers through `dotnet complete`.
# https://learn.microsoft.com/dotnet/core/tools/enable-tab-autocomplete#zsh
if [[ -o interactive ]] && (( $+functions[compdef] )) && command -v dotnet >/dev/null; then
    _dotnet_zsh_complete() {
        local completions=("$(dotnet complete "$words")")
        # With no suggestions, fall back to file names
        if [[ -z $completions ]]; then
            _arguments '*::arguments: _normal'
            return
        fi
        # Not an assignment: _values takes "=" as its separator argument
        _values = "${(ps:\n:)completions}"
    }
    compdef _dotnet_zsh_complete dotnet
fi
