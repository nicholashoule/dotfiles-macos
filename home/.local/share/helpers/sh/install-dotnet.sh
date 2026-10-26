#!/usr/bin/env bash
# Install a .NET SDK for the current user with Microsoft's dotnet-install script,
# and Microsoft's dotnet-core-uninstall tool beside it.
# Author: Nicholas Houle (https://github.com/nicholashoule)
#
# Usage: install-dotnet.sh [RELEASE | VERSION] [DOTNET-INSTALL OPTION...]
#
# Installs into ~/.dotnet (or $DOTNET_INSTALL_DIR, or -i/--install-dir DIR). The
# optional first argument picks what to install, as a shorthand for
# dotnet-install's --channel or --version: LTS or STS, a release such as 10.0
# (or just 10), a feature band such as 10.0.1xx, or an exact SDK version such as
# 10.0.100. Without it, that is the latest LTS SDK. Other options pass through,
# for example `--runtime aspnetcore` or `--dry-run`. A copy of dotnet-install.sh
# stays in the install directory for later installs, and so does
# dotnet-core-uninstall, which lists and removes SDKs; it is optional, so a
# failed download is reported but not fatal.
# dotnet.zsh puts ~/.dotnet on PATH; nothing here edits shell startup files.
# Exit status: 0 on success, 1 on failure, 2 for usage errors.
# Runs on the macOS system Bash 3.2.
# https://learn.microsoft.com/dotnet/core/tools/dotnet-install-script
# https://learn.microsoft.com/dotnet/core/additional-tools/uninstall-tool
set -euo pipefail

# Global variables
readonly INSTALL_URL='https://dot.net/v1/dotnet-install.sh'
readonly UNINSTALL_URL='https://github.com/dotnet/cli-lab/releases/latest/download'
# The forms of the first argument: a major version becomes a release (10 is
# 10.0); LTS, STS, a release, or a feature band is a channel; the rest is an
# exact version, with a preview suffix allowed (10.0.100-rc.2.25502.107).
readonly MAJOR_RE='^[0-9]+$'
readonly CHANNEL_RE='^([Ll][Tt][Ss]|[Ss][Tt][Ss]|[0-9]+\.[0-9]+(\.[0-9]xx)?)$'
readonly VERSION_RE='^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$'
INSTALL_DIR=${DOTNET_INSTALL_DIR:-$HOME/.dotnet}
TMP_DIR=''

# usage prints how to run the helper.
usage() {
    printf 'Usage: install-dotnet.sh [RELEASE | VERSION] [DOTNET-INSTALL OPTION...]\n'
    printf 'Installs a .NET SDK and dotnet-core-uninstall into %s: the latest LTS\n' "$INSTALL_DIR"
    printf 'release unless RELEASE or VERSION says otherwise.\n'
    printf '  RELEASE  LTS, STS, a release such as 10.0 (or 10), or a feature band such as 10.0.1xx\n'
    printf '  VERSION  an exact SDK version, such as 10.0.100\n'
    printf 'Other options pass through to dotnet-install.sh, for example --dry-run:\n'
    printf '  https://learn.microsoft.com/dotnet/core/tools/dotnet-install-script\n'
}

# usage_error MESSAGE prints MESSAGE and the usage, and exits with status 2.
usage_error() {
    printf 'install-dotnet.sh: %s\n' "$1" >&2
    usage >&2
    exit 2
}

# die prints an error message and exits with status 1.
die() {
    printf 'install-dotnet.sh: %s\n' "$1" >&2
    exit 1
}

# cleanup removes the temporary directory if it exists.
cleanup() {
    if [[ -n $TMP_DIR && -d $TMP_DIR ]]; then
        rm -rf -- "$TMP_DIR"
    fi
}

# fetch URL FILE downloads URL to FILE over HTTPS only, failing on HTTP errors.
fetch() {
    curl --disable --fail --silent --show-error --location --proto '=https' --tlsv1.2 \
        --retry 3 --output "$2" "$1"
}

# uninstall_asset prints the dotnet-core-uninstall archive name for this Mac's
# CPU, and fails on any other system.
uninstall_asset() {
    case $(uname -s)/$(uname -m) in
        Darwin/arm64) printf 'dotnet-core-uninstall-osx-arm64.tar.gz\n' ;;
        Darwin/x86_64) printf 'dotnet-core-uninstall-osx-x64.tar.gz\n' ;;
        *) return 1 ;;
    esac
}

# install_uninstall_tool downloads dotnet-core-uninstall into INSTALL_DIR. The
# tool is optional, so each failure is reported and the install still succeeds.
install_uninstall_tool() {
    local asset
    if ! asset=$(uninstall_asset); then
        printf 'install-dotnet.sh: skipped dotnet-core-uninstall, which is for macOS on arm64 or x86_64\n' >&2
        return 0
    fi
    if ! fetch "$UNINSTALL_URL/$asset" "$TMP_DIR/$asset"; then
        printf 'install-dotnet.sh: skipped dotnet-core-uninstall: could not download %s\n' \
            "$UNINSTALL_URL/$asset" >&2
        return 0
    fi
    if ! tar -xzf "$TMP_DIR/$asset" -C "$INSTALL_DIR" ./dotnet-core-uninstall; then
        printf 'install-dotnet.sh: skipped dotnet-core-uninstall: could not extract %s\n' "$asset" >&2
        return 0
    fi
    printf 'Installed dotnet-core-uninstall in %s\n' "$INSTALL_DIR"
}

# main turns the optional release or version into dotnet-install's option,
# checks the other options, downloads the installer to a file, checks it, and
# installs the SDK, then the uninstall tool.
main() {
    local installer i release='' dry_run=false custom_dir=false
    local -a args=() selector=()
    if [[ ${1-} == -h || ${1-} == --help ]]; then
        usage
        return 0
    fi
    if [[ $# -gt 0 && $1 != -* ]]; then
        release=$1
        shift
        if [[ $release =~ $MAJOR_RE ]]; then
            selector=(--channel "$release.0")
        elif [[ $release =~ $CHANNEL_RE ]]; then
            selector=(--channel "$release")
        elif [[ $release =~ $VERSION_RE ]]; then
            selector=(--version "$release")
        else
            usage_error "$release is not a release or version"
        fi
    fi
    if [[ $# -gt 0 ]]; then
        args=("$@")
    fi
    # A directory given to dotnet-install (-i, --install-dir, -InstallDir) is used
    # for everything here too, so the SDK, the installer copy, and the uninstall
    # tool end up together, and no second --install-dir is added.
    for ((i = 0; i < ${#args[@]}; i++)); do
        case ${args[i]} in
            --dry-run) dry_run=true ;;
            -i | --install-dir | -[Ii]nstall[Dd]ir)
                [[ -n ${args[i + 1]-} ]] || usage_error "${args[i]} needs a directory"
                INSTALL_DIR=${args[i + 1]}
                custom_dir=true
                ;;
            -c | --channel | -[Cc]hannel | -v | --version | -[Vv]ersion)
                [[ -z $release ]] || usage_error "give $release or ${args[i]}, not both"
                ;;
        esac
    done
    args=(${selector[@]+"${selector[@]}"} ${args[@]+"${args[@]}"})
    if [[ $custom_dir == false ]]; then
        args=(--install-dir "$INSTALL_DIR" ${args[@]+"${args[@]}"})
    fi
    command -v curl >/dev/null || die "curl is required"

    trap cleanup EXIT
    TMP_DIR=$(mktemp -d)
    installer="$TMP_DIR/dotnet-install.sh"
    # A file, not a pipe into bash: a failed or cut-off download stops here
    # instead of running nothing, or half a script, and reporting success.
    fetch "$INSTALL_URL" "$installer" || die "could not download $INSTALL_URL"
    [[ $(head -c 2 "$installer") == '#!' ]] || die "the download from $INSTALL_URL is not a script"

    # A dry run only prints what dotnet-install would download, so it changes nothing.
    if [[ $dry_run == true ]]; then
        bash "$installer" "${args[@]}"
        return
    fi
    mkdir -p -- "$INSTALL_DIR"
    bash "$installer" "${args[@]}"
    install -m 0755 -- "$installer" "$INSTALL_DIR/dotnet-install.sh"
    install_uninstall_tool
}
# Execute the main function with all command-line arguments.
main "$@"
