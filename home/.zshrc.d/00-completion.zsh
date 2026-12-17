# Completion helper for the other snippets and local.zsh; this file loads first.
# https://zsh.sourceforge.io/Doc/Release/Completion-System.html
[[ -o interactive ]] || return 0

# lazy_completion COMMAND GENERATOR...
# Completes COMMAND with the script GENERATOR prints, such as `kubectl completion zsh`, run on the first Tab after
# COMMAND instead of in every new shell. A completion already there, yours or one Homebrew installed, stays.
lazy_completion() {
    [[ $# -ge 2 ]] || { print -u2 'usage: lazy_completion COMMAND GENERATOR...'; return 2 }
    (( $+functions[compdef] && ! $+_comps[$1] )) || return 0
    typeset -gA __dotfiles_completions
    __dotfiles_completions[$1]="${*[2,-1]}"
    compdef __dotfiles_load_completion "$1"
}

# __dotfiles_load_completion
# The stand-in lazy_completion registers, which zsh calls with the command in $service: gives way to the generated
# script, which runs only if its generator succeeded, and completes with it, or else with file names.
__dotfiles_load_completion() {
    local script name=$service
    if [[ ${_comps[$name]-} == __dotfiles_load_completion ]]; then
        unset "_comps[$name]"
        if script=$(${=__dotfiles_completions[$name]} 2>/dev/null); then
            eval "$script"
        fi
    fi
    if [[ -n ${_comps[$name]-} ]]; then
        ${=_comps[$name]}
    else
        _default
    fi
}
