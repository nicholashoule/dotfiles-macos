# Contributor Guide

Conventions for changing this repository, for people and coding agents alike. [README.md](README.md) describes what the
configuration does; this file says how to change it without breaking its guarantees.

## Scope

- zsh on macOS only. Linux and Bash live in the separate `dotfiles-linux` repository; the manager lives in
  `homeskillet`.
- Everything meant for the user's home directory lives under `home/`, at the path it takes in `$HOME`, and homeskillet
  links it file by file; that includes the Brewfile, `home/.Brewfile`. Repository tooling (`scripts/`, `tests/`,
  `.githooks/`, CI) stays outside `home/`. Helper commands are called helpers, not scripts, and live in
  `home/.local/share/helpers/sh/`.
- Others reuse this repository: lists and defaults stay general, and what only one person or account needs, such as a
  cloud region, has no default.
- The repository is public. Commit nothing machine-specific: no user names, absolute home paths, email addresses,
  hostnames, tokens, or values copied from another project. Use placeholders such as `/path/to/homeskillet` and `$HOME`.
  Turn on the pre-commit hook in every clone (`git config core.hooksPath .githooks`); it and CI enforce part of this
  rule.
- Never put a file under `home/` that tools write personal settings into, such as `~/.gitconfig`: writes follow the link
  into this repository. Create such a file once with a setup step and a helper that leaves an existing file alone unless
  asked (`--force`), and then renames it to a backup first, as `init-gitconfig.sh` and `init-local.sh` do. Keep the
  shared settings in a linked file the tool also reads (`~/.config/git/config`).

## Shell Snippets (`home/.zshrc.d/*.zsh`)

- One tool per file, starting with a title line and a link to the tool's documentation. They are zsh, so they never get
  a `# shellcheck` directive and are checked with `zsh -n`, not ShellCheck.
- Defaults use `${VAR:-value}` so existing values win. Optional ones stay commented out; always-on ones (such as
  telemetry opt-outs) are explained.
- Run tool commands only when `command -v` finds the tool, and load completions, aliases, functions, and the prompt only
  in interactive shells (`[[ -o interactive ]]`). Completions also check that `compdef` or `complete` exists.
- Evaluate generated code only when its generator succeeded, quote `complete -C` paths with `${(q)...}`, keep PATH edits
  idempotent (`typeset -U path` in `.zshrc`, or `${path[(Ie)...]}` before adding), and unset helper variables.
- Load a tool's generated completion through `lazy_completion` (00-completion.zsh), which runs the tool on the first
  Tab. A snippet starts no process in a new shell but the prompt's: read settings from their files, as `golang.zsh`
  does.
- `aliases.zsh` holds aliases only and `functions.zsh` general-purpose functions only, each grouped by purpose and
  sorted by name within a group.
- When adding a tool, add its telemetry opt-out if it has one.

## Functions, Helpers, and Scripts

- Every function has a doc comment above it, `name ARGS` and what it does, and declares its local variables at the top.
- Interactive functions check their arguments and the tools they need with `__dotfiles_usage` and `__dotfiles_require`,
  and return 2 for incorrect use and 127 for a missing tool.
- Helpers (`home/.local/share/helpers/sh/*.sh`, executable) and repository scripts (`scripts/`, `tests/`, `.githooks/`)
  start with `#!/usr/bin/env bash` and `set -euo pipefail`, declare global variables at the top, run from a `main`
  function, and clean temporary directories with a trap. A helper names its author on an `# Author:` line under the line
  saying what it does.
- Code names the home directory `"$HOME"`, never `~`, except in a file that expands nothing else, such as `.inputrc`.
- A helper defines `die`, `usage`, and `usage_error` first, the same in every helper. It returns 0 on success, 1 on
  failure, and 2 for incorrect use. An error goes to stderr as one line that starts with the helper's name and says what
  to do next.
- A helper, setup step, or list that another system also has keeps its name and behavior in all three repositories;
  differ only where the system requires it.
- They must run on the macOS system Bash 3.2: no `mapfile`, `${var,,}`, associative arrays, or `declare -n`, and guard
  arrays that may be empty with `${array[@]+"${array[@]}"}`, which `set -u` otherwise rejects.
- Downloads use `curl --disable --fail --proto '=https' --tlsv1.2` (`--disable` first, so the user's `~/.curlrc` cannot
  change them) and go to a file that is checked before it runs; never pipe a download into a shell. Installers are
  idempotent and never edit shell startup files.
- Setup steps in `dotfiles.json` call helpers by their repository path, such as
  `home/.local/share/helpers/sh/install-dotnet.sh`, because the helpers directory is not on PATH until a new shell
  starts. Homebrew helpers look for `brew` in `/opt/homebrew` and `/usr/local` as well as on PATH.

## Documentation

- A `.txt` list groups its entries, each group under a short heading, such as `# Python`, with a blank line before it.
- Comments and prose wrap at 120 columns, not 80. A helper's usage text stays under 80, the width of a small
  terminal.
- No file holds emoji; the `demojify` pre-commit check reports any.
- Every file starts with a comment saying what it is for, where its format allows one (JSON does not), and every
  function with a doc comment. Comments explain why, not only what.
- The README describes every user-visible behavior: what each file under `home/` does, its defaults, how to override
  them (Customize), and how to recover (Troubleshooting). Update it in the same change as the behavior.
- Be robust but concise: say what a reader needs to use, change, or debug the file, and verify every claim against the
  code or by running it; where macOS and GNU tools differ (`date`, `ls`, `sed`), say which one a claim is about.
- Never list or count files, steps, or entries; describe sets by rule, such as "every file under `home/`", so docs
  cannot go stale when files are added.
- Keep dotfiles-linux aligned: shared files (`.vimrc`, `tmux.conf`, `.curlrc`, `.hushlogin`, the themes, `CODEOWNERS`,
  Dependabot) stay identical, and the rest mirror each other except where zsh or macOS requires a difference, such as
  the Bash 3.2 rules, Homebrew, or the zsh startup files.

## Every Change

- Add or update a check in `tests/check.sh` for every behavior change, and README coverage for every new file under
  `home/`. homeskillet links every file there, so `dotfiles.json` declares only the platform and setup steps.
- The `list-colors` style in `.zshrc` uses the colors its default `LSCOLORS` gives `ls`; change both together, since the
  checks compare them.
- A theme added to `home/.config/oh-my-posh/themes/` starts its top line with the date and time on a 12-hour clock
  (`time_format` `Mon Jan _2 03:04:05 PM MST 2006`), as every theme except the upstream `jandedobbeleer` does; the
  checks render each theme and enforce it.
- With pre-commit installed, `.githooks/pre-commit` also runs the hygiene checks in `.pre-commit-config.yaml` on staged
  files; run `pre-commit run --all-files` to check every file (and `pre-commit autoupdate` to refresh its revs). The
  hook skips that file's ShellCheck hook by its id, `shellcheck`, so keep that id if you replace the hook. Keep zsh
  files out of its ShellCheck hook, and keep scripts with a shebang executable.
- Raise `HOMESKILLET_VERSION` in CI as homeskillet releases. Use a feature from a release later than the README's
  minimum only in the same change that raises that minimum.
- Before finishing, run (on Linux, run the first in the container the README describes):

```sh
/bin/bash tests/check.sh /path/to/homeskillet
shellcheck home/.local/share/helpers/sh/*.sh scripts/*.sh tests/check.sh .githooks/pre-commit
bash scripts/check-secrets.sh --all
```
