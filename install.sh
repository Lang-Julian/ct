#!/usr/bin/env bash
# ct installer — https://github.com/Lang-Julian/ct
#
#   curl -fsSL https://raw.githubusercontent.com/Lang-Julian/ct/main/install.sh | bash
#   ./install.sh                 from a checkout
#
# Options
#   --yes            answer every question with yes (no prompts)
#   --no-images      skip Pillow (no background images; everything else works)
#   --iterm-allow    let iTerm2 show ct's own icons without asking each time
#   --no-iterm       leave iTerm2's settings alone (default when not asked)
#   --update         install the latest release over an existing install, quietly
#   --uninstall      remove ct (keeps ~/.ct/log and ~/.ct/dirs)
#
# Environment
#   CT_DIR=~/.ct          where ct lives
#   CT_REF=v2.1.0         install this tag or branch instead of the latest release
#   CT_REPO=owner/ct      install from a fork
set -euo pipefail

CT_DIR="${CT_DIR:-$HOME/.ct}"
CT_REPO="${CT_REPO:-Lang-Julian/ct}"
RC="${ZDOTDIR:-$HOME}/.zshrc"
MARK="# ct — context tag (https://github.com/${CT_REPO})"
LINE='[[ -f "$HOME/.ct/ct.zsh" ]] && source "$HOME/.ct/ct.zsh"'
[[ "$CT_DIR" != "$HOME/.ct" ]] && LINE="export CT_DIR=\"$CT_DIR\"; [[ -f \"\$CT_DIR/ct.zsh\" ]] && source \"\$CT_DIR/ct.zsh\""

YES=0 IMAGES=1 ITERM="" QUIET=0 MODE=install
for arg in "$@"; do
    case "$arg" in
        -y|--yes)      YES=1 ;;
        --no-images)   IMAGES=0 ;;
        --iterm-allow) ITERM=yes ;;
        --no-iterm)    ITERM=no ;;
        --update)      QUIET=1; YES=1 ;;
        --uninstall)   MODE=uninstall ;;
        -h|--help)     sed -n '2,20p' "$0" 2>/dev/null | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "install.sh: unknown option $arg (try --help)" >&2; exit 2 ;;
    esac
done

if [[ -t 1 ]]; then R=$'\e[0m' B=$'\e[1m' G=$'\e[32m' Y=$'\e[33m' D=$'\e[2m' E=$'\e[31m'
else R="" B="" G="" Y="" D="" E=""; fi
ok()   { printf '  %s✓%s %s\n' "$G" "$R" "$1"; }
warn() { printf '  %s!%s %s\n' "$Y" "$R" "$1"; }
note() { printf '    %s%s%s\n' "$D" "$1" "$R"; }
die()  { printf '  %s✗%s %s\n' "$E" "$R" "$1" >&2; exit 1; }

# Ask on the terminal even when this script arrives through a pipe.
ask() {   # $1=question, default yes
    (( YES )) && return 0
    local answer=""
    if [[ -r /dev/tty ]] && { exec 3</dev/tty; } 2>/dev/null; then
        printf '  %s?%s %s [Y/n] ' "$B" "$R" "$1"
        read -r answer <&3 || answer=""
        exec 3<&-
        [[ -z "$answer" || "$answer" == [Yy]* ]]
    else
        return 1
    fi
}

# ─── Uninstall ───────────────────────────────────────────────────

if [[ "$MODE" == uninstall ]]; then
    if [[ -s "$CT_DIR/iterm-allowed" && -f "$CT_DIR/ct.zsh" ]] && command -v zsh >/dev/null; then
        CT_DIR="$CT_DIR" zsh -fc 'source "$CT_DIR/ct.zsh" >/dev/null 2>&1; _ct_iterm_forget' &&
            ok "Removed ct's icons from iTerm2's allow list"
    fi
    if [[ -f "$RC" ]] && grep -qF "ct.zsh" "$RC"; then
        cp "$RC" "$RC.ct-backup"
        grep -vF "ct.zsh" "$RC" | grep -vF "# ct — context tag" > "$RC.ct-tmp" || true
        mv "$RC.ct-tmp" "$RC"
        ok "Removed ct from $RC (backup: $RC.ct-backup)"
    fi
    rm -rf "$CT_DIR/ct.zsh" "$CT_DIR/gen-icons.py" "$CT_DIR/context" "$CT_DIR/icons" \
           "$CT_DIR/sessions" "$CT_DIR/venv" "$CT_DIR/iterm-allowed" "$CT_DIR/.pillow-warned"
    ok "Removed ct from $CT_DIR"
    note "Kept your history and saved directories ($CT_DIR/log, $CT_DIR/dirs)."
    note "Delete them too: rm -rf $CT_DIR"
    note "Open a new terminal to finish."
    exit 0
fi

# ─── Source files: this checkout, or a release from GitHub ───────

command -v zsh >/dev/null || die "ct needs zsh. Install zsh first (macOS has it built in)."

SRC=""
self="${BASH_SOURCE[0]:-}"
if [[ -n "$self" && -f "$self" && -f "$(dirname "$self")/ct.zsh" ]]; then
    SRC="$(cd "$(dirname "$self")" && pwd)"
fi
TMP=""
cleanup() { [[ -n "$TMP" ]] && rm -rf "$TMP"; return 0; }
trap cleanup EXIT

if [[ -z "$SRC" ]]; then
    command -v curl >/dev/null || die "curl is needed to download ct."
    command -v tar >/dev/null || die "tar is needed to unpack ct."
    TMP="$(mktemp -d "${TMPDIR:-/tmp}/ct-install.XXXXXX")"
    if [[ -n "${CT_TARBALL:-}" ]]; then                 # tests: a local archive
        cp "$CT_TARBALL" "$TMP/ct.tar.gz"
        ref="local"
    else
        ref="${CT_REF:-}"
        if [[ -z "$ref" ]]; then
            ref="$(curl -fsSL "https://api.github.com/repos/$CT_REPO/releases/latest" 2>/dev/null |
                   sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -1)"
            ref="${ref:-main}"
        fi
        curl -fsSL "https://codeload.github.com/$CT_REPO/tar.gz/$ref" -o "$TMP/ct.tar.gz" ||
            die "Could not download $CT_REPO at $ref."
    fi
    tar -xzf "$TMP/ct.tar.gz" -C "$TMP"
    SRC="$(dirname "$(find "$TMP" -name ct.zsh -path '*/ct.zsh' | head -1)")"
    [[ -f "$SRC/ct.zsh" && -f "$SRC/gen-icons.py" ]] || die "The download does not contain ct.zsh."
fi

version_of() { sed -n 's/^CT_VERSION="\(.*\)"/\1/p' "$1" 2>/dev/null | head -1; }
old=""; [[ -f "$CT_DIR/ct.zsh" ]] && old="$(version_of "$CT_DIR/ct.zsh")"
new="$(version_of "$SRC/ct.zsh")"

(( QUIET )) || printf '\n  %sct%s %s · tag terminals, not tabs\n\n' "$B" "$R" "$new"

# ─── Files ───────────────────────────────────────────────────────

mkdir -p "$CT_DIR/icons"
cp "$SRC/ct.zsh" "$CT_DIR/ct.zsh.new" && mv -f "$CT_DIR/ct.zsh.new" "$CT_DIR/ct.zsh"
cp "$SRC/gen-icons.py" "$CT_DIR/gen-icons.py"
chmod +x "$CT_DIR/gen-icons.py"
if [[ -n "$old" && "$old" != "$new" ]]; then ok "Upgraded $old → $new"
elif [[ -n "$old" ]]; then ok "Reinstalled $new"
else ok "Installed $new in ${CT_DIR/#$HOME/~}"; fi

# ─── Pillow (background images) ──────────────────────────────────
# System Python first; otherwise a private venv in ~/.ct/venv, so nothing is
# installed into a Python that belongs to the system or to Homebrew.

PY=""
if (( IMAGES )); then
    if [[ -x "$CT_DIR/venv/bin/python3" ]] && "$CT_DIR/venv/bin/python3" -c 'import PIL' 2>/dev/null; then
        PY="$CT_DIR/venv/bin/python3"
    elif command -v python3 >/dev/null && python3 -c 'import PIL' 2>/dev/null; then
        PY=python3
    elif (( QUIET )); then
        :   # an update never installs what the first install did not
    elif command -v python3 >/dev/null; then
        if ask "Background images need Pillow. Install a private copy in ${CT_DIR/#$HOME/~}/venv?"; then
            [[ -t 1 ]] && printf '  %s…%s installing Pillow\r' "$D" "$R"
            if python3 -m venv "$CT_DIR/venv" >/dev/null 2>&1 &&
               "$CT_DIR/venv/bin/python3" -m pip install --quiet --disable-pip-version-check Pillow >/dev/null 2>&1; then
                PY="$CT_DIR/venv/bin/python3"
                [[ -t 1 ]] && printf '\e[K'
                ok "Pillow installed in ${CT_DIR/#$HOME/~}/venv"
            else
                rm -rf "$CT_DIR/venv"
                warn "Could not install Pillow; background images stay off."
                note "Later: python3 -m pip install --user Pillow   (then: ct doctor)"
            fi
        else
            warn "No background images (Pillow not installed). Everything else works."
        fi
    else
        warn "python3 not found: no background images. Everything else works."
    fi
fi
if [[ -n "$PY" ]]; then
    "$PY" "$CT_DIR/gen-icons.py" --all --dir "$CT_DIR/icons" >/dev/null
    redrawn="$("$PY" "$CT_DIR/gen-icons.py" --refresh "$CT_DIR/icons" | wc -l | tr -d ' ')"
    if [[ "$redrawn" != 0 ]]; then ok "Icons ready ($redrawn redrawn in the new style)"; else ok "Icons ready"; fi
fi

# ─── iTerm2: allow ct's own icons ────────────────────────────────

cfg="$CT_DIR/config.zsh"
already=0; [[ -f "$cfg" ]] && grep -q '^CT_ITERM_ALLOW=1' "$cfg" && already=1
has_iterm=0
[[ "$(uname -s)" == Darwin ]] && { [[ -d /Applications/iTerm.app || "${TERM_PROGRAM:-}" == iTerm.app ]]; } && has_iterm=1
if (( has_iterm && ! already )) && [[ -n "$PY" && "$ITERM" != no ]]; then
    if [[ "$ITERM" == yes ]] || { (( ! QUIET )) &&
        note "iTerm2 asks before a program sets a background image, once per picture." &&
        ask "Let iTerm2 show ct's own icons (only files in ${CT_DIR/#$HOME/~}/icons) without asking?"; }; then
        printf 'CT_ITERM_ALLOW=1\n' >> "$cfg"
        ok "iTerm2 will show ct's icons without asking (undo: ct iterm forget)"
    elif (( ! QUIET )); then
        note "iTerm2 will ask once per new icon. Change your mind later: ct iterm allow"
    fi
fi

# ─── Shell config ────────────────────────────────────────────────

if [[ -f "$RC" ]] && grep -qF "ct.zsh" "$RC"; then
    (( QUIET )) || ok "${RC/#$HOME/~} already loads ct"
else
    printf '\n%s\n%s\n' "$MARK" "$LINE" >> "$RC"
    ok "Added ct to ${RC/#$HOME/~}"
fi

(( QUIET )) && exit 0
cat <<EOF

  ${B}Done.${R} Open a new terminal, or run:  ${B}source ${CT_DIR/#$HOME/~}/ct.zsh${R}

    ct deploy      tag this terminal
    ct ps          every tagged terminal
    ct report      time per task
    ct doctor      check the setup
    ct help        everything else

EOF
