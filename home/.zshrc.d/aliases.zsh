# Aliases for interactive shells, grouped by purpose and sorted by name within each group. Functions live in
# functions.zsh.
[[ -o interactive ]] || return 0

# Shell
# History and command shortcuts
alias hist='history'
alias sudo='sudo ' # the trailing space makes the next word alias-expand too

# Commands macOS lacks, mapped to what it has, only when they are missing
command -v hd >/dev/null || alias hd='hexdump -C'
command -v md5sum >/dev/null || alias md5sum='md5'
command -v sha1sum >/dev/null || alias sha1sum='shasum'

# Listing
# BSD ls; CLICOLOR in .zshrc turns on its colors. adirs and ldirs print one name per line and leave out links to
# directories.
alias adirs='print -rl -- *(D/)' # directory names, hidden ones included
alias l='ls -lF'                 # long format, with type marks (/ * @)
alias l.='ls -d .*'              # hidden entries
alias la='ls -laF'               # long format, including dotfiles
alias ldirs='print -rl -- *(/)'  # directory names
alias ll='ls -lAhF'              # long format, including hidden files, human-readable sizes
alias llsd="ls -lF | grep '^d'"  # directories only, long format
alias llsf="ls -lF | grep '^-'"  # regular files only, long format
alias lsd='ls -ld'               # the entries named, or else the current directory, long format
alias lsda='ls -ld .*'           # hidden entries, long format
alias lsdir='ls -d */'           # directories, and links to them, that are not hidden
alias lsf='ls -d *'              # entries that are not hidden, files and directories alike

# Directory navigation shortcuts
alias ..='cd ..'                          # go up one directory level
alias cd1='cd ..'                         # go up one directory level
alias ...='cd ../..'                      # go up two directory levels
alias cd2='cd ../..'                      # go up two directory levels
alias ....='cd ../../..'                  # go up three directory levels
alias cd3='cd ../../..'                   # go up three directory levels
alias .....='cd ../../../..'              # go up four directory levels
alias cd4='cd ../../../..'                # go up four directory levels
alias cd5='cd ../../../../..'             # go up five directory levels
alias cd6='cd ../../../../../..'          # go up six directory levels
alias cd7='cd ../../../../../../..'       # go up seven directory levels
alias cd8='cd ../../../../../../../..'    # go up eight directory levels
alias cd9='cd ../../../../../../../../..' # go up nine directory levels
alias cddl='cd "$HOME/Downloads"'         # go to Downloads; cdl, in functions.zsh, changes to a directory and lists it
alias cdt='cd "$HOME/Desktop"'            # go to Desktop

# Network
# Short names for the functions in functions.zsh
alias ips='allips'
alias locip='localip'
alias pubip='publicip'

# HTTP requests with libwww-perl, when it is installed: GET URL, POST URL, ...
if command -v lwp-request >/dev/null; then
    for method in DELETE GET HEAD OPTIONS POST PUT TRACE; do
        alias "$method"="lwp-request -m $method"
    done
    unset method
fi

# Tools
# Git, grep, tmux, and other tools
alias gitcm='git commit'                     # commit
alias githash='git rev-parse --short=8 HEAD' # short hash of the current commit
alias grep='grep --color=auto'               # highlight matches
alias gs='git status'                        # status; `command gs` runs Ghostscript
alias tmuxa='tmux attach -d -t'              # tmuxa SESSION: attach, detaching other clients
alias tree='tree -C'                         # color output, even when piped

# Editor shortcuts
if command -v vim >/dev/null; then
    alias vi='vim' # only when vim exists, so vi keeps working without it
fi

# macOS
# Lock the screen
alias afk="osascript -e 'tell application \"System Events\" to keystroke \"q\" using {command down,control down}'"
# Delete .DS_Store files below the current directory
alias cleanupds="find . -type f -name '.DS_Store' -print -delete"
# Hide or show hidden files in Finder
alias dotfileshide='defaults write com.apple.finder AppleShowAllFiles -bool false && killall Finder'
alias dotfilesshow='defaults write com.apple.finder AppleShowAllFiles -bool true && killall Finder'
# Empty the Trash
alias emptytrash="osascript -e 'tell application \"Finder\" to empty trash'"
# Flush the DNS cache
alias flush='sudo dscacheutil -flushcache && sudo killall -HUP mDNSResponder'
# Install macOS updates, then upgrade Homebrew packages
alias update='sudo softwareupdate -i -a && brew update && brew upgrade --quiet && brew cleanup'
