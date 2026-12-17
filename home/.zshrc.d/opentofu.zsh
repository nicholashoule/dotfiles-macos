# OpenTofu
# https://opentofu.org/docs/cli/config/environment-variables/
# OpenTofu also reads the TF_* variables, so defaults set in terraform.zsh apply here too. Settings for tofu alone
# belong in ~/.tofurc.

# Completion through bashcompinit's `complete`, which evaluates the command as shell code, so the path is quoted for
# spaces.
if [[ -o interactive ]] && (( $+functions[complete] )) && tofu_bin=$(command -v tofu); then
    complete -C "${(q)tofu_bin}" tofu
fi
unset tofu_bin
