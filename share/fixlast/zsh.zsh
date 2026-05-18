# Zsh integration for fixlast. Source this file from ~/.zshrc.
# It records command boundaries and, by default, starts the interactive shell
# under script(1) so command output is available later.

[[ -o interactive ]] || return 0

if [[ -n "${__FIXLAST_ZSH_LOADED:-}" ]]; then
  return 0
fi
__FIXLAST_ZSH_LOADED=1

__fixlast_state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/fixlast"
__fixlast_log_dir="$__fixlast_state_dir/logs"

__fixlast_b64() {
  printf '%s' "$1" | base64 | tr -d '\n'
}

__fixlast_mkdirs() {
  umask 077
  mkdir -p "$__fixlast_state_dir" "$__fixlast_log_dir" 2>/dev/null || return 1
  chmod 700 "$__fixlast_state_dir" "$__fixlast_log_dir" 2>/dev/null || true
}

__fixlast_new_session_id() {
  printf 'zsh-%s-%s-%s' "$$" "$(date +%s%N 2>/dev/null || date +%s)" "$RANDOM"
}

__fixlast_start_script_if_needed() {
  [[ "${FIXLAST_CAPTURE:-script}" == "script" ]] || return 0
  [[ -z "${FIXLAST_SCRIPT_ACTIVE:-}" ]] || return 0
  [[ -z "${FIXLAST_NO_SCRIPT:-}" ]] || return 0
  [[ -t 0 && -t 1 ]] || return 0
  command -v script >/dev/null 2>&1 || return 0

  __fixlast_mkdirs || return 0
  export FIXLAST_SESSION_ID="${FIXLAST_SESSION_ID:-$(__fixlast_new_session_id)}"
  export FIXLAST_TYPESCRIPT="$__fixlast_log_dir/session-$FIXLAST_SESSION_ID.log"
  export FIXLAST_SCRIPT_ACTIVE=1

  local shell_path="${commands[zsh]:-${SHELL:-zsh}}"
  exec script -q -f -c "$shell_path -i" "$FIXLAST_TYPESCRIPT"
}

__fixlast_start_script_if_needed

export FIXLAST_SESSION_ID="${FIXLAST_SESSION_ID:-$(__fixlast_new_session_id)}"
export FIXLAST_TYPESCRIPT="${FIXLAST_TYPESCRIPT:-}"

__fixlast_skip_command() {
  local cmd=$1
  [[ -z "$cmd" ]] && return 0
  [[ "${FIXLAST_DISABLE:-}" == "1" ]] && return 0

  case "$cmd" in
    fixlast|fixlast\ *|*/fixlast|*/fixlast\ *|command\ fixlast|command\ fixlast\ *|command\ */fixlast|command\ */fixlast\ *|noglob\ fixlast|noglob\ fixlast\ *)
      return 0
      ;;
  esac
  return 1
}

__fixlast_zsh_preexec() {
  emulate -L zsh
  local cmd=$1
  local id current tmp

  __fixlast_skip_command "$cmd" && return 0
  __fixlast_mkdirs || return 0

  id="$FIXLAST_SESSION_ID-$(date +%s%N 2>/dev/null || date +%s)-$RANDOM"
  current="$__fixlast_state_dir/current.$FIXLAST_SESSION_ID.env"
  tmp="$current.$$"

  {
    printf 'CURRENT_ID=%q\n' "$id"
    printf 'CURRENT_COMMAND_B64=%q\n' "$(__fixlast_b64 "$cmd")"
    printf 'CURRENT_CWD_B64=%q\n' "$(__fixlast_b64 "$PWD")"
    printf 'CURRENT_LOG_B64=%q\n' "$(__fixlast_b64 "${FIXLAST_TYPESCRIPT:-}")"
    printf 'CURRENT_SHELL=%q\n' "zsh"
    printf 'CURRENT_TIME=%q\n' "$(date -Is 2>/dev/null || date)"
    printf 'CURRENT_COMMAND_CAPTURED=%q\n' "1"
  } > "$tmp" 2>/dev/null && mv "$tmp" "$current" 2>/dev/null

  printf '\033]777;fixlast-start;%s;%s\a' "$id" "$(__fixlast_b64 "$cmd")"
}

__fixlast_zsh_precmd() {
  local exit_status=$?
  emulate -L zsh
  local current last tmp

  current="$__fixlast_state_dir/current.$FIXLAST_SESSION_ID.env"
  [[ -r "$current" ]] || return "$exit_status"

  source "$current" 2>/dev/null || return "$exit_status"

  last="$__fixlast_state_dir/last.env"
  tmp="$last.$$"
  {
    printf 'LAST_ID=%q\n' "${CURRENT_ID:-}"
    printf 'LAST_STATUS=%q\n' "$exit_status"
    printf 'LAST_COMMAND_B64=%q\n' "${CURRENT_COMMAND_B64:-}"
    printf 'LAST_CWD_B64=%q\n' "${CURRENT_CWD_B64:-}"
    printf 'LAST_LOG_B64=%q\n' "${CURRENT_LOG_B64:-}"
    printf 'LAST_SHELL=%q\n' "${CURRENT_SHELL:-zsh}"
    printf 'LAST_TIME=%q\n' "${CURRENT_TIME:-}"
    printf 'LAST_COMMAND_CAPTURED=%q\n' "${CURRENT_COMMAND_CAPTURED:-1}"
  } > "$tmp" 2>/dev/null && mv "$tmp" "$last" 2>/dev/null

  rm -f "$current" 2>/dev/null || true
  printf '\033]777;fixlast-end;%s;%s\a' "${CURRENT_ID:-}" "$exit_status"
  return "$exit_status"
}

autoload -Uz add-zsh-hook
add-zsh-hook preexec __fixlast_zsh_preexec
add-zsh-hook precmd __fixlast_zsh_precmd
