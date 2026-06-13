#!/usr/bin/env bash

ap_die() {
  printf 'Error: %s\n' "$1" >&2
  exit 1
}

ap_validate_agent() {
  local agent="$1"
  [[ "$agent" == "codex" || "$agent" == "claude" ]]
}

ap_validate_mode() {
  local mode="$1"
  [[ "$mode" == "cli" || "$mode" == "desktop" ]]
}

ap_validate_profile_name() {
  local profile="$1"
  [[ "$profile" =~ ^[A-Za-z0-9_-]+$ ]]
}

ap_root_dir() {
  local agent="$1"

  if [[ -n "${AGENT_PROFILE_ROOT:-}" ]]; then
    printf '%s\n' "$AGENT_PROFILE_ROOT"
    return 0
  fi

  if [[ "$agent" == "codex" && -n "${CODEX_PROFILE_ROOT:-}" ]]; then
    printf '%s\n' "$CODEX_PROFILE_ROOT"
    return 0
  fi

  if [[ "$agent" == "claude" && -n "${CLAUDE_PROFILE_ROOT:-}" ]]; then
    printf '%s\n' "$CLAUDE_PROFILE_ROOT"
    return 0
  fi

  local source_dir
  source_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
  printf '%s\n' "$source_dir"
}

ap_profiles_dir() {
  local agent="$1"
  printf '%s/profiles\n' "$(ap_root_dir "$agent")"
}

ap_profile_path() {
  local agent="$1"
  local profile="$2"
  printf '%s/%s.conf\n' "$(ap_profiles_dir "$agent")" "$profile"
}

ap_reset_agent_vars() {
  local agent="$1"

  if [[ "$agent" == "codex" ]]; then
    CODEX_HOME=''
    CODEX_CLI_BIN=''
    CODEX_DESKTOP_USER_DATA_DIR=''
    CODEX_DESKTOP_APP=''
    return 0
  fi

  CLAUDE_CONFIG_DIR=''
  CLAUDE_CLI_BIN=''
  CLAUDE_DESKTOP_USER_DATA_DIR=''
  CLAUDE_DESKTOP_APP=''
}

ap_set_agent_defaults() {
  local agent="$1"

  if [[ "$agent" == "codex" ]]; then
    CODEX_HOME=''
    CODEX_CLI_BIN='codex'
    CODEX_DESKTOP_USER_DATA_DIR=''
    CODEX_DESKTOP_APP='/Applications/Codex.app'
    return 0
  fi

  CLAUDE_CONFIG_DIR=''
  CLAUDE_CLI_BIN='claude'
  CLAUDE_DESKTOP_USER_DATA_DIR=''
  CLAUDE_DESKTOP_APP='Claude'
}

ap_profile_supports_agent() {
  local agent="$1"
  local profile_path="$2"

  (
    ap_reset_agent_vars "$agent"
    # Profile files are trusted local shell config so paths can use $HOME naturally.
    # shellcheck source=/dev/null
    source "$profile_path"

    if [[ "$agent" == "codex" ]]; then
      [[ -n "${CODEX_HOME:-}" || -n "${CODEX_CLI_BIN:-}" || -n "${CODEX_DESKTOP_USER_DATA_DIR:-}" || -n "${CODEX_DESKTOP_APP:-}" ]]
      return $?
    fi

    [[ -n "${CLAUDE_CONFIG_DIR:-}" || -n "${CLAUDE_CLI_BIN:-}" || -n "${CLAUDE_DESKTOP_USER_DATA_DIR:-}" || -n "${CLAUDE_DESKTOP_APP:-}" ]]
  )
}

ap_list_profiles() {
  local agent="$1"
  local profiles_dir profile_file profile_name
  profiles_dir="$(ap_profiles_dir "$agent")"

  [[ -d "$profiles_dir" ]] || return 0

  while IFS= read -r profile_file; do
    profile_name="$(basename "$profile_file" .conf)"
    if ap_validate_profile_name "$profile_name" && ap_profile_supports_agent "$agent" "$profile_file"; then
      printf '%s\n' "$profile_name"
    fi
  done < <(find "$profiles_dir" -maxdepth 1 -type f -name '*.conf' -print | sort)
}

ap_profile_exists() {
  local agent="$1"
  local profile="$2"
  local profile_path

  ap_validate_profile_name "$profile" || return 1
  profile_path="$(ap_profile_path "$agent" "$profile")"
  [[ -f "$profile_path" ]] && ap_profile_supports_agent "$agent" "$profile_path"
}

ap_print_profiles() {
  local agent="$1"
  ap_list_profiles "$agent"
}

ap_select_profile() {
  local agent="$1"
  local requested="${2:-}"
  local profile count choice selected
  local profiles=()

  if [[ -n "$requested" ]]; then
    ap_validate_profile_name "$requested" || ap_die "Invalid profile '$requested'. Use letters, numbers, underscores, and hyphens."
    ap_profile_exists "$agent" "$requested" || ap_die "Unknown profile '$requested'. Run with 'agent-profile list $agent' to see available profiles."
    printf '%s\n' "$requested"
    return 0
  fi

  while IFS= read -r profile; do
    profiles+=("$profile")
  done < <(ap_list_profiles "$agent")

  count="${#profiles[@]}"
  if [[ "$count" -eq 0 ]]; then
    ap_die "No $agent profiles found in $(ap_profiles_dir "$agent")."
  fi

  if [[ "$count" -eq 1 ]]; then
    printf '%s\n' "${profiles[0]}"
    return 0
  fi

  printf 'Available %s profiles:\n' "$agent" >&2
  local i
  for ((i = 0; i < count; i++)); do
    printf '  %d) %s\n' "$((i + 1))" "${profiles[$i]}" >&2
  done
  printf 'Choose profile: ' >&2
  IFS= read -r choice

  if ! [[ "$choice" =~ ^[0-9]+$ ]]; then
    ap_die "Profile choice must be a number."
  fi

  if ((choice < 1 || choice > count)); then
    ap_die "Profile choice '$choice' is out of range."
  fi

  selected="${profiles[$((choice - 1))]}"
  printf '%s\n' "$selected"
}

ap_load_profile() {
  local agent="$1"
  local profile="$2"
  local profile_path

  ap_validate_profile_name "$profile" || ap_die "Invalid profile '$profile'. Use letters, numbers, underscores, and hyphens."
  profile_path="$(ap_profile_path "$agent" "$profile")"
  [[ -f "$profile_path" ]] || ap_die "Profile '$profile' not found at $profile_path."

  ap_set_agent_defaults "$agent"
  # Profile files are trusted local shell config so paths can use $HOME naturally.
  # shellcheck source=/dev/null
  source "$profile_path"
}

ap_require_desktop_profile() {
  local agent="$1"

  if [[ "$agent" == "codex" ]]; then
    [[ -n "${CODEX_DESKTOP_USER_DATA_DIR:-}" ]] || ap_die "Profile must set CODEX_DESKTOP_USER_DATA_DIR."
    [[ -n "${CODEX_DESKTOP_APP:-}" ]] || ap_die "Profile must set CODEX_DESKTOP_APP."
    return 0
  fi

  [[ -n "${CLAUDE_DESKTOP_USER_DATA_DIR:-}" ]] || ap_die "Profile must set CLAUDE_DESKTOP_USER_DATA_DIR."
  [[ -n "${CLAUDE_DESKTOP_APP:-}" ]] || ap_die "Profile must set CLAUDE_DESKTOP_APP."
}

ap_desktop_profile_running() {
  local agent="$1"
  local user_data_dir="$2"
  local process_name line

  if [[ "$agent" == "codex" ]]; then
    process_name='Codex'
  else
    process_name='Claude'
  fi

  while IFS= read -r line; do
    if [[ "$line" == *"--user-data-dir=$user_data_dir"* ]] || [[ "$line" == *"--user-data-dir $user_data_dir"* ]]; then
      return 0
    fi
  done < <(pgrep -af "$process_name" 2>/dev/null || true)

  return 1
}

ap_export_home_var() {
  local agent="$1"

  if [[ "$agent" == "codex" ]]; then
    if [[ -n "${CODEX_HOME:-}" ]]; then
      export CODEX_HOME
    else
      unset CODEX_HOME
    fi
    return 0
  fi

  if [[ -n "${CLAUDE_CONFIG_DIR:-}" ]]; then
    export CLAUDE_CONFIG_DIR
  else
    unset CLAUDE_CONFIG_DIR
  fi
}

ap_run_cli() {
  local agent="$1"
  local profile_arg="${2:-}"
  shift 2

  local profile
  profile="$(ap_select_profile "$agent" "$profile_arg")"
  ap_load_profile "$agent" "$profile"
  ap_export_home_var "$agent"

  if [[ "$agent" == "codex" ]]; then
    exec "${CODEX_CLI_BIN:-codex}" "$@"
  fi

  exec "${CLAUDE_CLI_BIN:-claude}" "$@"
}

ap_run_desktop() {
  local agent="$1"
  local profile_arg="${2:-}"
  shift 2

  if [[ $# -gt 0 ]]; then
    ap_die "$agent desktop does not accept extra arguments."
  fi

  local profile
  profile="$(ap_select_profile "$agent" "$profile_arg")"
  ap_load_profile "$agent" "$profile"
  ap_require_desktop_profile "$agent"

  if [[ "$agent" == "codex" ]]; then
    if ap_desktop_profile_running "$agent" "$CODEX_DESKTOP_USER_DATA_DIR"; then
      osascript -e 'tell application "Codex" to activate'
      exit 0
    fi

    ap_export_home_var "$agent"
    open -na "$CODEX_DESKTOP_APP" --args "--user-data-dir=$CODEX_DESKTOP_USER_DATA_DIR"
    return 0
  fi

  if ap_desktop_profile_running "$agent" "$CLAUDE_DESKTOP_USER_DATA_DIR"; then
    osascript -e 'tell application "Claude" to activate'
    exit 0
  fi

  ap_export_home_var "$agent"
  open -n -a "$CLAUDE_DESKTOP_APP" --args "--user-data-dir=$CLAUDE_DESKTOP_USER_DATA_DIR"
}

ap_usage() {
  local command_name="$1"
  cat <<USAGE
Usage:
  $command_name <codex|claude> <cli|desktop> [profile] [args...]
  $command_name list [codex|claude|all]
  $command_name --help

Examples:
  $command_name codex cli work status --quiet
  $command_name claude cli personal --version
  $command_name codex desktop work
  $command_name list all

If no profile is provided, the command uses the only configured profile or prompts.
USAGE
}
