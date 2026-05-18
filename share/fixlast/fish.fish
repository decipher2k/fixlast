# Fish integration for fixlast. Source this file from ~/.config/fish/config.fish.
# It records command boundaries and, by default, starts the interactive shell
# under script(1) so command output is available later.

status is-interactive; or return 0

if set -q __FIXLAST_FISH_LOADED
    return 0
end
set -g __FIXLAST_FISH_LOADED 1

set -g __fixlast_state_dir (set -q XDG_STATE_HOME; and printf '%s/fixlast' "$XDG_STATE_HOME"; or printf '%s/.local/state/fixlast' "$HOME")
set -g __fixlast_log_dir "$__fixlast_state_dir/logs"

function __fixlast_b64
    printf '%s' "$argv[1]" | base64 | tr -d '\n'
end

function __fixlast_mkdirs
    umask 077
    mkdir -p "$__fixlast_state_dir" "$__fixlast_log_dir" 2>/dev/null; or return 1
    chmod 700 "$__fixlast_state_dir" "$__fixlast_log_dir" 2>/dev/null; or true
end

function __fixlast_now
    set -l value (date +%s%N 2>/dev/null)
    if test -z "$value"
        set value (date +%s)
    end
    printf '%s' "$value"
end

function __fixlast_new_session_id
    printf 'fish-%s-%s-%s' "$fish_pid" (__fixlast_now) (random)
end

function __fixlast_start_script_if_needed
    set -l capture script
    if set -q FIXLAST_CAPTURE
        set capture "$FIXLAST_CAPTURE"
    end

    test "$capture" = script; or return 0
    not set -q FIXLAST_SCRIPT_ACTIVE; or return 0
    not set -q FIXLAST_NO_SCRIPT; or return 0
    isatty stdin; or return 0
    isatty stdout; or return 0
    command -q script; or return 0

    __fixlast_mkdirs; or return 0
    if not set -q FIXLAST_SESSION_ID
        set -gx FIXLAST_SESSION_ID (__fixlast_new_session_id)
    end
    set -gx FIXLAST_TYPESCRIPT "$__fixlast_log_dir/session-$FIXLAST_SESSION_ID.log"
    set -gx FIXLAST_SCRIPT_ACTIVE 1

    set -l fish_path (status fish-path)
    set -l shell_cmd (string escape -- "$fish_path")" -i"
    exec script -q -f -c "$shell_cmd" "$FIXLAST_TYPESCRIPT"
end

__fixlast_start_script_if_needed

if not set -q FIXLAST_SESSION_ID
    set -gx FIXLAST_SESSION_ID (__fixlast_new_session_id)
end
if not set -q FIXLAST_TYPESCRIPT
    set -gx FIXLAST_TYPESCRIPT ''
end

function __fixlast_skip_command
    set -l cmd "$argv[1]"
    test -n "$cmd"; or return 0
    if set -q FIXLAST_DISABLE; and test "$FIXLAST_DISABLE" = 1
        return 0
    end

    switch "$cmd"
        case fixlast 'fixlast *' '*/fixlast' '*/fixlast *' \
             'command fixlast' 'command fixlast *' 'command */fixlast' 'command */fixlast *'
            return 0
    end
    return 1
end

function __fixlast_write_last_env
    set -l last_file "$__fixlast_state_dir/last.env"
    set -l tmp "$last_file.$fish_pid"

    begin
        printf "LAST_ID='%s'\n" "$argv[1]"
        printf "LAST_STATUS='%s'\n" "$argv[2]"
        printf "LAST_COMMAND_B64='%s'\n" "$argv[3]"
        printf "LAST_CWD_B64='%s'\n" "$argv[4]"
        printf "LAST_LOG_B64='%s'\n" "$argv[5]"
        printf "LAST_SHELL='%s'\n" fish
        printf "LAST_TIME='%s'\n" "$argv[6]"
        printf "LAST_COMMAND_CAPTURED='%s'\n" 1
    end > "$tmp"; and mv "$tmp" "$last_file" 2>/dev/null
end

function __fixlast_fish_preexec --on-event fish_preexec
    set -l cmd "$argv[1]"
    __fixlast_skip_command "$cmd"; and return 0
    __fixlast_mkdirs; or return 0

    set -l id "$FIXLAST_SESSION_ID-"(__fixlast_now)"-"(random)
    set -l command_b64 (__fixlast_b64 "$cmd")
    set -l cwd_b64 (__fixlast_b64 "$PWD")
    set -l log_b64 (__fixlast_b64 "$FIXLAST_TYPESCRIPT")
    set -l started_at (date -Is 2>/dev/null; or date)

    set -g __fixlast_current_id "$id"
    set -g __fixlast_current_command_b64 "$command_b64"
    set -g __fixlast_current_cwd_b64 "$cwd_b64"
    set -g __fixlast_current_log_b64 "$log_b64"
    set -g __fixlast_current_time "$started_at"

    printf '\033]777;fixlast-start;%s;%s\a' "$id" "$command_b64"
end

function __fixlast_fish_postexec --on-event fish_postexec
    set -l exit_status $status

    set -q __fixlast_current_id; or return "$exit_status"

    set -l current_id "$__fixlast_current_id"
    __fixlast_mkdirs; and __fixlast_write_last_env \
        "$current_id" \
        "$exit_status" \
        "$__fixlast_current_command_b64" \
        "$__fixlast_current_cwd_b64" \
        "$__fixlast_current_log_b64" \
        "$__fixlast_current_time"

    set -e __fixlast_current_id
    set -e __fixlast_current_command_b64
    set -e __fixlast_current_cwd_b64
    set -e __fixlast_current_log_b64
    set -e __fixlast_current_time

    printf '\033]777;fixlast-end;%s;%s\a' "$current_id" "$exit_status"
    return "$exit_status"
end

function __fixlast_fish_posterror --on-event fish_posterror
    set -l exit_status $status
    set -l cmd "$argv[1]"
    __fixlast_skip_command "$cmd"; and return "$exit_status"
    __fixlast_mkdirs; or return "$exit_status"

    set -l id "$FIXLAST_SESSION_ID-"(__fixlast_now)"-"(random)
    set -l command_b64 (__fixlast_b64 "$cmd")
    set -l cwd_b64 (__fixlast_b64 "$PWD")
    set -l started_at (date -Is 2>/dev/null; or date)

    # fish_preexec is not emitted for syntax errors, so no reliable output
    # boundary exists. Record the command/status and let fixlast explain this.
    __fixlast_write_last_env \
        "$id" \
        "$exit_status" \
        "$command_b64" \
        "$cwd_b64" \
        '' \
        "$started_at"

    return "$exit_status"
end
