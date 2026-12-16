# Terraform
# https://developer.hashicorp.com/terraform/cli/config/environment-variables
# OpenTofu reads these TF_* variables too. Registry tokens come from `terraform login`, never here.

# Telemetry: no checkpoint calls to HashiCorp (upgrade and security bulletin checks that send the version, platform, and
# an anonymous ID).
export CHECKPOINT_DISABLE=${CHECKPOINT_DISABLE:-1}

# Uncomment defaults to use them on every machine, or set them in ~/.zshrc.d/local.zsh for this one; values already set
# take precedence.
# export TF_PLUGIN_CACHE_DIR=${TF_PLUGIN_CACHE_DIR:-$HOME/.terraform.d/plugin-cache}  # must already exist

# Completion through bashcompinit's `complete`, which evaluates the command as shell code, so the path is quoted for
# spaces.
if [[ -o interactive ]] && (( $+functions[complete] )) && terraform_bin=$(command -v terraform); then
    complete -C "${(q)terraform_bin}" terraform
fi
unset terraform_bin
