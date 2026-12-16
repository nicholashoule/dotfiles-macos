# AWS CLI and SDKs
# https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-envvars.html
# Keep credentials in ~/.aws or IAM Identity Center (aws sso login), never here.

# Region: none by default, so your profile's applies. AWS_REGION is read by the CLI v2 and most SDKs, AWS_DEFAULT_REGION
# by the CLI and boto3, and both override a profile's region, so when one is set the other follows it.
if [[ -n ${AWS_REGION:-${AWS_DEFAULT_REGION-}} ]]; then
    export AWS_REGION=${AWS_REGION:-$AWS_DEFAULT_REGION}
    export AWS_DEFAULT_REGION=${AWS_DEFAULT_REGION:-$AWS_REGION}
fi

# Uncomment defaults to use them on every machine, or set them in ~/.zshrc.d/local.zsh for this one; values already set
# take precedence.
# export AWS_PROFILE=${AWS_PROFILE:-default}
# export AWS_DEFAULT_OUTPUT=${AWS_DEFAULT_OUTPUT:-json}
# export AWS_PAGER=${AWS_PAGER-}  # empty disables the CLI pager

# Completion through bashcompinit's `complete`, which evaluates the command as shell code, so the path is quoted for
# spaces.
if [[ -o interactive ]] && (( $+functions[complete] )) && aws_completer=$(command -v aws_completer); then
    complete -C "${(q)aws_completer}" aws
fi
unset aws_completer
