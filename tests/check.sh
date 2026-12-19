#!/usr/bin/env bash
# Regression checks for the zsh startup files, the helpers, the repository tooling, and, optionally, the manager.
#
# Usage: bash tests/check.sh [MANAGER]
#
# Each shell check runs a startup file with zsh in an empty environment (env -i) and a throwaway HOME, so nothing reads
# or changes your real home. The driver, the helpers, the secret scan, and the pre-commit hook run on the Bash that runs
# this file: the macOS system Bash 3.2 on a Mac. Passing a built homeskillet binary as MANAGER also links, checks, and
# unlinks every file under home/ in a temporary home, and dry-runs the setup steps.
# Exit status: 0 when all checks pass, 1 when a check fails, 2 for usage errors.

# POSIX syntax until bash is confirmed, so `sh tests/check.sh` fails clearly.
if [ -z "${BASH_VERSION:-}" ]; then
    printf 'check.sh: run with bash: bash tests/check.sh\n' >&2
    exit 2
fi
set -euo pipefail
# CDPATH can redirect cd to another directory and make it print the path.
unset CDPATH

# Global variables
REPO=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
readonly REPO
readonly HELPERS="$REPO/home/.local/share/helpers/sh"
MANAGER=''
MANAGER_OUTPUT=''
ZSH_BIN=''
SNIPPETS=()
TEST_ROOT=''

# usage prints the help text.
usage() {
    printf 'Usage: bash tests/check.sh [MANAGER]\n'
    printf 'Runs the regression checks; with a homeskillet binary as MANAGER, also\n'
    printf 'links, checks, and unlinks every file under home/ in a temporary home.\n'
}

# die prints an error message and exits with status 2.
die() {
    printf 'check.sh: %s\n' "$1" >&2
    exit 2
}

# pass prints a success message for the given test name.
pass() {
    printf 'ok   %s\n' "$1"
}

# skip reports a check that cannot run here, such as one needing an absent tool.
skip() {
    printf 'skip %s: %s\n' "$1" "$2"
}

# fail prints a failure message for the given test name and reason, then exits.
fail() {
    printf 'FAIL %s: %s\n' "$1" "$2" >&2
    exit 1
}

# cleanup removes the temporary test root directory if it exists.
cleanup() {
    if [[ -n $TEST_ROOT && -d $TEST_ROOT ]]; then
        rm -rf -- "$TEST_ROOT"
    fi
}

# setup checks required commands, locates zsh and the snippets, and creates a temporary test root.
setup() {
    local cmd
    for cmd in env find ls mktemp readlink tar zsh; do
        command -v "$cmd" >/dev/null || die "missing required command: $cmd"
    done
    ZSH_BIN=$(command -v zsh)
    # Git in the throwaway repositories ignores the user's and the system's config, so commit signing, hooks, and
    # templates set there never run or prompt here.
    export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null

    SNIPPETS=("$REPO"/home/.zshrc.d/*.zsh)
    [[ -f ${SNIPPETS[0]} ]] || die "no snippets found in $REPO/home/.zshrc.d"

    trap cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    TEST_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-check.XXXXXX")
}

# new_home prints a new empty directory to use as HOME.
new_home() {
    mktemp -d "$TEST_ROOT/home.XXXXXX"
}

# expect NAME EXPECTED HOME [VAR=value...] -- [ARG...] < script
# Runs the script on stdin with zsh -f (no startup files) in an empty environment holding only HOME, PATH=/nonexistent,
# and any VAR=value given. It must exit zero and print exactly EXPECTED, stderr included, so stray warnings fail the
# check too.
expect() {
    local name=$1 expected=$2 home=$3 output status=0
    local -a vars=()
    shift 3
    while [[ $# -gt 0 && $1 != -- ]]; do
        vars+=("$1")
        shift
    done
    [[ ${1-} == -- ]] || die "expect: missing -- for '$name'"
    shift
    output=$(env -i HOME="$home" PATH=/nonexistent ${vars[@]+"${vars[@]}"} \
        "$ZSH_BIN" -f -s -- "$@" 2>&1) || status=$?
    if [[ $status -ne 0 ]]; then
        fail "$name" "exit status $status: $output"
    elif [[ $output != "$expected" ]]; then
        fail "$name" "expected '$expected', got '$output'"
    fi
    pass "$name"
}

# manage HOME COMMAND [OPTION...]
# Runs a manager command for this repository against HOME, acting for macOS so the checks also run elsewhere, and keeps
# its output in MANAGER_OUTPUT; a nonzero exit fails with that output.
manage() {
    local home=$1 command=$2 status=0
    shift 2
    MANAGER_OUTPUT=$("$MANAGER" "$command" --repo "$REPO" --home "$home" --platform darwin "$@" 2>&1) || status=$?
    if [[ $status -ne 0 ]]; then
        fail "homeskillet $command${*:+ $*}" "exit status $status: $MANAGER_OUTPUT"
    fi
}

# Every zsh startup file parses.
check_syntax() {
    local file status output
    for file in "$REPO"/home/.zshenv "$REPO"/home/.zprofile "$REPO"/home/.zshrc "${SNIPPETS[@]}"; do
        status=0
        output=$("$ZSH_BIN" -n "$file" 2>&1) || status=$?
        [[ $status -eq 0 ]] || fail "zsh -n ${file#"$REPO"/}" "$output"
    done
    pass "zsh -n on every startup file"
}

# Every helper is an executable Bash script that this Bash can parse, so the helpers stay runnable with the macOS system
# Bash 3.2.
check_helpers() {
    local helper first status output
    for helper in "$HELPERS"/*; do
        [[ -f $helper && -x $helper ]] || fail "helpers" "${helper#"$REPO"/} is not an executable file"
        first=''
        IFS= read -r first <"$helper" || true
        [[ $first == '#!/usr/bin/env bash' ]] || fail "helpers" "${helper#"$REPO"/} lacks #!/usr/bin/env bash"
        status=0
        output=$("$BASH" -n "$helper" 2>&1) || status=$?
        [[ $status -eq 0 ]] || fail "helpers" "bash -n ${helper#"$REPO"/}: $output"
    done
    pass "helpers are executable Bash scripts that parse"
}

# .zshrc prepends the user bins once and sets up completion silently, and its ~/.zshrc.d loop runs golang.zsh, which
# appends the Go bin directory that the environment, or else the file `go env -w` writes, names. go runs only to turn
# telemetry off, once: the stub logs its arguments and saves the mode as Go does.
check_shell_path() {
    local home mode label log suffix config
    for mode in absent default gopath gobin environment ignored relative telemetry; do
        home=$(new_home)
        config="$home/Library/Application Support/go"
        mkdir -p "$home/.zshrc.d" "$config/telemetry"
        ln -s "$REPO/home/.zshrc.d/golang.zsh" "$home/.zshrc.d/golang.zsh"
        printf 'off 2026-01-01' >"$config/telemetry/mode"
        log=''
        case $mode in
            absent) label='go not installed' suffix='' ;;
            default) label='default GOPATH' suffix=":$home/go/bin" ;;
            gopath)
                label='GOPATH from go env -w' suffix=:/tools/go/bin
                printf 'GOPATH=/tools/go:/other/go\n' >"$config/env"
                ;;
            gobin)
                label='GOBIN from go env -w' suffix=:/tools/bin
                printf 'GOPATH=/tools/go\nGOBIN=/tools/bin' >"$config/env"
                ;;
            environment)
                label='GOBIN from the environment' suffix=:/preset/bin
                printf 'GOBIN=/tools/bin\n' >"$config/env"
                ;;
            ignored)
                label='GOENV=off' suffix=":$home/go/bin"
                printf 'GOBIN=/tools/bin\n' >"$config/env"
                ;;
            relative)
                label='relative GOBIN skipped' suffix=''
                printf 'GOBIN=relative/bin\n' >"$config/env"
                ;;
            telemetry)
                label='Go telemetry switched off once' suffix=":$home/go/bin" log='[local go telemetry off]'
                printf 'local' >"$config/telemetry/mode"
                ;;
        esac
        expect ".zshrc PATH, $label" "$home/.local/bin:$home/bin:/nonexistent$suffix$log" \
            "$home" -- "$mode" "$REPO/home/.zshrc" <<'ZSH'
case $1 in
    environment) GOBIN=/preset/bin ;;
    ignored) GOENV=off ;;
esac
if [[ $1 != absent ]]; then
    go() {
        printf '[%s go %s]' "$GOTOOLCHAIN" "$*" >>"$HOME/go.log"
        printf 'off 2026-01-01' >"$HOME/Library/Application Support/go/telemetry/mode"
    }
fi
# compinit saves its dump with mv, and the sandbox PATH is empty.
zmodload zsh/files
for attempt in 1 2; do
    source "$2"
done
printf '%s' "$PATH"
if [[ -e $HOME/go.log ]]; then printf '%s' "$(<"$HOME/go.log")"; fi
ZSH
    done
}

# .zshrc appends the helpers directory once, after everything else on PATH, so a helper never shadows another command,
# even when sourced twice.
check_helpers_path() {
    local home
    home=$(new_home)
    mkdir -p "$home/.local/share/helpers/sh"
    expect ".zshrc PATH, helpers last" \
        "$home/.local/bin:$home/bin:/nonexistent:$home/.local/share/helpers/sh" \
        "$home" -- "$REPO/home/.zshrc" <<'ZSH'
# compinit saves its dump with mv, and the sandbox PATH is empty.
zmodload zsh/files
for attempt in 1 2; do
    source "$1"
done
printf '%s' "$PATH"
ZSH
}

# .zshenv turns off Apple Terminal's per-window history, and .zprofile is silent and puts Homebrew's directories first
# on PATH, or leaves PATH alone when Homebrew is not installed. The check expects whichever this machine has.
check_login_files() {
    local home brew_bin prefix='' expected=/nonexistent
    home=$(new_home)
    # The same search order as .zprofile; the first brew found wins.
    for brew_bin in /opt/homebrew/bin/brew /usr/local/bin/brew; do
        if [[ -x $brew_bin ]]; then
            prefix=${brew_bin%/bin/brew}
            expected="$prefix/bin:$prefix/sbin:$expected"
            break
        fi
    done
    expect ".zshenv and .zprofile" "0|$prefix|$expected" "$home" -- "$REPO/home" <<'ZSH'
source "$1/.zshenv"
source "$1/.zprofile"
printf '%s|%s|%s' "$SHELL_SESSION_HISTORY" "$HOMEBREW_PREFIX" "$PATH"
ZSH
    # A login shell started from another one runs brew shellenv again, here a stub's.
    cat >"$home/brew" <<'STUB'
#!/bin/sh
echo 'export INFOPATH="/brew/share/info:${INFOPATH:-}";'
STUB
    chmod +x "$home/brew"
    expect ".zprofile INFOPATH" 'INFOPATH=/brew/share/info:/mine' "$home" INFOPATH=/mine -- "$REPO/home/.zprofile" "$home/brew" <<'ZSH'
for attempt in 1 2; do source <(print -r -- "${$(<$1)/\/opt\/homebrew\/bin\/brew/$2}"); done
/usr/bin/env | while read -r line; do [[ $line != INFOPATH=* ]] || print -rn -- $line; done
ZSH
}

# Every ~/.zshrc.d snippet is silent and leaves PATH alone when its tool is missing.
check_snippets_without_tools() {
    local home rc
    home=$(new_home)
    for rc in "${SNIPPETS[@]}"; do
        expect "${rc##*/}, tool missing" /nonexistent "$home" -- "$rc" <<'ZSH'
source "$1"
printf '%s' "$PATH"
ZSH
    done
}

# aws.zsh leaves the region to the user's profile, and when either region variable is set, gives the other its value.
check_aws_region() {
    local home preset expected
    home=$(new_home)
    for preset in '' AWS_REGION=eu-west-1 AWS_DEFAULT_REGION=eu-west-1; do
        expected='unset unset'
        if [[ -n $preset ]]; then
            expected='eu-west-1 eu-west-1'
        fi
        expect "aws.zsh region, ${preset:-nothing preset}" "$expected" "$home" \
            ${preset:+"$preset"} -- "$REPO/home/.zshrc.d/aws.zsh" <<'ZSH'
source "$1"
printf '%s %s' "${AWS_REGION-unset}" "${AWS_DEFAULT_REGION-unset}"
ZSH
    done
}

# Telemetry opt-outs from .zshrc and the gcp, terraform, dotnet, and homebrew snippets are on by default, and values
# already in the environment win.
check_telemetry_defaults() {
    local home scenario expected
    local -a vars
    home=$(new_home)
    for scenario in defaults presets; do
        vars=()
        expected='1 true true 1 1 1'
        if [[ $scenario == presets ]]; then
            vars=(DO_NOT_TRACK=0 CLOUDSDK_SURVEY_DISABLE_PROMPTS=false
                CLOUDSDK_CORE_DISABLE_USAGE_REPORTING=false CHECKPOINT_DISABLE=0
                DOTNET_CLI_TELEMETRY_OPTOUT=0 HOMEBREW_NO_ANALYTICS=0)
            expected='0 false false 0 0 0'
        fi
        expect "telemetry opt-outs, $scenario" "$expected" "$home" ${vars[@]+"${vars[@]}"} \
            -- "$REPO/home" <<'ZSH'
# compinit saves its dump with mv, and the sandbox PATH is empty.
zmodload zsh/files
source "$1/.zshrc"
for rc in gcp terraform dotnet homebrew; do
    source "$1/.zshrc.d/$rc.zsh"
done
printf '%s %s %s %s %s %s' "$DO_NOT_TRACK" "$CLOUDSDK_SURVEY_DISABLE_PROMPTS" \
    "$CLOUDSDK_CORE_DISABLE_USAGE_REPORTING" "$CHECKPOINT_DISABLE" \
    "$DOTNET_CLI_TELEMETRY_OPTOUT" "$HOMEBREW_NO_ANALYTICS"
ZSH
    done
}

# history.zsh sets the history file, sizes, and options, even when sourced twice.
check_history() {
    local home
    home=$(new_home)
    # Some systems' /etc/zshenv, read even by zsh -f, set ZDOTDIR; history follows it.
    expect "history.zsh settings" "zdotdir|100000|100000|on on on on" \
        "$home" -- "$REPO/home/.zshrc.d/history.zsh" <<'ZSH'
for attempt in 1 2; do
    source "$1"
done
for option in extendedhistory incappendhistorytime histignorespace histignorealldups; do
    if [[ -o $option ]]; then states+=(on); else states+=(off); fi
done
location=elsewhere
if [[ $HISTFILE == "${ZDOTDIR:-$HOME}/.zsh_history" ]]; then location=zdotdir; fi
printf '%s|%s|%s|%s' "$location" "$HISTSIZE" "$SAVEHIST" "$states"
ZSH
}

# history.zsh starts the archive from the history file, readable only by you, only in an interactive shell and only
# once. Its zshaddhistory hook appends each command with its time and returns 0, so zsh still saves it, and skips empty
# lines, lines typed with a leading space, and a repeat of the line before; a line break inside a command becomes a
# backslash and a new line. Its interactive-only test is replaced for the sandbox shell.
check_history_archive() {
    local home
    home=$(new_home)
    expect "history.zsh archive" 'none|seeded|private|000000|on|echo one~for i in 1\~do :; done~echo two~' \
        "$home" PATH=/usr/bin:/bin -- "$REPO/home/.zshrc.d/history.zsh" <<'ZSH'
hist=${ZDOTDIR:-$HOME}/.zsh_history
archive=$HOME/.local/state/zsh/history
print -rl -- 'old untimed' ': 1700000000:0;git status' >$hist
cp $hist $HOME/original
source $1
[[ -e $archive ]] || print -rn 'none|'
interactive() { source <(sed 's/\[\[ -o interactive && /[[ /' $1) }
interactive $1
print x >>$hist
interactive $1
cmp -s $HOME/original $archive && print -rn 'seeded|'
[[ $(ls -l $archive) == -rw-------* ]] && print -rn 'private|'
statuses=()
for line in 'echo one'$'\n' 'echo one'$'\n' ' secret'$'\n' $'\n' $'for i in 1\ndo :; done\n' 'echo two'$'\n'; do
    __dotfiles_history_archive $line
    statuses+=($?)
done
print -rn -- "${(j::)statuses}|"
autoload -Uz add-zsh-hook
(( ${zshaddhistory_functions[(Ie)__dotfiles_history_archive]} )) && print -rn 'on|'
tail -n +3 $archive | while IFS= read -r l; do print -rn -- "${l#: <->:0;}~"; done
ZSH
}

# hgrep searches the history archive, ignoring case, and prints each match with its time, blank for a line saved without
# one; a time never matches the pattern, and no match returns 1. Without an archive it searches the live history.
check_hgrep() {
    local home expected
    home=$(new_home)
    cat >"$home/archive" <<'EOF'
old untimed git log
: 1700000000:0;git status
: 1700000100:3;echo 1700000100
: 1700000200:0;GIT push \
git second line
EOF
    expected='                     old untimed git log
2023-11-14 22:13:20  git status
2023-11-14 22:16:40  GIT push \
                     git second line
|2023-11-14 22:15:00  echo 1700000100
|1|live'
    expect "hgrep" "$expected" "$home" TZ=UTC HISTARCHIVE="$home/archive" PATH=/usr/bin:/bin -- \
        "$REPO/home/.zshrc.d/functions.zsh" <<'ZSH'
source <(sed '/^\[\[ -o interactive \]\] || return 0$/d' $1)
hgrep git
print -rn '|'
hgrep 17000
print -rn '|'
hgrep nothing
print -rn "$?|"
HISTARCHIVE=/nonexistent
print -s 'git from memory'
[[ $(hgrep 'from memory') == *'  git from memory' ]] && print -rn live
ZSH
}

# Code names the home directory "$HOME", which works quoted and everywhere, and never ~, which expands only unquoted and
# in some places. Comments and messages may say ~, and so must files that expand nothing else, such as .inputrc.
check_home_paths() {
    local found
    found=$(cd "$REPO" && find home scripts tests .githooks -type f ! -name .inputrc ! -name '*.json' ! -name .Brewfile \
        -exec grep -nE "^[^#\"']*(^|[[:space:]=(:])~/|^[^#]*(alias|expand\().*~/" {} +) || true
    [[ -z $found ]] || fail "home paths" "use \$HOME instead of ~: $found"
    pass "code names the home directory \$HOME, not ~"
}

# Every helper has the same parts: a header naming its author, usage, and exit status, then die and usage, and
# usage_error where it checks arguments itself.
check_helper_headers() {
    local helper part
    for helper in "$REPO"/home/.local/share/helpers/sh/*.sh; do
        for part in '^# Author: ' '^# Usage: ' '^# Exit status: ' '^die() {' '^usage() {' '^main "\$@"$'; do
            grep -q -- "$part" "$helper" || fail "helper headers" "${helper##*/} has no line matching $part"
        done
        if grep -q 'return 2' "$helper"; then fail "helper headers" "${helper##*/} skips usage_error"; fi
    done
    pass "every helper has the same header and functions"
}

# gcp.zsh prepends an archive install's bin directory once, even when sourced twice.
check_gcloud_path() {
    local home
    home=$(new_home)
    mkdir -p "$home/google-cloud-sdk/bin"
    expect "gcp.zsh PATH, archive install" "$home/google-cloud-sdk/bin:/brew/bin:/nonexistent" \
        "$home" -- "$REPO/home/.zshrc.d/gcp.zsh" <<'ZSH'
source "$1"
path=(/brew/bin $path) # as in a login shell started from another shell
source "$1"
printf '%s' "$PATH"
ZSH
}

# dotnet.zsh puts a user install in ~/.dotnet first on PATH and its global tools last, once each, and sets DOTNET_ROOT,
# even when sourced twice.
check_dotnet_path() {
    local home
    home=$(new_home)
    mkdir -p "$home/.dotnet/tools"
    : >"$home/.dotnet/dotnet"
    chmod +x "$home/.dotnet/dotnet"
    expect "dotnet.zsh PATH, user install" \
        "$home/.dotnet:/brew/bin:/nonexistent:$home/.dotnet/tools $home/.dotnet" \
        "$home" -- "$REPO/home/.zshrc.d/dotnet.zsh" <<'ZSH'
source "$1"
path=(/brew/bin $path) # as in a login shell started from another shell
source "$1"
printf '%s %s' "$PATH" "$DOTNET_ROOT"
ZSH
}

# .zshrc colors completion lists: options green, other words that are not files yellow, and files by type in the colors
# the default LSCOLORS gives ls. The expected file colors are converted here from that LSCOLORS (a letter per foreground
# and background; uppercase is bold), so the two cannot drift apart.
check_completion_colors() {
    local home
    home=$(new_home)
    expect ".zshrc completion list colors" ok "$home" -- "$REPO/home/.zshrc" <<'ZSH'
# compinit saves its dump with mv, and the sandbox PATH is empty.
zmodload zsh/files
source "$1"
zstyle -a ':completion:*' list-colors actual
keys=(di ln so pi ex bd cd su sg tw ow)
typeset -A code=(a 0 b 1 c 2 d 3 e 4 f 5 g 6 h 7)
expected=('=-*=00;32' 'no=00;33')
for i in {1..11}; do
    fg=${LSCOLORS[2*i-1]} bg=${LSCOLORS[2*i]}
    attrs=()
    if [[ $fg == [A-H] ]]; then attrs+=(01); fi
    if [[ $fg != x ]]; then attrs+=(3${code[${(L)fg}]}); fi
    if [[ $bg != x ]]; then attrs+=(4${code[${(L)bg}]}); fi
    expected+=("${keys[i]}=${(j.;.)attrs}")
done
expected+=('fi=0')
if [[ ${(j.:.)actual} == "${(j.:.)expected}" ]]; then
    print -rn ok
else
    print -rn -- "${(j.:.)actual} instead of ${(j.:.)expected}"
fi
ZSH
}

# bashcompinit's `complete -C` evaluates its command, so the snippets quote the completer path with ${(q)...}; a
# completer in a directory with a space must run.
check_completion_quoting() {
    local home
    home=$(new_home)
    mkdir "$home/My Tools"
    printf '#!/bin/sh\necho completed-by-stub\n' >"$home/My Tools/completer"
    chmod +x "$home/My Tools/completer"
    expect "complete -C path with spaces" completed-by-stub "$home" -- <<'ZSH'
autoload -Uz bashcompinit
bashcompinit
completer="$HOME/My Tools/completer"
compgen -C "${(q)completer}"
ZSH
}

# stub_manager DIR MODE writes a stand-in homeskillet into DIR for the completion checks. Its completion command
# succeeds with a script that registers a completion (ok), or prints code that must never run and fails (fail), or is
# missing with an error, as in a homeskillet too old to have it (old).
stub_manager() {
    local dir=$1 mode=$2
    mkdir -p "$dir"
    case $mode in
        ok)
            cat >"$dir/homeskillet" <<'SH'
#!/bin/sh
[ "$1 $2" = 'completion zsh' ] || exit 2
printf '%s\n' 'compdef _homeskillet homeskillet'
SH
            ;;
        fail)
            cat >"$dir/homeskillet" <<'SH'
#!/bin/sh
printf '%s\n' 'print -rn -- evaluated'
exit 1
SH
            ;;
        old)
            cat >"$dir/homeskillet" <<'SH'
#!/bin/sh
echo 'homeskillet: unknown command "completion"' >&2
exit 1
SH
            ;;
    esac
    chmod +x "$dir/homeskillet"
}

# homeskillet.zsh, through 00-completion.zsh, registers a stand-in, starting nothing. The first completion loads the
# script homeskillet writes itself (homeskillet completion zsh) only when that command succeeds, and completes with it:
# a failing command's output never runs, and a homeskillet too old to have the command completes file names. Without
# homeskillet nothing is registered. The interactive-only guards are removed, because the sandbox shell is not
# interactive, and stubs stand in for zsh's completion system.
check_homeskillet_completion() {
    local home mode expected
    for mode in ok fail old none; do
        home=$(new_home)
        case $mode in
            ok) expected='stand-in|completed|completed|' ;;
            none) expected='' ;;
            *) expected='stand-in|files|files|' ;;
        esac
        if [[ $mode != none ]]; then
            stub_manager "$home/bin" "$mode"
        fi
        expect "homeskillet.zsh, generator $mode" "$expected" "$home" PATH="$home/bin" -- \
            "$REPO/home/.zshrc.d" <<'ZSH'
typeset -A _comps
compdef() { _comps[$2]=$1 }
_homeskillet() { print -rn -- 'completed|' }
_default() { print -rn -- 'files|' }
for file in 00-completion homeskillet; do
    source <(print -r -- "${${$(<$1/$file.zsh)/'[[ -o interactive ]] && '/}/'[[ -o interactive ]] || return 0'/}")
done
[[ ${_comps[homeskillet]-} == __dotfiles_load_completion ]] || exit 0
print -rn -- 'stand-in|'
service=homeskillet
__dotfiles_load_completion
__dotfiles_load_completion
ZSH
    done
}

# kubectl, uv, and uvx are registered without running, and a completion that is already there, as Homebrew installs
# them, is kept.
check_lazy_completion() {
    local home tool
    home=$(new_home)
    mkdir "$home/bin"
    for tool in kubectl uv uvx; do
        printf '#!/bin/sh\necho ran\n' >"$home/bin/$tool"
        chmod +x "$home/bin/$tool"
    done
    expect "kubectl, uv, and uvx completion wait for the first Tab" \
        '_kubectl|__dotfiles_load_completion|__dotfiles_load_completion|uv generate-shell-completion zsh' \
        "$home" PATH="$home/bin" -- "$REPO/home/.zshrc.d" <<'ZSH'
typeset -A _comps
_comps[kubectl]=_kubectl
compdef() { _comps[$2]=$1 }
for file in 00-completion kubectl python; do
    source <(print -r -- "${${$(<$1/$file.zsh)/'[[ -o interactive ]] && '/}/'[[ -o interactive ]] || return 0'/}")
done
print -rn -- "$_comps[kubectl]|$_comps[uv]|$_comps[uvx]|$__dotfiles_completions[uv]"
ZSH
}

# aliases.zsh defines aliases and no functions. Its interactive-only guard is removed, because the sandbox shell is not
# interactive. Each listing alias runs in a directory holding a file, a directory, a hidden directory, and a link to a
# directory, and the names it lists are compared.
check_aliases() {
    local home tool
    home=$(new_home)
    expect "aliases.zsh defines aliases only" "gitcm='git commit' githash='git rev-parse --short=8 HEAD' gs='git status'|0" \
        "$home" -- "$REPO/home/.zshrc.d/aliases.zsh" <<'ZSH'
before=${#functions}
source <(print -r -- "${$(<$1)/'[[ -o interactive ]] || return 0'/}")
print -rn -- "$(alias gitcm) $(alias githash) $(alias gs)|$(( ${#functions} - before ))"
ZSH
    mkdir -p "$home/core" "$home/list/dir" "$home/list/.hidden"
    printf '%2048s' '' >"$home/list/file"
    ln -s dir "$home/list/link"
    for tool in grep ls; do
        ln -s "$(command -v "$tool")" "$home/core/$tool"
    done
    expect "listing aliases" \
        "adirs .hidden dir|l dir/ file link|l. .hidden|la .hidden/ dir/ file link|ldirs dir|ll .hidden/ dir/ file link|llsd dir/|llsf file|lsd dir file|lsda .hidden|lsdir dir/ link/|lsf dir file link|2.0K|lsd itself|grep='grep --color=auto' file" \
        "$home" PATH="$home/core" -- "$REPO/home/.zshrc.d/aliases.zsh" <<'ZSH'
source <(print -r -- "${$(<$1)/'[[ -o interactive ]] || return 0'/}")
cd $HOME/list
# names NAME prints NAME and the name at the end of each line on stdin, except the directory itself and its parent. In
# the long format, ls -F marks a link with @ on macOS, and GNU ls does not.
names() {
    local line list=$1
    while IFS= read -r line; do
        [[ $line != *' -> '* ]] || line=${${line%% -> *}%@}
        case ${line##* } in
            (.|..|./|../) ;;
            (*) [[ $line == 'total '* ]] || list+=" ${line##* }" ;;
        esac
    done
    print -rn -- "$list|"
}
adirs | names adirs
l | names l
l. | names l.
la | names la
ldirs | names ldirs
ll | names ll
llsd | names llsd
llsf | names llsf
lsd dir file | names lsd
lsda | names lsda
lsdir | names lsdir
lsf | names lsf
[[ $(ll) == *' 2.0K '* ]] && print -rn -- '2.0K|'
[[ $(lsd) == d*' .' ]] && print -rn -- 'lsd itself|'
print -rn -- "$(alias grep) $(lsf | grep file)"
ZSH
}

# functions.zsh helpers work without external tools where they can, report incorrect use (status 2), a missing tool
# (status 127), and a host with no SSH keys clearly, and define no aliases. Its interactive-only guard is removed,
# because the sandbox shell is not interactive; stub functions stand in for ssh-keyscan and ssh-keygen.
check_functions() {
    local home
    home=$(new_home)
    expect "functions.zsh helpers" \
        'a+b%26c%2F%C3%A9~_.-%2B%25|/a|/b c|usage: hgrep PATTERN (2)|usage: urlencode STRING (2)|publicip: curl is not installed (127)|sshfingerprint: no SSH host keys received from host.invalid (1)|0' \
        "$home" -- "$REPO/home/.zshrc.d/functions.zsh" <<'ZSH'
before=${#aliases}
source <(print -r -- "${$(<$1)/'[[ -o interactive ]] || return 0'/}")
print -rn -- "$(urlencode 'a b&c/é~_.-+%')|"
path=(/a '/b c')
print -rn -- "${(j:|:)${(f)$(paths)}}|"
path=(/nonexistent)
message=$(hgrep 2>&1)
print -rn -- "$message ($?)|"
message=$(urlencode 2>&1)
print -rn -- "$message ($?)|"
message=$(publicip 2>&1)
print -rn -- "$message ($?)|"
ssh-keyscan() { return 1 }
ssh-keygen() { print -r -- 'ssh-keygen ran without keys' }
message=$(sshfingerprint host.invalid 2>&1)
print -rn -- "$message ($?)|"
print -rn -- "$(( ${#aliases} - before ))"
ZSH
    # reload replaces the shell with the zsh SHELL names, or else, as when that one is gone, the first on PATH, here stubs
    # that say which ran, with what, and where, and a login shell with a login shell; "returned" after that would mean the
    # shell was not replaced. The job is zselect waiting, since sleep is not on PATH; reload runs in this shell for it,
    # because a subshell has no jobs, and its message goes through a file. Aliases of the same names do not stop the file
    # from being read to its end.
    mkdir -p "$home/bin" "$home/other" "$home/start"
    cat >"$home/bin/zsh" <<'STUB'
#!/bin/sh
printf '%s ran%s in %s' "${0#"$HOME/"}" "${1:+ $1}" "${PWD##*/}"
STUB
    cp "$home/bin/zsh" "$home/other/zsh"
    chmod +x "$home/bin/zsh" "$home/other/zsh"
    expect "reload" \
        'truecolor: function|usage: reload (2)|reload: this shell has jobs; finish them first (jobs lists them) (1)|other/zsh ran in start|bin/zsh ran in start|bin/zsh ran in start|other/zsh ran -l in start' \
        "$home" -- "$REPO/home/.zshrc.d/functions.zsh" "$ZSH_BIN" <<'ZSH'
code=$(print -r -- "${$(<$1)/'[[ -o interactive ]] || return 0'/}")
alias cdl='echo old' reload='echo old'
source <(print -r -- $code)
unalias cdl reload
print -rn -- "$(whence -w truecolor)|"
cd $HOME/start
message=$(reload now 2>&1)
print -rn -- "$message ($?)|"
zmodload zsh/zselect
zselect -t 3000 &
reload 2>$HOME/message
result=$?
print -rn -- "$(<$HOME/message) ($result)|"
kill %1
wait
path=($HOME/bin)
for SHELL in $HOME/other/zsh /bin/sh $HOME/gone/zsh; do
    print -rn -- "$(reload; print -n ' and returned')|"
done
export SHELL=$HOME/other/zsh
print -rn -- "$("$2" -f -l -c "$code"$'\nreload; print -n " and returned"')"
ZSH
}

# check_cd_shortcuts checks that cdl lists the directory it changes to, and nothing when cd fails, and that cddl goes to
# Downloads.
check_cd_shortcuts() {
    local home
    home=$(new_home)
    mkdir -p "$home/core" "$home/list/sub" "$home/Downloads"
    ln -s "$(command -v ls)" "$home/core/ls"
    expect "cdl" 'sub|list|1 list|usage: cdl [DIRECTORY] (2)|Downloads' "$home" PATH="$home/core" -- \
        "$REPO/home/.zshrc.d/functions.zsh" "$REPO/home/.zshrc.d/aliases.zsh" <<'ZSH'
for file in "$@"; do source <(print -r -- "${$(<$file)/'[[ -o interactive ]] || return 0'/}"); done
print -rn -- "$(cdl $HOME/list)|"
cdl $HOME/list >/dev/null
print -rn -- "${PWD:t}|"
cdl $HOME/none 2>/dev/null
print -rn -- "$? ${PWD:t}|"
message=$(cdl a b 2>&1)
print -rn -- "$message ($?)|"
cddl
print -rn -- "${PWD:t}"
ZSH
}

# localip reads the interface of the default route, or the one it is given, and reports a missing tool (127), incorrect
# use (2), and no default route or no IPv4 address (1). Stub functions stand in for route and ipconfig, so no network is
# needed.
check_localip() {
    local home
    home=$(new_home)
    expect "functions.zsh localip" \
        'localip: ipconfig is not installed (127)|192.0.2.7 (0)|192.0.2.9 (0)|localip: no IPv4 address on en5 (1)|localip: no default route; pass an interface, such as en0 (1)|usage: localip [INTERFACE] (2)' \
        "$home" -- "$REPO/home/.zshrc.d/functions.zsh" <<'ZSH'
source <(print -r -- "${$(<$1)/'[[ -o interactive ]] || return 0'/}")
message=$(localip 2>&1)
print -rn -- "$message ($?)|"
ipconfig() {
    [[ $1 == getifaddr ]] || return 1
    case $2 in
        en7) print -r -- 192.0.2.7 ;;
        en9) print -r -- 192.0.2.9 ;;
        *) return 1 ;;
    esac
}
# The default route uses en7; an interface given by name must win over it.
route() {
    print -r -- '   route to: default'
    print -r -- 'destination: default'
    print -r -- '    gateway: 192.0.2.1'
    print -r -- '  interface: en7'
    print -r -- '      flags: <UP,GATEWAY,DONE,STATIC,PRCLONING>'
}
message=$(localip 2>&1)
print -rn -- "$message ($?)|"
message=$(localip en9 2>&1)
print -rn -- "$message ($?)|"
message=$(localip en5 2>&1)
print -rn -- "$message ($?)|"
route() { print -ru2 -- 'route: writing to routing socket: not in table'; return 1 }
message=$(localip 2>&1)
print -rn -- "$message ($?)|"
message=$(localip en0 en1 2>&1)
print -rn -- "$message ($?)"
ZSH
}

# run_secret_scan HOME REPO MODE prints the output of scripts/check-secrets.sh run in REPO with HOME, ignoring the real
# global Git config, and returns its status.
run_secret_scan() {
    (cd "$2" && env -i HOME="$1" PATH="$PATH" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
        "$BASH" "$REPO/scripts/check-secrets.sh" "$3" 2>&1)
}

# scripts/check-secrets.sh passes clean content; blocks secrets without printing them, force-added ignored files, and
# personal details; honors the allow marker and !exceptions; and checks committed files with --all. The fake secrets are
# assembled at run time, so this file never contains one.
check_secret_scan() {
    local home repo output status aws aws_secret github key expected
    if ! command -v git >/dev/null; then
        skip "secret scan" "git is not installed"
        return
    fi
    home=$(new_home)
    repo="$home/repo"
    aws="AKIA""$(printf 'Q%.0s' {1..16})"
    aws_secret="$(printf 'k%.0s' {1..40})"
    github="ghp_""$(printf 'a%.0s' {1..36})"
    key="-----BEGIN OPENSSH ""PRIVATE KEY-----"
    git init -q "$repo"
    cp "$REPO/.gitignore" "$repo/.gitignore"
    git -C "$repo" config user.email 'tester@example.invalid'
    git -C "$repo" config user.name 'Tester'

    printf 'hello\n' >"$repo/notes.txt"
    git -C "$repo" add .gitignore notes.txt
    status=0
    output=$(run_secret_scan "$home" "$repo" --staged) || status=$?
    [[ $status -eq 0 && -z $output ]] || fail "secret scan, clean" "exit status $status: $output"
    pass "secret scan, clean content passes"

    # Both spellings of the AWS secret key variable are caught.
    printf 'id=%s\ntoken=%s\n%s\nallowed=%s # secret-scan: allow\nexport AWS_SECRET_ACCESS_KEY=%s\naws_secret_access_key = %s\n' \
        "$aws" "$github" "$key" "$github" "$aws_secret" "$aws_secret" >"$repo/config.txt"
    mkdir -p "$repo/home/.aws"
    printf '[default]\n' >"$repo/home/.aws/credentials"
    printf 'path=%s/x\nemail=tester@example.invalid\n' "$home" >"$repo/personal.txt"
    git -C "$repo" add config.txt personal.txt
    git -C "$repo" add -f home/.aws/credentials
    status=0
    output=$(run_secret_scan "$home" "$repo" --staged) || status=$?
    [[ $status -eq 1 ]] || fail "secret scan, findings" "exit status $status: $output"
    for expected in 'config.txt:1: AWS access key ID' 'config.txt:2: GitHub token' \
        'config.txt:3: private key' 'config.txt:5: AWS secret access key' \
        'config.txt:6: AWS secret access key' 'home/.aws/credentials: ignored by .gitignore' \
        'personal.txt:1: home directory path' 'personal.txt:2: Git user email'; do
        [[ $output == *"$expected"* ]] || fail "secret scan, findings" "missing '$expected' in: $output"
    done
    [[ $output != *'config.txt:4:'* ]] || fail "secret scan, findings" "the allow marker was ignored: $output"
    [[ $output != *"$aws"* && $output != *"$github"* && $output != *"$aws_secret"* ]] ||
        fail "secret scan, findings" "the output prints a secret"
    pass "secret scan blocks secrets, ignored files, and personal details unprinted"

    git -C "$repo" commit -q -m test
    status=0
    output=$(run_secret_scan "$home" "$repo" --all) || status=$?
    [[ $status -eq 1 && $output == *'config.txt:1: AWS access key ID'* ]] ||
        fail "secret scan, --all" "exit status $status: $output"
    pass "secret scan --all checks committed files"

    printf 'save-exact=true\n' >"$repo/home/.npmrc"
    git -C "$repo" add -f home/.npmrc
    output=$(run_secret_scan "$home" "$repo" --staged) || true
    [[ $output == *'home/.npmrc: ignored by'* ]] || fail "secret scan, exception" "not blocked: $output"
    printf '!home/.npmrc\n' >>"$repo/.gitignore"
    git -C "$repo" add .gitignore
    status=0
    output=$(run_secret_scan "$home" "$repo" --staged) || status=$?
    [[ $status -eq 0 ]] || fail "secret scan, exception" "exit status $status: $output"
    pass "secret scan accepts a file with a !exception in .gitignore"
}

# run_hook HOME REPO [VAR=value...] prints the output of .githooks/pre-commit run in REPO with HOME, HOME/bin first on
# PATH, and the variables, ignoring the real global Git config, and returns its status.
run_hook() {
    (cd "$2" && env -i HOME="$1" PATH="$1/bin:$PATH" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
        "${@:3}" "$BASH" .githooks/pre-commit 2>&1)
}

# .githooks/pre-commit checks the staged content, not the working tree: it passes clean files; keeps zsh files, by name
# or by shebang, from bash -n and ShellCheck; blocks a secret, a Bash syntax error (also in a file found only by its
# shebang), and a zsh syntax error when zsh is installed; and blocks ShellCheck warnings when ShellCheck is installed.
# It runs pre-commit, a stub here, with that file's ShellCheck hook added to SKIP, blocks the commit when pre-commit
# fails, and skips it when it is not installed.
check_pre_commit_hook() {
    local home repo output status token expected zsh_only
    if ! command -v git >/dev/null; then
        skip "pre-commit hook" "git is not installed"
        return
    fi
    home=$(new_home)
    repo="$home/repo"
    token="ghp_""$(printf 'c%.0s' {1..36})"
    # Valid zsh that bash -n and ShellCheck both reject.
    zsh_only='for word (a b) print -r -- ok'
    git init -q "$repo"
    mkdir -p "$repo/.githooks" "$repo/scripts" "$repo/tools" "$repo/home/.zshrc.d"
    cp "$REPO/.githooks/pre-commit" "$repo/.githooks/pre-commit"
    cp "$REPO/scripts/check-secrets.sh" "$repo/scripts/check-secrets.sh"
    cp "$REPO/.gitignore" "$repo/.gitignore"
    # The stub pre-commit records how it was run, and fails when STUB_STATUS says.
    mkdir -p "$home/bin"
    cat >"$home/bin/pre-commit" <<'SCRIPT'
#!/usr/bin/env bash
printf '%s SKIP=%s\n' "$*" "${SKIP-}" >"$HOME/pre-commit.log"
exit "${STUB_STATUS:-0}"
SCRIPT
    chmod +x "$home/bin/pre-commit"

    cat >"$repo/tools/run" <<'SCRIPT'
#!/usr/bin/env bash
printf '%s\n' "$1"
SCRIPT
    cp "$repo/tools/run" "$repo/tool.sh"
    printf '%s\n' "$zsh_only" >"$repo/home/.zshrc.d/ok.zsh"
    printf '#!/bin/zsh\n%s\n' "$zsh_only" >"$repo/tools/zrun"
    git -C "$repo" add tools/run tool.sh tools/zrun home/.zshrc.d/ok.zsh
    printf 'if then\n' >>"$repo/tool.sh"
    status=0
    output=$(run_hook "$home" "$repo") || status=$?
    [[ $status -eq 0 ]] || fail "pre-commit, clean staged content" "exit status $status: $output"
    pass "pre-commit passes clean staged content and keeps zsh files from bash -n and ShellCheck"

    printf 'if then\n' >>"$repo/tools/run"
    printf 'if then\n' >>"$repo/home/.zshrc.d/ok.zsh"
    printf 'token=%s\n' "$token" >"$repo/leak.txt"
    git -C "$repo" add tools/run home/.zshrc.d/ok.zsh leak.txt
    # The failures the hook names, in its order; ShellCheck also rejects the syntax error when it is installed.
    expected='failed: secret scan, bash -n'
    if command -v shellcheck >/dev/null; then
        expected="$expected, shellcheck"
    fi
    if command -v zsh >/dev/null; then
        expected="$expected, zsh -n"
    fi
    status=0
    output=$(run_hook "$home" "$repo") || status=$?
    [[ $status -eq 1 && $output == *'tools/run'* && $output == *"$expected" ]] ||
        fail "pre-commit, secret and syntax errors" "exit status $status: $output"
    [[ $output != *'ok.zsh: line'* ]] || fail "pre-commit, secret and syntax errors" "bash -n ran on a zsh file: $output"
    [[ $output != *"$token"* ]] || fail "pre-commit, secret and syntax errors" "the output prints a secret"
    if command -v zsh >/dev/null; then
        [[ $output == *'ok.zsh'* ]] || fail "pre-commit, zsh -n" "the zsh file is not named: $output"
        pass "pre-commit blocks a secret, a Bash syntax error in a file found by its shebang, and a zsh syntax error"
    else
        [[ $output == *'zsh is not installed'* ]] || fail "pre-commit, zsh -n" "no skip notice: $output"
        pass "pre-commit blocks a secret and a Bash syntax error in a file found by its shebang"
        skip "pre-commit, zsh -n" "zsh is not installed"
    fi

    if command -v shellcheck >/dev/null; then
        # Empty the index without touching the working tree, so only these are staged.
        git -C "$repo" read-tree --empty
        cat >"$repo/warn.sh" <<'SCRIPT'
#!/usr/bin/env bash
echo $1
SCRIPT
        printf '%s\n' "$zsh_only" >"$repo/home/.zshrc.d/ok.zsh"
        git -C "$repo" add warn.sh home/.zshrc.d/ok.zsh
        status=0
        output=$(run_hook "$home" "$repo") || status=$?
        [[ $status -eq 1 && $output == *'warn.sh'* && $output == *SC2086* && $output == *'failed: shellcheck' ]] ||
            fail "pre-commit, shellcheck" "exit status $status: $output"
        [[ $output != *'ok.zsh'* ]] || fail "pre-commit, shellcheck" "ShellCheck ran on a zsh file: $output"
        pass "pre-commit blocks ShellCheck warnings and never gives ShellCheck a zsh file"
    else
        skip "pre-commit, shellcheck" "shellcheck is not installed"
    fi

    git -C "$repo" read-tree --empty
    printf 'notes\n' >"$repo/notes.txt"
    git -C "$repo" add notes.txt
    status=0
    output=$(run_hook "$home" "$repo" SKIP=check-yaml) || status=$?
    [[ $status -eq 0 && $(<"$home/pre-commit.log") == 'run --hook-stage pre-commit SKIP=shellcheck,check-yaml' ]] ||
        fail "pre-commit, pre-commit run" "exit status $status: $output; ran: $(<"$home/pre-commit.log")"
    status=0
    output=$(run_hook "$home" "$repo" STUB_STATUS=1) || status=$?
    [[ $status -eq 1 && $output == *'failed: pre-commit run'* ]] ||
        fail "pre-commit, pre-commit run" "exit status $status: $output"
    pass "pre-commit runs pre-commit without its ShellCheck hook, and blocks when it fails"

    rm "$home/bin/pre-commit"
    if ! command -v pre-commit >/dev/null; then
        status=0
        output=$(run_hook "$home" "$repo") || status=$?
        [[ $status -eq 0 && $output == *'pre-commit is not installed'* ]] ||
            fail "pre-commit, no pre-commit" "exit status $status: $output"
        pass "pre-commit skips pre-commit when it is not installed"
    else
        skip "pre-commit, no pre-commit" "pre-commit is installed"
    fi
}

# run_helper HOME PATHS HELPER [VAR=value...] [-- ARG...] prints the output of a helper run with HOME, the stub
# directories PATHS first on PATH, and LOG in HOME, and returns its status. The directory of this Bash stays on PATH, so
# the stubs and the installers they serve run with it.
run_helper() {
    local home=$1 paths=$2 helper=$3
    local -a vars=()
    shift 3
    while [[ $# -gt 0 && $1 != -- ]]; do
        vars+=("$1")
        shift
    done
    [[ ${1-} != -- ]] || shift
    env -i HOME="$home" PATH="$paths:${BASH%/*}:/usr/bin:/bin" LOG="$home/log" ${vars[@]+"${vars[@]}"} \
        "$BASH" "$HELPERS/$helper" "$@" 2>&1
}

# log_of HOME prints the stub log in HOME, or nothing when there is none.
log_of() {
    if [[ -f $1/log ]]; then
        cat -- "$1/log"
    fi
}

# system_brew succeeds when Homebrew is installed in a default prefix, which the helpers find even when it is not on
# PATH.
system_brew() {
    [[ -x /opt/homebrew/bin/brew || -x /usr/local/bin/brew ]]
}

# make_stubs DIR writes the stub commands and fake downloads into DIR: curl (any download, when --disable comes first),
# brew (installs a fake oh-my-posh), uname (reports an Apple silicon Mac, in DIR/mac), and fake installers that log
# their arguments. Nothing is downloaded or installed.
make_stubs() {
    local dir=$1
    mkdir -p "$dir/curl" "$dir/brew" "$dir/mac" "$dir/files/pkg"
    cat >"$dir/curl/curl" <<'STUB'
#!/usr/bin/env bash
# Logs the URL to ~/curl.log and copies $CURL_SOURCE (or, for a .tar.gz URL, $CURL_TARBALL, or the file named like the
# URL's last part in $CURL_FILES) to the --output file, or fails like `curl --fail` on a 404 when that is unset or
# CURL_FAIL is set. It refuses a call whose first option is not --disable, which keeps ~/.curlrc from changing how a
# helper downloads, or without --retry 3, which keeps a short network problem from stopping an install.
out='' url='' source=''
if [[ ${1-} != --disable ]]; then
    echo 'stub curl: --disable must be the first option' >&2
    exit 2
fi
if [[ " $* " != *' --retry 3 '* ]]; then
    echo 'stub curl: --retry 3 is missing' >&2
    exit 2
fi
while [[ $# -gt 0 ]]; do
    case $1 in
        --output) out=$2; shift ;;
        https://*) url=$1 ;;
    esac
    shift
done
printf '%s\n' "$url" >>"$HOME/curl.log"
source=${CURL_SOURCE-}
if [[ $url == *.tar.gz ]]; then source=${CURL_TARBALL-}; fi
if [[ -n ${CURL_FILES-} && -f $CURL_FILES/${url##*/} ]]; then source=$CURL_FILES/${url##*/}; fi
if [[ -n ${CURL_FAIL-} || -z $source ]]; then
    echo 'curl: (22) The requested URL returned error: 404' >&2
    exit 22
fi
cp "$source" "$out"
STUB
    cat >"$dir/brew/brew" <<'STUB'
#!/usr/bin/env bash
# Logs its arguments; --prefix prints $BREW_PREFIX. Installing the VS Code cask puts a fake code there that prints a
# version, unless NO_CODE is set; any other install puts a fake oh-my-posh there that logs its arguments.
printf 'brew %s\n' "$*" >>"$LOG"
case $* in
    --prefix) printf '%s\n' "$BREW_PREFIX" ;;
    'install --cask visual-studio-code')
        if [[ -z ${NO_CODE-} ]]; then
            mkdir -p "$BREW_PREFIX/bin"
            printf '#!/usr/bin/env bash\necho 1.0.0\n' >"$BREW_PREFIX/bin/code"
            chmod +x "$BREW_PREFIX/bin/code"
        fi
        ;;
    install*)
        mkdir -p "$BREW_PREFIX/bin"
        printf '#!/usr/bin/env bash\nprintf "oh-my-posh %%s\\n" "$*" >>"$LOG"\n' >"$BREW_PREFIX/bin/oh-my-posh"
        chmod +x "$BREW_PREFIX/bin/oh-my-posh"
        ;;
esac
STUB
    cat >"$dir/mac/uname" <<'STUB'
#!/usr/bin/env bash
case ${1-} in
    -m) echo "${UNAME_M:-arm64}" ;;
    *) echo Darwin ;;
esac
STUB
    cat >"$dir/files/homebrew-installer.sh" <<'STUB'
#!/usr/bin/env bash
printf 'homebrew-install\n' >>"$LOG"
STUB
    cat >"$dir/files/dotnet-installer.sh" <<'STUB'
#!/usr/bin/env bash
printf 'dotnet-install %s\n' "$*" >>"$LOG"
STUB
    printf '<html>not a script</html>\n' >"$dir/files/error-page.html"
    printf '#!/bin/sh\n' >"$dir/files/pkg/dotnet-core-uninstall"
    chmod +x "$dir/curl/curl" "$dir/brew/brew" "$dir/mac/uname" "$dir/files/pkg/dotnet-core-uninstall"
    (cd "$dir/files/pkg" && tar -czf ../uninstall.tar.gz ./dotnet-core-uninstall)
}

# The Homebrew helpers find brew before it is on PATH, do nothing when Homebrew is installed, and otherwise download the
# installer to a file, check it, and stop on a failed download before running anything.
check_homebrew_helpers() {
    local stubs home status output dir
    stubs="$TEST_ROOT/stubs"

    home=$(new_home)
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/brew" install-homebrew.sh) || status=$?
    [[ $status -eq 0 && $output == "Homebrew is already installed: $stubs/brew/brew" && -z $(log_of "$home") ]] ||
        fail "install-homebrew.sh, installed" "exit status $status: $output; log: $(log_of "$home")"
    pass "install-homebrew.sh does nothing when brew is installed"

    if system_brew; then
        skip "install-homebrew.sh, install" "Homebrew is installed on this machine"
    else
        home=$(new_home)
        status=0
        output=$(run_helper "$home" "$stubs/curl" install-homebrew.sh \
            CURL_SOURCE="$stubs/files/homebrew-installer.sh") || status=$?
        [[ $status -eq 0 && $(log_of "$home") == homebrew-install && $output == *'already runs brew shellenv'* ]] ||
            fail "install-homebrew.sh, install" "exit status $status: $output; log: $(log_of "$home")"
        pass "install-homebrew.sh downloads the installer to a file and runs it"

        home=$(new_home)
        status=0
        output=$(run_helper "$home" "$stubs/curl" install-homebrew.sh CURL_FAIL=1) || status=$?
        [[ $status -ne 0 && $output == *'could not download'* && -z $(log_of "$home") ]] ||
            fail "install-homebrew.sh, failed download" "exit status $status: $output"
        pass "install-homebrew.sh stops on a failed download without running anything"
    fi

    home=$(new_home)
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/brew" install-oh-my-posh.sh BREW_PREFIX="$home/brew") ||
        status=$?
    [[ $status -eq 0 && $(log_of "$home") == "brew install jandedobbeleer/oh-my-posh/oh-my-posh"$'\n'"brew --prefix"$'\n'"oh-my-posh enable reload" ]] ||
        fail "install-oh-my-posh.sh" "exit status $status: $output; log: $(log_of "$home")"
    pass "install-oh-my-posh.sh installs with brew and enables reload once"

    # install-vscode.sh installs the cask and checks code, does nothing when code is on PATH, uses the code of an app
    # installed some other way, and stops when code is missing afterward, when there is no Homebrew, or on extra
    # arguments.
    home=$(new_home)
    status=0
    output=$(run_helper "$home" "$stubs/brew" install-vscode.sh BREW_PREFIX="$home/brew" \
        INSTALL_VSCODE_ROOT="$home/root" -- --no-extensions) || status=$?
    [[ $status -eq 0 && $output == "Installed VS Code: $home/brew/bin/code" &&
        $(log_of "$home") == "brew --prefix"$'\n'"brew install --cask visual-studio-code"$'\n'"brew --prefix" ]] ||
        fail "install-vscode.sh" "exit status $status: $output; log: $(log_of "$home")"
    home=$(new_home)
    mkdir -p "$home/bin"
    printf '#!/usr/bin/env bash\necho 1.0.0\n' >"$home/bin/code"
    chmod +x "$home/bin/code"
    status=0
    output=$(run_helper "$home" "$home/bin:$stubs/brew" install-vscode.sh INSTALL_VSCODE_ROOT="$home/root" -- --no-extensions) ||
        status=$?
    [[ $status -eq 0 && $output == *'already installed'* && -z $(log_of "$home") ]] ||
        fail "install-vscode.sh, on PATH" "exit status $status: $output"
    for dir in root/Applications Applications; do
        home=$(new_home)
        mkdir -p "$home/$dir/Visual Studio Code.app/Contents/Resources/app/bin"
        printf '#!/usr/bin/env bash\necho 1.0.0\n' >"$home/$dir/Visual Studio Code.app/Contents/Resources/app/bin/code"
        chmod +x "$home/$dir/Visual Studio Code.app/Contents/Resources/app/bin/code"
        status=0
        output=$(run_helper "$home" "$stubs/brew" install-vscode.sh INSTALL_VSCODE_ROOT="$home/root" -- --no-extensions) || status=$?
        [[ $status -eq 0 && $output == *"$home/$dir/Visual Studio Code.app"* && -z $(log_of "$home") ]] ||
            fail "install-vscode.sh, app in $dir" "exit status $status: $output"
    done
    pass "install-vscode.sh installs the cask and checks code, or uses the code already there"

    home=$(new_home)
    status=0
    output=$(run_helper "$home" "$stubs/brew" install-vscode.sh BREW_PREFIX="$home/brew" NO_CODE=1 \
        INSTALL_VSCODE_ROOT="$home/root" -- --no-extensions) || status=$?
    [[ $status -eq 1 && $output == *'not available after the install'* ]] ||
        fail "install-vscode.sh, no code afterward" "exit status $status: $output"
    status=0
    output=$(run_helper "$home" "$stubs/brew" install-vscode.sh INSTALL_VSCODE_ROOT="$home/root" -- --bogus) ||
        status=$?
    [[ $status -eq 2 ]] || fail "install-vscode.sh, usage" "exit status $status: $output"
    if system_brew; then
        skip "install-vscode.sh, no Homebrew" "Homebrew is installed in a default prefix"
    else
        home=$(new_home)
        status=0
        output=$(run_helper "$home" "$stubs/curl" install-vscode.sh INSTALL_VSCODE_ROOT="$home/root" -- --no-extensions) || status=$?
        [[ $status -eq 1 && $output == *'Homebrew is not installed'* ]] ||
            fail "install-vscode.sh, no Homebrew" "exit status $status: $output"
    fi
    pass "install-vscode.sh stops when code is missing afterward, without Homebrew, or on extra arguments"

    home=$(new_home)
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/brew" brew-bundle.sh -- --no-upgrade) || status=$?
    [[ $status -ne 0 && $output == *'.Brewfile is missing'* && -z $(log_of "$home") ]] ||
        fail "brew-bundle.sh, no Brewfile" "exit status $status: $output"
    : >"$home/.Brewfile"
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/brew" brew-bundle.sh -- --no-upgrade) || status=$?
    [[ $status -eq 0 && $(log_of "$home") == "brew bundle --file=$home/.Brewfile --no-upgrade" ]] ||
        fail "brew-bundle.sh" "exit status $status: $output; log: $(log_of "$home")"
    pass "brew-bundle.sh runs brew bundle on ~/.Brewfile with options passed through"
}

# install-dotnet.sh downloads to a file, refuses a download that is not a script, installs into ~/.dotnet or a directory
# given with -i or --install-dir (never adding a second one), and installs dotnet-core-uninstall beside the SDK on a
# Mac, reporting but surviving a failed tool download. It turns its optional first argument into --channel or --version,
# and rejects an unknown one, or one given with --channel or --version, before downloading.
check_dotnet_helper() {
    local stubs home status output dir option pair
    stubs="$TEST_ROOT/stubs"

    home=$(new_home)
    status=0
    output=$(run_helper "$home" "$stubs/curl" install-dotnet.sh CURL_SOURCE="$stubs/files/error-page.html") ||
        status=$?
    [[ $status -ne 0 && $output == *'is not a script'* && -z $(log_of "$home") && ! -e $home/.dotnet ]] ||
        fail "install-dotnet.sh, not a script" "exit status $status: $output"
    pass "install-dotnet.sh refuses a download that is not a script"

    home=$(new_home)
    status=0
    output=$(run_helper "$home" "$stubs/curl" install-dotnet.sh CURL_SOURCE="$stubs/files/dotnet-installer.sh") ||
        status=$?
    [[ $status -eq 0 && $(log_of "$home") == "dotnet-install --install-dir $home/.dotnet" &&
        -x $home/.dotnet/dotnet-install.sh && $output == *'skipped dotnet-core-uninstall'* ]] ||
        fail "install-dotnet.sh" "exit status $status: $output; log: $(log_of "$home")"
    pass "install-dotnet.sh installs into ~/.dotnet"

    for option in --install-dir -i; do
        home=$(new_home)
        dir="$home/custom dir"
        status=0
        output=$(run_helper "$home" "$stubs/curl" install-dotnet.sh CURL_SOURCE="$stubs/files/dotnet-installer.sh" \
            -- "$option" "$dir" --channel 9.0) || status=$?
        [[ $status -eq 0 && $(log_of "$home") == "dotnet-install $option $dir --channel 9.0" &&
            -x $dir/dotnet-install.sh && ! -e $home/.dotnet ]] ||
            fail "install-dotnet.sh, $option" "exit status $status: $output; log: $(log_of "$home")"
        pass "install-dotnet.sh honors $option without adding another"
    done

    home=$(new_home)
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-dotnet.sh \
        CURL_SOURCE="$stubs/files/dotnet-installer.sh" CURL_TARBALL="$stubs/files/uninstall.tar.gz") ||
        status=$?
    [[ $status -eq 0 && -x $home/.dotnet/dotnet-core-uninstall && $output == *'Installed dotnet-core-uninstall'* ]] ||
        fail "install-dotnet.sh, uninstall tool" "exit status $status: $output"
    home=$(new_home)
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-dotnet.sh \
        CURL_SOURCE="$stubs/files/dotnet-installer.sh") || status=$?
    [[ $status -eq 0 && -x $home/.dotnet/dotnet-install.sh && $output == *'could not download'* ]] ||
        fail "install-dotnet.sh, uninstall tool download fails" "exit status $status: $output"
    pass "install-dotnet.sh installs dotnet-core-uninstall on a Mac and survives a failed tool download"

    # Each pair is a first argument and the options it becomes.
    for pair in 'lts|--channel lts' '10|--channel 10.0' '10.0|--channel 10.0' '10.0.1xx|--channel 10.0.1xx' \
        '10.0.100|--version 10.0.100' '10.0.100-rc.2.25502.107|--version 10.0.100-rc.2.25502.107'; do
        home=$(new_home)
        status=0
        output=$(run_helper "$home" "$stubs/curl" install-dotnet.sh CURL_SOURCE="$stubs/files/dotnet-installer.sh" \
            -- "${pair%%|*}" --dry-run) || status=$?
        [[ $status -eq 0 && $(log_of "$home") == "dotnet-install --install-dir $home/.dotnet ${pair#*|} --dry-run" ]] ||
            fail "install-dotnet.sh ${pair%%|*}" "exit status $status: $output; log: $(log_of "$home")"
    done
    pass "install-dotnet.sh turns a release into --channel and a version into --version"

    home=$(new_home)
    for pair in '10.0.x|10.0.x is not a release or version' '10.0 --version 10.0.100|give 10.0 or --version, not both'; do
        status=0
        # shellcheck disable=SC2086 # the arguments are split on purpose
        output=$(run_helper "$home" "$stubs/curl" install-dotnet.sh CURL_SOURCE="$stubs/files/dotnet-installer.sh" \
            -- ${pair%%|*}) || status=$?
        [[ $status -eq 2 && $output == *"${pair#*|}"* && -z $(log_of "$home") ]] ||
            fail "install-dotnet.sh ${pair%%|*}" "exit status $status: $output"
    done
    pass "install-dotnet.sh rejects an unknown release, or one with --channel or --version, before downloading"
}

# go_archive DIR VERSION writes DIR/VERSION.darwin-arm64.tar.gz, a fake toolchain whose go prints VERSION for `go env
# GOVERSION`, and prints its SHA-256.
go_archive() {
    local dir=$1 version=$2 sum
    rm -rf "$dir/tree"
    mkdir -p "$dir/tree/go/bin"
    printf '%s\ntime 2026-01-01T00:00:00Z\n' "$version" >"$dir/tree/go/VERSION"
    printf '#!/usr/bin/env bash\nif [[ $* == "env GOVERSION" ]]; then echo %s; fi\n' "$version" >"$dir/tree/go/bin/go"
    printf '#!/usr/bin/env bash\n' >"$dir/tree/go/bin/gofmt"
    chmod +x "$dir/tree/go/bin/go" "$dir/tree/go/bin/gofmt"
    tar -czf "$dir/$version.darwin-arm64.tar.gz" -C "$dir/tree" go
    if command -v shasum >/dev/null; then
        sum=$(shasum -a 256 <"$dir/$version.darwin-arm64.tar.gz")
    else
        sum=$(sha256sum <"$dir/$version.darwin-arm64.tar.gz")
    fi
    printf '%s\n' "${sum%% *}"
}

# go_release VERSION SUM prints a release entry for go.dev's JSON list, with a source file and a darwin-arm64 archive,
# formatted as go.dev formats it.
go_release() {
    printf ' {\n  "version": "%s",\n  "stable": true,\n  "files": [\n' "$1"
    printf '   {\n    "filename": "%s.src.tar.gz",\n    "version": "%s",\n    "sha256": "%064d",\n    "kind": "source"\n   },\n' "$1" "$1" 0
    printf '   {\n    "filename": "%s.darwin-arm64.tar.gz",\n    "os": "darwin",\n    "arch": "arm64",\n    "version": "%s",\n    "sha256": "%s",\n    "kind": "archive"\n   }\n  ]\n }' "$1" "$1" "$2"
}

# install-go.sh installs the newest patch of the release one behind the latest, moves to a new patch, installs the
# latest with --latest or the version given (found in the full list), only when its SHA-256 matches go.dev's list, links
# go and gofmt into ~/.local/bin, and leaves a toolchain at that version alone. It changes nothing on a wrong checksum,
# a version the list lacks, or an install directory that is not a Go toolchain, leaves a go in ~/.local/bin that is not
# its link alone, and refuses a bad argument or an unknown CPU before downloading. It keeps a newer toolchain unless a
# version is named, reads versions with GOTOOLCHAIN=local, picks stable releases by number from a list in any order or
# layout, and changes nothing with --dry-run. The stub curl serves the list and the archives.
check_go_installer() {
    local stubs="$TEST_ROOT/stubs" files="$TEST_ROOT/go" home status output latest previous patched older
    mkdir -p "$files"
    latest=$(go_archive "$files" go1.27.3)
    previous=$(go_archive "$files" go1.26.10)
    patched=$(go_archive "$files" go1.26.11)
    older=$(go_archive "$files" go1.25.0)
    { printf '[\n'; go_release go1.27.3 "$latest"; printf ',\n'; go_release go1.26.10 "$previous"; printf ',\n'
        go_release go1.25.0 "$older"; printf '\n]\n'; } >"$files/releases.json"
    { printf '[\n'; go_release go1.27.3 "$latest"; printf ',\n'; go_release go1.26.11 "$patched"
        printf '\n]\n'; } >"$files/patched-releases.json"
    { printf '[\n'; go_release go1.27.3 "$latest"; printf ',\n'; go_release go1.26.10 "$(printf '%064d' 1)"
        printf '\n]\n'; } >"$files/bad-releases.json"

    home=$(new_home)
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh CURL_SOURCE="$files/releases.json" \
        CURL_FILES="$files") || status=$?
    if [[ $status -ne 0 || $output != *'Installed go1.26.10'* ]] ||
        [[ $(cat "$home/curl.log") != $'https://go.dev/dl/?mode=json\nhttps://go.dev/dl/go1.26.10.darwin-arm64.tar.gz' ]] ||
        [[ $(head -n 1 "$home/.local/share/go/VERSION") != go1.26.10 ]] ||
        [[ $(readlink "$home/.local/bin/go") != "$home/.local/share/go/bin/go" ]] ||
        [[ $(readlink "$home/.local/bin/gofmt") != "$home/.local/share/go/bin/gofmt" ]]; then
        fail "install-go.sh" "exit status $status: $output"
    fi
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh CURL_SOURCE="$files/releases.json" \
        CURL_FILES="$files") || status=$?
    [[ $status -eq 0 && $output == *'already installed'* && $(grep -c 'tar.gz' "$home/curl.log") -eq 1 ]] ||
        fail "install-go.sh, up to date" "exit status $status: $output"
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh CURL_SOURCE="$files/patched-releases.json" \
        CURL_FILES="$files") || status=$?
    [[ $status -eq 0 && $(head -n 1 "$home/.local/share/go/VERSION") == go1.26.11 && $(ls -A "$home/.local/share") == go ]] ||
        fail "install-go.sh, new patch" "exit status $status: $output"
    pass "install-go.sh installs the newest patch one release behind, links go and gofmt, keeps it, and moves to a new patch"

    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh CURL_SOURCE="$files/releases.json" \
        CURL_FILES="$files" -- --latest) || status=$?
    [[ $status -eq 0 && $(head -n 1 "$home/.local/share/go/VERSION") == go1.27.3 ]] ||
        fail "install-go.sh --latest" "exit status $status: $output"
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh CURL_SOURCE="$files/releases.json" \
        CURL_FILES="$files" -- 1.25.0) || status=$?
    [[ $status -eq 0 && $(head -n 1 "$home/.local/share/go/VERSION") == go1.25.0 &&
        $(tail -n 2 "$home/curl.log") == $'https://go.dev/dl/?mode=json&include=all\nhttps://go.dev/dl/go1.25.0.darwin-arm64.tar.gz' ]] ||
        fail "install-go.sh 1.25.0" "exit status $status: $output"
    pass "install-go.sh installs the latest with --latest or the version given, replacing the old toolchain"

    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh CURL_SOURCE="$files/bad-releases.json" \
        CURL_FILES="$files") || status=$?
    [[ $status -eq 1 && $output == *'does not match its checksum'* && $(head -n 1 "$home/.local/share/go/VERSION") == go1.25.0 ]] ||
        fail "install-go.sh, wrong checksum" "exit status $status: $output"
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh CURL_SOURCE="$files/releases.json" \
        CURL_FILES="$files" -- 1.99.0) || status=$?
    [[ $status -eq 1 && $output == *'has no go1.99.0.darwin-arm64.tar.gz'* ]] ||
        fail "install-go.sh, missing version" "exit status $status: $output"
    home=$(new_home)
    mkdir -p "$home/mine"
    : >"$home/mine/notes"
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh CURL_SOURCE="$files/releases.json" \
        CURL_FILES="$files" GO_INSTALL_DIR="$home/mine") || status=$?
    [[ $status -eq 1 && $output == *'is not a Go toolchain'* && $(ls -A "$home/mine") == notes && ! -e $home/curl.log ]] ||
        fail "install-go.sh, not a toolchain" "exit status $status: $output"
    pass "install-go.sh changes nothing on a wrong checksum, a missing version, or a directory that is not Go"

    home=$(new_home)
    mkdir -p "$home/.local/bin"
    printf 'mine\n' >"$home/.local/bin/go"
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh CURL_SOURCE="$files/releases.json" \
        CURL_FILES="$files") || status=$?
    [[ $status -eq 0 && $output == *'left'*'/.local/bin/go alone'* && $(cat "$home/.local/bin/go") == mine &&
        -L $home/.local/bin/gofmt ]] || fail "install-go.sh, own go" "exit status $status: $output"
    home=$(new_home)
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh -- --newest) || status=$?
    [[ $status -eq 2 && ! -e $home/curl.log ]] || fail "install-go.sh, usage" "exit status $status: $output"
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh UNAME_M=ppc) || status=$?
    [[ $status -eq 1 && $output == *'no macOS build'* && ! -e $home/curl.log ]] ||
        fail "install-go.sh, unknown CPU" "exit status $status: $output"
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh -- --latest 1.25.0) || status=$?
    [[ $status -eq 2 && $output == *'not both'* && ! -e $home/curl.log ]] ||
        fail "install-go.sh --latest 1.25.0" "exit status $status: $output"
    pass "install-go.sh leaves its own go alone and refuses a bad argument or an unknown CPU before downloading"

    # A newer toolchain, as --latest installs, stays on a plain run.
    home=$(new_home)
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh CURL_SOURCE="$files/releases.json" \
        CURL_FILES="$files" -- --latest) || status=$?
    [[ $status -eq 0 && $(head -n 1 "$home/.local/share/go/VERSION") == go1.27.3 ]] ||
        fail "install-go.sh --latest, new home" "exit status $status: $output"
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh CURL_SOURCE="$files/releases.json" \
        CURL_FILES="$files") || status=$?
    [[ $status -eq 0 && $output == *'go1.27.3 in '*' is newer than go1.26.10; left alone'* &&
        $(head -n 1 "$home/.local/share/go/VERSION") == go1.27.3 && $(grep -c 'tar.gz' "$home/curl.log") -eq 1 ]] ||
        fail "install-go.sh, newer installed" "exit status $status: $output"
    pass "install-go.sh leaves a newer toolchain alone unless a version is named"

    # Versions are read with GOTOOLCHAIN=local: this go reports another version without it, as one switched by a go.mod
    # asking for a newer toolchain would.
    cat >"$home/.local/share/go/bin/go" <<'STUB'
#!/usr/bin/env bash
if [[ ${GOTOOLCHAIN-} == local ]]; then echo go1.27.3; else echo go1.99.0; fi
STUB
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh CURL_SOURCE="$files/releases.json" \
        CURL_FILES="$files" -- --latest) || status=$?
    [[ $status -eq 0 && $output == *'go1.27.3 is already installed'* ]] ||
        fail "install-go.sh, GOTOOLCHAIN" "exit status $status: $output"
    pass "install-go.sh reads versions with GOTOOLCHAIN=local, so a go.mod cannot switch the toolchain"

    # --dry-run changes nothing. Releases count by version number and only when stable, wherever they are in the list,
    # and the list may be on one line.
    home=$(new_home)
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh CURL_SOURCE="$files/releases.json" \
        CURL_FILES="$files" -- --dry-run) || status=$?
    [[ $status -eq 0 &&
        $output == "Would install go1.26.10 from https://go.dev/dl/go1.26.10.darwin-arm64.tar.gz into $home/.local/share/go." &&
        ! -e $home/.local && $(cat "$home/curl.log") == 'https://go.dev/dl/?mode=json' ]] ||
        fail "install-go.sh --dry-run" "exit status $status: $output"
    { printf '['; go_release go1.26.10 "$previous"; printf ','; go_release go1.28rc1 "$(printf '%064d' 2)"; printf ','
        go_release go1.27.3 "$latest"; printf ']'; } | tr -d '\n' >"$files/mixed-releases.json"
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh CURL_SOURCE="$files/mixed-releases.json" \
        CURL_FILES="$files" -- --dry-run) || status=$?
    [[ $status -eq 0 && $output == 'Would install go1.26.10 from '* ]] ||
        fail "install-go.sh --dry-run, an unordered list on one line" "exit status $status: $output"
    status=0
    output=$(run_helper "$home" "$stubs/curl:$stubs/mac" install-go.sh CURL_SOURCE="$files/mixed-releases.json" \
        CURL_FILES="$files" -- --latest --dry-run) || status=$?
    [[ $status -eq 0 && $output == 'Would install go1.27.3 from '* && ! -e $home/.local ]] ||
        fail "install-go.sh --latest --dry-run, an unordered list on one line" "exit status $status: $output"
    pass "install-go.sh --dry-run changes nothing, and picks stable releases by number from any order or layout"
}

# The install helpers run against stubs, so nothing is downloaded or installed.
check_install_helpers() {
    make_stubs "$TEST_ROOT/stubs"
    check_homebrew_helpers
    check_dotnet_helper
    check_go_installer
}

# run_init_local HOME [ARG...] prints the output of init-local.sh run with HOME in an empty environment holding only the
# core utilities, and returns its status.
run_init_local() {
    local home=$1
    shift
    env -i HOME="$home" PATH=/usr/bin:/bin "$BASH" "$HELPERS/init-local.sh" "$@" 2>&1
}

# init-local.sh creates ~/.zshrc.d/local.zsh, readable only by you and holding only comments, so it changes nothing
# until a line is uncommented. It passes zsh -n, and each example, uncommented, runs silently and keeps a single copy of
# its PATH entry however often the file runs. An existing file is left alone unless --force moves it to a backup first;
# a symlinked ~/.zshrc.d is never written through; --dry-run creates nothing, and an unknown argument is a usage error.
check_init_local() {
    local home other file output status examples
    local -a backups
    home=$(new_home)
    file="$home/.zshrc.d/local.zsh"
    status=0
    output=$(run_init_local "$home" --dry-run) || status=$?
    [[ $status -eq 0 && $output == "Would create $file." && ! -e $home/.zshrc.d ]] ||
        fail "init-local.sh --dry-run" "exit status $status: $output"
    status=0
    output=$(run_init_local "$home" --bogus) || status=$?
    [[ $status -eq 2 && ! -e $file ]] || fail "init-local.sh, usage" "exit status $status: $output"
    pass "init-local.sh --dry-run creates nothing, and a bad argument is a usage error"

    status=0
    output=$(run_init_local "$home") || status=$?
    [[ $status -eq 0 && -f $file && $(ls -l "$file") == '-rw-------'* ]] ||
        fail "init-local.sh, create" "exit status $status: $output; $(ls -l "$file" 2>&1)"
    if grep -q -v -E '^(#|$)' "$file"; then
        fail "init-local.sh, create" "the starter sets something: $(grep -v -E '^(#|$)' "$file")"
    fi
    output=$("$ZSH_BIN" -n "$file" 2>&1) || fail "init-local.sh, create" "zsh -n: $output"
    pass "init-local.sh creates ~/.zshrc.d/local.zsh with only comments, readable only by you"

    examples="$home/examples.zsh"
    sed -E 's/^# ((export |alias |zstyle |path=|[A-Z_]+=).*)$/\1/' "$file" >"$examples"
    grep -q -v -E '^(#|$)' "$examples" || fail "init-local.sh, examples" "nothing to uncomment"
    expect "init-local.sh examples run silently and keep one PATH copy" 1 "$home" -- "$examples" <<'ZSH'
typeset -U path
source "$1"
source "$1"
print -rn -- ${#${(M)path:#$HOME/opt/tool/bin}}
ZSH

    cp "$file" "$home/starter"
    printf 'OHMYPOSH_THEME=emodipt\n' >"$file"
    status=0
    output=$(run_init_local "$home") || status=$?
    [[ $status -eq 0 && $output == *'exists; leaving it unchanged'* && $(<"$file") == 'OHMYPOSH_THEME=emodipt' ]] ||
        fail "init-local.sh, existing file" "exit status $status: $output"
    status=0
    output=$(run_init_local "$home" --force) || status=$?
    backups=("$file".bak.*)
    if [[ $status -ne 0 || ${#backups[@]} -ne 1 || ! -f ${backups[0]} ]] ||
        [[ $(<"${backups[0]}") != 'OHMYPOSH_THEME=emodipt' ]] || ! cmp -s "$home/starter" "$file"; then
        fail "init-local.sh --force" "exit status $status: $output"
    fi
    other=$(new_home)
    mkdir "$other/target"
    ln -s "$other/target" "$other/.zshrc.d"
    status=0
    output=$(run_init_local "$other") || status=$?
    [[ $status -eq 1 && $output == *'is a symlink'* && -z $(ls -A "$other/target") ]] ||
        fail "init-local.sh, symlinked directory" "exit status $status: $output"
    pass "init-local.sh keeps an existing file unless --force backs it up, and never writes through a symlink"
}

# run_init_gitconfig HOME TOOLS [ARG...] prints the output of init-gitconfig.sh run with HOME in an empty environment
# whose PATH holds only the stub directories TOOLS and the core utilities it needs, so the gpg, gh, and glab installed
# here never change the result, and returns its status.
run_init_gitconfig() {
    local home=$1 tools=$2
    shift 2
    env -i HOME="$home" PATH="$tools:$TEST_ROOT/gitconfig/core" \
        "$BASH" "$HELPERS/init-gitconfig.sh" "$@" 2>&1
}

# init-gitconfig.sh creates a starter ~/.gitconfig, after which `git config --global` writes there instead of the linked
# ~/.config/git/config. The starter sets nothing on a machine without a usable gpg secret key, gh, or glab, and turns
# each on when it is ready, naming a tool by its path unless the path needs quoting; gpg is never run without a GnuPG
# home. An existing ~/.gitconfig or a symlink in its place is left unchanged unless --force moves it to an unused backup
# name first. --dry-run changes nothing, and an unknown argument is a usage error. Stubs stand in for gpg (listing the
# keys in HOME/keys), gh, glab, and date (fixing the backup name).
check_init_gitconfig() {
    local home other output status git dir cmd tools none spaced fixed expected backup
    if ! command -v git >/dev/null; then
        skip "init-gitconfig.sh" "git is not installed"
        return
    fi
    git=$(command -v git)
    dir="$TEST_ROOT/gitconfig"
    tools="$dir/tools"
    none="$dir/none"
    spaced="$dir/spaced tools"
    fixed="$dir/fixed-date"
    mkdir -p "$dir/core" "$tools" "$none" "$spaced" "$fixed"
    for cmd in awk bash cat date mv; do
        ln -s "$(command -v "$cmd")" "$dir/core/$cmd"
    done
    cat >"$tools/gpg" <<'STUB'
#!/usr/bin/env bash
printf 'gpg %s\n' "$*" >>"$HOME/gpg.log"
cat "$HOME/keys" 2>/dev/null || true
STUB
    printf '#!/usr/bin/env bash\n' >"$tools/gh"
    cp "$tools/gh" "$tools/glab"
    cp "$tools/gh" "$spaced/gh"
    printf '#!/usr/bin/env bash\nprintf "20260102-030405\\n"\n' >"$fixed/date"
    chmod +x "$tools/gpg" "$tools/gh" "$tools/glab" "$spaced/gh" "$fixed/date"

    home=$(new_home)
    mkdir -p "$home/.config/git"
    cp "$REPO/home/.config/git/config" "$home/.config/git/config"
    expected="Would create $home/.gitconfig with:
  commit signing: off until gpg has a secret key
  github.com and gist.github.com credentials: off; gh is not installed
  gitlab.com credentials: off; glab is not installed"
    status=0
    output=$(run_init_gitconfig "$home" "$none" --dry-run) || status=$?
    [[ $status -eq 0 && $output == "$expected" && ! -e $home/.gitconfig ]] ||
        fail "init-gitconfig.sh --dry-run" "exit status $status: $output"
    status=0
    output=$(run_init_gitconfig "$home" "$none" --bogus) || status=$?
    [[ $status -eq 2 && ! -e $home/.gitconfig ]] || fail "init-gitconfig.sh, usage" "exit status $status: $output"
    pass "init-gitconfig.sh --dry-run creates nothing, and a bad argument is a usage error"

    status=0
    output=$(run_init_gitconfig "$home" "$none") || status=$?
    [[ $status -eq 0 && -f $home/.gitconfig && ! -L $home/.gitconfig ]] ||
        fail "init-gitconfig.sh, create" "exit status $status: $output"
    output=$("$git" config --file "$home/.gitconfig" --list 2>&1) ||
        fail "init-gitconfig.sh, create" "Git cannot read the starter file: $output"
    [[ -z $output ]] || fail "init-gitconfig.sh, create" "the starter file sets: $output"
    env -i HOME="$home" PATH="${git%/*}" GIT_CONFIG_NOSYSTEM=1 "$git" config --global user.name Tester
    if [[ $("$git" config --file "$home/.gitconfig" user.name) != Tester ]] ||
        ! cmp -s "$REPO/home/.config/git/config" "$home/.config/git/config"; then
        fail "init-gitconfig.sh, create" "git config --global did not write to ~/.gitconfig"
    fi
    pass "init-gitconfig.sh creates a starter ~/.gitconfig, setting nothing without gpg keys, gh, or glab, that git config --global writes to"

    other=$(new_home)
    mkdir "$other/.gnupg"
    printf 'sec:u:255:22:0123456789ABCDEF:1700000000:::u:::scESC:::+:::23::0:\n' >"$other/keys"
    expected="commit.gpgsign=true
gpg.program=$tools/gpg
credential.https://github.com.helper=
credential.https://github.com.helper=!$tools/gh auth git-credential
credential.https://gist.github.com.helper=
credential.https://gist.github.com.helper=!$tools/gh auth git-credential
credential.https://gitlab.com.helper=
credential.https://gitlab.com.helper=!$tools/glab auth git-credential"
    status=0
    output=$(run_init_gitconfig "$other" "$tools") || status=$?
    [[ $status -eq 0 && $("$git" config --file "$other/.gitconfig" --list 2>&1) == "$expected" ]] ||
        fail "init-gitconfig.sh, ready tools" "exit status $status: $output; file: $(cat "$other/.gitconfig")"
    pass "init-gitconfig.sh turns on signing with a secret key, and gh and glab credentials when installed"

    other=$(new_home)
    mkdir "$other/.gnupg"
    printf 'sec:e:255:22:0123456789ABCDEF:1600000000:1650000000::u:::scESC:::+:::23::0:\n' >"$other/keys"
    expected="credential.https://github.com.helper=
credential.https://github.com.helper=!gh auth git-credential
credential.https://gist.github.com.helper=
credential.https://gist.github.com.helper=!gh auth git-credential
credential.https://gitlab.com.helper=
credential.https://gitlab.com.helper=!$tools/glab auth git-credential"
    status=0
    output=$(run_init_gitconfig "$other" "$spaced:$tools") || status=$?
    [[ $status -eq 0 && $("$git" config --file "$other/.gitconfig" --list 2>&1) == "$expected" ]] ||
        fail "init-gitconfig.sh, expired key" "exit status $status: $output; file: $(cat "$other/.gitconfig")"
    other=$(new_home)
    status=0
    output=$(run_init_gitconfig "$other" "$tools" --dry-run) || status=$?
    [[ $status -eq 0 && $output == *'commit signing: off'* && ! -e $other/gpg.log ]] ||
        fail "init-gitconfig.sh, no GnuPG home" "exit status $status: $output"
    pass "init-gitconfig.sh skips an expired key, runs no gpg without a GnuPG home, and names a tool whose path needs quoting"

    cp "$home/.gitconfig" "$home/before"
    status=0
    output=$(run_init_gitconfig "$home" "$tools") || status=$?
    if [[ $status -ne 0 || $output != *'exists; leaving it unchanged'* ]] || ! cmp -s "$home/before" "$home/.gitconfig"; then
        fail "init-gitconfig.sh, existing file" "exit status $status: $output"
    fi
    other=$(new_home)
    ln -s "$other/missing" "$other/.gitconfig"
    status=0
    output=$(run_init_gitconfig "$other" "$tools") || status=$?
    [[ $status -eq 0 && -L $other/.gitconfig && ! -e $other/missing ]] ||
        fail "init-gitconfig.sh, symlink" "exit status $status: $output"
    pass "init-gitconfig.sh leaves an existing ~/.gitconfig or a symlink unchanged"

    backup="$home/.gitconfig.bak.20260102-030405"
    status=0
    output=$(run_init_gitconfig "$home" "$fixed" --dry-run --force) || status=$?
    if [[ $status -ne 0 || $output != "Would move $home/.gitconfig to $backup."* || -e $backup ]] ||
        ! cmp -s "$home/before" "$home/.gitconfig"; then
        fail "init-gitconfig.sh --dry-run --force" "exit status $status: $output"
    fi
    : >"$backup"
    status=0
    output=$(run_init_gitconfig "$home" "$fixed" --force) || status=$?
    if [[ $status -ne 0 || ! -f $home/.gitconfig || -n $("$git" config --file "$home/.gitconfig" --list 2>&1) ]] ||
        ! cmp -s "$home/before" "$backup.1"; then
        fail "init-gitconfig.sh --force" "exit status $status: $output"
    fi
    other=$(new_home)
    printf '[user]\n\tname = Linked\n' >"$other/target"
    ln -s "$other/target" "$other/.gitconfig"
    status=0
    output=$(run_init_gitconfig "$other" "$fixed" --force) || status=$?
    [[ $status -eq 0 && -L $other/.gitconfig.bak.20260102-030405 && -f $other/.gitconfig && ! -L $other/.gitconfig &&
        $(cat "$other/target") == *'name = Linked' ]] ||
        fail "init-gitconfig.sh --force, symlink" "exit status $status: $output"
    pass "init-gitconfig.sh --force moves the old file or symlink to an unused backup name, then writes a fresh starter"
}

# oh-my-posh.zsh resolves OHMYPOSH_THEME: bubblesextra by default, a bare name from ~/.config/oh-my-posh/themes, or a
# path used as is; a missing theme leaves the plain prompt without running oh-my-posh. A value set in
# ~/.zshrc.d/local.zsh applies, because .zshrc's loop sources local.zsh before oh-my-posh.zsh. The interactive-only
# guard is removed, and a stub oh-my-posh function prints the theme that `oh-my-posh init` was given.
check_prompt_selection() {
    local home themes
    home=$(new_home)
    themes="$home/.config/oh-my-posh/themes"
    mkdir -p "$themes" "$home/custom" "$home/.zshrc.d"
    : >"$themes/bubblesextra.omp.json"
    : >"$themes/jandedobbeleer.omp.json"
    : >"$home/custom/mine.omp.json"
    printf 'OHMYPOSH_THEME=jandedobbeleer\n' >"$home/.zshrc.d/local.zsh"
    expect "oh-my-posh.zsh theme selection" \
        "$themes/bubblesextra.omp.json|$themes/jandedobbeleer.omp.json|$home/custom/mine.omp.json||$themes/jandedobbeleer.omp.json" \
        "$home" -- "$REPO/home/.zshrc.d/oh-my-posh.zsh" "$REPO/home/.zshrc" <<'ZSH'
snippet="${$(<$1)/'[[ -o interactive ]] && '/}"
oh-my-posh() { print -r -- "print -rn -- ${(q)4}" }
for theme in '' jandedobbeleer "$HOME/custom/mine.omp.json" missing; do
    OHMYPOSH_THEME=$theme
    source <(print -r -- "$snippet")
    print -rn -- '|'
done
# The same snippet through .zshrc's ~/.zshrc.d loop, after local.zsh.
unset OHMYPOSH_THEME
print -r -- "$snippet" >"$HOME/.zshrc.d/oh-my-posh.zsh"
# compinit saves its dump with mv, and the sandbox PATH is empty.
zmodload zsh/files
source "$2"
ZSH
}

# render_prompt THEME HOME DIR WIDTH prints the prompt that oh-my-posh renders for zsh from the theme file THEME with
# HOME for the directory DIR at WIDTH columns, without colors (--plain), and returns its status. env -i keeps out a live
# Oh My Posh session, whose cached config would otherwise be rendered in place of --config.
render_prompt() {
    env -i HOME="$2" PATH="$PATH" LANG=en_US.UTF-8 TERM=xterm-256color \
        oh-my-posh print primary --config "$1" --shell zsh --plain --pwd "$3" --terminal-width "$4" 2>&1
}

# Every theme except jandedobbeleer, which stays identical to upstream, starts its top line with the date and time in
# the style of GNU date with a 12-hour clock, preceded only by glyphs or brackets, and shows the directory on that line;
# a theme with a right-aligned part moves that part to a line of its own when the terminal is too narrow for both. Runs
# when oh-my-posh is installed. A template error would print in place of the time (with a stray % or none at all).
check_prompt_themes() {
    local home dir theme name output status top
    local clock='^[^[:alnum:]]*[A-Z][a-z]{2} [A-Z][a-z]{2} [ 0-9][0-9] [0-9]{2}:[0-9]{2}:[0-9]{2} (AM|PM) [^ ]+ [0-9]{4}'
    if ! command -v oh-my-posh >/dev/null; then
        skip "oh-my-posh themes render" "oh-my-posh is not installed"
        return
    fi
    home=$(new_home)
    dir="$home/prompt-dir"
    mkdir "$dir"
    for theme in "$REPO"/home/.config/oh-my-posh/themes/*.omp.json; do
        name=${theme##*/}
        name=${name%.omp.json}
        [[ $name != jandedobbeleer ]] || continue
        status=0
        output=$(render_prompt "$theme" "$home" "$dir" 120) || status=$?
        top=${output%%$'\n'*}
        [[ $status -eq 0 && $output != *'%'* && $top =~ $clock && $top == *prompt-dir* ]] ||
            fail "$name theme" "the clock does not lead the top line (exit status $status): $output"
        if grep -q '"alignment": "right"' "$theme"; then
            status=0
            output=$(render_prompt "$theme" "$home" "$dir" 50) || status=$?
            top=${output%%$'\n'*}
            [[ $status -eq 0 && $top =~ $clock && $top != *prompt-dir* && $output == *prompt-dir* ]] ||
                fail "$name theme, narrow terminal" "exit status $status: $output"
        fi
        pass "$name theme starts its top line with the date and time"
    done
}

# check_private_files requires .gitignore to keep each machine's own files, which can hold names, emails, and keys, out
# of a commit when one is copied under home/.
check_private_files() {
    local repo path
    if ! command -v git >/dev/null; then
        skip "private files" "git is not installed"
        return
    fi
    repo=$(new_home)
    git init -q "$repo"
    cp "$REPO/.gitignore" "$repo/.gitignore"
    for path in home/.zshrc.d/local.zsh home/.gitconfig; do
        git -C "$repo" check-ignore -q "$path" || fail "private files" ".gitignore does not ignore $path"
    done
    pass ".gitignore keeps each machine's own files out of commits"
}

# .vimrc and tmux.conf load without errors, when vim and tmux are installed, and .vimrc sets its ruler (colorcolumn) to
# column 120.
check_editor_configs() {
    local home output status
    home=$(new_home)
    if command -v vim >/dev/null; then
        status=0
        output=$(HOME="$home" vim -N -u "$REPO/home/.vimrc" -i NONE -n -es \
            -c 'if v:errmsg != "" | cquit | endif' \
            -c 'call writefile([&colorcolumn], "/dev/stdout")' -c 'qa!' 2>&1) || status=$?
        [[ $status -eq 0 && $output == 120 ]] || fail ".vimrc loads" "exit status $status: $output"
        pass ".vimrc loads, with its ruler at column 120"
    else
        skip ".vimrc loads" "vim is not installed"
    fi
    if command -v tmux >/dev/null; then
        status=0
        # A named server (-L) keeps the socket path short and apart from real sessions. tmux exits 0 even after an
        # invalid option, printing only a message, so the output must be exactly the prefix that the file sets.
        output=$(tmux -L "dotfiles-check-$$" -f /dev/null start-server \; \
            source-file "$REPO/home/.config/tmux/tmux.conf" \; show-options -gv prefix \; \
            kill-server 2>&1) || status=$?
        [[ $status -eq 0 && $output == C-a ]] ||
            fail "tmux.conf loads" "exit status $status: $output"
        pass "tmux.conf loads"
    else
        skip "tmux.conf loads" "tmux is not installed"
    fi
}

# tmux.conf sets the terminal title to start with "tmux", and turns a window's tab red while any of its panes runs a
# privilege tool in the foreground, leaving other tabs as tmux draws them. Copies of bash named sudo and su stand in
# for the tools: sudo in a window's only pane, su in a split pane that is not the active one. A copy of sleep would not
# do: Ubuntu 26.04's coreutils are one program that acts on the name it runs as. Runs when tmux is installed.
check_tmux_status() {
    local dir socket tool attempt tabs plain sudo_tab su_tab titles title
    if ! command -v tmux >/dev/null; then
        skip "tmux status" "tmux is not installed"
        return
    fi
    dir="$TEST_ROOT/tmux-tools"
    mkdir -p "$dir"
    for tool in sudo su; do
        cp "$(command -v bash)" "$dir/$tool"
    done
    # A named server (-L) keeps the test apart from real sessions.
    socket="dotfiles-check-tabs-$$"
    tmux -L "$socket" -f "$REPO/home/.config/tmux/tmux.conf" \
        new-session -d -s check -x 160 -y 40 "sleep 30" \; \
        new-window -d -t check:2 "$dir/sudo -c 'read -r -t 30'" \; \
        new-window -d -t check:3 "sleep 30" \; \
        split-window -d -t check:3 "$dir/su -c 'read -r -t 30'" ||
        fail "tmux tabs" "could not start a tmux server"
    # The panes' programs start after tmux returns; wait until they run.
    for ((attempt = 0; attempt < 50; attempt++)); do
        [[ $(tmux -L "$socket" display -p -t check:3 '#{P:#{pane_current_command} }') == 'sleep su ' &&
            $(tmux -L "$socket" display -p -t check:2 '#{pane_current_command}') == sudo ]] && break
        sleep 0.1
    done
    tabs=$(tmux -L "$socket" display -p -t check:1 '#{E:window-status-format}' \; \
        display -p -t check:2 '#{E:window-status-format}' \; \
        display -p -t check:3 '#{E:window-status-current-format}' 2>&1)
    titles=$(tmux -L "$socket" show-options -gv set-titles 2>&1)
    title=$(tmux -L "$socket" display -p -t check:1 '#{E:set-titles-string}' 2>&1)
    tmux -L "$socket" kill-server 2>/dev/null || true
    [[ $titles == on && $title == 'tmux: check:1:'* ]] ||
        fail "tmux title" "set-titles '$titles', title '$title'"
    pass "tmux sets the terminal title, starting with tmux"
    plain=$(sed -n 1p <<<"$tabs")
    sudo_tab=$(sed -n 2p <<<"$tabs")
    su_tab=$(sed -n 3p <<<"$tabs")
    [[ $plain != *'bg=red'* && $sudo_tab == '#[bg=red,fg=white,bold]2:'* && $su_tab == '#[bg=red,fg=white,bold]3:'* ]] ||
        fail "tmux tabs" "unexpected tabs: $tabs"
    pass "tmux turns a window's tab red while a pane runs sudo or su"
}

# init-vscode.sh creates settings.json and keybindings.json, or adds what each lacks at its start, keeping what is
# there, your values included, and a backup; a second run and --dry-run change nothing. It covers every VS Code in use
# and their profiles, and a file it cannot read is left alone without stopping the rest.
check_vscode_settings() {
    local home dir helper output status old
    local copy=workbench.action.terminal.copyAndClearSelection paste=workbench.action.terminal.paste
    helper="$REPO/home/.local/share/helpers/sh/init-vscode.sh"
    home=$(new_home)
    dir="$home/Library/Application Support/Code/User"
    output=$(env -u XDG_CONFIG_HOME HOME="$home" "$BASH" "$helper" --dry-run 2>&1) || fail "init-vscode.sh --dry-run" "$output"
    [[ $output == 'Would add to '* && -z $(ls -A "$home") ]] || fail "init-vscode.sh --dry-run" "$output"
    output=$(env -u XDG_CONFIG_HOME HOME="$home" "$BASH" "$helper" 2>&1) || fail "init-vscode.sh" "$output"
    [[ $(<"$dir/settings.json") == '{
    "telemetry.telemetryLevel": "off",
    "extensions.ignoreRecommendations": true,
    "extensions.showRecommendationsOnlyOnDemand": true,
    "workbench.remoteIndicator.showExtensionRecommendations": false,
    "python.terminal.shellIntegration.enabled": false,
    "editor.rulers": [120],
    "prettier.printWidth": 120
}' && $(<"$dir/keybindings.json") == '[
    { "key": "ctrl+c", "command": "'"$copy"'",
      "when": "terminalFocus && terminalTextSelected || terminalTextSelectedInFocused" },
    { "key": "ctrl+v", "command": "'"$paste"'", "when": "terminalFocus" }
]' ]] || fail "init-vscode.sh, new files" "$output: $(cat "$dir"/*.json)"
    output=$(env -u XDG_CONFIG_HOME HOME="$home" "$BASH" "$helper" 2>&1) || fail "init-vscode.sh, again" "$output"
    [[ $output == 'Already set: '*'Already set: '* && -z $(find "$dir" -name '*.bak.*') ]] || fail "init-vscode.sh, again" "$output"

    old='// Mine
{
    "editor.fontSize": 14,
    "extensions.ignoreRecommendations": false
}'
    printf '%s\n' "$old" >"$dir/settings.json"
    printf '[]\n' >"$dir/keybindings.json"
    output=$(env -u XDG_CONFIG_HOME HOME="$home" "$BASH" "$helper" 2>&1) || fail "init-vscode.sh, existing files" "$output"
    [[ $(<"$dir/settings.json") == '// Mine
{
    "telemetry.telemetryLevel": "off",
    "extensions.showRecommendationsOnlyOnDemand": true,
    "workbench.remoteIndicator.showExtensionRecommendations": false,
    "python.terminal.shellIntegration.enabled": false,
    "editor.rulers": [120],
    "prettier.printWidth": 120,
    "editor.fontSize": 14,
    "extensions.ignoreRecommendations": false
}' && $(cat "$dir"/settings.json.bak.*) == "$old" && $(<"$dir/keybindings.json") == *"\"$paste\""* ]] ||
        fail "init-vscode.sh, existing files" "$output: $(<"$dir/settings.json")"

    home=$(new_home)
    dir="$home/Library/Application Support/Code - Insiders/User"
    mkdir -p "$dir/profiles/1a2b" "$dir/profiles/builtin" "$home/Library/Application Support/VSCodium/User"
    printf '{}\n' >"$dir/profiles/1a2b/settings.json"
    printf '{ "inline": 1 }\n' >"$dir/settings.json"
    status=0
    output=$(env -u XDG_CONFIG_HOME HOME="$home" "$BASH" "$helper" 2>&1) || status=$?
    [[ $status -eq 1 && $output == *'Code - Insiders/User/settings.json has no line holding only {; add these yourself'* &&
        $(<"$dir/settings.json") == '{ "inline": 1 }' && ! -e $dir/profiles/builtin/settings.json ]] ||
        fail "init-vscode.sh, every VS Code" "exit status $status: $output"
    for dir in "$dir/profiles/1a2b" "$home/Library/Application Support/VSCodium/User"; do
        [[ $(<"$dir/settings.json") == *ignoreRecommendations* && $(<"$dir/keybindings.json") == *"\"$copy\""* ]] ||
            fail "init-vscode.sh, every VS Code" "$dir is not set: $output"
    done
    status=0
    output=$("$BASH" "$helper" extra 2>&1) || status=$?
    [[ $status -eq 2 ]] || fail "init-vscode.sh, usage" "exit status $status: $output"
    pass "init-vscode.sh hides recommendations and sets the terminal keys once, keeping your settings and a backup"
}

# install-font.sh installs the Meslo cask unless its font is there, another font cask, or font files without Homebrew,
# once; a failure or a bad argument says why.
check_font_installer() {
    local home fonts name output status want pattern
    local -a args
    home=$(new_home)
    fonts="$home/Library/Fonts"
    mkdir "$home/bin"
    cat >"$home/bin/brew" <<'SH'
#!/bin/sh
echo "brew $*"
exit "${FAIL:-0}"
SH
    chmod +x "$home/bin/brew"
    printf mine >"$home/My Font.otf"
    for name in meslo cask fails file again dry-run installed both bad missing; do
        args=()
        want=0
        case $name in
            meslo) pattern='brew install --cask font-meslo-lg-nerd-font' ;;
            cask) args=(--cask font-hack) pattern='brew install --cask font-hack' ;;
            fails) want=1 pattern='*Homebrew could not install font-meslo-lg-nerd-font; *' ;;
            file) args=("$home/My Font.otf") pattern='Installed 1 font files into *' ;;
            again) args=("$home/My Font.otf") pattern='My Font.otf is already installed in *' ;;
            dry-run) args=(--dry-run) pattern='Would run: brew install --cask font-meslo-lg-nerd-font' ;;
            installed)
                : >"$fonts/MesloLGLNerdFont-Regular.ttf"
                pattern='The Meslo Nerd Font is already installed in *'
                ;;
            both) args=(--cask font-hack "$home/My Font.otf") want=2 pattern='*not both*' ;;
            bad) args=(notes.txt) want=2 pattern='*not a .ttf*' ;;
            missing) args=(none.ttf) want=1 pattern='*does not exist*' ;;
        esac
        status=0
        [[ $name != fails ]] || export FAIL=1
        output=$(HOME="$home" PATH="$home/bin:$PATH" "$BASH" "$HELPERS/install-font.sh" ${args[@]+"${args[@]}"} 2>&1) || status=$?
        unset FAIL
        # shellcheck disable=SC2053 # a pattern on purpose
        [[ $status -eq $want && $output == $pattern ]] || fail "install-font.sh, $name" "exit status $status: $output"
    done
    [[ $(<"$fonts/My Font.otf") == mine ]] || fail "install-font.sh, file" "it was not copied"
    pass "install-font.sh installs the Meslo Nerd Font, another cask, or the files given, once"
}

# install-vscode.sh installs only the extensions its list names that are missing, in one run, finds code in the app
# before a new shell does, and says what did not install; a bad line or no VS Code changes nothing. The list this
# repository ships parses. The code stub keeps what is installed in $HOME/installed, logs each install, and never
# installs BROKEN.
check_vscode_extensions() {
    local home app list output status name want pattern log
    local -a vars args
    home=$(new_home)
    app="$home/Applications/Visual Studio Code.app/Contents/Resources/app/bin"
    mkdir -p "$app"
    cat >"$app/code" <<'SH'
#!/bin/sh
[ "$1" != --list-extensions ] || { cat "$HOME/installed"; exit 0; }
echo "code $*" >>"$HOME/log"
status=0
while [ $# -gt 0 ]; do
    if [ "$2" = "${BROKEN-}" ]; then echo "Extension '$2' not found."; status=1
    elif [ "$1" = --uninstall-extension ]; then
        grep -vixF -- "$2" "$HOME/installed" >"$HOME/left"
        cat "$HOME/left" >"$HOME/installed"
    elif [ "$2" = "${BUILT_IN-}" ]; then echo "Extension '$2' v1.0.0 is already installed. Use '--force' option to update."
    else echo "$2" >>"$HOME/installed"; fi
    shift 2
done
exit "$status"
SH
    chmod +x "$app/code"
    list="$home/list"
    printf 'Example.One\n' >"$home/installed"
    printf '# a comment\n\nexample.one\nexample.two  # after an ID\nexample.three' >"$list"
    printf 'example.one example.two\n' >"$home/bad"
    for name in dry-run fails missing installed bad built-in remove remove-again replaced extensions.txt extensions-ai.txt extensions-additional.txt extensions-devtools.txt usage no-code; do
        vars=()
        args=("$list")
        want=0
        log=''
        case $name in
            dry-run) args=(--dry-run "$list") pattern='*Would install: example.two example.three' ;;
            fails)
                vars=(BROKEN=example.two) want=1
                pattern="*Extension 'example.two' not found.*not installed: example.two; *remove it from $list"
                log='code --install-extension example.two --install-extension example.three'
                ;;
            missing) pattern='*Installed every missing extension.' log='code --install-extension example.two' ;;
            installed) pattern='*Every listed extension is installed.' ;;
            bad) args=("$home/bad") want=1 pattern='*not an extension ID*' ;;
            built-in)
                printf 'example.four\n' >"$home/built-in"
                args=("$home/built-in") vars=(BUILT_IN=example.four)
                pattern='*Installed every missing extension.' log='code --install-extension example.four'
                ;;
            remove)
                printf 'Example.Old\n' >>"$home/installed"
                printf 'example.old\n' >"$home/old"
                args=(--remove "$home/old") pattern='*Removed every replaced extension.'
                log='code --uninstall-extension Example.Old'
                ;;
            remove-again) args=(--remove "$home/old") pattern='No replaced extension is installed.' ;;
            replaced)
                args=(--remove "$REPO/home/.config/vscode/extensions-replaced.txt") pattern='No replaced extension is installed.'
                ;;
            extensions*) args=(--dry-run "$REPO/home/.config/vscode/$name") pattern='*Would install: *' ;;
            usage) args=("$list" extra) want=2 pattern='*unexpected argument*' ;;
            no-code) args=(--dry-run "$list") pattern='Would install VS Code, then the extensions' && rm -- "$app/code" ;;
        esac
        : >"$home/log"
        status=0
        output=$(env -i HOME="$home" PATH=/usr/bin:/bin INSTALL_VSCODE_ROOT="$home/root" ${vars[@]+"${vars[@]}"} \
            "$BASH" "$HELPERS/install-vscode.sh" "${args[@]}" 2>&1) || status=$?
        # shellcheck disable=SC2053 # a pattern on purpose
        [[ $status -eq $want && $output == $pattern && $(<"$home/log") == "$log" ]] ||
            fail "install-vscode.sh, $name" "exit status $status: $output; log: $(<"$home/log")"
    done
    output=$(grep -hv '^#' "$REPO"/home/.config/vscode/extensions* | sort -f | uniq -di)
    [[ -z $output ]] || fail "VS Code extensions" "listed twice: $output"
    pass "install-vscode.sh installs only missing extensions, in one run, and reports failures"
}

# dotfiles.json is for macOS alone, and every file under home/ that its steps name exists, so a misspelled helper fails
# here and not on a new machine.
check_manifest() {
    local path paths
    grep -q '^  "platforms": \["darwin"\],$' "$REPO/dotfiles.json" ||
        fail "dotfiles.json" "it does not declare platforms [\"darwin\"]"
    paths=$(grep -o '"home/[^"]*"' "$REPO/dotfiles.json") || fail "dotfiles.json" "its steps name no file under home/"
    while IFS= read -r path; do
        path=${path//\"/}
        [[ -f $REPO/$path ]] || fail "dotfiles.json" "a step names $path, which does not exist"
    done <<<"$paths"
    pass "dotfiles.json is for macOS alone, and every file its steps name exists"
}

# Link, relink, status, and unlink every file under home/ in an empty home, then dry-run the setup steps.
check_manager_integration() {
    local home setup_home completion_home path state
    local -a paths=()
    home=$(new_home)
    # The expected links are every file under home/, found the way homeskillet discovers them (skipping .DS_Store and
    # .git), so nothing here lists them.
    while IFS= read -r -d '' path; do
        paths+=("${path#"$REPO/home/"}")
    done < <(find "$REPO/home" -name .git -prune -o \( -type f -o -type l \) ! -name .DS_Store -print0)
    [[ ${#paths[@]} -gt 0 ]] || fail "link" "no files found under $REPO/home"

    manage "$home" link --dry-run
    [[ -z $(ls -A "$home") ]] || fail "link --dry-run" "it changed the test home"
    pass "link --dry-run changes nothing"

    if "$MANAGER" link --repo "$REPO" --home "$home" --platform linux >/dev/null 2>&1 || [[ -n $(ls -A "$home") ]]; then
        fail "link --platform linux" "it applies to another system"
    fi
    pass "link refuses another system"

    manage "$home" link
    manage "$home" link
    for path in "${paths[@]}"; do
        [[ -L $home/$path && $(readlink "$home/$path") == "$REPO/home/$path" ]] ||
            fail "link" "$path does not link to $REPO/home/$path"
    done
    pass "link links every file under home/ and is idempotent"

    manage "$home" status
    while IFS=$'\t' read -r state _; do
        [[ $state == linked ]] || fail "status" "unexpected state '$state'"
    done <<<"$MANAGER_OUTPUT"
    pass "status reports every file linked"

    manage "$home" unlink
    for path in "${paths[@]}"; do
        [[ ! -e $home/$path && ! -L $home/$path ]] || fail "unlink" "$path remains"
    done
    pass "unlink removes every link"

    # unlink leaves parent directories behind, so the dry run gets a fresh home.
    setup_home=$(new_home)
    manage "$setup_home" setup --dry-run
    [[ -z $(ls -A "$setup_home") ]] || fail "setup --dry-run" "it changed the test home"
    pass "setup --dry-run succeeds and changes nothing"

    # The first completion loads the manager's own script, which registers for homeskillet after compinit. The
    # interactive-only guards are removed, because the sandbox shell is not interactive, and _homeskillet then has
    # nothing to complete, so its output and status are ignored.
    completion_home=$(new_home)
    mkdir -p "$completion_home/bin"
    ln -s "$MANAGER" "$completion_home/bin/homeskillet"
    expect "homeskillet completion through the manager" _homeskillet "$completion_home" \
        PATH="$completion_home/bin:/usr/bin:/bin" -- "$REPO/home/.zshrc.d" <<'ZSH'
autoload -Uz compinit && compinit -u -D
for file in 00-completion homeskillet; do
    source <(print -r -- "${${$(<$1/$file.zsh)/'[[ -o interactive ]] && '/}/'[[ -o interactive ]] || return 0'/}")
done
service=homeskillet
__dotfiles_load_completion &>/dev/null || :
print -rn -- "${_comps[homeskillet]}"
ZSH
}

# Main entry point for the test script. Parses arguments, sets up the environment, and runs the shell checks, then the
# manager checks when a manager is given.
main() {
    case $# in
        0) ;;
        1)
            if [[ $1 == -h || $1 == --help ]]; then
                usage
                return
            fi
            MANAGER=$(command -v -- "$1") || die "manager not found or not executable: $1"
            [[ -f $MANAGER && -x $MANAGER ]] || die "manager is not an executable file: $1"
            ;;
        *)
            usage >&2
            exit 2
            ;;
    esac
    setup

    check_syntax
    check_helpers
    check_shell_path
    check_helpers_path
    check_login_files
    check_snippets_without_tools
    check_aws_region
    check_telemetry_defaults
    check_history
    check_history_archive
    check_hgrep
    check_helper_headers
    check_home_paths
    check_manifest
    check_gcloud_path
    check_dotnet_path
    check_completion_quoting
    check_completion_colors
    check_homeskillet_completion
    check_lazy_completion
    check_font_installer
    check_vscode_extensions
    check_vscode_settings
    check_aliases
    check_functions
    check_cd_shortcuts
    check_localip
    check_secret_scan
    check_pre_commit_hook
    check_install_helpers
    check_init_gitconfig
    check_init_local
    check_private_files
    check_editor_configs
    check_tmux_status
    check_prompt_selection
    check_prompt_themes
    printf 'Shell regression checks passed.\n'

    if [[ -n $MANAGER ]]; then
        check_manager_integration
        printf 'Manager integration checks passed.\n'
    fi
}
# Invoke the main function with all script arguments.
main "$@"
