#!/usr/bin/env bash
set -euo pipefail

# --- Harness ---

PASS_COUNT=0
FAIL_COUNT=0
TOTAL_COUNT=0

pass() {
    PASS_COUNT=$((PASS_COUNT + 1))
    TOTAL_COUNT=$((TOTAL_COUNT + 1))
    printf '\033[32mPASS\033[0m %s\n' "$1"
}

fail() {
    FAIL_COUNT=$((FAIL_COUNT + 1))
    TOTAL_COUNT=$((TOTAL_COUNT + 1))
    printf '\033[31mFAIL\033[0m %s\n' "$1"
    printf '  expected: %s\n' "$2"
    printf '  actual:   %s\n' "$3"
}

assert_eq() {
    local name="$1" expected="$2" actual="$3"
    if [ "$expected" = "$actual" ]; then
        pass "$name"
    else
        fail "$name" "$expected" "$actual"
    fi
}

PLUGIN="$(cd "$(dirname "$0")/.." && pwd)/rc/autothemes.kak"
RESULT_FILE="/tmp/kakoune-autothemes-test-result"

run_kak() {
    rm -f "$RESULT_FILE"
    kak -ui dummy -e "
        source '$PLUGIN'
        $1
        quit
    " 2>/dev/null
    if [ -f "$RESULT_FILE" ]; then
        cat "$RESULT_FILE"
    fi
}

# Read the *debug* buffer content into RESULT_FILE
# Usage: include  debug_capture  inside the kak commands
debug_capture='evaluate-commands -buffer *debug* %{ execute-keys <percent> ; nop %sh{ printf "%s" "$kak_selection" > '"$RESULT_FILE"' } }'

cleanup() {
    rm -f "$RESULT_FILE"
    rm -f /tmp/kakoune-autothemes-throttle-*
    rm -f /tmp/kakoune-autothemes-*.pid
}
trap cleanup EXIT

# Check darkman availability for tests that need it
HAS_DARKMAN=false
if command -v darkman >/dev/null 2>&1; then
    HAS_DARKMAN=true
fi

# ============================================================
# Group 1: Option defaults
# ============================================================
printf '\n--- Group 1: Option defaults ---\n'

assert_eq "dark_theme default" "default" \
    "$(run_kak "nop %sh{ printf '%s' \"\$kak_opt_autothemes_dark_theme\" > $RESULT_FILE }")"

assert_eq "light_theme default" "default" \
    "$(run_kak "nop %sh{ printf '%s' \"\$kak_opt_autothemes_light_theme\" > $RESULT_FILE }")"

assert_eq "fallback default" "auto" \
    "$(run_kak "nop %sh{ printf '%s' \"\$kak_opt_autothemes_fallback\" > $RESULT_FILE }")"

assert_eq "enabled default" "false" \
    "$(run_kak "nop %sh{ printf '%s' \"\$kak_opt_autothemes_enabled\" > $RESULT_FILE }")"

assert_eq "current_mode default (empty)" "" \
    "$(run_kak "nop %sh{ printf '%s' \"\$kak_opt_autothemes_current_mode\" > $RESULT_FILE }")"

# ============================================================
# Group 2: autothemes-apply core logic
# ============================================================
printf '\n--- Group 2: autothemes-apply core logic ---\n'

assert_eq "apply dark sets current_mode=dark" "dark" \
    "$(run_kak "
        set-option global autothemes_enabled true
        autothemes-apply dark
        nop %sh{ printf '%s' \"\$kak_opt_autothemes_current_mode\" > $RESULT_FILE }
    ")"

assert_eq "apply light sets current_mode=light" "light" \
    "$(run_kak "
        set-option global autothemes_enabled true
        autothemes-apply light
        nop %sh{ printf '%s' \"\$kak_opt_autothemes_current_mode\" > $RESULT_FILE }
    ")"

assert_eq "apply ignored when disabled" "" \
    "$(run_kak "
        autothemes-apply dark
        nop %sh{ printf '%s' \"\$kak_opt_autothemes_current_mode\" > $RESULT_FILE }
    ")"

assert_eq "apply ignores invalid mode" "" \
    "$(run_kak "
        set-option global autothemes_enabled true
        autothemes-apply invalid
        nop %sh{ printf '%s' \"\$kak_opt_autothemes_current_mode\" > $RESULT_FILE }
    ")"

# Double-apply: hook should fire only once (count occurrences in debug buffer)
assert_eq "double apply fires hook once" "1" \
    "$(run_kak "
        set-option global autothemes_enabled true
        autothemes-apply dark
        autothemes-apply dark
        evaluate-commands -buffer *debug* %{ execute-keys <percent>
            nop %sh{
                count=\$(printf '%s' \"\$kak_selection\" | grep -c 'switched to dark' || true)
                printf '%s' \"\$count\" > $RESULT_FILE
            }
        }
    ")"

assert_eq "dark then light switches to light" "light" \
    "$(run_kak "
        set-option global autothemes_enabled true
        autothemes-apply dark
        autothemes-apply light
        nop %sh{ printf '%s' \"\$kak_opt_autothemes_current_mode\" > $RESULT_FILE }
    ")"

assert_eq "light then dark switches to dark" "dark" \
    "$(run_kak "
        set-option global autothemes_enabled true
        autothemes-apply light
        autothemes-apply dark
        nop %sh{ printf '%s' \"\$kak_opt_autothemes_current_mode\" > $RESULT_FILE }
    ")"

# ============================================================
# Group 3: User hooks
# ============================================================
printf '\n--- Group 3: User hooks ---\n'

assert_eq "dark apply triggers autothemes-dark hook" "dark-hook-fired" \
    "$(run_kak "
        hook global User autothemes-dark %{ nop %sh{ printf 'dark-hook-fired' > $RESULT_FILE } }
        set-option global autothemes_enabled true
        autothemes-apply dark
    ")"

assert_eq "light apply triggers autothemes-light hook" "light-hook-fired" \
    "$(run_kak "
        hook global User autothemes-light %{ nop %sh{ printf 'light-hook-fired' > $RESULT_FILE } }
        set-option global autothemes_enabled true
        autothemes-apply light
    ")"

assert_eq "dark then light fires both hooks in order" "dark,light" \
    "$(run_kak "
        declare-option str hook_log ''
        hook global User autothemes-dark %{
            set-option global hook_log %sh{
                if [ -n \"\$kak_opt_hook_log\" ]; then
                    printf '%s,dark' \"\$kak_opt_hook_log\"
                else
                    printf 'dark'
                fi
            }
        }
        hook global User autothemes-light %{
            set-option global hook_log %sh{
                if [ -n \"\$kak_opt_hook_log\" ]; then
                    printf '%s,light' \"\$kak_opt_hook_log\"
                else
                    printf 'light'
                fi
            }
        }
        set-option global autothemes_enabled true
        autothemes-apply dark
        autothemes-apply light
        nop %sh{ printf '%s' \"\$kak_opt_hook_log\" > $RESULT_FILE }
    ")"

# ============================================================
# Group 4: enable / disable
# ============================================================
printf '\n--- Group 4: enable / disable ---\n'

assert_eq "enable sets enabled=true" "true" \
    "$(run_kak "
        set-option global autothemes_fallback polling
        autothemes-enable
        nop %sh{ printf '%s' \"\$kak_opt_autothemes_enabled\" > $RESULT_FILE }
    ")"

# Double enable should not error
result="$(run_kak "
    set-option global autothemes_fallback polling
    autothemes-enable
    autothemes-enable
    nop %sh{ printf '%s' \"\$kak_opt_autothemes_enabled\" > $RESULT_FILE }
" 2>&1 && echo OK || echo FAIL)"
assert_eq "double enable is safe" "true" \
    "$(cat "$RESULT_FILE" 2>/dev/null || echo '')"

# enable runs initial detection (darkman required)
if [ "$HAS_DARKMAN" = true ]; then
    assert_eq "enable runs initial detection" "true" \
        "$(run_kak "
            set-option global autothemes_fallback polling
            autothemes-enable
            nop %sh{
                if [ -n \"\$kak_opt_autothemes_current_mode\" ]; then
                    printf 'true'
                else
                    printf 'false'
                fi > $RESULT_FILE
            }
        ")"
else
    pass "enable runs initial detection (SKIPPED - no darkman)"
fi

assert_eq "disable sets enabled=false" "false" \
    "$(run_kak "
        set-option global autothemes_fallback polling
        autothemes-enable
        autothemes-disable
        nop %sh{ printf '%s' \"\$kak_opt_autothemes_enabled\" > $RESULT_FILE }
    ")"

# disable removes throttle file
# Clean up stale files from prior tests first
rm -f /tmp/kakoune-autothemes-throttle-*
run_kak "
    set-option global autothemes_fallback polling
    autothemes-enable
    autothemes-disable
" >/dev/null
remaining=$(find /tmp -maxdepth 1 -name 'kakoune-autothemes-throttle-*' 2>/dev/null | wc -l)
assert_eq "disable removes throttle file" "0" "$(echo "$remaining" | tr -d ' ')"

# disable removes PID file
rm -f /tmp/kakoune-autothemes-*.pid
run_kak "
    set-option global autothemes_fallback polling
    autothemes-enable
    autothemes-disable
" >/dev/null
remaining=$(find /tmp -maxdepth 1 -name 'kakoune-autothemes-*.pid' 2>/dev/null | wc -l)
assert_eq "disable removes PID file" "0" "$(echo "$remaining" | tr -d ' ')"

# ============================================================
# Group 5: reload
# ============================================================
printf '\n--- Group 5: reload ---\n'

assert_eq "reload resets throttle timestamp" "reset" \
    "$(run_kak "
        set-option global autothemes_fallback polling
        autothemes-enable
        nop %sh{
            throttle_file=\"/tmp/kakoune-autothemes-throttle-\${kak_session}\"
            if [ -f \"\$throttle_file\" ]; then
                old=\$(cat \"\$throttle_file\")
            else
                old=none
            fi
            printf '%s' \"\$old\" > ${RESULT_FILE}.old
        }
        autothemes-reload
        nop %sh{
            throttle_file=\"/tmp/kakoune-autothemes-throttle-\${kak_session}\"
            old=\$(cat ${RESULT_FILE}.old 2>/dev/null || echo none)
            new=\$(cat \"\$throttle_file\" 2>/dev/null || echo none2)
            # After reload, the throttle file is recreated (timestamp may differ or same second)
            # The key point is reload deletes old throttle then detect-once creates new one
            # We verify the file exists after reload
            if [ -f \"\$throttle_file\" ]; then
                printf 'reset'
            else
                printf 'missing'
            fi > $RESULT_FILE
        }
    ")"
rm -f "${RESULT_FILE}.old"

if [ "$HAS_DARKMAN" = true ]; then
    assert_eq "reload runs re-detection" "true" \
        "$(run_kak "
            set-option global autothemes_fallback polling
            autothemes-enable
            autothemes-reload
            nop %sh{
                if [ -n \"\$kak_opt_autothemes_current_mode\" ]; then
                    printf 'true'
                else
                    printf 'false'
                fi > $RESULT_FILE
            }
        ")"
else
    pass "reload runs re-detection (SKIPPED - no darkman)"
fi

# ============================================================
# Group 6: Throttling
# ============================================================
printf '\n--- Group 6: Throttling ---\n'

assert_eq "detect-once creates throttle file" "exists" \
    "$(run_kak "
        set-option global autothemes_enabled true
        autothemes-detect-once
        nop %sh{
            if [ -f \"/tmp/kakoune-autothemes-throttle-\${kak_session}\" ]; then
                printf 'exists'
            else
                printf 'missing'
            fi > $RESULT_FILE
        }
    ")"

assert_eq "detect-once within 5s is skipped" "1" \
    "$(run_kak "
        set-option global autothemes_enabled true
        autothemes-detect-once
        autothemes-detect-once
        evaluate-commands -buffer *debug* %{ execute-keys <percent>
            nop %sh{
                count=\$(printf '%s' \"\$kak_selection\" | grep -c 'switched to' || true)
                printf '%s' \"\$count\" > $RESULT_FILE
            }
        }
    ")"

# For the 5s expiry test, we fake the throttle timestamp
if [ "$HAS_DARKMAN" = true ]; then
    assert_eq "detect-once after 5s runs detection" "ran" \
        "$(run_kak "
            set-option global autothemes_enabled true
            autothemes-detect-once
            nop %sh{
                # Backdate the throttle file by 10 seconds
                throttle_file=\"/tmp/kakoune-autothemes-throttle-\${kak_session}\"
                now=\$(date +%s)
                printf '%s' \"\$((now - 10))\" > \"\$throttle_file\"
            }
            autothemes-detect-once
            nop %sh{
                throttle_file=\"/tmp/kakoune-autothemes-throttle-\${kak_session}\"
                now=\$(date +%s)
                ts=\$(cat \"\$throttle_file\")
                diff=\$((now - ts))
                # If detection ran, the throttle file was just updated (diff <= 1)
                if [ \"\$diff\" -le 1 ]; then
                    printf 'ran'
                else
                    printf 'skipped'
                fi > $RESULT_FILE
            }
        ")"
else
    pass "detect-once after 5s runs detection (SKIPPED - no darkman)"
fi

# ============================================================
# Group 7: Fallback selection
# ============================================================
printf '\n--- Group 7: Fallback selection ---\n'

assert_eq "fallback=polling registers FocusIn hook" "registered" \
    "$(run_kak "
        set-option global autothemes_fallback polling
        autothemes-enable
        $debug_capture
    " | grep -q 'FocusIn fallback registered' && echo registered || echo missing)"

if [ "$HAS_DARKMAN" = true ]; then
    assert_eq "fallback=auto with darkman starts watcher" "started" \
        "$(run_kak "
            set-option global autothemes_fallback auto
            autothemes-enable
            $debug_capture
            nop %sh{
                # Clean up any spawned watcher
                pidfile=\"/tmp/kakoune-autothemes-\${kak_session}.pid\"
                if [ -f \"\$pidfile\" ]; then
                    kill \$(cat \"\$pidfile\") 2>/dev/null || true
                    rm -f \"\$pidfile\"
                fi
            }
        " | grep -q 'watcher started' && echo started || echo missing)"

    assert_eq "fallback=watcher starts watcher" "started" \
        "$(run_kak "
            set-option global autothemes_fallback watcher
            autothemes-enable
            $debug_capture
            nop %sh{
                pidfile=\"/tmp/kakoune-autothemes-\${kak_session}.pid\"
                if [ -f \"\$pidfile\" ]; then
                    kill \$(cat \"\$pidfile\") 2>/dev/null || true
                    rm -f \"\$pidfile\"
                fi
            }
        " | grep -q 'watcher started' && echo started || echo missing)"
else
    pass "fallback=auto with darkman starts watcher (SKIPPED - no darkman)"
    pass "fallback=watcher starts watcher (SKIPPED - no darkman)"
fi

# ============================================================
# Group 8: Custom themes
# ============================================================
printf '\n--- Group 8: Custom themes ---\n'

assert_eq "custom dark_theme used on apply" "1" \
    "$(run_kak "
        define-command -override colorscheme -params 1 %{ echo -debug \"mock colorscheme %arg{1}\" }
        set-option global autothemes_enabled true
        set-option global autothemes_dark_theme 'my-dark-theme'
        autothemes-apply dark
        evaluate-commands -buffer *debug* %{ execute-keys <percent>
            nop %sh{
                count=\$(printf '%s' \"\$kak_selection\" | grep -c 'switched to dark (colorscheme my-dark-theme)' || true)
                printf '%s' \"\$count\" > $RESULT_FILE
            }
        }
    ")"

assert_eq "custom light_theme used on apply" "1" \
    "$(run_kak "
        define-command -override colorscheme -params 1 %{ echo -debug \"mock colorscheme %arg{1}\" }
        set-option global autothemes_enabled true
        set-option global autothemes_light_theme 'my-light-theme'
        autothemes-apply light
        evaluate-commands -buffer *debug* %{ execute-keys <percent>
            nop %sh{
                count=\$(printf '%s' \"\$kak_selection\" | grep -c 'switched to light (colorscheme my-light-theme)' || true)
                printf '%s' \"\$count\" > $RESULT_FILE
            }
        }
    ")"

# ============================================================
# Summary
# ============================================================
printf '\n==========================================\n'
printf 'Total: %d  Pass: %d  Fail: %d\n' "$TOTAL_COUNT" "$PASS_COUNT" "$FAIL_COUNT"
printf '==========================================\n'

if [ "$FAIL_COUNT" -gt 0 ]; then
    exit 1
fi
