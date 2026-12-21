# Contributing

Thanks for helping. Bug reports, ideas and pull requests are all welcome.

## Report a bug

Open an issue with the output of `ct doctor`, your terminal (and tmux, if you use it),
and what you expected to happen.

## Change the code

```bash
git clone https://github.com/Lang-Julian/ct.git && cd ct
./tests/run                    # every test; CT_TEST_NETWORK=1 also tests the Pillow download
source ./ct.zsh                # try your working copy in the current shell
./install.sh                   # or install it as your real ct
```

- **`ct.zsh`** is one file, sourced into every interactive shell. The prompt hooks
  (`_ct_precmd`, `_ct_preexec`) must not fork: no `$(…)`, no external commands on the
  normal path. Measure before and after if you touch them.
- **`gen-icons.py`** runs on Python 3.9+ with Pillow. Bump `ICON_VERSION` when the
  drawing changes; installs then redraw old icons.
- **`install.sh`** is bash and must work through a pipe (`curl … | bash`) and from a
  checkout. It must never ask a question without a terminal.
- **Tests:** add one for every bug you fix. `tests/test_ct.zsh` runs ct in a throw-away
  `HOME` with a fake clock (`_CT_TEST_NOW`). `tests/test_install.sh` covers the
  installer, and `tests/test_icons.py` covers the generator.

zsh traps that have bitten this code before:

- zsh also runs `preexec` and `precmd` hooks in scripts. The tests remove them.
- `local x` without a value, for a name already set in the same function, prints it.
- `local path` replaces `$PATH`.
- `${(%):-%D{…}}` ends at the first `}`. Use `strftime` instead.

## Pull requests

Keep a pull request to one topic, with tests, and add a line under a new version
heading in `CHANGELOG.md`. CI must pass on macOS and Ubuntu.

## Releases

Maintainers bump `CT_VERSION` in `ct.zsh`, then add the `CHANGELOG.md` entry. After
merging, they tag `vX.Y.Z` on `main` and publish a GitHub release; the installer picks up
the latest release.
