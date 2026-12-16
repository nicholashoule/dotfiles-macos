# homeskillet
# Documentation: Shell Completion in homeskillet's docs/install.md, and `homeskillet help`. homeskillet writes its own
# completion script, so commands, options, setup step names, and installed versions always match the installed version.
# A homeskillet too old to have the completion command fails quietly and loads nothing. The first Tab after homeskillet
# loads the script (see 00-completion.zsh).
if [[ -o interactive ]] && command -v homeskillet >/dev/null; then
    lazy_completion homeskillet homeskillet completion zsh
fi
