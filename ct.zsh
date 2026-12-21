#!/usr/bin/env zsh
# ct — context tag. Tag terminals, not tabs.
# https://github.com/Lang-Julian/ct
#
# iTerm2:           background watermark + badge + tab colour + title
# Any terminal:     title + one-time ASCII banner
# Everywhere:       active-time tracking, history, report, live session list
#
#   ct <name>      tag this terminal (and remember this directory)
#   ct             current task
#   ct ps          every tagged terminal that is open right now
#   ct report      active time per task
#   ct help        everything else

CT_VERSION="2.1.0"

zmodload zsh/datetime 2>/dev/null

_CT_DIR="${CT_DIR:-$HOME/.ct}"
_CT_ICON_DIR="${_CT_DIR}/icons"
_CT_SESS_DIR="${_CT_DIR}/sessions"
_CT_DIRS_FILE="${_CT_DIR}/dirs"
_CT_LOG_FILE="${_CT_DIR}/log"
_CT_IDLE=${CT_IDLE:-600}        # a prompt left alone longer than this is not counted

# Per-shell state; kept when ct.zsh is sourced again in the same shell.
: ${_CT_CURRENT:=}              # label shown to the user, e.g. "Frontend"
: ${_CT_KEY:=}                  # stable key, e.g. "web" or "my-app"
: ${_CT_ACTIVE:=0}              # active seconds since the tag
: ${_CT_MARK:=0}                # epoch of the last accounting point
: ${_CT_RUNNING:=0}             # 1 while a command runs (preexec → precmd)
: ${_CT_SINCE:=0}               # epoch of the tag
typeset -g _CT_DRAWN=""         # last badge sent, so unchanged prompts cost nothing

# ─── Pre-built tasks ────────────────────────────────────────────
# key  "Label;r;g;b;icon"     (icon = ~/.ct/icons/<icon>.png)

typeset -gA _CT_TASKS
_CT_TASKS=(
    deploy    "Deploy;220;60;60;deploy"
    api       "API;30;100;220;api"
    web       "Frontend;40;180;70;web"
    site      "Frontend;40;180;70;web"
    frontend  "Frontend;40;180;70;web"
    infra     "Infrastructure;220;170;30;infra"
    security  "Security;200;40;70;security"
    data      "Data;240;130;20;data"
    docs      "Docs;140;60;200;docs"
)

[[ -f "${_CT_DIR}/config.zsh" ]] && source "${_CT_DIR}/config.zsh"

_CT_RESERVED=(help -h --help version -v --version clear reset list ls log delete rm
              context go ps report icons iterm doctor update upgrade)

# ─── Small pure-zsh helpers (no forks: they run on every prompt) ─

_ct_now() { REPLY=${_CT_TEST_NOW:-${EPOCHSECONDS:-$(date +%s)}} }   # _CT_TEST_NOW: tests only

_ct_dur() {                         # $1=seconds → REPLY="1h 05m" / "12m" / "40s"
    local s=${1:-0}
    if (( s >= 3600 )); then REPLY="$(( s / 3600 ))h ${(l:2::0:)$(( s % 3600 / 60 ))}m"
    elif (( s >= 60 )); then REPLY="$(( s / 60 ))m"
    else REPLY="${s}s"; fi
}

_ct_slug() {                        # any input → [a-z0-9_-]+ (safe as a file name)
    setopt localoptions extendedglob
    local s="${1//[^a-zA-Z0-9_-]/-}"
    s="${(L)s}"
    s="${s//--##/-}"
    s="${s#-}"; s="${s%-}"
    REPLY="${s:-unnamed}"
}

_ct_parse() {                       # $1=key → _p_label _p_r _p_g _p_b _p_icon
    local def="${_CT_TASKS[$1]}"
    [[ -z "$def" ]] && return 1
    local -a f=("${(@s:;:)def}")
    _p_label="$f[1]" _p_r="$f[2]" _p_g="$f[3]" _p_b="$f[4]" _p_icon="${f[5]:-$1}"
}

_ct_say() { print ""; print -rP -- "  $1"; print "" }     # prompt-escaped line, padded

_ct_esc() { REPLY="${1//\%/%%}" }    # make user text safe for print -P

_ct_ago() {                         # $1=epoch → REPLY="just now" / "3m ago" / "2h ago" / "4d ago"
    local now; _ct_now; now=$REPLY
    local d=$(( now - $1 ))
    if (( d < 60 )); then REPLY="just now"
    elif (( d < 86400 )); then _ct_dur $d; REPLY="${REPLY%% *} ago"
    else REPLY="$(( d / 86400 ))d ago"; fi
}

# ─── Timer ───────────────────────────────────────────────────────
# Active time = time a command was running + time at the prompt, but a
# prompt left alone longer than CT_IDLE counts as away. So an hour inside
# `claude`, `vim` or a test run counts; a terminal left open overnight does not.

_ct_tick() {
    [[ -z "$_CT_KEY" ]] && return
    _ct_now; local now=$REPLY
    if (( _CT_MARK > 0 )); then
        local gap=$(( now - _CT_MARK ))
        if (( gap > 0 )) && (( _CT_RUNNING || gap < _CT_IDLE )); then
            (( _CT_ACTIVE += gap ))
        fi
    fi
    _CT_MARK=$now
}

# ─── Files: log, sessions, saved dirs ────────────────────────────
# log:      date|start|label|0|key|dir     date|end|label|seconds|key|dir
#           (v1 lines "date|end|label|1h 2m" are still read)
# sessions: one file per open tagged shell, named by its pid
# dirs:     key|dir   (what `ct go` / `cw` jump to)

_ct_log() {                         # $1=start|end
    [[ -d "$_CT_DIR" ]] || mkdir -p "$_CT_DIR"
    local secs=0; [[ $1 == end ]] && secs=$_CT_ACTIVE
    _ct_now; local when; strftime -s when '%Y-%m-%d %H:%M' $REPLY
    print -r -- "$when|$1|$_CT_CURRENT|$secs|$_CT_KEY|$PWD" >> "$_CT_LOG_FILE"
}

_ct_session_write() {
    [[ -z "$_CT_KEY" ]] && return
    [[ -d "$_CT_SESS_DIR" ]] || mkdir -p "$_CT_SESS_DIR"
    print -r -- "task=$_CT_CURRENT
key=$_CT_KEY
dir=$PWD
since=$_CT_SINCE
active=$_CT_ACTIVE
seen=$_CT_MARK
running=$_CT_RUNNING
tty=${TTY:-}
pid=$$" > "${_CT_SESS_DIR}/$$"
}

_ct_session_drop() { rm -f "${_CT_SESS_DIR}/$$" 2>/dev/null }

_ct_export() {                      # env + ~/.ct/context (the last-tagged terminal)
    export CT_TASK="$_CT_CURRENT" CT_TASK_KEY="$_CT_KEY"
    [[ -d "$_CT_DIR" ]] || mkdir -p "$_CT_DIR"
    print -r -- "task=$_CT_CURRENT
key=$_CT_KEY
dir=$PWD
pid=$$" > "${_CT_DIR}/context"
}

_ct_unexport() {
    unset CT_TASK CT_TASK_KEY 2>/dev/null
    # Only remove the shared context file if it still describes this shell.
    [[ -f "${_CT_DIR}/context" ]] && [[ "$(<"${_CT_DIR}/context")" == *$'\n'"pid=$$"* ]] &&
        rm -f "${_CT_DIR}/context"
}

_ct_dir_save() {                    # $1=key $2=dir
    [[ -z "$1" || -z "$2" ]] && return
    [[ -d "$_CT_DIR" ]] || mkdir -p "$_CT_DIR"
    local -a keep
    [[ -f "$_CT_DIRS_FILE" ]] && keep=("${(@f)$(<"$_CT_DIRS_FILE")}")
    keep=("${(@)keep:#${1}|*}")
    keep+=("$1|$2")
    print -rl -- "${(@)keep:#}" > "${_CT_DIRS_FILE}.$$" && mv -f "${_CT_DIRS_FILE}.$$" "$_CT_DIRS_FILE"
}

_ct_dir_lookup() {                  # $1=key → REPLY=dir
    REPLY=""
    [[ -f "$_CT_DIRS_FILE" ]] || return 1
    local line
    for line in "${(@f)$(<"$_CT_DIRS_FILE")}"; do
        [[ "$line" == "$1|"* ]] && REPLY="${line#*|}"
    done
    [[ -n "$REPLY" ]]
}

_ct_dir_list() {
    if [[ ! -s "$_CT_DIRS_FILE" ]]; then
        print -rP -- "    %F{8}(none yet: run 'ct <name>' in a directory)%f"
        return
    fi
    local line
    for line in "${(@of)$(<"$_CT_DIRS_FILE")}"; do
        [[ -z "$line" ]] && continue
        printf "    \e[1m%-22s\e[0m \e[2m%s\e[0m\n" "${line%%|*}" "${${line#*|}/#$HOME/~}"
    done
}

# ─── Escape sequences ────────────────────────────────────────────

_ct_rich() { [[ "$TERM_PROGRAM" == (iTerm.app|WezTerm) || "$LC_TERMINAL" == iTerm2 || -n "$CT_FORCE_RICH" ]] }

_ct_osc() {                         # wrap for tmux pass-through when needed
    if [[ -n "$TMUX" ]]; then printf '\ePtmux;\e%s\e\\' "${1//$'\e'/$'\e\e'}"
    else printf '%s' "$1"; fi
}

_ct_b64() { REPLY="$(print -rn -- "$1" | base64)"; REPLY="${REPLY//[$'\n\r']/}" }

_ct_badge() {
    _ct_rich || return
    _ct_b64 "$1"; _ct_osc $'\e]1337;SetBadgeFormat='"$REPLY"$'\a'
}

_ct_tab_color() {
    _ct_rich || return
    _ct_osc $'\e]6;1;bg;red;brightness;'"$1"$'\a'
    _ct_osc $'\e]6;1;bg;green;brightness;'"$2"$'\a'
    _ct_osc $'\e]6;1;bg;blue;brightness;'"$3"$'\a'
}

_ct_tab_color_reset() { _ct_rich && _ct_osc $'\e]6;1;bg;*;default\a' }

_ct_bg_image() {
    _ct_rich || return
    if [[ -n "$1" && -f "$1" ]]; then
        _ct_b64 "$1"; _ct_osc $'\e]1337;SetBackgroundImageFile='"$REPLY"$'\a'
    else
        _ct_osc $'\e]1337;SetBackgroundImageFile=\a'
    fi
}

_ct_title() { printf '\e]0;%s\a' "$1" }

# ─── Hooks ───────────────────────────────────────────────────────

_ct_preexec() {
    [[ -z "$_CT_KEY" ]] && return
    _ct_tick
    _CT_RUNNING=1
    _ct_session_write
}

_ct_precmd() {
    [[ -z "$_CT_KEY" ]] && return
    _ct_tick
    _CT_RUNNING=0

    local where="${PWD/#$HOME/~}"
    [[ "$where" == */*/* ]] && where="…/${PWD:h:t}/${PWD:t}"
    _ct_dur $_CT_ACTIVE
    local badge="${(U)_CT_CURRENT}"$'\n\n'"$where"$'\n'"$REPLY"

    # Title every prompt (other programs, e.g. claude, rewrite it while they run).
    _ct_title "◈ $_CT_CURRENT"
    _ct_session_write
    [[ "$badge" == "$_CT_DRAWN" ]] && return
    _CT_DRAWN="$badge"
    _ct_badge "$badge"
}

_ct_chpwd() {
    [[ -n "$CT_AUTO" ]] || return
    _ct_auto_match || return
    [[ "$REPLY" == "$_CT_KEY" ]] && return
    _ct_tag "$REPLY" quiet
}

_ct_auto_match() {                  # REPLY = key of the longest saved dir containing $PWD
    [[ -f "$_CT_DIRS_FILE" && "$PWD" != "$HOME" ]] || return 1
    local line best="" bestkey="" d
    for line in "${(@f)$(<"$_CT_DIRS_FILE")}"; do
        d="${line#*|}"
        [[ -z "$d" || "$d" == "$HOME" || "$d" == / ]] && continue
        if [[ "$PWD" == "$d" || "$PWD" == "$d"/* ]] && (( ${#d} > ${#best} )); then
            best="$d" bestkey="${line%%|*}"
        fi
    done
    REPLY="$bestkey"
    [[ -n "$REPLY" ]]
}

_ct_zshexit() {
    [[ -z "$_CT_KEY" ]] && return
    _ct_tick
    _ct_log end
    _ct_session_drop
    _ct_unexport
}

autoload -Uz add-zsh-hook
add-zsh-hook precmd  _ct_precmd
add-zsh-hook preexec _ct_preexec
add-zsh-hook chpwd   _ct_chpwd
add-zsh-hook zshexit _ct_zshexit

# ─── Icons ───────────────────────────────────────────────────────

# ct.zsh may run from ~/.ct (install.sh) or from a plugin manager's checkout.
_CT_HOME="${${(%):-%x}:A:h}"

_ct_gen() {                         # REPLY = path of gen-icons.py
    REPLY="${_CT_DIR}/gen-icons.py"
    [[ -f "$REPLY" ]] || REPLY="${_CT_HOME}/gen-icons.py"
    [[ -f "$REPLY" ]]
}

_ct_py() {                          # REPLY = python with Pillow if ct has one (install.sh's venv)
    if [[ -x "${_CT_DIR}/venv/bin/python3" ]]; then REPLY="${_CT_DIR}/venv/bin/python3"
    elif (( $+commands[python3] )); then REPLY=python3
    else REPLY=""; return 1; fi
}

_ct_icon() {                        # $1=icon name → REPLY=path (generated once, then cached)
    _ct_slug "$1"
    local png="${_CT_ICON_DIR}/${REPLY}.png" name="$REPLY" py gen
    REPLY=""
    if [[ -f "$png" ]]; then REPLY="$png"; return 0; fi
    _ct_gen || return 1; gen=$REPLY
    _ct_py || return 1; py=$REPLY
    if ! "$py" -c 'import PIL' 2>/dev/null; then
        if [[ ! -f "${_CT_DIR}/.pillow-warned" ]]; then
            print -rP -- "  %F{3}No background images:%f Pillow is missing. %Bct doctor%b shows how to fix it." >&2
            [[ -d "$_CT_DIR" ]] || mkdir -p "$_CT_DIR"
            : >| "${_CT_DIR}/.pillow-warned"
        fi
        return 1
    fi
    [[ -d "$_CT_ICON_DIR" ]] || mkdir -p "$_CT_ICON_DIR"
    "$py" "$gen" --task "$name" --out "$png" 2>/dev/null
    [[ -f "$png" ]] && REPLY="$png"
}

# ─── iTerm2: show ct's own icons without asking each time ───────
# iTerm2 asks before a program sets a background image and remembers "Always"
# per file, in the AlwaysAllowBackgroundImage list of its settings. With
# CT_ITERM_ALLOW=1 (asked by install.sh, or `ct iterm allow`), ct adds the icons
# it draws itself (files in ~/.ct/icons) to that list. Nothing else is added.

_CT_ITERM_DOMAIN=com.googlecode.iterm2
_CT_ITERM_KEY=AlwaysAllowBackgroundImage

_ct_iterm() { [[ "$TERM_PROGRAM" == iTerm.app || "$LC_TERMINAL" == iTerm2 ]] }

_ct_iterm_allow_file() {            # $1=png → added to iTerm2's list once
    [[ -n "$CT_ITERM_ALLOW" && "$1" == "${_CT_ICON_DIR}/"* ]] || return 0
    (( $+commands[defaults] || $+functions[defaults] )) || return 0
    local done="${_CT_DIR}/iterm-allowed" line
    if [[ -f "$done" ]]; then
        for line in "${(@f)$(<"$done")}"; do [[ "$line" == "$1" ]] && return 0; done
    fi
    defaults write "$_CT_ITERM_DOMAIN" "$_CT_ITERM_KEY" -array-add "$1" 2>/dev/null &&
        print -r -- "$1" >> "$done"
}

_ct_iterm_forget() {                # remove every path ct added; leaves the rest of the list
    local done="${_CT_DIR}/iterm-allowed"
    [[ -s "$done" ]] || return 0
    (( $+commands[defaults] || $+functions[defaults] )) || return 0
    _ct_py || return 1
    local -a keep
    keep=("${(@f)$(defaults export "$_CT_ITERM_DOMAIN" - 2>/dev/null | "$REPLY" -c '
import plistlib, sys
mine = set(open(sys.argv[1]).read().split("\n"))
data = plistlib.loads(sys.stdin.buffer.read() or plistlib.dumps({}))
for p in data.get(sys.argv[2], []):
    if p not in mine:
        print(p)
' "$done" "$_CT_ITERM_KEY")}")
    keep=("${(@)keep:#}")
    if (( $#keep )); then
        defaults write "$_CT_ITERM_DOMAIN" "$_CT_ITERM_KEY" -array "${keep[@]}"
    else
        defaults delete "$_CT_ITERM_DOMAIN" "$_CT_ITERM_KEY" 2>/dev/null
    fi
    rm -f "$done"
}

_ct_config_set() {                  # $1=NAME $2=value|"" → line in ~/.ct/config.zsh
    local cfg="${_CT_DIR}/config.zsh"
    local -a lines
    [[ -f "$cfg" ]] && lines=("${(@f)$(<"$cfg")}")
    lines=("${(@)lines:#$1=*}")
    [[ -n "$2" ]] && lines+=("$1=$2")
    [[ -d "$_CT_DIR" ]] || mkdir -p "$_CT_DIR"
    print -rl -- "${lines[@]}" > "$cfg"
}

_ct_iterm_cmd() {
    case "$1" in
        allow)
            _ct_config_set CT_ITERM_ALLOW 1; CT_ITERM_ALLOW=1
            local f n=0
            for f in "${_CT_ICON_DIR}"/*.png(N); do _ct_iterm_allow_file "$f"; (( n++ )); done
            _ct_say "iTerm2 shows ct's icons without asking from now on %F{8}($n allowed; undo: ct iterm forget)%f"
            [[ -n "$_CT_KEY" ]] && _ct_apply quiet ;;
        forget)
            _ct_iterm_forget; _ct_config_set CT_ITERM_ALLOW ""; unset CT_ITERM_ALLOW
            _ct_say "Removed ct's icons from iTerm2's list. iTerm2 asks again before showing one." ;;
        *)
            _ct_say "usage: ct iterm allow | ct iterm forget"; return 1 ;;
    esac
}

typeset -gA _CT_RGB_CACHE
_ct_rgb() {                         # $1=key → REPLY="r;g;b" (same hash as the icon)
    REPLY="${_CT_RGB_CACHE[$1]}"
    [[ -n "$REPLY" ]] && return
    local gen
    if _ct_gen && gen=$REPLY && _ct_py; then
        REPLY="$("$REPLY" "$gen" --rgb "$1" 2>/dev/null)"
    fi
    [[ "$REPLY" == <->\;<->\;<-> ]] || REPLY="120;120;180"
    _CT_RGB_CACHE[$1]="$REPLY"
}

# ─── ASCII banner (terminals without images) ────────────────────

_ct_ascii() {
    local r=$'\e[0m'
    case "$1" in
        deploy) print -r -- $'\e[1;31m'"
           ╱╲
          ╱  ╲
         │ ◈◈ │
         │    │
        ╱└────┘╲
       ╱   ▓▓   ╲$r" ;;
        api) print -r -- $'\e[1;34m'"
          ●
         ╱│╲
        ╱ │ ╲
       ●──●──●
        ╲ │ ╱
         ╲│╱
          ●$r" ;;
        web|site|frontend) print -r -- $'\e[1;32m'"
     ┌── ● ● ● ──────────┐
     │  ╱──●──╲          │
     │ ●───┼───●         │
     │  ╲──●──╱          │
     └───────────────────┘$r" ;;
        infra) print -r -- $'\e[1;33m'"
     ┌───────────────────┐
     │ ▪▪▪ ═══════  ◉ ◉  │
     ├───────────────────┤
     │ ▪▪▪ ═══════  ◉ ◉  │
     └────────┬──────────┘
        ══════╧══════$r" ;;
        security) print -r -- $'\e[1;31m'"
         ╱────╲
        ╱╱    ╲╲
       ║   ██   ║
        ╲╲    ╱╱
         ╲────╱$r" ;;
        data) print -r -- $'\e[38;5;208m'"
              ┃
           ┃  ┃
        ┃  ┃  ┃  ┃
     ┃  ┃  ┃  ┃  ┃
     ┻──┻──┻──┻──┻──$r" ;;
        docs) print -r -- $'\e[1;35m'"
     ┌────────────────┐
     │ ≡≡≡≡≡≡≡≡≡≡≡≡≡≡ │
     │ ≡≡≡≡≡≡≡≡≡≡     │
     │ ≡≡≡≡≡≡≡≡       │
     └────────────────┘$r" ;;
        *) local box="${(l:${#2}+4::─:)}"
           print -r -- $'\e[1;37m'"
     ┌${box}┐
     │  ${(U)2}  │
     └${box}┘$r" ;;
    esac
}

# ─── Tagging ─────────────────────────────────────────────────────

_ct_apply() {                       # paint the current task (visuals only)
    local r g b icon
    if _ct_parse "$_CT_KEY"; then
        r=$_p_r g=$_p_g b=$_p_b icon=$_p_icon
    else
        _ct_rgb "$_CT_KEY"; local -a c=("${(@s:;:)REPLY}")
        r=$c[1] g=$c[2] b=$c[3] icon=$_CT_KEY
    fi
    if _ct_rich; then
        if _ct_icon "$icon"; then
            _ct_iterm && _ct_iterm_allow_file "$REPLY"
            _ct_bg_image "$REPLY"
        fi
        _ct_tab_color "$r" "$g" "$b"
    elif [[ "$1" != quiet ]]; then
        _ct_ascii "$_CT_KEY" "$_CT_CURRENT"
    fi
    _CT_DRAWN=""                    # force the badge on the next prompt
    _ct_title "◈ $_CT_CURRENT"
}

_ct_tag() {                         # $1=name as typed  $2=quiet?
    local key label
    if [[ -n "${_CT_TASKS[${1:l}]}" ]]; then
        key="${1:l}"; _ct_parse "$key"; label="$_p_label"
    else
        _ct_slug "$1"; key="$REPLY"; label="${1//[|$'\n\r\t']/ }"
    fi

    if [[ "$key" == "$_CT_KEY" ]]; then
        # Same task again (e.g. jumping back with `ct go`): keep the clock running.
        _ct_tick
        _CT_CURRENT="$label"
        _ct_apply quiet
        _ct_dir_save "$key" "$PWD"
        _ct_export
        if [[ "$2" != quiet ]]; then
            _ct_dur $_CT_ACTIVE; local act=$REPLY
            _ct_esc "$label"; _ct_say "%B◈ $REPLY%b  %F{8}$act active%f"
        fi
        return 0
    fi

    if [[ -n "$_CT_KEY" ]]; then _ct_tick; _ct_log end; fi

    _ct_now
    _CT_KEY="$key" _CT_CURRENT="$label" _CT_ACTIVE=0 _CT_MARK=$REPLY _CT_SINCE=$REPLY _CT_RUNNING=0
    _ct_apply "$2"
    _ct_log start
    _ct_export
    _ct_dir_save "$key" "$PWD"
    _ct_session_write
    [[ "$2" == quiet ]] || { _ct_esc "$label"; _ct_say "%B◈ $REPLY%b" }
}

_ct_untag() {
    if [[ -n "$_CT_KEY" ]]; then _ct_tick; _ct_log end; fi
    _ct_badge ""
    _ct_tab_color_reset
    _ct_bg_image ""
    _ct_title "${SHELL:t}"
    _ct_session_drop
    _ct_unexport
    _CT_KEY="" _CT_CURRENT="" _CT_ACTIVE=0 _CT_MARK=0 _CT_SINCE=0 _CT_RUNNING=0 _CT_DRAWN=""
}

# ─── Subcommands ─────────────────────────────────────────────────

_ct_status() {
    if [[ -z "$_CT_KEY" ]]; then
        _ct_say "Not tagged. %Bct <name>%b tags this terminal, %Bct help%b shows more."
        return
    fi
    _ct_tick
    local branch; branch="$(git branch --show-current 2>/dev/null)"
    _ct_dur $_CT_ACTIVE; local active=$REPLY
    _ct_ago $_CT_SINCE
    local ago=$REPLY
    print ""
    _ct_esc "$_CT_CURRENT"; print -rP -- "  %B◈ $REPLY%b"
    print ""
    [[ -n "$branch" ]] && { _ct_esc "$branch"; print -rP -- "  %F{4}branch%f  $REPLY" }
    _ct_esc "${PWD/#$HOME/~}"; print -rP -- "  %F{8}dir%f     $REPLY"
    print -rP -- "  %F{3}active%f  $active  %F{8}(tagged $ago)%f"
    print ""
}

_ct_help() {
    cat <<EOF

  ct ${CT_VERSION}: tag terminals, not tabs.

  TAG
    ct <name>          Tag this terminal and remember this directory
    ct                 Current task: branch, directory, active time
    ct clear           Remove the tag (background, badge, tab colour, title)

  JUMP
    ct go <name>       cd into the directory tagged <name> and tag again
    cw <name>          Same as ct go (unless another cw is already defined)
    ct go              List saved directories

  SEE
    ct ps              Every tagged terminal open right now
    ct report [range]  Active time per task: today, week (default), month, all, or N days
    ct log [N]         Last N starts and ends (default 20) · ct log clear
    ct list            Pre-built tasks and generated icons
    ct context         key=value for scripts and AI tools

  ICONS
    ct delete <name>   Delete a generated icon (made again on next use)
    ct icons refresh   Re-render icons from an older ct
    ct iterm allow     Let iTerm2 show ct's own icons without asking each time
    ct iterm forget    Undo that

  MAINTAIN
    ct doctor          Check the setup and say how to fix what is missing
    ct update          Install the latest release

  ACTIVE TIME
    Time a command runs counts (claude, vim, a test run). Time sitting at
    the prompt counts until the prompt is left alone longer than CT_IDLE
    seconds (now ${_CT_IDLE}). Tagging the same task again keeps the clock.

  SETTINGS  (env, or ~/.ct/config.zsh)
    CT_IDLE=600        Idle threshold in seconds
    CT_AUTO=1          Tag automatically when you cd into a saved directory
    _CT_TASKS+=( myapp "My App;80;140;220;myapp" )    fixed label and colour

  INTEGRATIONS
    \$CT_TASK, \$CT_TASK_KEY in the shell · ~/.ct/context (last tagged)
    ~/.ct/sessions/<pid> (one per open tagged shell)

EOF
}

_ct_list() {
    print ""; print -rP -- "  %BPre-built%b"
    local -A seen
    local key
    for key in ${(ko)_CT_TASKS}; do
        _ct_parse "$key"
        [[ -n "${seen[$_p_icon]}" ]] && { seen[$_p_icon]+=", $key"; continue }
        seen[$_p_icon]="$key"
    done
    # One row per drawing, named by its main key (the one equal to the icon), aliases after.
    local icon row
    local -a rows keys
    for icon in ${(k)seen}; do
        keys=("${(@s:, :)seen[$icon]}")
        key="$icon"; (( ${keys[(Ie)$icon]} )) || key="$keys[1]"
        rows+=("$key|${(j:, :)${(@)keys:#$key}}")
    done
    for row in ${(o)rows}; do
        key="${row%%|*}"; _ct_parse "$key"
        printf "    \e[38;2;%d;%d;%dm██\e[0m  %-12s %-16s \e[2m%s\e[0m\n" \
            "$_p_r" "$_p_g" "$_p_b" "$key" "$_p_label" "${row#*|}"
    done
    local -a custom
    local f
    for f in "${_CT_ICON_DIR}"/*.png(N); do
        [[ -n "${seen[${f:t:r}]}" ]] || custom+=("${f:t:r}")
    done
    if (( $#custom )); then
        print ""; print -rP -- "  %BGenerated icons%b"
        print -rC4 -- "${(@)custom/#/    }"
    fi
    print ""
}

_ct_log_show() {
    if [[ "$1" == clear ]]; then
        rm -f "$_CT_LOG_FILE"; _ct_say "%F{8}History cleared.%f"; return
    fi
    [[ -s "$_CT_LOG_FILE" ]] || { _ct_say "%F{8}No history yet.%f"; return }
    local n="${1:-20}"
    [[ "$n" == <-> ]] || { _ct_say "usage: ct log [N] | ct log clear"; return 1 }
    print ""; print -rP -- "  %BHistory%b"; print ""
    local line
    for line in "${(@f)$(tail -n "$n" "$_CT_LOG_FILE")}"; do
        local -a f=("${(@s:|:)line}")
        case "$f[2]" in
            start) printf "  \e[32m▶\e[0m %s  \e[1m%-20s\e[0m  \e[2m%s\e[0m\n" "$f[1]" "${f[3][1,20]}" "${f[6]/#$HOME/~}" ;;
            end)   _ct_secs_of "$f[4]"; _ct_dur $REPLY
                   printf "  \e[2m■ %s  %-20s  %s\e[0m\n" "$f[1]" "${f[3][1,20]}" "$REPLY" ;;
        esac
    done
    if [[ -n "$_CT_KEY" ]]; then
        _ct_tick; _ct_dur $_CT_ACTIVE
        printf "\n  \e[33m●\e[0m %-16s  \e[1m%-20s\e[0m  %s active\n" "now" "${_CT_CURRENT[1,20]}" "$REPLY"
    fi
    print ""
}

_ct_secs_of() {                     # "754" or v1 "1h 2m" / "5m" / "35s" → REPLY=seconds
    local v="$1" t
    if [[ "$v" == <-> ]]; then REPLY=$v; return; fi
    REPLY=0
    for t in ${(s: :)v}; do
        case "$t" in
            <->h) (( REPLY += ${t%h} * 3600 )) ;;
            <->m) (( REPLY += ${t%m} * 60 )) ;;
            <->s) (( REPLY += ${t%s} )) ;;
        esac
    done
}

_ct_read_session() {                # $1=file → assoc _ct_s (task key dir since active seen running …)
    typeset -gA _ct_s; _ct_s=()
    local line
    for line in "${(@f)$(<"$1")}"; do _ct_s[${line%%=*}]="${line#*=}"; done
    # A command still running has been active since the last hook.
    if [[ "${_ct_s[running]}" == 1 && "${_ct_s[pid]}" != "$$" ]]; then
        _ct_now; (( _ct_s[active] += REPLY - _ct_s[seen] ))
    fi
}

_ct_sessions() {                    # reply=(live session files)
    # A shell that died without running zshexit (crash, kill -9) left its file:
    # write its end to the log from the last state it recorded, then remove it.
    reply=()
    local f when
    for f in "${_CT_SESS_DIR}"/<->(N); do
        if kill -0 "${f:t}" 2>/dev/null; then reply+=("$f"); continue; fi
        _ct_read_session "$f"
        if [[ -n "${_ct_s[key]}" ]]; then
            _ct_now; strftime -s when '%Y-%m-%d %H:%M' "${_ct_s[seen]:-$REPLY}"
            print -r -- "$when|end|${_ct_s[task]}|${_ct_s[active]:-0}|${_ct_s[key]}|${_ct_s[dir]}" >> "$_CT_LOG_FILE"
        fi
        rm -f "$f"
    done
}

_ct_ps() {
    [[ -n "$_CT_KEY" ]] && { _ct_tick; _ct_session_write }
    _ct_sessions
    if (( ! $#reply )); then
        _ct_say "%F{8}No tagged terminals open.%f"; return
    fi
    print ""; print -rP -- "  %BOpen tagged terminals%b"; print ""
    local f rows=()
    for f in $reply; do
        _ct_read_session "$f"
        rows+=("${(l:10::0:)_ct_s[active]}|${_ct_s[pid]}|${_ct_s[task]}|${_ct_s[dir]}|${_ct_s[seen]}|${_ct_s[tty]}|${_ct_s[running]}")
    done
    local row
    for row in "${(@On)rows}"; do
        local -a c=("${(@s:|:)row}")
        _ct_dur $(( 10#$c[1] )); local act=$REPLY
        _ct_ago "$c[5]"
        local here=" "; [[ "$c[2]" == "$$" ]] && here=$'\e[33m●\e[0m'
        local state="idle $REPLY"; [[ "$c[7]" == 1 ]] && state="running"
        [[ "$c[2]" == "$$" ]] && state="this terminal"
        printf "  %s \e[1m%-20s\e[0m %8s  \e[2m%-34s %-9s %s\e[0m\n" \
            "$here" "${c[3][1,20]}" "$act" "${c[4]/#$HOME/~}" "${c[6]#/dev/}" "$state"
    done
    print ""
}

_ct_report() {
    local range="${1:-week}" days from="" line f k row label
    local -a fields rows
    local -A total name
    local -i sum=0 max=0 secs n width=28
    case "$range" in
        today|day) days=1 ;;
        week)      days=7 ;;
        month)     days=30 ;;
        all)       days=0 ;;
        <->)       days=$range ;;
        *) _ct_say "usage: ct report [today|week|month|all|N]"; return 1 ;;
    esac
    if (( days > 0 )); then
        _ct_now; strftime -s from '%Y-%m-%d' $(( REPLY - (days - 1) * 86400 ))
    fi
    case "$days" in
        0) label="all time" ;;  1) label="today" ;;  7) label="last week" ;;
        30) label="last 30 days" ;;  *) label="last $days days" ;;
    esac

    # Tasks are grouped by key; v1 lines carry no key, so it is derived from the label.
    if [[ -s "$_CT_LOG_FILE" ]]; then
        for line in "${(@f)$(<"$_CT_LOG_FILE")}"; do
            [[ "$line" == *"|end|"* ]] || continue
            [[ -n "$from" && "${line[1,10]}" < "$from" ]] && continue
            fields=("${(@s:|:)line}")
            k="${fields[5]}"; [[ -z "$k" ]] && { _ct_slug "${fields[3]}"; k=$REPLY }
            _ct_secs_of "${fields[4]}"
            (( total[$k] += REPLY ))
            name[$k]="${fields[3]}"
        done
    fi
    # Terminals still open count up to now.
    [[ -n "$_CT_KEY" ]] && { _ct_tick; _ct_session_write }
    _ct_sessions
    for f in $reply; do
        _ct_read_session "$f"
        k="${_ct_s[key]}"; [[ -z "$k" ]] && continue
        (( total[$k] += _ct_s[active] ))
        name[$k]="${_ct_s[task]}"
    done

    for k in ${(k)total}; do
        (( total[$k] > 0 )) || continue
        rows+=("${(l:10::0:)total[$k]}|$k")
        (( sum += total[$k] ))
        (( total[$k] > max )) && max=${total[$k]}
    done
    if (( ! $#rows )); then
        _ct_say "%F{8}Nothing tracked ($label).%f"; return
    fi
    _ct_dur $sum
    print ""; print -rP -- "  %BActive time, $label%b  %F{8}$REPLY across ${#rows} task${${${#rows}:#1}:+s}%f"; print ""
    for row in "${(@On)rows}"; do
        secs=$(( 10#${row%%|*} )); k="${row#*|}"
        n=$(( (secs * width + max - 1) / max ))
        _ct_dur $secs
        printf "  %-22s %8s  \e[36m%s\e[0m\n" "${name[$k][1,22]}" "$REPLY" "${(l:n::█:)}"
    done
    _ct_say "%F{8}Time per terminal: two terminals on one task both count.%f"
}

_ct_go() {
    if [[ -z "$1" ]]; then
        print ""; print -rP -- "  %Bct go <name>%b jumps to:"; print ""; _ct_dir_list; print ""; return 0
    fi
    local key
    if [[ -n "${_CT_TASKS[${1:l}]}" ]]; then key="${1:l}"; else _ct_slug "$1"; key=$REPLY; fi
    if ! _ct_dir_lookup "$key"; then
        _ct_esc "$1"; _ct_say "%F{8}No directory saved for '$REPLY'. Tag it there first:%f ct $REPLY"
        _ct_dir_list; print ""; return 1
    fi
    if [[ ! -d "$REPLY" ]]; then
        local gone="${REPLY/#$HOME/~}"; _ct_esc "$1"; local n=$REPLY; _ct_esc "$gone"
        _ct_say "%F{3}'$n' points to a directory that is gone:%f $REPLY"
        return 1
    fi
    cd "$REPLY" && _ct_tag "$1"
}

_ct_context() {
    [[ -z "$_CT_KEY" ]] && return 0
    _ct_tick
    print -rl -- "task=$_CT_CURRENT" "key=$_CT_KEY" "dir=$PWD" "active=$_CT_ACTIVE" "since=$_CT_SINCE" "pid=$$"
}

_ct_delete() {
    [[ -z "$1" ]] && { _ct_say "usage: ct delete <name>"; return 1 }
    _ct_slug "${1:l}"
    if [[ -f "${_CT_ICON_DIR}/${REPLY}.png" ]]; then
        rm -f "${_CT_ICON_DIR}/${REPLY}.png"; _ct_say "%F{8}Deleted icon: $REPLY%f"
    else
        _ct_say "%F{8}No icon named $REPLY%f"; return 1
    fi
}

_ct_icons() {
    [[ "$1" == refresh ]] || { _ct_say "usage: ct icons refresh"; return 1 }
    local gen
    _ct_gen && gen=$REPLY && _ct_py && [[ -d "$_CT_ICON_DIR" ]] || { _ct_say "%F{8}No icons to refresh.%f"; return 0 }
    local out; out="$("$REPLY" "$gen" --refresh "$_CT_ICON_DIR")" || return 1
    if [[ -n "$out" ]]; then print "\n  Re-rendered:\n$out\n"; else _ct_say "%F{8}All icons are current.%f"; fi
    [[ -n "$_CT_KEY" ]] && _ct_apply quiet
}

_ct_doctor() {
    local ok=$'\e[32m✓\e[0m' warn=$'\e[33m!\e[0m' bad=$'\e[31m✗\e[0m' dim=$'\e[2m' r=$'\e[0m'
    local -i problems=0
    _d() { printf "  %s %-14s %s\n" "$1" "$2" "$3"; [[ -n "$4" ]] && printf "    %s→ %s%s\n" "$dim" "$4" "$r"; [[ "$1" != "$ok" ]] && (( problems++ )); return 0 }
    print ""; print -rP -- "  %Bct doctor%b  %F{8}ct $CT_VERSION · zsh $ZSH_VERSION · ${OSTYPE}%f"; print ""

    if [[ "$_CT_HOME" == "${_CT_DIR:A}" ]]; then _d "$ok" install "${_CT_HOME/#$HOME/~} (install.sh)"
    else _d "$ok" install "${_CT_HOME/#$HOME/~} (plugin manager or checkout)"; fi

    autoload -Uz is-at-least
    if is-at-least 5.4; then _d "$ok" zsh "$ZSH_VERSION"
    else _d "$bad" zsh "$ZSH_VERSION is too old" "ct needs zsh 5.4 or newer"; fi

    local -a missing=()
    (( ${precmd_functions[(Ie)_ct_precmd]} ))   || missing+=(precmd)
    (( ${preexec_functions[(Ie)_ct_preexec]} )) || missing+=(preexec)
    (( ${zshexit_functions[(Ie)_ct_zshexit]} )) || missing+=(zshexit)
    if (( $#missing )); then _d "$bad" hooks "not registered: ${(j:, :)missing}" "source ct.zsh from ~/.zshrc, not from a subshell"
    else _d "$ok" hooks "precmd, preexec, chpwd, zshexit"; fi

    [[ -w "${_CT_DIR}" || ( ! -e "${_CT_DIR}" && -w "${_CT_DIR:h}" ) ]] &&
        _d "$ok" storage "${_CT_DIR/#$HOME/~}" ||
        _d "$bad" storage "${_CT_DIR/#$HOME/~} is not writable" "check its owner: ls -ld ${_CT_DIR}"

    local term="${TERM_PROGRAM:-unknown}"; [[ -n "$TMUX" ]] && term+=" in tmux"
    if _ct_rich; then _d "$ok" terminal "$term: watermark, badge, tab colour, title"
    else _d "$warn" terminal "$term: title, timer and history only" "watermark, badge and tab colour need iTerm2"; fi

    if [[ -n "$TMUX" ]] && _ct_rich; then
        local pass; pass="$(tmux show -gv allow-passthrough 2>/dev/null)"
        if [[ "$pass" == (on|all) ]]; then _d "$ok" tmux "allow-passthrough $pass"
        else _d "$warn" tmux "passthrough is off, so iTerm2 never sees the visuals" "add 'set -g allow-passthrough on' to ~/.tmux.conf, then: tmux source ~/.tmux.conf"; fi
    fi

    local gen py=""
    if _ct_gen; then gen=$REPLY; _d "$ok" generator "${gen/#$HOME/~}"
    else _d "$bad" generator "gen-icons.py not found" "reinstall: ct update"; fi
    if _ct_py; then
        py=$REPLY
        local pv; pv="$("$py" -c 'import sys; print("%d.%d" % sys.version_info[:2])' 2>/dev/null)"
        _d "$ok" python "$py $pv"
        if "$py" -c 'import PIL' 2>/dev/null; then
            _d "$ok" pillow "$("$py" -c 'import PIL; print(PIL.__version__)' 2>/dev/null)"
        else
            _d "$warn" pillow "missing: no background images" \
                "python3 -m pip install --user Pillow, or rerun the installer (it offers a private copy): curl -fsSL https://raw.githubusercontent.com/${CT_REPO:-Lang-Julian/ct}/main/install.sh | bash"
        fi
    else
        _d "$warn" python "python3 not found: no background images or task colours" "install Python 3, then: ct update"
    fi

    if _ct_iterm; then
        local n=0 f; for f in "${_CT_ICON_DIR}"/*.png(N); do (( n++ )); done
        if [[ -n "$CT_ITERM_ALLOW" ]]; then
            local a=0; [[ -s "${_CT_DIR}/iterm-allowed" ]] && a=${#${(@f)"$(<"${_CT_DIR}/iterm-allowed")"}}
            _d "$ok" iterm2 "shows ct's icons without asking ($a allowed)"
        else
            _d "$warn" iterm2 "asks before showing each new icon" "let ct allow its own icons: ct iterm allow"
        fi
    fi

    if (( $+functions[cw] )); then
        [[ "$functions_source[cw]" == "$_CT_SELF" ]] && _d "$ok" cw "ct go" || _d "$ok" cw "yours (${functions_source[cw]/#$HOME/~}); ct go works the same"
    fi

    print ""
    if (( problems == 1 )); then print -rP -- "  %F{3}1 thing to look at.%f"
    elif (( problems )); then print -rP -- "  %F{3}$problems things to look at.%f"
    else print -rP -- "  %F{2}All good.%f"; fi
    print ""
    unfunction _d
}

_ct_update() {
    if [[ "$_CT_HOME" != "${_CT_DIR:A}" ]]; then
        _ct_say "ct was loaded from ${_CT_HOME/#$HOME/~}: update it with your plugin manager (or git pull there)."
        return 1
    fi
    (( $+commands[curl] )) || { _ct_say "ct update needs curl."; return 1 }
    curl -fsSL "https://raw.githubusercontent.com/${CT_REPO:-Lang-Julian/ct}/main/install.sh" |
        CT_DIR="$_CT_DIR" bash -s -- --update || return
    source "${_CT_DIR}/ct.zsh"
}

# ─── Entry points ────────────────────────────────────────────────

ct() {
    local cmd="${1:l}"
    case "$cmd" in
        "")                  _ct_status ;;
        help|-h|--help)      _ct_help ;;
        version|-v|--version) print "ct $CT_VERSION" ;;
        clear|reset)         _ct_untag; _ct_say "%F{8}Cleared.%f" ;;
        list|ls)             _ct_list ;;
        log)                 _ct_log_show "$2" ;;
        delete|rm)           _ct_delete "$2" ;;
        context)             _ct_context ;;
        go)                  _ct_go "$2" ;;
        ps)                  _ct_ps ;;
        report)              _ct_report "$2" ;;
        icons)               _ct_icons "$2" ;;
        iterm)               _ct_iterm_cmd "$2" ;;
        doctor)              _ct_doctor ;;
        update|upgrade)      _ct_update ;;
        *)
            if [[ "$*" =~ ^[[:space:]]*$ ]]; then _ct_status; return; fi
            _ct_tag "$*"
            ;;
    esac
}

# `cw` is a short alias for `ct go`. If something else already defines cw
# (a project jumper of your own), that one wins and ct leaves it alone.
if (( ! $+functions[cw] )) || [[ "$functions_source[cw]" == "${(%):-%x}" ]]; then
    _CT_OWNS_CW=1
    cw() {
        case "${1:l}" in
            "") _ct_go ;;
            *) if (( ${_CT_RESERVED[(Ie)${1:l}]} )); then ct "$@"; else _ct_go "$*"; fi ;;
        esac
    }
fi

# ─── Completion ──────────────────────────────────────────────────

_ct_saved_keys() {
    reply=()
    [[ -f "$_CT_DIRS_FILE" ]] && reply=("${(@)${(@f)$(<"$_CT_DIRS_FILE")}%%|*}")
}

_ct_complete() {
    if (( CURRENT == 2 )); then
        local -a subs tasks
        subs=(
            'go:jump to a saved directory' 'ps:open tagged terminals' 'report:active time per task'
            'log:history' 'list:pre-built tasks and icons' 'clear:remove the tag'
            'context:key=value output' 'delete:delete a generated icon' 'icons:refresh icons'
            'iterm:iTerm2 icon permission' 'doctor:check the setup' 'update:install the latest release'
            'help:all commands' 'version:show version'
        )
        _ct_saved_keys
        tasks=(${(k)_CT_TASKS} $reply)
        local f; for f in "${_CT_ICON_DIR}"/*.png(N); do tasks+=("${f:t:r}"); done
        _describe -t commands 'command' subs
        _describe -t tasks 'task' tasks
        return
    fi
    case "${words[2]:l}" in
        go)     _ct_saved_keys; _describe 'saved directory' reply ;;
        report) local -a r=(today week month all); _describe 'range' r ;;
        icons)  local -a r=(refresh); _describe 'action' r ;;
        iterm)  local -a r=(allow forget); _describe 'action' r ;;
        log)    local -a r=(clear); _describe 'action' r ;;
        delete|rm) local -a ic; local f
                for f in "${_CT_ICON_DIR}"/*.png(N); do ic+=("${f:t:r}"); done
                _describe 'icon' ic ;;
    esac
}

_ct_cw_complete() { _ct_saved_keys; _describe 'saved directory' reply }

_ct_compdef() {
    (( $+functions[compdef] )) || return 1
    compdef _ct_complete ct
    (( ${+_CT_OWNS_CW} )) && [[ "$functions_source[cw]" == "$_CT_SELF" ]] && compdef _ct_cw_complete cw
    add-zsh-hook -d precmd _ct_compdef
    return 0
}
_CT_SELF="${(%):-%x}"
# compinit often runs after this file is sourced: register on the first prompt then.
_ct_compdef || add-zsh-hook precmd _ct_compdef

# ─── Start-up ────────────────────────────────────────────────────

if [[ -o interactive && -z "$_CT_KEY" ]]; then
    if [[ -f "${_CT_SESS_DIR}/$$" ]]; then
        # Same pid, fresh shell: `exec zsh` replaced the tagged one. Carry the tag over.
        _ct_read_session "${_CT_SESS_DIR}/$$"
        if [[ -n "${_ct_s[key]}" ]]; then
            _CT_KEY="${_ct_s[key]}" _CT_CURRENT="${_ct_s[task]}" _CT_ACTIVE="${_ct_s[active]:-0}"
            _CT_SINCE="${_ct_s[since]:-0}" _CT_RUNNING=0
            _ct_now; _CT_MARK=$REPLY
            _ct_apply quiet
            _ct_export
        fi
    elif [[ -n "$CT_AUTO" ]] && _ct_auto_match; then
        # A new shell that starts inside a saved directory picks up its tag.
        _ct_tag "$REPLY" quiet
    fi
fi
true
