# Bash integration for fixlast. Source this file from ~/.bashrc.
# It records command boundaries and, by default, starts the interactive shell
# under script(1) so command output is available later.

if [[ $- != *i* ]]; then
  return 0 2>/dev/null || exit 0
fi

if [[ -n "${__FIXLAST_BASH_LOADED:-}" ]]; then
  return 0 2>/dev/null || exit 0
fi
__FIXLAST_BASH_LOADED=1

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
  printf 'bash-%s-%s-%s' "$$" "$(date +%s%N 2>/dev/null || date +%s)" "$RANDOM"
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

  # util-linux script creates a PTY, preserving interactive program behavior.
  exec script -q -f -c "${BASH:-${SHELL:-bash}} -i" "$FIXLAST_TYPESCRIPT"
}

__fixlast_start_script_if_needed

export FIXLAST_SESSION_ID="${FIXLAST_SESSION_ID:-$(__fixlast_new_session_id)}"
export FIXLAST_TYPESCRIPT="${FIXLAST_TYPESCRIPT:-}"

__fixlast_skip_command() {
  local cmd=$1
  [[ -z "$cmd" ]] && return 0
  [[ "${FIXLAST_DISABLE:-}" == "1" ]] && return 0

  case "$cmd" in
    fixlast|fixlast\ *|*/fixlast|*/fixlast\ *|command\ fixlast|command\ fixlast\ *|command\ */fixlast|command\ */fixlast\ *)
      return 0
      ;;
  esac
  return 1
}

__fixlast_write_current() {
  local cmd=$1
  local captured=$2
  local hist_no=$3
  local id current tmp

  __fixlast_mkdirs || return 0
  id="$FIXLAST_SESSION_ID-$(date +%s%N 2>/dev/null || date +%s)-$RANDOM"
  current="$__fixlast_state_dir/current.$FIXLAST_SESSION_ID.env"
  tmp="$current.$$"

  {
    printf 'CURRENT_ID=%q\n' "$id"
    printf 'CURRENT_COMMAND_B64=%q\n' "$(__fixlast_b64 "$cmd")"
    printf 'CURRENT_CWD_B64=%q\n' "$(__fixlast_b64 "$PWD")"
    printf 'CURRENT_LOG_B64=%q\n' "$(__fixlast_b64 "${FIXLAST_TYPESCRIPT:-}")"
    printf 'CURRENT_SHELL=%q\n' "bash"
    printf 'CURRENT_TIME=%q\n' "$(date -Is 2>/dev/null || date)"
    printf 'CURRENT_COMMAND_CAPTURED=%q\n' "$captured"
    printf 'CURRENT_HIST_NO=%q\n' "$hist_no"
  } > "$tmp" 2>/dev/null && mv "$tmp" "$current" 2>/dev/null

  printf '\033]777;fixlast-start;%s;%s\a' "$id" "$(__fixlast_b64 "$cmd")"
}

__fixlast_bash_preexec() {
  local hist_line hist_no cmd session_file prev_hist_no captured

  hist_line=$(HISTTIMEFORMAT= history 1 2>/dev/null)
  hist_no=$(printf '%s' "$hist_line" | sed -E 's/^ *([0-9]+).*/\1/')
  cmd=$(printf '%s' "$hist_line" | sed -E 's/^ *[0-9]+[*]? +//')

  __fixlast_skip_command "$cmd" && return 0

  captured=1
  session_file="$__fixlast_state_dir/session.$FIXLAST_SESSION_ID.env"
  prev_hist_no=
  if [[ -r "$session_file" ]]; then
    # shellcheck disable=SC1090
    . "$session_file" 2>/dev/null || true
    prev_hist_no="${LAST_BASH_HIST_NO:-}"
  fi

  if [[ -n "$hist_no" && -n "$prev_hist_no" && "$hist_no" == "$prev_hist_no" ]]; then
    captured=0
    cmd="[Bash hat diesen Befehl nicht in der History gespeichert. Vermutlich greift HISTCONTROL=ignorespace/ignoreboth oder ein aehnlicher Mechanismus.]"
  fi

  __fixlast_write_current "$cmd" "$captured" "$hist_no"
}

__fixlast_bash_precmd() {
  local status=$?
  local current last tmp session_file

  current="$__fixlast_state_dir/current.$FIXLAST_SESSION_ID.env"
  [[ -r "$current" ]] || return "$status"

  # shellcheck disable=SC1090
  . "$current" 2>/dev/null || return "$status"

  last="$__fixlast_state_dir/last.env"
  tmp="$last.$$"
  {
    printf 'LAST_ID=%q\n' "${CURRENT_ID:-}"
    printf 'LAST_STATUS=%q\n' "$status"
    printf 'LAST_COMMAND_B64=%q\n' "${CURRENT_COMMAND_B64:-}"
    printf 'LAST_CWD_B64=%q\n' "${CURRENT_CWD_B64:-}"
    printf 'LAST_LOG_B64=%q\n' "${CURRENT_LOG_B64:-}"
    printf 'LAST_SHELL=%q\n' "${CURRENT_SHELL:-bash}"
    printf 'LAST_TIME=%q\n' "${CURRENT_TIME:-}"
    printf 'LAST_COMMAND_CAPTURED=%q\n' "${CURRENT_COMMAND_CAPTURED:-1}"
  } > "$tmp" 2>/dev/null && mv "$tmp" "$last" 2>/dev/null

  session_file="$__fixlast_state_dir/session.$FIXLAST_SESSION_ID.env"
  {
    printf 'LAST_BASH_HIST_NO=%q\n' "${CURRENT_HIST_NO:-}"
  } > "$session_file" 2>/dev/null || true

  rm -f "$current" 2>/dev/null || true
  printf '\033]777;fixlast-end;%s;%s\a' "${CURRENT_ID:-}" "$status"
  return "$status"
}

if [[ ${BASH_VERSINFO[0]:-0} -gt 4 || ( ${BASH_VERSINFO[0]:-0} -eq 4 && ${BASH_VERSINFO[1]:-0} -ge 4 ) ]]; then
  PS0='$(__fixlast_bash_preexec)'"${PS0-}"
else
  printf 'fixlast: Bash 4.4+ is required for transparent Bash capture via PS0.\n' >&2
fi

if declare -p PROMPT_COMMAND 2>/dev/null | grep -q '^declare -[^ ]*a'; then
  PROMPT_COMMAND=(__fixlast_bash_precmd "${PROMPT_COMMAND[@]}")
else
  if [[ -n "${PROMPT_COMMAND:-}" ]]; then
    PROMPT_COMMAND="__fixlast_bash_precmd; $PROMPT_COMMAND"
  else
    PROMPT_COMMAND="__fixlast_bash_precmd"
  fi
fi
