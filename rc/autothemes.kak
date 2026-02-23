# autothemes.kak — auto-switch Kakoune colorscheme based on OS dark/light mode
# https://github.com/kaki/kakoune-autothemes

# Capture plugin root at source time (%val{source} is only valid here)
declare-option -hidden str autothemes_root %sh{dirname "$kak_source"}

provide-module autothemes %{

# --- Options ---
declare-option str autothemes_dark_theme 'default'
declare-option str autothemes_light_theme 'default'
declare-option str autothemes_fallback 'auto'
declare-option -hidden str autothemes_current_mode ''
declare-option -hidden bool autothemes_enabled false

# --- Commands ---

define-command autothemes-enable -docstring 'Enable automatic dark/light theme switching' %{
    evaluate-commands %sh{
        if [ "$kak_opt_autothemes_enabled" = true ]; then
            printf 'echo -debug "autothemes: already enabled"\n'
            exit 0
        fi
    }
    set-option global autothemes_enabled true

    # Initial detection
    autothemes-detect-once

    # Start watcher or register FocusIn fallback
    evaluate-commands %sh{
        fallback="$kak_opt_autothemes_fallback"
        root="$kak_opt_autothemes_root"

        start_watcher() {
            case "$(uname)" in
                Darwin)
                    # Search for the dark-mode-watcher binary
                    watcher=""
                    for candidate in \
                        "$root/dark-mode-watcher" \
                        "$root/../src/dark-mode-watcher" \
                        "$root/../bin/dark-mode-watcher"; do
                        if [ -x "$candidate" ]; then
                            watcher="$candidate"
                            break
                        fi
                    done
                    if [ -z "$watcher" ]; then
                        return 1
                    fi
                    pidfile="/tmp/kakoune-autothemes-${kak_session}.pid"
                    fifopath="/tmp/kakoune-autothemes-fifo-${kak_session}"
                    rm -f "$fifopath"
                    mkfifo -m 600 "$fifopath" || return 1
                    {
                        trap 'kill "$watcher_pid" 2>/dev/null; rm -f "$fifopath"; exit 1' TERM
                        trap 'kill "$watcher_pid" 2>/dev/null; rm -f "$fifopath"' EXIT
                        "$watcher" > "$fifopath" &
                        watcher_pid=$!
                        sleep 0.1
                        if ! kill -0 "$watcher_pid" 2>/dev/null; then
                            rm -f "$fifopath"
                            exit 1
                        fi
                        while read -r mode; do
                            printf "autothemes-apply '%s'\n" "$mode" | kak -p "$kak_session" 2>/dev/null || break
                        done < "$fifopath"
                        rm -f "$fifopath"
                    } </dev/null >/dev/null 2>&1 &
                    printf '%s\n' "$!" > "$pidfile"
                    printf 'echo -debug "autothemes: macOS watcher started (pid %s)"\n' "$!"
                    ;;
                Linux)
                    if ! command -v dbus-monitor >/dev/null 2>&1; then
                        return 1
                    fi
                    if ! command -v darkman >/dev/null 2>&1; then
                        return 1
                    fi
                    pidfile="/tmp/kakoune-autothemes-${kak_session}.pid"
                    fifopath="/tmp/kakoune-autothemes-fifo-${kak_session}"
                    rm -f "$fifopath"
                    mkfifo -m 600 "$fifopath" || return 1
                    {
                        trap 'kill "$watcher_pid" 2>/dev/null; rm -f "$fifopath"; exit 1' TERM
                        trap 'kill "$watcher_pid" 2>/dev/null; rm -f "$fifopath"' EXIT
                        dbus-monitor --session \
                            "type='signal',interface='nl.whynothugo.darkman',member='ModeChanged'" > "$fifopath" 2>/dev/null &
                        watcher_pid=$!
                        sleep 0.1
                        if ! kill -0 "$watcher_pid" 2>/dev/null; then
                            rm -f "$fifopath"
                            exit 1
                        fi
                        while read -r line; do
                            case "$line" in
                                *'"dark"'*)  printf "autothemes-apply 'dark'\n"  | kak -p "$kak_session" 2>/dev/null || break ;;
                                *'"light"'*) printf "autothemes-apply 'light'\n" | kak -p "$kak_session" 2>/dev/null || break ;;
                            esac
                        done < "$fifopath"
                        rm -f "$fifopath"
                    } </dev/null >/dev/null 2>&1 &
                    printf '%s\n' "$!" > "$pidfile"
                    printf 'echo -debug "autothemes: dbus-monitor watcher started (pid %s)"\n' "$!"
                    ;;
                *)
                    return 1
                    ;;
            esac
            return 0
        }

        register_focusin() {
            printf 'hook -group autothemes global FocusIn .* "autothemes-detect-once"\n'
            printf 'echo -debug "autothemes: FocusIn fallback registered"\n'
        }

        case "$fallback" in
            watcher)
                start_watcher || printf 'echo -debug "autothemes: watcher not available"\n'
                ;;
            polling)
                register_focusin
                ;;
            *)  # auto
                start_watcher || register_focusin
                ;;
        esac
    }

    # Clean up on session end
    hook -group autothemes global KakEnd .* %{
        nop %sh{
            pidfile="/tmp/kakoune-autothemes-${kak_session}.pid"
            fifopath="/tmp/kakoune-autothemes-fifo-${kak_session}"
            if [ -f "$pidfile" ]; then
                pid=$(cat "$pidfile")
                case "$pid" in
                    ''|*[!0-9]*) ;;
                    *) kill "$pid" 2>/dev/null ;;
                esac
                rm -f "$pidfile"
            fi
            rm -f "$fifopath"
            rm -f "/tmp/kakoune-autothemes-throttle-${kak_session}"
        }
    }
}

define-command autothemes-disable -docstring 'Disable automatic dark/light theme switching' %{
    set-option global autothemes_enabled false
    remove-hooks global autothemes
    nop %sh{
        pidfile="/tmp/kakoune-autothemes-${kak_session}.pid"
        fifopath="/tmp/kakoune-autothemes-fifo-${kak_session}"
        if [ -f "$pidfile" ]; then
            pid=$(cat "$pidfile")
            case "$pid" in
                ''|*[!0-9]*) ;;
                *) kill "$pid" 2>/dev/null ;;
            esac
            rm -f "$pidfile"
        fi
        rm -f "$fifopath"
        rm -f "/tmp/kakoune-autothemes-throttle-${kak_session}"
    }
    echo -debug 'autothemes: disabled'
}

define-command autothemes-reload -docstring 'Manually re-detect and apply the current OS mode' %{
    evaluate-commands %sh{
        # Reset throttle so detection runs immediately
        rm -f "/tmp/kakoune-autothemes-throttle-${kak_session}"
    }
    autothemes-detect-once
}

define-command -hidden autothemes-apply -params 1 %{
    evaluate-commands %sh{
        if [ "$kak_opt_autothemes_enabled" != true ]; then
            exit 0
        fi

        mode="$1"

        # Validate mode
        case "$mode" in
            dark|light) ;;
            *) exit 0 ;;
        esac

        # Skip if mode unchanged
        if [ "$mode" = "$kak_opt_autothemes_current_mode" ]; then
            exit 0
        fi

        # Apply theme
        if [ "$mode" = dark ]; then
            theme="$kak_opt_autothemes_dark_theme"
        else
            theme="$kak_opt_autothemes_light_theme"
        fi

        printf "set-option global autothemes_current_mode '%s'\n" "$mode"
        printf "colorscheme '%s'\n" "$theme"
        printf "trigger-user-hook autothemes-%s\n" "$mode"
        printf "echo -debug 'autothemes: switched to %s (colorscheme %s)'\n" "$mode" "$theme"
    }
}

define-command -hidden autothemes-detect-once %{
    evaluate-commands %sh{
        # Throttle: skip if last detection was less than 5 seconds ago
        throttle_file="/tmp/kakoune-autothemes-throttle-${kak_session}"
        now=$(date +%s)
        if [ -f "$throttle_file" ]; then
            last=$(cat "$throttle_file")
            elapsed=$((now - last))
            if [ "$elapsed" -lt 5 ]; then
                exit 0
            fi
        fi
        printf '%s' "$now" > "$throttle_file"

        # OS detection
        mode=""
        case "$(uname)" in
            Darwin)
                if defaults read -g AppleInterfaceStyle >/dev/null 2>&1; then
                    mode="dark"
                else
                    mode="light"
                fi
                ;;
            Linux)
                if command -v darkman >/dev/null 2>&1; then
                    result=$(darkman get 2>/dev/null)
                    case "$result" in
                        dark|light) mode="$result" ;;
                    esac
                fi
                ;;
        esac

        if [ -n "$mode" ]; then
            printf "autothemes-apply '%s'\n" "$mode"
        fi
    }
}

} # end provide-module

require-module autothemes
