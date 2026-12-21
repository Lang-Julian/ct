#!/usr/bin/env bash
# shellcheck disable=SC2034  # $code is read inside the check strings (eval)
# Installer tests: from a checkout, through a pipe (as with curl | bash), update,
# custom CT_DIR and uninstall. Everything happens in a throw-away HOME.
#   bash tests/test_install.sh
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/ct-install-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

PASS=0 FAIL=0
ok()  { PASS=$((PASS + 1)); }
bad() { FAIL=$((FAIL + 1)); printf '  ✗ %s\n' "$1"; [[ -n "${2:-}" ]] && printf '      %s\n' "$2"; }
check() { if eval "$2"; then ok; else bad "$1" "$2"; fi; }

fresh() { rm -rf "${TMP:?}/home"; mkdir -p "$TMP/home"; printf 'echo mine\n' > "$TMP/home/.zshrc"; }
run()   { HOME="$TMP/home" ZDOTDIR='' TERM_PROGRAM='' "$@" </dev/null >"$TMP/out" 2>&1; }

# A release archive built from the working tree, laid out like GitHub's (ct-<ref>/...).
mkdir -p "$TMP/pkg/ct-test"
cp "$ROOT"/ct.zsh "$ROOT"/gen-icons.py "$ROOT"/install.sh "$ROOT"/ct.plugin.zsh "$TMP/pkg/ct-test/"
tar -czf "$TMP/ct.tar.gz" -C "$TMP/pkg" ct-test

# ── from a checkout ───────────────────────────────────────────────
fresh
run bash "$ROOT/install.sh" --no-images; code=$?
check "checkout: exit 0" '[[ $code == 0 ]]'
check "checkout: files" '[[ -f $TMP/home/.ct/ct.zsh && -f $TMP/home/.ct/gen-icons.py ]]'
check "checkout: zshrc line" 'grep -q "source \"\$HOME/.ct/ct.zsh\"" "$TMP/home/.zshrc"'
check "checkout: existing zshrc kept" 'grep -q "^echo mine" "$TMP/home/.zshrc"'
check "checkout: shell loads ct" '[[ "$(HOME=$TMP/home zsh -ic "ct version" 2>/dev/null)" == *"ct "* ]]'

run bash "$ROOT/install.sh" --no-images
check "again: one zshrc line" '[[ $(grep -c "ct.zsh" "$TMP/home/.zshrc") == 1 ]]'
check "again: says reinstalled" 'grep -q "Reinstalled" "$TMP/out"'

sed -i.bak 's/^CT_VERSION=.*/CT_VERSION="0.9.0"/' "$TMP/home/.ct/ct.zsh"
run bash "$ROOT/install.sh" --no-images
check "upgrade: says from → to" 'grep -q "Upgraded 0.9.0 →" "$TMP/out"'

# ── through a pipe, as curl | bash ────────────────────────────────
fresh
HOME="$TMP/home" CT_TARBALL="$TMP/ct.tar.gz" TERM_PROGRAM='' bash -s -- --no-images \
    < "$ROOT/install.sh" >"$TMP/out" 2>&1; code=$?
check "pipe: exit 0" '[[ $code == 0 ]]'
check "pipe: files" '[[ -f $TMP/home/.ct/ct.zsh && -f $TMP/home/.ct/gen-icons.py ]]'
check "pipe: no temp left in output dir" '[[ ! -e $TMP/home/.ct/ct-test ]]'

HOME="$TMP/home" CT_TARBALL="$TMP/ct.tar.gz" TERM_PROGRAM='' bash -s -- --update \
    < "$ROOT/install.sh" >"$TMP/out" 2>&1; code=$?
check "update: exit 0" '[[ $code == 0 ]]'
check "update: quiet" '[[ $(wc -l < "$TMP/out") -le 2 ]]'

# ── no questions without a terminal ───────────────────────────────
check "pipe: never waits for input" '! grep -q "\[Y/n\]" "$TMP/out"'

# ── custom CT_DIR ─────────────────────────────────────────────────
fresh
HOME="$TMP/home" CT_DIR="$TMP/home/tools/ct" TERM_PROGRAM='' bash "$ROOT/install.sh" --no-images >"$TMP/out" 2>&1
check "CT_DIR: files there" '[[ -f $TMP/home/tools/ct/ct.zsh ]]'
check "CT_DIR: zshrc exports it" 'grep -q "export CT_DIR=\"$TMP/home/tools/ct\"" "$TMP/home/.zshrc"'
check "CT_DIR: shell uses it" '[[ "$(HOME=$TMP/home zsh -ic "print -r -- \$_CT_DIR" 2>/dev/null | tail -1)" == "$TMP/home/tools/ct" ]]'

# ── uninstall ─────────────────────────────────────────────────────
fresh
run bash "$ROOT/install.sh" --no-images
printf '2026-01-01 10:00|end|x|60|x|/\n' > "$TMP/home/.ct/log"
run bash "$ROOT/install.sh" --uninstall; code=$?
check "uninstall: exit 0" '[[ $code == 0 ]]'
check "uninstall: files gone" '[[ ! -e $TMP/home/.ct/ct.zsh && ! -e $TMP/home/.ct/icons ]]'
check "uninstall: history kept" '[[ -f $TMP/home/.ct/log ]]'
check "uninstall: zshrc clean" '! grep -q "ct" "$TMP/home/.zshrc"'
check "uninstall: zshrc backup" '[[ -f $TMP/home/.zshrc.ct-backup ]]'
check "uninstall: rest of zshrc kept" 'grep -q "^echo mine" "$TMP/home/.zshrc"'

# ── Pillow in a private venv (downloads Pillow: only with CT_TEST_NETWORK=1) ──
if [[ "${CT_TEST_NETWORK:-}" == 1 ]]; then
    fresh
    HOME="$TMP/home" PYTHONUSERBASE="$TMP/nouser" PYTHONNOUSERSITE=1 TERM_PROGRAM='' \
        bash "$ROOT/install.sh" --yes --no-iterm </dev/null >"$TMP/out" 2>&1; code=$?
    if python3 -s -c 'import PIL' 2>/dev/null; then
        check "venv: not needed when python3 has Pillow" '[[ ! -d $TMP/home/.ct/venv ]]'
    else
        check "venv: created" '"$TMP/home/.ct/venv/bin/python3" -c "import PIL"'
    fi
    check "venv: exit 0" '[[ $code == 0 ]]'
    check "venv: icons drawn" '[[ -f $TMP/home/.ct/icons/deploy.png ]]'
fi

# ── options ───────────────────────────────────────────────────────
run bash "$ROOT/install.sh" --bogus; code=$?
check "unknown option: exit 2" '[[ $code == 2 ]]'
run bash "$ROOT/install.sh" --help
check "help: lists options" 'grep -q -- "--uninstall" "$TMP/out"'

echo
if (( FAIL )); then echo "  install.sh: $FAIL failed, $PASS passed"; exit 1; fi
echo "  install.sh: $PASS passed"
