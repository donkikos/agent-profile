# Agent Profile Launchers

Small macOS shell launchers for running Codex and Claude with named local profiles.

Profiles live in `profiles/*.conf`. Each profile can define Codex settings, Claude settings, or both.

## Usage

```sh
bin/agent-profile <codex|claude> <cli|desktop> [profile] [args...]
bin/agent-profile list [codex|claude|all]
```

Examples:

```sh
bin/agent-profile codex cli work status --quiet
bin/agent-profile codex desktop work

bin/agent-profile claude cli personal --version
bin/agent-profile claude desktop personal

bin/agent-profile list all
bin/agent-profile list codex
```

If no profile is passed:

- one matching profile: used automatically
- multiple matching profiles: numbered prompt

CLI mode forwards extra arguments to the selected agent. Desktop mode does not accept extra arguments.

## Profile Config

Tracked examples:

- `profiles/personal.conf`
- `profiles/work.conf`

Codex keys:

```sh
CODEX_HOME="$HOME/.codex-work"
CODEX_DESKTOP_USER_DATA_DIR="$HOME/Library/Application Support/Codex-Work"
CODEX_DESKTOP_APP="/Applications/Codex.app"
CODEX_CLI_BIN="codex"
```

Claude keys:

```sh
CLAUDE_CONFIG_DIR="$HOME/.claude-work"
CLAUDE_DESKTOP_USER_DATA_DIR="$HOME/Library/Application Support/Claude-Work"
CLAUDE_DESKTOP_APP="Claude"
CLAUDE_CLI_BIN="claude"
```

Missing app keys are allowed. A profile with only Codex keys is ignored by Claude commands, and a profile with only Claude keys is ignored by Codex commands.

## Local Profiles

Extra profile configs are intentionally ignored by git:

```gitignore
profiles/*.conf
!profiles/personal.conf
!profiles/work.conf
```

Create private profiles locally without committing them:

```sh
cp profiles/work.conf profiles/client.conf
$EDITOR profiles/client.conf
```

## Desktop Behavior

Desktop commands check running process arguments for the configured `--user-data-dir`.

If the requested profile is already running, the app is focused. Otherwise a new app instance is launched with that profile's config directory.

## Symlinks

The scripts resolve their real path before loading config, so the main command can be symlinked:

```sh
ln -s "$PWD/bin/agent-profile" ~/.local/bin/agent-profile
```
