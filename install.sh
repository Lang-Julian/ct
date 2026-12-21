#!/usr/bin/env bash
# ct installer.   ./install.sh            install or upgrade
#                 ./install.sh --uninstall remove ct (keeps ~/.ct/log unless you delete it)
set -euo pipefail

CT_DIR="${CT_DIR:-$HOME/.ct}"
SRC="$(cd "$(dirname "$0")" && pwd)"
RC="${ZDOTDIR:-$HOME}/.zshrc"
MARK="# ct — context tag (https://github.com/Lang-Julian/ct)"
LINE='[[ -f "$HOME/.ct/ct.zsh" ]] && source "$HOME/.ct/ct.zsh"'

R=$'\e[0m' B=$'\e[1m' G=$'\e[32m' Y=$'\e[33m' D=$'\e[2m'
ok()   { printf '  %s✓%s %s\n' "$G" "$R" "$1"; }
note() { printf '  %s%s%s\n' "$D" "$1" "$R"; }

if [[ "${1:-}" == "--uninstall" ]]; then
    if [[ -f "$RC" ]] && grep -qF ".ct/ct.zsh" "$RC"; then
        cp "$RC" "$RC.ct-backup"
        grep -vF ".ct/ct.zsh" "$RC" | grep -vxF "$MARK" > "$RC.ct-tmp" || true
        mv "$RC.ct-tmp" "$RC"
        ok "Removed the source line from $RC (backup: $RC.ct-backup)"
    fi
    rm -f "$CT_DIR/ct.zsh" "$CT_DIR/gen-icons.py" "$CT_DIR/context"
    rm -rf "$CT_DIR/icons" "$CT_DIR/sessions"
    ok "Removed ct from $CT_DIR"
    note "Kept your history and saved directories: $CT_DIR/log, $CT_DIR/dirs (rm -rf $CT_DIR to drop them)"
    note "Open a new terminal to finish."
    exit 0
fi

command -v zsh >/dev/null || { printf '  %sct needs zsh%s\n' "$Y" "$R"; exit 1; }

printf '\n  %sct%s · tag terminals, not tabs\n\n' "$B" "$R"

old=""
[[ -f "$CT_DIR/ct.zsh" ]] && old="$(sed -n 's/^CT_VERSION="\(.*\)"/\1/p' "$CT_DIR/ct.zsh" | head -1)"
new="$(sed -n 's/^CT_VERSION="\(.*\)"/\1/p' "$SRC/ct.zsh" | head -1)"

mkdir -p "$CT_DIR/icons"
cp "$SRC/ct.zsh" "$CT_DIR/ct.zsh"
cp "$SRC/gen-icons.py" "$CT_DIR/gen-icons.py"
chmod +x "$CT_DIR/gen-icons.py"
if [[ -n "$old" && "$old" != "$new" ]]; then ok "Upgraded $old → $new in $CT_DIR"; else ok "Installed $new in $CT_DIR"; fi

if command -v python3 >/dev/null && python3 -c 'import PIL' 2>/dev/null; then
    python3 "$CT_DIR/gen-icons.py" --all --dir "$CT_DIR/icons" >/dev/null
    refreshed="$(python3 "$CT_DIR/gen-icons.py" --refresh "$CT_DIR/icons" | wc -l | tr -d ' ')"
    if [[ "$refreshed" != 0 ]]; then ok "Icons ready ($refreshed re-rendered in the new style)"; else ok "Icons ready"; fi
else
    printf '  %s!%s Background images need Pillow: python3 -m pip install --user Pillow\n' "$Y" "$R"
    note "Without it, badge, tab colour, title and timer still work."
fi

if [[ -f "$RC" ]] && grep -qF ".ct/ct.zsh" "$RC"; then
    ok "$RC already loads ct"
else
    printf '\n%s\n%s\n' "$MARK" "$LINE" >> "$RC"
    ok "Added ct to $RC"
fi

cat <<EOF

  ${B}Open a new terminal${R}, or run:  source ~/.ct/ct.zsh

    ct deploy      tag this terminal
    ct ps          every tagged terminal
    ct report      time per task
    ct help        everything else

EOF
