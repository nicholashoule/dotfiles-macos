# Functions for interactive shells, grouped by purpose and sorted by name within each group. Aliases live in
# aliases.zsh. Each function checks its arguments and the tools it needs, and reports a problem on stderr with a nonzero
# status: 2 for incorrect use, 127 for a missing tool.
[[ -o interactive ]] || return 0

# Helpers {{{
# __dotfiles_require COMMAND...
# Succeeds when every COMMAND is installed; otherwise names the first missing one on behalf of the calling function and
# returns 127.
__dotfiles_require() {
    local tool
    for tool in "$@"; do
        if ! command -v "$tool" >/dev/null; then
            print -ru2 -- "${funcstack[2]:-dotfiles}: $tool is not installed"
            return 127
        fi
    done
}

# __dotfiles_usage USAGE
# Prints USAGE as a usage line and returns 2.
__dotfiles_usage() {
    print -ru2 -- "usage: $1"
    return 2
}
# }}}

# Shell {{{
# cdl [DIRECTORY]
# Changes to DIRECTORY, or to the home directory, as cd does, and lists it. When cd fails, lists nothing and returns its
# status. Written with the word function, as reload is, so an alias of that name in an open shell does not stop this
# file from being read again.
function cdl {
    (( $# <= 1 )) || { __dotfiles_usage 'cdl [DIRECTORY]'; return; }
    cd -- "$@" && command ls
}

# hgrep PATTERN
# Searches every saved command for PATTERN (a grep pattern), ignoring case, and prints each match with the date and time
# it started. It reads the history archive (see history.zsh), which keeps the commands the live history has dropped, or
# the live history when there is no archive. A line saved without a time, such as the rest of a multi-line command, gets
# a blank one.
hgrep() {
    local line stamp when
    local -a lines
    (( $# > 0 )) || { __dotfiles_usage 'hgrep PATTERN'; return; }
    __dotfiles_require grep sed awk || return
    if [[ ! -r ${HISTARCHIVE-} ]]; then
        fc -l -i 1 2>/dev/null | grep -i -- "$*"
        return
    fi
    zmodload -F zsh/datetime b:strftime
    # grep sees each command without its ": TIME:DURATION;" prefix, so a pattern never matches a time; awk then puts
    # each match's time back by line number, reading the matches from a temporary file (=(...)) and then the archive.
    # The output is read whole, because zsh reads a pipe a byte at a time, which is slow for many matches. \x1f
    # separates the time, which may be empty, from the command.
    lines=(${(f)"$(awk -F: '
        FILENAME == ARGV[1] { cmd[$1] = substr($0, length($1) + 2); next }
        FNR in cmd {
            ts = ""
            if (match($0, /^: [0-9]+:/)) ts = substr($0, 3, RLENGTH - 3)
            print ts "\037" cmd[FNR]
        }' =(sed -E 's/^: [0-9]+:[0-9]+;//' "$HISTARCHIVE" | grep -n -i -- "$*") "$HISTARCHIVE")"})
    for line in $lines; do
        stamp=${line%%$'\x1f'*} when=''
        if [[ -n $stamp ]]; then
            strftime -s when '%F %T' "$stamp"
        fi
        print -r -- "${(r:19:)when}  ${line#*$'\x1f'}"
    done
    (( $#lines ))
}

# paths
# Prints PATH one entry per line, as it is now. Pure zsh, so it works even when PATH itself is broken.
paths() {
    print -rl -- $path
}

# reload
# Replaces this shell with a new zsh of the same kind, login or not, so edited or newly linked dotfiles take effect
# without opening another terminal: the zsh SHELL names, if it is still there, else the first on PATH, else /bin/zsh.
# zsh saves the history before exec, as it does at exit. Exported variables carry over, so one the dotfiles no longer
# set, or whose default they change, keeps its value until a new terminal. A shell with jobs is left alone: replacing it
# would orphan them.
function reload {
    local shell=$SHELL
    (( $# == 0 )) || { __dotfiles_usage 'reload'; return; }
    zmodload -F zsh/parameter p:jobstates
    if (( ${#jobstates} )); then
        print -ru2 -- 'reload: this shell has jobs; finish them first (jobs lists them)'
        return 1
    fi
    [[ ${shell:t} == zsh && -x $shell ]] || shell=${commands[zsh]:-/bin/zsh}
    if [[ -o login ]]; then
        exec $shell -l
    else
        exec $shell
    fi
}

# timer
# Measures the time until Enter is pressed. The subshell makes zsh's `time` report, which it does not do for a builtin
# such as read.
timer() {
    print -r -- 'Timer started; press Enter to stop.'
    time ( read -r )
}
# }}}

# Network {{{
# allips
# Lists every IPv4 and IPv6 address on every network interface.
allips() {
    __dotfiles_require ifconfig awk || return
    ifconfig -a | awk '$1 == "inet" || $1 == "inet6" { print $2 }'
}

# localip [INTERFACE]
# Prints the IPv4 address of INTERFACE, by default the interface of the default route, which carries traffic to the
# internet (Wi-Fi or Ethernet). Reports, with status 1, when there is no default route or the interface has no IPv4
# address.
localip() {
    local interface='' address line
    (( $# <= 1 )) || { __dotfiles_usage 'localip [INTERFACE]'; return; }
    __dotfiles_require ipconfig || return
    if (( $# == 1 )); then
        interface=$1
    else
        __dotfiles_require route || return
        # `route -n get default` prints an "interface: en0" line, or fails when there is no default route.
        for line in ${(f)"$(route -n get default 2>/dev/null)"}; do
            if [[ $line == *interface:* ]]; then
                interface=${${line##*interface:}//[[:space:]]/}
                break
            fi
        done
        if [[ -z $interface ]]; then
            print -ru2 -- 'localip: no default route; pass an interface, such as en0'
            return 1
        fi
    fi
    address=$(ipconfig getifaddr "$interface" 2>/dev/null)
    if [[ -z $address ]]; then
        print -ru2 -- "localip: no IPv4 address on $interface"
        return 1
    fi
    print -r -- "$address"
}

# publicip [URL]
# Prints the public IP address as an HTTPS service sees it; the default is https://checkip.amazonaws.com. Gives up after
# 10 seconds.
publicip() {
    __dotfiles_require curl || return
    curl --fail --silent --show-error --max-time 10 --proto '=https' \
        "${1:-https://checkip.amazonaws.com}"
}

# sshfingerprint HOST
# Prints the fingerprints of HOST's SSH keys as ssh shows them, to compare before trusting a host on first connection.
sshfingerprint() {
    local keys
    (( $# == 1 )) || { __dotfiles_usage 'sshfingerprint HOST'; return; }
    __dotfiles_require ssh-keyscan ssh-keygen || return
    keys=$(ssh-keyscan -T 5 -- "$1" 2>/dev/null)
    if [[ -z $keys ]]; then
        print -ru2 -- "sshfingerprint: no SSH host keys received from $1"
        return 1
    fi
    ssh-keygen -l -f - <<<"$keys"
}
# }}}

# Text {{{
# urlencode STRING
# Prints STRING encoded for a URL query, with spaces as +, like Python's urllib.parse.quote_plus. Pure zsh; multibyte
# characters are encoded byte by byte.
urlencode() {
    local char hex encoded='' i
    (( $# == 1 )) || { __dotfiles_usage 'urlencode STRING'; return; }
    # Without multibyte support, zsh indexes the string by byte.
    setopt local_options no_multibyte
    for (( i = 1; i <= ${#1}; i++ )); do
        char=${1[i]}
        case $char in
            [a-zA-Z0-9.~_-]) encoded+=$char ;;
            ' ') encoded+='+' ;;
            *)
                printf -v hex '%%%02X' "'$char"
                encoded+=$hex
                ;;
        esac
    done
    print -r -- "$encoded"
}
# }}}

# Terminal {{{
# colors
# Prints the 16-color table: each foreground on each background. It replaces zsh's autoloadable colors function, which
# this configuration does not use.
colors() {
    local fg bg text='gYw'
    printf '\n%13s' ''
    for bg in 40m 41m 42m 43m 44m 45m 46m 47m; do
        printf '%8s' "$bg"
    done
    printf '\n'
    for fg in '    m' '   1m' '  30m' '1;30m' '  31m' '1;31m' '  32m' '1;32m' '  33m' \
        '1;33m' '  34m' '1;34m' '  35m' '1;35m' '  36m' '1;36m' '  37m' '1;37m'; do
        printf ' %s \e[%s  %s  ' "$fg" "${fg// /}" "$text"
        for bg in 40m 41m 42m 43m 44m 45m 46m 47m; do
            printf ' \e[%s\e[%s  %s  \e[0m' "${fg// /}" "$bg" "$text"
        done
        printf '\n'
    done
    printf '\n'
}

# truecolor
# Prints a 24-bit color gradient. It is smooth only when the terminal, and tmux if it is running, pass RGB color
# through; banding means they do not.
truecolor() {
    __dotfiles_require awk || return
    awk 'BEGIN {
        for (col = 0; col < 77; col++) {
            r = 255 - (col * 255 / 76); g = col * 510 / 76; b = col * 255 / 76
            if (g > 255) g = 510 - g
            printf "\033[48;2;%d;%d;%dm\033[38;2;%d;%d;%dm_\033[0m", r, g, b, 255 - r, 255 - g, 255 - b
        }
        printf "\n"
    }'
}
# }}}
