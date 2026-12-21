#!/usr/bin/env zsh -f
# Behaviour tests for ct.zsh. Runs in a throw-away CT_DIR and HOME; never touches ~/.ct.
#   zsh -f tests/test_ct.zsh

emulate -R zsh
setopt err_return no_unset 2>/dev/null; unsetopt err_return no_unset

ROOT="${CT_ROOT:-${0:A:h:h}}"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/ct-test.XXXXXX")"; TMP="${TMP:A}"
trap 'rm -rf "$TMP"' EXIT

export HOME="$TMP/home" CT_DIR="$TMP/home/.ct"
mkdir -p "$HOME/code/app/sub" "$HOME/code/other" "$CT_DIR"
cp "$ROOT/gen-icons.py" "$CT_DIR/gen-icons.py"
unset TERM_PROGRAM LC_TERMINAL TMUX CT_AUTO CT_FORCE_RICH CT_IDLE
cd "$HOME/code/app"

source "$ROOT/ct.zsh" >/dev/null
# zsh runs preexec/precmd hooks for scripts too; the tests call them by hand.
add-zsh-hook -d preexec _ct_preexec
add-zsh-hook -d precmd _ct_precmd

typeset -i PASS=0 FAIL=0
ok()   { PASS+=1 }
bad()  { FAIL+=1; print -r -- "  ✗ $1"; [[ -n "${2-}" ]] && print -r -- "      $2" }
eq()   { [[ "$2" == "$3" ]] && ok || bad "$1" "expected [$3] got [$2]" }
has()  { [[ "$2" == *"$3"* ]] && ok || bad "$1" "[$3] not in [$2]" }
hasnt(){ [[ "$2" != *"$3"* ]] && ok || bad "$1" "[$3] unexpectedly in [$2]" }
plain(){ REPLY="$(print -r -- "$1" | sed $'s/\e\\[[0-9;]*m//g')" }

reset_state() {
    _ct_untag >/dev/null 2>&1
    rm -rf "$CT_DIR/log" "$CT_DIR/dirs" "$CT_DIR/sessions" "$CT_DIR/context"
    cd "$HOME/code/app"
    _CT_TEST_NOW=1000000
}
at() { _CT_TEST_NOW=$(( 1000000 + $1 )) }

# ── slug ──────────────────────────────────────────────────────────
_ct_slug "Fix Login!!";   eq "slug: spaces and punctuation" "$REPLY" "fix-login"
_ct_slug "--a--b--";      eq "slug: dash runs collapse" "$REPLY" "a-b"
_ct_slug "../../etc/pw";  eq "slug: no path traversal" "$REPLY" "etc-pw"
_ct_slug '$(rm -rf ~)';   eq "slug: no shell expansion" "$REPLY" "rm-rf"
_ct_slug "";              eq "slug: empty" "$REPLY" "unnamed"

# ── durations ─────────────────────────────────────────────────────
_ct_dur 0;     eq "dur 0" "$REPLY" "0s"
_ct_dur 59;    eq "dur 59" "$REPLY" "59s"
_ct_dur 61;    eq "dur 61" "$REPLY" "1m"
_ct_dur 3725;  eq "dur 3725" "$REPLY" "1h 02m"
_ct_secs_of "1h 2m"; eq "v1 duration 1h 2m" "$REPLY" "3720"
_ct_secs_of "35s";   eq "v1 duration 35s" "$REPLY" "35"
_ct_secs_of "754";   eq "v2 seconds" "$REPLY" "754"

# ── tag a custom task ─────────────────────────────────────────────
reset_state
out="$(ct My App)"; ct My App >/dev/null
eq "custom: key"   "$_CT_KEY" "my-app"
eq "custom: label" "$_CT_CURRENT" "My App"
eq "custom: env"   "$CT_TASK|$CT_TASK_KEY" "My App|my-app"
has "custom: prints label" "$out" "◈ My App"
eq "custom: dir saved" "$(<"$CT_DIR/dirs")" "my-app|$HOME/code/app"
has "custom: log start" "$(<"$CT_DIR/log")" "|start|My App|0|my-app|$HOME/code/app"
[[ -f "$CT_DIR/sessions/$$" ]] && ok || bad "custom: session file written"
has "custom: context file" "$(<"$CT_DIR/context")" "pid=$$"

# ── pre-built task and alias ──────────────────────────────────────
reset_state
ct Site >/dev/null
eq "prebuilt: key" "$_CT_KEY" "site"
eq "prebuilt: label" "$_CT_CURRENT" "Frontend"

# ── timer: commands count, idle prompts do not ────────────────────
reset_state
ct timer-test >/dev/null
at 100;  _ct_precmd >/dev/null                    # 100 s at the prompt
eq "timer: prompt time counts" "$_CT_ACTIVE" "100"
at 160;  _ct_preexec                              # +60 s typing
at 4000; _ct_precmd >/dev/null                    # command ran 3840 s (e.g. claude)
eq "timer: running command counts" "$_CT_ACTIVE" "4000"
at 5000; _ct_preexec                              # 1000 s untouched prompt > CT_IDLE
eq "timer: idle prompt skipped" "$_CT_ACTIVE" "4000"
at 5010; _ct_precmd >/dev/null
eq "timer: short command counts" "$_CT_ACTIVE" "4010"

# ── same task again keeps the clock ───────────────────────────────
at 5100; out="$(ct timer-test)"; ct timer-test >/dev/null
eq "retag: active kept" "$_CT_ACTIVE" "4100"
has "retag: shows active" "$out" "1h 08m active"
lines=("${(@f)$(<"$CT_DIR/log")}"); starts=(${(M)lines:#*\|start\|*})
eq "retag: one start in log" "${#starts}" "1"

# ── switching logs the end with seconds ───────────────────────────
at 5200; ct other >/dev/null
has "switch: end logged" "$(<"$CT_DIR/log")" "|end|timer-test|4200|timer-test|"
eq "switch: clock restarts" "$_CT_ACTIVE" "0"

# ── labels cannot break the log format ────────────────────────────
ct 'a|b' >/dev/null
hasnt "label: pipe removed" "$(tail -1 "$CT_DIR/log")" "a|b"

# ── exit writes the end and removes the session ───────────────────
reset_state
ct exit-test >/dev/null
at 300; _ct_precmd >/dev/null
at 330; _ct_zshexit
has "exit: end logged" "$(<"$CT_DIR/log")" "|end|exit-test|330|exit-test|"
[[ ! -f "$CT_DIR/sessions/$$" ]] && ok || bad "exit: session file removed"
[[ ! -f "$CT_DIR/context" ]] && ok || bad "exit: context file removed"
_CT_KEY="" _CT_CURRENT=""

# ── a crashed shell is recovered into the log ─────────────────────
reset_state
mkdir -p "$CT_DIR/sessions"
print -r -- "task=Crashed
key=crashed
dir=$HOME/code/other
since=1000000
active=777
seen=1000777
running=0
tty=/dev/ttys099
pid=999999" > "$CT_DIR/sessions/999999"
sed 's/999999/999998/' "$CT_DIR/sessions/999999" > "$CT_DIR/sessions/999998"
out="$(_ct_sessions)"
eq "crash: pruning prints nothing" "$out" ""
_ct_sessions
eq "crash: dead session not listed" "${#reply}" "0"
has "crash: end recovered" "$(<"$CT_DIR/log")" "|end|Crashed|777|crashed|$HOME/code/other"
[[ ! -f "$CT_DIR/sessions/999999" ]] && ok || bad "crash: file pruned"

# ── ps lists this terminal ────────────────────────────────────────
reset_state
ct ps-test >/dev/null
at 120; _ct_precmd >/dev/null
plain "$(ct ps)"
has "ps: lists task" "$REPLY" "ps-test"
has "ps: marks this terminal" "$REPLY" "this terminal"

# ── report: v1 + v2 lines + the live terminal ─────────────────────
reset_state
strftime -s today '%Y-%m-%d' $EPOCHSECONDS
print -rl -- \
  "$today 09:00|start|alpha|" \
  "$today 10:00|end|alpha|1h 2m" \
  "$today 11:00|end|beta|600|beta|/x" \
  "2001-01-01 10:00|end|ancient|9999|ancient|/x" > "$CT_DIR/log"
_CT_TEST_NOW=$EPOCHSECONDS
ct gamma >/dev/null
_CT_TEST_NOW=$(( EPOCHSECONDS + 90 )); _ct_precmd >/dev/null
plain "$(ct report today)"
has   "report: v1 line"      "$REPLY" "alpha"
has   "report: v1 duration"  "$REPLY" "1h 02m"
has   "report: v2 line"      "$REPLY" "beta"
has   "report: live session" "$REPLY" "gamma"
hasnt "report: range filter" "$REPLY" "ancient"
hasnt "report: no stray variable dumps" "$REPLY" "=("
print -r -- "$today 12:00|end|My App|60|my-app|/x" >> "$CT_DIR/log"
print -r -- "$today 13:00|end|my app|60|my-app|/x" >> "$CT_DIR/log"
plain "$(ct report today)"
row=""; for l in "${(@f)REPLY}"; do [[ "$l" == *"my app"* ]] && row="${(j: :)${=l}}"; done
eq    "report: grouped by key" "$row" "my app 2m █"
plain "$(ct report all)"
has   "report all: old line" "$REPLY" "ancient"
plain "$(ct report nonsense)"
has   "report: bad range"    "$REPLY" "usage"

# ── ct go / cw ────────────────────────────────────────────────────
reset_state
cd "$HOME/code/other"; ct other-proj >/dev/null
cd "$HOME"
ct go other-proj >/dev/null
eq "go: cd" "$PWD" "$HOME/code/other"
eq "go: tagged" "$_CT_KEY" "other-proj"
cd "$HOME"; cw other-proj >/dev/null
eq "cw: cd" "$PWD" "$HOME/code/other"
print -r -- "gone|$HOME/nope" >> "$CT_DIR/dirs"
plain "$(ct go gone 2>&1)"
has "go: missing dir explained" "$REPLY" "gone"
ct go unknown-xyz >/dev/null 2>&1 && bad "go: unknown fails" || ok

# ── a cw defined before ct is left alone ──────────────────────────
out="$(zsh -f -c "
  export HOME='$HOME' CT_DIR='$CT_DIR'
  cw() { print mine }
  source '$ROOT/ct.zsh' >/dev/null
  cw x")"
eq "cw: existing one wins" "$out" "mine"

# ── CT_AUTO tags on cd into a saved directory ─────────────────────
reset_state
ct app >/dev/null                                 # saves ~/code/app
_ct_untag >/dev/null
CT_AUTO=1
cd "$HOME/code/app/sub" >/dev/null
eq "auto: tagged in subdir" "$_CT_KEY" "app"
cd "$HOME" >/dev/null
eq "auto: home never auto-tags" "$_CT_KEY" "app"
unset CT_AUTO

# ── escape sequences only for iTerm2 / WezTerm ────────────────────
reset_state
ct plain-term >/dev/null
out="$(_CT_DRAWN=''; _ct_precmd)"
hasnt "plain terminal: no badge" "$out" "1337"
has   "plain terminal: title" "$out" $'\e]0;◈ plain-term\a'
out="$(CT_FORCE_RICH=1; _CT_DRAWN=''; _ct_precmd)"
has   "rich terminal: badge" "$out" $'\e]1337;SetBadgeFormat='
b64="${${out#*SetBadgeFormat=}%%$'\a'*}"
has   "rich terminal: badge content" "$(print -rn -- "$b64" | base64 -d 2>/dev/null || print -rn -- "$b64" | base64 -D)" "PLAIN-TERM"
out="$(CT_FORCE_RICH=1; TMUX=1; _ct_tab_color 1 2 3)"
has   "tmux: pass-through" "$out" $'\ePtmux;'
out="$(CT_FORCE_RICH=1; _CT_DRAWN=''; _ct_precmd; _ct_precmd)"
parts=("${(@s:SetBadgeFormat:)out}")
eq    "badge: sent once while unchanged" "${#parts}" "2"

# ── exec zsh keeps the tag (same pid, new shell) ──────────────────
reset_state
mkdir -p "$CT_DIR/sessions"
out="$(zsh -f -i -c "
  export HOME='$HOME' CT_DIR='$CT_DIR'
  print -r -- 'task=Survivor
key=survivor
dir=$HOME
since=1
active=42
seen=1
running=0
pid='\$\$ > '$CT_DIR'/sessions/\$\$
  source '$ROOT/ct.zsh' >/dev/null 2>&1
  print -r -- \"\$_CT_KEY:\$_CT_ACTIVE\"
  rm -f '$CT_DIR'/sessions/\$\$" 2>/dev/null)"
has "exec: tag restored" "$out" "survivor:42"

# ── list: one row per drawing, main key first, aliases after ──────
plain "$(ct list)"
row=""; for l in "${(@f)REPLY}"; do [[ "$l" == *Frontend* ]] && row="${(j: :)${=l}}"; done
eq "list: aliases grouped" "$row" "██ web Frontend frontend, site"

# ── iTerm2 allow list (with a stand-in for macOS `defaults`) ──────
reset_state
FAKE_PREFS="$TMP/prefs"; : > "$FAKE_PREFS"
defaults() {
    case "$1 $3" in
        "write AlwaysAllowBackgroundImage")
            if [[ "$4" == -array-add ]]; then print -r -- "$5" >> "$FAKE_PREFS"
            else shift 4; print -rl -- "$@" > "$FAKE_PREFS"; fi ;;
        "delete AlwaysAllowBackgroundImage") : > "$FAKE_PREFS" ;;
        "export -")
            "$CT_PY" -c '
import plistlib, sys
items = [l for l in open(sys.argv[1]).read().split("\n") if l]
sys.stdout.buffer.write(plistlib.dumps({"AlwaysAllowBackgroundImage": items, "Other": 1}))' "$FAKE_PREFS" ;;
    esac
}
CT_PY=python3
print -r -- "/somewhere/else.png" >> "$FAKE_PREFS"          # an entry that is not ct's
mkdir -p "$CT_DIR/icons"; : > "$CT_DIR/icons/one.png"; : > "$CT_DIR/icons/two.png"
_ct_iterm_allow_file "$CT_DIR/icons/one.png"
eq "iterm: off by default" "$(<"$FAKE_PREFS")" "/somewhere/else.png"
ct iterm allow >/dev/null
has "iterm allow: config written" "$(<"$CT_DIR/config.zsh")" "CT_ITERM_ALLOW=1"
has "iterm allow: existing icons added" "$(<"$FAKE_PREFS")" "$CT_DIR/icons/two.png"
_ct_iterm_allow_file "$CT_DIR/icons/one.png"
lines=("${(@f)$(<"$FAKE_PREFS")}")
eq "iterm allow: no duplicates" "${#lines}" "3"
_ct_iterm_allow_file "/tmp/not-ct.png"
hasnt "iterm allow: only ct's icons" "$(<"$FAKE_PREFS")" "/tmp/not-ct.png"
ct iterm forget >/dev/null
eq "iterm forget: only ct's entries removed" "$(<"$FAKE_PREFS")" "/somewhere/else.png"
hasnt "iterm forget: config cleared" "$(<"$CT_DIR/config.zsh")" "CT_ITERM_ALLOW"
[[ -z "${CT_ITERM_ALLOW-}" ]] && ok || bad "iterm forget: variable unset"
unfunction defaults; rm -rf "$CT_DIR/icons" "$CT_DIR/config.zsh"

# ── doctor ────────────────────────────────────────────────────────
add-zsh-hook precmd _ct_precmd; add-zsh-hook preexec _ct_preexec
plain "$(ct doctor 2>&1)"
has   "doctor: runs" "$REPLY" "ct doctor"
has   "doctor: hooks ok" "$REPLY" "precmd, preexec, chpwd, zshexit"
has   "doctor: plain terminal explained" "$REPLY" "title, timer and history only"
hasnt "doctor: no shell errors" "$REPLY" "command not found"
add-zsh-hook -d precmd _ct_precmd; add-zsh-hook -d preexec _ct_preexec

# ── plugin mode: generator found next to ct.zsh, data in CT_DIR ───
out="$(zsh -f -c "
  export HOME='$HOME' CT_DIR='$TMP/plugin-data'
  source '$ROOT/ct.plugin.zsh' >/dev/null
  _ct_gen && print -r -- \$REPLY
  _ct_rgb deploy; print -r -- \$REPLY")"
eq "plugin: generator next to ct.zsh" "${out%%$'\n'*}" "$ROOT/gen-icons.py"
eq "plugin: colours work" "${out##*$'\n'}" "220;60;60"
plain "$(zsh -f -c "export HOME='$HOME' CT_DIR='$TMP/plugin-data'; source '$ROOT/ct.plugin.zsh' >/dev/null; ct update")"
has "plugin: update points to the plugin manager" "$REPLY" "plugin manager"

# ── help and version ──────────────────────────────────────────────
has "help" "$(ct help)" "ct go <name>"
eq  "version" "$(ct version)" "ct $CT_VERSION"

print ""
if (( FAIL )); then print "  ct.zsh: $FAIL failed, $PASS passed"; exit 1; fi
print "  ct.zsh: $PASS passed"
