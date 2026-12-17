# Go
# https://pkg.go.dev/cmd/go#hdr-Environment_variables
# Uncomment defaults to use them on every machine, or set them in ~/.zshrc.d/local.zsh for this one; values already set
# take precedence. Exports override `go env -w`. Set GOBIN or GOPATH here or with `go env -w`; exports from later
# .zshrc.d files come too late for the PATH step below.
# export GOPATH=${GOPATH:-$HOME/go}
# export GOBIN=${GOBIN:-$HOME/.local/bin}
# export GOPRIVATE=${GOPRIVATE:-github.com/example}
# export GOTOOLCHAIN=${GOTOOLCHAIN:-auto}

# PATH gains GOBIN, or else the first GOPATH entry's bin, where `go install` puts programs; relative paths are ignored.
# Both are read as Go reads them, the environment first and then the file `go env -w` writes, because starting go to ask
# would slow every new shell. Go telemetry (Go 1.23+) has no environment switch, so it is turned off with `go telemetry
# off`, which runs only while the mode file Go saves does not say off, and with GOTOOLCHAIN=local, so a go.mod in the
# starting directory cannot make go download another toolchain.
if command -v go >/dev/null; then
    go_config="$HOME/Library/Application Support/go"
    go_file=${GOENV:-$go_config/env}
    go_bin=${GOBIN-}
    go_path=${GOPATH-}
    if [[ $go_file != off && -r $go_file ]]; then
        while IFS= read -r go_line || [[ -n $go_line ]]; do
            case $go_line in
                GOBIN=*) go_bin=${go_bin:-${go_line#*=}} ;;
                GOPATH=*) go_path=${go_path:-${go_line#*=}} ;;
            esac
        done <"$go_file"
    fi
    if [[ -z $go_bin ]]; then
        go_path=${go_path:-$HOME/go}
        go_bin="${go_path%%:*}/bin"
    fi
    if [[ $go_bin == /* ]] && (( ! ${path[(Ie)$go_bin]} )); then
        path+=("$go_bin")
    fi
    go_mode=''
    if [[ -r $go_config/telemetry/mode ]]; then
        read -r go_mode _ <"$go_config/telemetry/mode"
    fi
    if [[ $go_mode != off ]]; then
        GOTOOLCHAIN=local go telemetry off >/dev/null 2>&1
    fi
    unset go_config go_file go_bin go_path go_line go_mode
fi
