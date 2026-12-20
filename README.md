# dotfiles-macos

zsh dotfiles for macOS, managed by the separate [homeskillet](https://github.com/nicholashoule/homeskillet) CLI. This
repository holds the configuration, its setup steps, and shell checks; the manager's Go source, tests, and releases live
in the homeskillet repository.

## What's Included

- **Shell:** `.zshenv`, `.zprofile`, and `.zshrc`, with one snippet per tool in `~/.zshrc.d` for AWS, Google Cloud, Go,
  Homebrew, .NET, kubectl, OpenTofu, Terraform, Python with uv, and VS Code, plus history, aliases, and functions.
  Telemetry is off wherever a tool allows it.
- **Prompt:** Oh My Posh with the `bubblesextra` theme, showing the path, Git state, language versions, battery, and the
  date and time; the other bundled upstream themes are one setting away.
- **Tools:** Git defaults, tmux, vim, and curl settings, a Brewfile, and `.hushlogin`.
- **Helpers and setup steps:** a starter `~/.gitconfig` for your identity, commit signing, and GitHub and GitLab
  credentials, a commented `local.zsh` for this machine's overrides, and reviewed installers for Homebrew, Oh My Posh,
  the Brewfile's packages, the .NET SDK, VS Code and its extensions, and Go.
- **Safety:** a pre-commit hook, CI, and `.gitignore` rules that keep secrets and personal details out of this public
  repository, plus regression checks.

## Install

Install [homeskillet](https://github.com/nicholashoule/homeskillet) v0.3.0 or later, which the commands below need.
Every release publishes a static binary per platform and a `SHA256SUMS` file on its
[Releases](https://github.com/nicholashoule/homeskillet/releases) page. Download the macOS binary for your machine
(`homeskillet-darwin-amd64` on Intel), check it, and let it install itself:

```sh
gh release download --repo nicholashoule/homeskillet --pattern homeskillet-darwin-arm64 --pattern SHA256SUMS
grep ' homeskillet-darwin-arm64$' SHA256SUMS | shasum -a 256 --check
chmod +x homeskillet-darwin-arm64
./homeskillet-darwin-arm64 self install
rm homeskillet-darwin-arm64 SHA256SUMS
```

Without the GitHub CLI, download the same two files from the Releases page. `gh attestation verify
homeskillet-darwin-arm64 --repo nicholashoule/homeskillet`, run before `self install`, also confirms that the release
workflow built the binary from its tag. With Go installed, `make install` in a checkout of the homeskillet repository
builds and installs it instead; Go is needed only to build the manager, not to use this configuration.

`self install` keeps each version under `~/.local/share/homeskillet/versions/` and links `~/.local/bin/homeskillet` to
the active one. macOS does not put `~/.local/bin` on PATH by default, but this repository's `.zshrc` does; until it is
linked, run `~/.local/bin/homeskillet`. From then on, homeskillet updates itself, downloading only from its own GitHub
releases and checking each download against the release's `SHA256SUMS`, and keeps the version you had so going back is
one command:

```sh
homeskillet version           # version and build details
homeskillet update            # install the newest release, if it is not installed
homeskillet update --dry-run  # download and check it, but change nothing
homeskillet self releases     # the published releases, and which are installed
homeskillet use previous      # roll back; update's closing note names the version
```

Keep this clone in a permanent location, because installed symlinks point into it. From the repository root:

```sh
git config core.hooksPath .githooks
homeskillet status --repo .
homeskillet link --repo . --dry-run
homeskillet link --repo .
homeskillet setup --repo .
```

The first command turns on the pre-commit hook that blocks secrets (see [Secrets](#secrets)); Git needs it once per
clone. Link before running setup, because the `brew-bundle` step reads the linked `~/.Brewfile`.

`status` is the default command and never changes files. It reports each file as `missing`, `linked`, `conflict`, or
`no-source` (the file is absent from this repository). Conflicts and missing sources make both `status` and `link` exit
nonzero, so `status` doubles as a check that `link` would succeed. Options follow the command; from another directory,
pass `--repo` with the path to this clone. Run `homeskillet -h` for every command and option.

Linked files run with your privileges, so `link` refuses a clone that someone else could modify, much like OpenSSH's
StrictModes. The clone and every linked file must be owned by you and not writable by your group or others, and each
directory above the clone must be owned by you or root and not writable by others unless it is sticky, like `/tmp`. The
manager also refuses to run as root unless given `--allow-root`, and refuses system directories such as `/`, `/Users`,
`/home`, `/usr`, and `/etc` as the home, repository, or install prefix.

Existing files, directories, and unrelated symlinks are never overwritten. Before installing, inspect each conflict and
move the original into a backup directory. For example, for an existing `.zshrc`:

```sh
mkdir -p "$HOME/.local/state/dotfiles-backups"
backup=$(mktemp -d "$HOME/.local/state/dotfiles-backups/backup.XXXXXX")
mv -i "$HOME/.zshrc" "$backup/"
```

Repeat for the other conflicts you choose to replace, then run `link` again. No automatic backup or force-overwrite mode
is provided. Existing shells do not reload automatically; open a new terminal after installation.

## Update and Uninstall

To update, run `git pull` in this clone, then `homeskillet link --repo .` to link any new files. Changes to files that
are already linked take effect at once, in new shells; there is nothing to reinstall. Approve the `brew-bundle` setup
step, or run `brew-bundle.sh`, to install and upgrade what `~/.Brewfile` lists. `homeskillet update` updates homeskillet
itself (see [Install](#install)).

`reload` applies the changes in the shell you are in. It replaces the shell with a new zsh of the same kind, login or
not, after saving its history, and refuses while the shell has jobs. Exported variables carry over, so one the dotfiles
no longer set, or whose default they change, keeps its old value until you open a new terminal. Leave a Python virtual
environment first, since its `deactivate` command and its place on PATH do not carry over. In VS Code's terminal, its
shell integration, such as the marks beside commands, is off after `reload` until you open a new one, since VS Code
loads it only as it starts the shell.

To uninstall, unlink, then restore anything you backed up:

```sh
homeskillet unlink --repo . --dry-run
homeskillet unlink --repo .
```

`unlink` removes only the links that point into this clone. Settings that tools saved outside it stay until you remove
them: Go's telemetry choice, Oh My Posh's auto-reload setting, `~/.vim/undo`, and anything the setup steps installed:
`~/.dotnet`, the Brewfile's packages (`brew uninstall`), and Homebrew itself (its [uninstall
script](https://github.com/Homebrew/install#uninstall-homebrew)).

## Setup Steps

`homeskillet setup` offers the steps declared in [dotfiles.json](dotfiles.json). Each one is shown exactly as it will
run, from the repository root with `HOME` set, and runs only if you answer yes; a step is skipped once the file it
`creates` exists or the command it `provides` is on PATH or in `~/.local/bin`. Steps run with `~/.local/bin` added to
the end of PATH, so a step can use a program that an earlier step installed there. Homebrew installs into
`/opt/homebrew` (Apple silicon) or `/usr/local` (Intel) instead, which a shell puts on PATH only once `.zprofile` runs,
so the Homebrew helpers look for `brew` there themselves and work right after the `homebrew` step. `homeskillet setup
--repo . --dry-run` lists the steps without running anything.

| Step | Runs | Done when |
| --- | --- | --- |
| `gitconfig` | [init-gitconfig.sh](home/.local/share/helpers/sh/init-gitconfig.sh): a starter `~/.gitconfig` with commented examples, plus commit signing and the `gh` and `glab` credential helpers when the machine is ready for them | `~/.gitconfig` exists |
| `local` | [init-local.sh](home/.local/share/helpers/sh/init-local.sh): a starter `~/.zshrc.d/local.zsh` for this machine's own settings, holding only commented examples | `~/.zshrc.d/local.zsh` exists |
| `homebrew` | [install-homebrew.sh](home/.local/share/helpers/sh/install-homebrew.sh): Homebrew's official installer, which asks for your password | `brew` is on PATH or in `~/.local/bin` |
| `oh-my-posh` | [install-oh-my-posh.sh](home/.local/share/helpers/sh/install-oh-my-posh.sh): the Homebrew formula, then config auto-reload turned on once | `oh-my-posh` is on PATH or in `~/.local/bin` |
| `meslo-nerd-font` | [install-font.sh](home/.local/share/helpers/sh/install-font.sh): the Meslo Nerd Font, from its Homebrew cask | `~/Library/Fonts/MesloLGLNerdFont-Regular.ttf` exists |
| `brew-bundle` | [brew-bundle.sh](home/.local/share/helpers/sh/brew-bundle.sh): `brew bundle` on `~/.Brewfile`, installing what is missing and upgrading what is outdated | never; it is offered on every run, because it also updates |
| `dotnet-sdk` | [install-dotnet.sh](home/.local/share/helpers/sh/install-dotnet.sh): the latest LTS SDK and Microsoft's `dotnet-core-uninstall` into `~/.dotnet` | `~/.dotnet/dotnet` exists |
| `vscode` | [install-vscode.sh](home/.local/share/helpers/sh/install-vscode.sh): VS Code from Homebrew's `visual-studio-code` cask, unless it is here, then the missing standard extensions from [extensions.txt](home/.config/vscode/extensions.txt) | it has succeeded with the list and helper as they are |
| `vscode-ai` | the same helper, for AI assistants, from [extensions-ai.txt](home/.config/vscode/extensions-ai.txt); decline it to go without | it has succeeded with the list and helper as they are |
| `vscode-additional` | the same helper, for other languages and tools, from [extensions-additional.txt](home/.config/vscode/extensions-additional.txt); decline it for the standard ones alone | it has succeeded with the list and helper as they are |
| `vscode-devtools` | the same helper, to debug in Firefox and use Edge's developer tools, from [extensions-devtools.txt](home/.config/vscode/extensions-devtools.txt); VS Code debugs Chrome and Edge without it | it has succeeded with the list and helper as they are |
| `vscode-replaced` | the same helper, removing the extensions our lists replace, such as Black's and Flake8's by Ruff, from [extensions-replaced.txt](home/.config/vscode/extensions-replaced.txt); decline it to keep them | it has succeeded with the list and helper as they are |
| `vscode-settings` | [init-vscode.sh](home/.local/share/helpers/sh/init-vscode.sh): no extension recommendations, no telemetry, and Ctrl+C and Ctrl+V in VS Code's terminal | it has succeeded with the helper as it is |
| `go` | [install-go.sh](home/.local/share/helpers/sh/install-go.sh): the newest patch of the Go release one behind the latest into `~/.local/share/go`, checked against go.dev's SHA-256, with `go` and `gofmt` linked into `~/.local/bin` | `go` is on PATH |

The installers download from the internet, so read each step before approving it. The helpers that download try again
after a timeout or a temporary server error, save the official installer to a file, check that it is a script, and stop
if the download fails, instead of piping it into a shell. A helper that finds its tool already installed does nothing,
so a step offered again before a new shell has Homebrew on PATH is safe to approve. Homebrew's installer ends by
suggesting lines to add to `~/.zprofile`; skip them, because `.zprofile` already runs `brew shellenv` and the lines
would be written into this repository through the link.

[home/.Brewfile](home/.Brewfile) installs command-line tools, ShellCheck, tmux, and the MesloLGL Nerd Font, and upgrades
Oh My Posh where its own step installed it. Casks go to `~/Applications` and must have checksums. Decline `brew-bundle`
when you do not want to update; it has no done check because only Homebrew can tell whether a Brewfile is satisfied.

Oh My Posh comes from its own tap, and Homebrew 6 and later load a formula from a third-party tap only once it is
trusted. The Brewfile's `tap` line trusts the `oh-my-posh` formula alone, not everything the tap offers, and the
`oh-my-posh` setup step needs no trust of its own, because installing a fully qualified name
(`jandedobbeleer/oh-my-posh/oh-my-posh`) trusts that formula. Declare trust in the Brewfile rather than only with `brew
trust`: `brew bundle cleanup` resets Homebrew's trust list to what the Brewfile declares.

Once linked, `install-dotnet.sh` is also a command of its own. Its optional first argument picks what to install: `LTS`
or `STS`, a release such as `10.0` (or `10`), a feature band such as `10.0.1xx`, or an exact SDK version such as
`10.0.100`. Other options pass through to Microsoft's `dotnet-install.sh`, for example `--install-dir DIR`, `--runtime
aspnetcore`, or `--dry-run`:

```sh
install-dotnet.sh 9.0            # the latest .NET 9 SDK
install-dotnet.sh 10.0.100       # exactly SDK 10.0.100
install-dotnet.sh STS --dry-run  # what the latest STS release would download
```

Microsoft's `.pkg` installer works as well; the snippets handle either kind of install.

## Helpers

Helper commands live in [home/.local/share/helpers/sh/](home/.local/share/helpers/sh/) and are linked into
`~/.local/share/helpers/sh/`, which `.zshrc` adds to the end of PATH so a helper never shadows another command. They run
on the macOS system Bash 3.2. The setup steps run them from the repository; afterward they are ordinary commands:

| Helper | Does |
| --- | --- |
| [init-gitconfig.sh](home/.local/share/helpers/sh/init-gitconfig.sh) | Creates a starter `~/.gitconfig` unless one exists, even as a symlink; `--force` renames an existing one to a timestamped backup and replaces it; `--dry-run` only reports |
| [init-local.sh](home/.local/share/helpers/sh/init-local.sh) | Creates `~/.zshrc.d/local.zsh`, readable only by you and holding only commented examples, unless one exists; `--force` renames an existing one to a timestamped backup and replaces it; `--dry-run` only reports |
| [brew-bundle.sh](home/.local/share/helpers/sh/brew-bundle.sh) | Installs and upgrades everything `~/.Brewfile` lists; options pass through to `brew bundle`, for example `--no-upgrade` |
| [install-dotnet.sh](home/.local/share/helpers/sh/install-dotnet.sh) | Installs a .NET SDK with Microsoft's `dotnet-install.sh`: the latest LTS, or the release or version you name, into `~/.dotnet` unless told otherwise, and `dotnet-core-uninstall` beside it |
| [install-vscode.sh](home/.local/share/helpers/sh/install-vscode.sh) | Installs VS Code from Homebrew's `visual-studio-code` cask, unless it is here, then the extensions `~/.config/vscode/extensions.txt` (or a list you name) has that are missing; `--no-extensions` installs VS Code alone; `--remove` uninstalls those `extensions-replaced.txt` names; `--dry-run` only reports |
| [init-vscode.sh](home/.local/share/helpers/sh/init-vscode.sh) | Hides extension recommendations, turns telemetry off, makes Ctrl+C copy and Ctrl+V paste in the terminal, stops the Python extension from asking to relaunch it, and marks column 120, for VS Code, Insiders, VSCodium, and their profiles; keeps what you set yourself and a backup; `--dry-run` only reports. Cmd+C and Cmd+V still work |
| [install-go.sh](home/.local/share/helpers/sh/install-go.sh) | Installs Go from go.dev into `~/.local/share/go` (or `GO_INSTALL_DIR`): the newest patch of the release one behind the latest, the latest with `--latest`, or a version (`install-go.sh 1.26.10`), counting only stable releases, by version number, after checking the archive's SHA-256; links `go` and `gofmt` into `~/.local/bin`, which leads PATH; rerun it to move to a newer patch. A newer toolchain stays unless you name a version, versions are read with `GOTOOLCHAIN=local` so a `go.mod` cannot switch toolchains, and `--dry-run` reports what it would install |
| [install-homebrew.sh](home/.local/share/helpers/sh/install-homebrew.sh) | Installs Homebrew with its official installer, unless it is already installed |
| [install-oh-my-posh.sh](home/.local/share/helpers/sh/install-oh-my-posh.sh) | Installs Oh My Posh with Homebrew and turns on config auto-reload |
| [install-font.sh](home/.local/share/helpers/sh/install-font.sh) | Installs the Meslo Nerd Font, another Homebrew font with `--cask NAME`, or the font files you name, for this user; needs no Oh My Posh; `--dry-run` only reports |

`dotnet-core-uninstall list` shows the installed SDKs, and `dotnet-core-uninstall remove --sdk VERSION` removes one.

## Layout

```text
home/                          linked into your home directory, file by file
  .zshenv  .zprofile  .zshrc   shell startup
  .zshrc.d/                    one snippet per tool, plus aliases and functions
  .config/git/  .config/tmux/  .config/ruff/  .config/oh-my-posh/themes/
  .local/share/helpers/sh/     helper commands
  .Brewfile  .curlrc  .hushlogin  .vimrc
dotfiles.json                  platform and setup steps for homeskillet
scripts/check-secrets.sh       secret scan, run by the hook and CI
tests/check.sh                 regression checks
.githooks/pre-commit           pre-commit hook
.github/                       CI and Dependabot
.pre-commit-config.yaml        optional pre-commit checks
AGENTS.md  CODEOWNERS  LICENSE  .editorconfig  .gitattributes  .gitignore
```

## Manage Files

Everything meant for your home directory lives under `home/`; repository tooling ([scripts/](scripts/),
[tests/](tests/), [.githooks/](.githooks/), and CI) stays outside it and is never linked. homeskillet links every file
under `home/` to the same path in your home directory, skipping `.DS_Store` and `.git`; [dotfiles.json](dotfiles.json)
declares only the platform and the setup steps. Adding a file under `home/` is all it takes:
`home/.config/example/config.toml` becomes `~/.config/example/config.toml` on the next `link`. Files are linked one by
one, never whole directories such as `.config` or `.zshrc.d`, so other files in those directories stay yours. Target
parent directories that already exist must be real directories, not symlinks.

Once linked, editing either the home-directory path or the repository file changes the same file. Review with `git
diff`, then commit and push with Git. On another machine, pull and run `status`, preview, and `link` again. Content
updates take effect through existing links; new files need `link`. Keep credentials, tokens, private keys, and
machine-specific secrets out of Git; [Secrets](#secrets) describes what enforces that.

To stop linking a file, remove or rename it under `home/`, then run `link` again, which also removes its old link. To
remove every link, as before deleting the clone, unlink:

```sh
homeskillet unlink --repo . --dry-run
homeskillet unlink --repo .
```

`unlink` removes only links that point to files under `home/` in this clone. It does not remove source files or parent
directories, or restore your backups.

After moving the clone, run `link` from its new location, which points the links there. That needs homeskillet v0.7.0 or
later; with an earlier version, unlink before moving the clone.

Every file is checked before anything changes, so a conflict or missing source prevents every change. Operations are not
transactional: an I/O failure partway through can leave a partial installation. Resolve the error and rerun the command,
which is idempotent. Do not change files under `home/` while the manager is running.

## Secrets

This repository is public, so three layers keep secrets and personal details out of it:

1. [.gitignore](.gitignore) ignores credential, key, history, and environment files anywhere in the repository,
   including under `home/`: files named `credentials` or `credentials.*`, keys and keystores, everything in `.ssh`
   except `config` and public keys, tool files such as `.netrc`, `.npmrc`, `.pgpass`, and kubeconfig, zsh history and
   session files, and macOS Finder files. It also ignores `home/.zshrc.d/local.zsh`, which belongs only in your home
   directory.
2. The pre-commit hook, [.githooks/pre-commit](.githooks/pre-commit), runs
   [scripts/check-secrets.sh](scripts/check-secrets.sh) on what each commit would add. It blocks files that `.gitignore`
   ignores but were added with `git add -f`; private keys and AWS, GitHub, GitLab, Slack, Google, Stripe, npm, PyPI, and
   Anthropic tokens; and your home directory path and Git email. Findings name the file and line without printing the
   secret. The same hook runs `bash -n` and, when it is installed, ShellCheck on staged Bash files (by extension,
   shebang, or `# shellcheck shell=` directive), and `zsh -n` on staged zsh files (`*.zsh`, `.zshrc`, `.zprofile`,
   `.zshenv`, or a zsh shebang), which never go to ShellCheck, then, when [pre-commit](https://pre-commit.com) is
   installed, the checks in `.pre-commit-config.yaml` (see [Checks](#checks)). It checks the staged content, not the
   working tree, runs every check, and blocks the commit if any of them fails.
3. GitHub Actions runs the same scan over every tracked file, so a commit made without the hook, or with `git commit
   --no-verify`, still fails.

For a deliberate, secret-free copy of an ignored file, such as an `.npmrc` with only registry settings, add an exception
like `!home/.npmrc` to `.gitignore`; its contents are still scanned. For a reviewed false positive, add a `secret-scan:
allow` comment on that line. Run `bash scripts/check-secrets.sh --all` to check every tracked file by hand. On GitHub,
also turn on secret scanning and push protection, under Secret Protection in the repository's Settings, Advanced
Security, so pushes with known token formats are rejected on the server. GitHub offers them on a personal account's
public repositories, not its private ones.

## Shell Snippets

zsh reads `~/.zshenv` in every shell, then `~/.zprofile` in login shells, then `~/.zshrc` in interactive ones. macOS
Terminal and iTerm2 open a login shell for each window, so every one of these files runs there.

- [.zshenv](home/.zshenv) only turns off Apple Terminal's per-window history, which would otherwise keep each window's
  commands apart until it closes.
- [.zprofile](home/.zprofile) runs `brew shellenv` for `/opt/homebrew` or `/usr/local`, after `/etc/zprofile`'s
  `path_helper`, so Homebrew stays first.
- [.zshrc](home/.zshrc) puts `~/.local/bin` and `~/bin` first on PATH and the helpers last, sets `DO_NOT_TRACK=1` and
  the BSD `ls` colors, loads completion (with Homebrew's zsh functions) and its list colors, and then sources every file
  in `~/.zshrc.d` in alphabetical order.

Environment defaults apply whether or not a tool is installed; tool commands run only when the tool is on PATH, and
aliases, functions, completions, and the prompt load only in interactive shells.

| Snippet | Always applied | Interactive shells |
| --- | --- | --- |
| [00-completion.zsh](home/.zshrc.d/00-completion.zsh) | — | `lazy_completion`, for the other snippets and `local.zsh` |
| [aliases.zsh](home/.zshrc.d/aliases.zsh) | — | aliases: listings (`l`, `la`, `ll`, `l.`, `adirs`, `ldirs`, `llsd`, `llsf`, `lsd`, `lsda`, `lsdir`, `lsf`), `grep` in color, `hist`, `sudo`, `gs` (`git status`), `gitcm` (`git commit`), `githash`, `tmuxa`, `tree`, `vi` for vim, directory shortcuts (`..` to `.....`, `cd1` to `cd9`, `cddl` to Downloads, `cdt` to the Desktop), `ips`, `locip`, and `pubip` for `allips`, `localip`, and `publicip`, `GET`, `POST`, and the other HTTP methods with libwww-perl's `lwp-request`, when it is installed, GNU names such as `md5sum` when missing, and macOS ones such as `update`, `flush`, and `afk` |
| [aws.zsh](home/.zshrc.d/aws.zsh) | `AWS_REGION` and `AWS_DEFAULT_REGION` follow each other when one is set; otherwise your profile's region applies | `aws` completion |
| [dotnet.zsh](home/.zshrc.d/dotnet.zsh) | .NET telemetry and first-run banner off; `~/.dotnet` and its global tools added to PATH when present | `dotnet` completion |
| [functions.zsh](home/.zshrc.d/functions.zsh) | — | shell: `cdl` (`cd`, then `ls`), `hgrep`, `paths`, `reload`, `timer`; network: `allips`, `localip`, `publicip`, `sshfingerprint`; text: `urlencode`; terminal: `colors`, `truecolor` |
| [gcp.zsh](home/.zshrc.d/gcp.zsh) | gcloud surveys and usage reporting off; `~/google-cloud-sdk/bin` added to PATH when present | `gcloud` completion for that install or the Homebrew cask |
| [golang.zsh](home/.zshrc.d/golang.zsh) | `GOBIN`, or the first `GOPATH` entry's `bin`, added to PATH; Go telemetry off | — |
| [history.zsh](home/.zshrc.d/history.zsh) | 100,000 entries with start times and durations, no duplicates, saved as each command finishes; every command also goes, with its time, to an archive that `hgrep` searches | — |
| [homebrew.zsh](home/.zshrc.d/homebrew.zsh) | `HOMEBREW_NO_ANALYTICS=1` | — |
| [homeskillet.zsh](home/.zshrc.d/homeskillet.zsh) | — | `homeskillet` completion, written by homeskillet itself (`homeskillet completion zsh`), so it always matches the installed version; loaded on the first Tab |
| [kubectl.zsh](home/.zshrc.d/kubectl.zsh) | — | `kubectl` completion, loaded on the first Tab |
| [oh-my-posh.zsh](home/.zshrc.d/oh-my-posh.zsh) | — | prompt with the theme named by `OHMYPOSH_THEME` (`bubblesextra` by default): the date and time on the left with a 12-hour clock (`Sun Oct 25 03:51:28 AM UTC 2026`), and the path, Git, language versions, and battery on the right, on a line of their own when the terminal is too narrow for both |
| [opentofu.zsh](home/.zshrc.d/opentofu.zsh) | — | `tofu` completion |
| [python.zsh](home/.zshrc.d/python.zsh) | — | `uv` and `uvx` completion, loaded on the first Tab |
| [terraform.zsh](home/.zshrc.d/terraform.zsh) | `CHECKPOINT_DISABLE=1`, so no checkpoint calls to HashiCorp | `terraform` completion |
| [vscode.zsh](home/.zshrc.d/vscode.zsh) | the app's `code` command added to PATH when Homebrew has not linked it | — |

The functions check their arguments and the tools they need, and report a problem on stderr with status 2 for incorrect
use and 127 for a missing tool. `localip` reads the interface of the default route (from `route -n get default`) unless
given one, and says so when there is no default route or no IPv4 address; `publicip` uses HTTPS only and gives up after
10 seconds; and `sshfingerprint` says so when a host returns no keys.

`.zshrc` also sets `DO_NOT_TRACK=1`, a telemetry opt-out some tools honor. Go has no environment switch for telemetry,
so `golang.zsh` runs `go telemetry off` once and Go keeps that setting. VS Code's telemetry and recommendations are
settings instead, in a `settings.json` that VS Code writes itself and so is never linked; `init-vscode.sh` sets them.
OpenTofu also reads the `TF_*` variables set in `terraform.zsh`. Oh My Posh's config auto-reload is a saved setting, so
the snippet does not turn it on at each start; `install-oh-my-posh.sh` turns it on once, or run `oh-my-posh enable
reload` after installing it another way.

Most snippets also list optional defaults as commented exports. Uncomment one to use it on every machine, or set it in
`~/.zshrc.d/local.zsh` for this one:

```sh
export CLOUDSDK_CORE_PROJECT=${CLOUDSDK_CORE_PROJECT:-example-project}
```

Defaults use the `${VAR:-value}` form, so a value already set by CI, direnv, or another file wins and load order rarely
matters. The exception is `golang.zsh`, which reads `GOBIN` and `GOPATH` as it runs: set those in `golang.zsh` or with
`go env -w`, not in a file that sorts after it. Prefix a snippet's name with `00-` or `zz-` to run it first or last.

History has two layers, so no command is lost and no shell slows down. zsh reads the whole history file into every new
shell and keeps the list in memory, so the live history, which up-arrow and Ctrl+R use, stays at 100,000 entries. Every
command also goes, with its start time, to an archive that zsh never loads, `~/.local/state/zsh/history` (readable only
by you), and `hgrep PATTERN` (a grep pattern, ignoring case) searches it, printing each match with when it started. The
first interactive shell to find no archive starts it from `~/.zsh_history`, so switching loses nothing. Commands typed
with a leading space are not archived either. History settings are assigned directly, because `/etc/zshrc` sets them
before any snippet runs; override the sizes or options in a later file such as `local.zsh`. To move the archive, set
`HISTARCHIVE` in a file that sorts before `history.zsh`, such as `00-local.zsh`.

Installers that offer to edit `~/.zshrc` or `~/.zprofile`, such as gcloud's `install.sh`, the uv installer, and
Homebrew's closing advice, would write through the link into this repository. Decline, or set `UV_NO_MODIFY_PATH=1` for
uv; the snippets already handle PATH and completion. Credentials, kubeconfig files, and settings written by `aws
configure` or `gcloud config set` stay in their usual home-directory locations, unmanaged.

`compinit -i` skips completion directories that others can write to rather than asking at every start, so completions
from such a directory do not load (see [Troubleshooting](#troubleshooting)).

Completion uses zsh's own system, `compinit`, which finds a file named `_NAME` for each command in
`~/.local/share/zsh/site-functions` (yours), then in Homebrew's directories, its `zsh-completions` package included.
Files you add under `home/.local/share/zsh/site-functions/` are linked and shared. For a tool that writes its own
completion, a line in `local.zsh` loads it on the first Tab, unless one exists already:

```zsh
lazy_completion gh gh completion -s zsh
```

Arrow keys pick from the list, and case does not matter when nothing matches as typed.

Completion lists are in color, set by `.zshrc`'s `list-colors` style:

| Candidate | Color |
| --- | --- |
| Options, anything starting with `-`, such as `--force` | green (`00;32`) |
| Other words that are not files, such as `homeskillet link` | yellow (`no=00;33`) |
| Files, by type | the colors the default `LSCOLORS` gives `ls`: directories bold cyan, symlinks magenta, executables red |

zsh lets a pattern such as `=-*` win over a file's type color, which is also why the part already typed is not
highlighted: such a pattern would hide the type colors. The colors use GNU `ls` codes even on macOS, whose BSD `ls`
reads `LSCOLORS` instead, and the checks require them to match the default `LSCOLORS`. After changing `LSCOLORS`, or to
change a color, set the style again in `local.zsh`, where the last setting wins.

## Git, Editors, and Login

[home/.config/git/config](home/.config/git/config) holds shared Git defaults: `main` as the initial branch, rebasing
pulls, automatic upstreams on first push, pruned fetches, histogram diffs, `zdiff3` conflicts, reused conflict
resolutions, and aliases such as `git ghist` and `git unstage`. It needs Git 2.37 or later. Git reads it before
`~/.gitconfig`, which wins, so keep your name, email, signing key, and credential helper (such as `osxkeychain`) in
`~/.gitconfig`.

`~/.gitconfig` is never linked, because what it holds is personal and tools such as `gh auth setup-git` add to it. The
`gitconfig` setup step creates a starter one instead, with commented examples for identity, SSH commit signing, and the
Keychain credential helper for other hosts, and turns on what the machine is ready for when it runs: GnuPG commit
signing (`commit.gpgsign` and `gpg.program`) when `gpg` has a usable secret key, and HTTPS credentials from the GitHub
CLI for github.com and gist.github.com, and from the GitLab CLI for gitlab.com, when `gh` or `glab` is installed. Those
credential sections are what `gh auth setup-git` and `glab auth login --setup-git-credential-helper` write; anything not
ready is a comment naming the command that turns it on. It never touches an existing file unless you run
`init-gitconfig.sh --force`, which first renames it to `~/.gitconfig.bak.DATE-TIME`. Git reads `~/.config/git/config` as
well, so the starter needs no include. The file must exist: `git config --global` writes to `~/.gitconfig` only when it
does, and otherwise to the linked `~/.config/git/config`, which puts the change in this repository. Set your identity
after the step runs:

```sh
git config --global user.name 'Your Name'
git config --global user.email you@example.com
```

[home/.config/tmux/tmux.conf](home/.config/tmux/tmux.conf) needs tmux 3.2 or later. It moves the prefix to `C-a`, starts
windows and panes at 1, keeps 100,000 lines of scrollback, passes true color through, binds `C-a r` to reload, and sets
the terminal's title to `tmux: session:window:name - pane title`, so the window or tab shows that tmux is running. It
uses `tmux-256color` where that terminfo entry exists and `screen-256color` elsewhere, such as older macOS releases that
lack it, and waits 10 ms after Esc so key sequences arrive whole without a noticeable delay in vim.

A window's tab in the tmux status bar turns red while any of its panes runs `sudo`, `sudoedit`, `su`, `doas`, or `run0`,
and every tab is red when tmux itself runs as root. tmux knows only the name of the program in front: `sudo` keeps the
terminal for a whole session when it uses its own pty, so `sudo -i` and `sudo su -` stay red until they exit. That is
the default since sudo 1.9.14; if `sudo -V` reports an older version, add `Defaults use_pty` with `sudo visudo`. A plain
`su -` hands the terminal to root's shell, which looks like any other shell; use `sudo -i` to keep the tab red.

[home/.vimrc](home/.vimrc) works on a stock vim without plugins. It loads Vim's `defaults.vim` first (a vimrc otherwise
skips it) and follows a project's `.editorconfig` through Vim's bundled plugin (Vim 9.0.1799 and later; an older vim
skips it silently). On top of that: marker folding, two-space indents with spaces, persistent undo in a private
`~/.vim/undo`, a red ruler at column 120 (`colorcolumn`), trailing whitespace and non-ASCII characters highlighted in
every window, trailing whitespace stripped on save (except in binary files, Markdown, and diffs), and `,` as the leader
key. A project whose `.editorconfig` sets `max_line_length` gets a second ruler just past that limit.

[home/.config/ruff/ruff.toml](home/.config/ruff/ruff.toml) sets Ruff's line length to 120 for Python files in no project
of their own, for `uv format`, `uvx ruff`, and VS Code alike; a project's own settings replace it.

[home/.curlrc](home/.curlrc) shows a single progress bar instead of curl's statistics table. curl reads it on every run,
scripts included, so keep it to display preferences; the helpers pass `--disable` so it never affects them.
[home/.Brewfile](home/.Brewfile) links to `~/.Brewfile`, the file `brew bundle --global` reads by default, so that
command and the `brew-bundle.sh` helper work from any directory.

[home/.hushlogin](home/.hushlogin) turns off the "Last login" banner that `login` prints at the start of each Terminal
window and SSH session; only its presence matters. macOS has no command-line setting for Terminal or iTerm2 fonts, so
set the profile's font to MesloLGL Nerd Font, which the Brewfile installs, for the prompt's glyphs to render. The
prompt's colors need a terminal that passes 24-bit color through: iTerm2 does, and Apple Terminal does from macOS 26,
while earlier releases show at most 256 colors. Run `truecolor` to check; a smooth gradient means the terminal, and tmux
if it is running, pass 24-bit color through.

## Customize

Keep personal and machine-specific settings out of this repository, in places homeskillet never manages:

| To change | Where |
| --- | --- |
| Environment, aliases, functions for one machine | `~/.zshrc.d/local.zsh`, created by the `local` setup step with commented examples of the supported overrides and then yours; it loads in alphabetical order with the snippets, so its assignments override defaults set before it, and `${VAR:-value}` defaults set after it yield to it |
| Git name, email, signing key, credential helper | `~/.gitconfig`, created by the `gitconfig` setup step and then yours: `git config --global` writes there; `init-gitconfig.sh --force` backs it up and writes a fresh starter |
| Prompt theme | `OHMYPOSH_THEME` in `local.zsh`, which loads before `oh-my-posh.zsh`: a theme's name from `~/.config/oh-my-posh/themes`, such as `bubbles`, or a path to any theme file; every bundled theme except `jandedobbeleer` starts with the date and time at the left |
| Another prompt, such as Starship | decline the `oh-my-posh` setup step, or set `OHMYPOSH_THEME=none`, and start yours in `local.zsh`; with neither, the system's own prompt stays |
| Go's `GOBIN`, `GOPATH`, or other settings | `go env -w`, which Go saves outside this repository |
| VS Code extensions | `extensions.txt` (standard), `extensions-ai.txt`, `extensions-additional.txt`, and `extensions-devtools.txt` in `home/.config/vscode/`, in your fork |
| Packages for one machine | `brew install`; `brew bundle` leaves packages that `~/.Brewfile` does not list alone |
| Completion list colors | `zstyle ':completion:*' list-colors ...` in `local.zsh`, replacing the whole list; see [Shell Snippets](#shell-snippets) |
| History sizes, archive location | `HISTSIZE` and `SAVEHIST` in `local.zsh`; `HISTARCHIVE` in a `~/.zshrc.d` file that sorts before `history.zsh`, such as `00-local.zsh` |
| Another font | `install-font.sh --cask NAME` for one `brew search --cask font-` lists, or `install-font.sh FILE` for one you have |
| Terminal font and colors | the Terminal or iTerm2 profile settings |

Shared settings belong in the repository files themselves: the clock format is the `time_format` of the theme's `time`
segment (a Go time layout), the shared package list is `home/.Brewfile`, and the editors and tools read the files under
`home/` described above. Edits there are shared by every machine that links this clone, so commit them deliberately.

## Troubleshooting

- **`link` reports `conflict`:** a real file or another link is in the way. Move it to a backup directory, as shown
  under [Install](#install), and rerun `link`.
- **VS Code asks to relaunch the terminal:** hover over the warning to see which extension asks. For Python, run
  `init-vscode.sh`. Python Debugger asks when you first open a Python file after the terminal, and has no setting to
  stop it; new terminals are not affected. If you do not debug Python, disable it in the Extensions view; the Python
  extension installs it again if you remove it.
- **The prompt shows boxes or question marks:** the terminal font is not a Nerd Font. Run the `meslo-nerd-font` setup
  step, then pick `MesloLGL Nerd Font` in the Terminal or iTerm2 profile's text settings.
- **No prompt theme:** check `oh-my-posh version`, and that `OHMYPOSH_THEME` names a theme that exists in
  `~/.config/oh-my-posh/themes`.
- **`brew` is not found:** `.zprofile` runs `brew shellenv` in login shells, which Terminal, iTerm2, and tmux start;
  open a new window, or run `zsh -l`. If Homebrew is missing, approve the `homebrew` setup step.
- **Homebrew completions are missing:** `compinit -i` skipped a directory that others can write to; fix it with `chmod
  -R go-w "$(brew --prefix)/share"`.
- **Homebrew refuses a formula from an untrusted tap:** declare the trust on the tap's line in `~/.Brewfile`, for one
  formula (`tap "user/repository", trusted: { formula: "name" }`) or for the whole tap (`trusted: true`), then run the
  `brew-bundle` step again. `brew trust --formula user/repository/name` also works, until `brew bundle cleanup` resets
  it.
- **A commit is blocked:** the hook prints each problem as `file:line: reason`, without the secret. Remove the secret,
  or for a reviewed false positive add a `secret-scan: allow` comment or a `!path` exception to `.gitignore`. `git
  commit --no-verify` skips the hook, but CI still runs the scan.
- **A commit is blocked by `pre-commit run`:** its output names each failed hook. A fixer (line endings, final newlines,
  trailing whitespace) has already fixed the file; review and stage the fix, then commit again. To skip one hook for a
  reviewed commit, name its id: `SKIP=check-yaml git commit`. A first commit without network access fails until
  `pre-commit install-hooks` has run.
- **An old command is missing from up-arrow or Ctrl+R:** the live history keeps the newest 100,000 entries. `hgrep
  PATTERN` searches the archive, which keeps every command since it started.
- **A new shell starts slowly:** time it with `time zsh -i -c exit`, and find the slow snippet with `zsh -x -i -c exit
  2>&1 | less`. `compinit`, `brew shellenv`, and the prompt run once per shell.
- **An edit to a linked file disappears:** an editor that still has the old version open can save it over the change.
  Reload the file from disk before saving.
- **Commits fail with `gpg failed to sign the data`:** the starter turned on signing because `gpg` had a secret key, but
  Git signs with the key for `user.email`. Point it at your key with `git config --global user.signingkey KEYID`, or
  turn signing off with `git config --global commit.gpgsign false`.
- **`git config --global` changed this repository:** `~/.gitconfig` did not exist, so Git wrote to the linked
  `~/.config/git/config`. Run the `gitconfig` setup step (or `init-gitconfig.sh`), move the new lines into
  `~/.gitconfig`, and restore the repository file with `git restore home/.config/git/config`.
- **Colors look wrong:** run `truecolor`; banding means the terminal shows at most 256 colors, as Apple Terminal does
  before macOS 26. In tmux, `tmux show -gv default-terminal` should print `tmux-256color`; if it prints
  `screen-256color`, this system lacks that terminfo entry, which the fallback handles.

## Requirements

macOS with its zsh and system Bash 3.2, which runs the helpers and the checks, and homeskillet v0.3.0 or later, which
added `homeskillet update`. Tools (Homebrew, Go, .NET, the cloud and infrastructure CLIs, uv, Oh My Posh, tmux, vim, VS
Code) and terminal applications are optional and installed separately or through the setup steps; anything missing is
skipped.

## Checks

```sh
/bin/bash tests/check.sh                        # startup files, snippets, helpers, hook, secret scan
/bin/bash tests/check.sh /path/to/homeskillet   # also link, status, unlink, and setup --dry-run
shellcheck home/.local/share/helpers/sh/*.sh scripts/*.sh tests/check.sh .githooks/pre-commit
```

`tests/check.sh` runs everything in an empty environment and temporary homes, with stand-ins for downloads, Homebrew,
and VS Code, so it installs nothing and never reads or changes your real home or Git config. A check whose tool is
missing, such as vim, tmux, or Oh My Posh, is reported as skipped. It stops at the first failure and exits 0 when every
check passes, 1 when one fails, and 2 on a usage error. ShellCheck has no zsh mode, so zsh files are checked with `zsh
-n`.

GitHub Actions runs the checks and ShellCheck on macOS on every push and pull request, with the homeskillet release
`HOMESKILLET_VERSION` in [checks.yml](.github/workflows/checks.yml) names; raise it when homeskillet releases a new
version.

[.pre-commit-config.yaml](.pre-commit-config.yaml) adds optional checks for [pre-commit](https://pre-commit.com), such
as YAML and JSON syntax, whitespace, executable bits, private keys, and emoji
([demojify](https://github.com/nicholashoule/demojify-sanitize)). When pre-commit is installed, the hook runs them on
staged files after its own checks; `pre-commit install` refuses to run, because `core.hooksPath` is set, and is not
needed:

```sh
pre-commit install-hooks    # once per clone, so commits never wait on the network
pre-commit run --all-files  # every check on every tracked file (SKIP=shellcheck without Docker)
pre-commit autoupdate       # refresh the pinned hook versions
```

Without zsh, such as on a Linux workstation, run the checks in a container; its image has no Git, so the secret scan and
hook checks are skipped:

```sh
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD:/repo:ro" \
  zshusers/zsh:5.9 bash /repo/tests/check.sh
```

For a manual sandbox, point the manager at an empty directory:

```sh
test_home=$(mktemp -d)
homeskillet link --repo . --home "$test_home"
homeskillet status --repo . --home "$test_home"
homeskillet unlink --repo . --home "$test_home"
```

## Contributing

[AGENTS.md](AGENTS.md) lists the conventions for changes: scope, snippet, function, and helper structure, documentation,
and the checks to run before finishing. [.editorconfig](.editorconfig) sets matching indentation and line endings in
editors that support it. [CODEOWNERS](CODEOWNERS) requests the owner's review on pull requests.

## License and Credits

Released under the [MIT License](LICENSE). The prompt themes in
[home/.config/oh-my-posh/themes/](home/.config/oh-my-posh/themes/) come from [Oh My
Posh](https://github.com/JanDeDobbeleer/oh-my-posh), also released under the MIT License. Every theme except
`jandedobbeleer` starts its top line with the date and time on a 12-hour clock (`Sun Oct 25 03:51:28 AM UTC 2026`):
`bubbles` and `bubblesextra` add it at the left and move the right side of that line to a line of its own when both do
not fit (`"overflow": "break"`), and `emodipt` shows the full date in its bracketed clock instead of only the time, and
the full path (`~/projects/app`) instead of `..` for each parent folder. `jandedobbeleer`, which keeps its clock on the
right, is the upstream file unchanged.
