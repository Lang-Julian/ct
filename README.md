<div align="center">

# ct

**Tag terminals, not tabs.**

[![test](https://github.com/Lang-Julian/ct/actions/workflows/test.yml/badge.svg)](https://github.com/Lang-Julian/ct/actions/workflows/test.yml)
[![release](https://img.shields.io/github/v/release/Lang-Julian/ct)](https://github.com/Lang-Julian/ct/releases)
[![license](https://img.shields.io/github/license/Lang-Julian/ct)](LICENSE)
![zsh](https://img.shields.io/badge/shell-zsh-89e051)

![Generated watermarks for deploy, api, frontend, security, fix-login, db-migration, docker-setup and perf-audit](screenshots/icons.png)

<sub>Watermarks as ct draws them, shown at 2.4× their real opacity. In the terminal
they sit faintly behind your text, right of centre.</sub>

</div>

You have eight terminals open. You switch to one. Which project was this again?

```
ct deploy
```

The terminal gets a watermark of the task, a matching tab colour, a badge with
the directory and the time you spent, and the title `◈ Deploy`. It stays while you
scroll, run commands and `cd` around.

- **See it at a glance:** watermark, tab colour, badge and title, in iTerm2.
- **Know where the time went:** active time per task, including time inside
  `claude`, `vim` or a test run, but not a terminal left open overnight.
- **Find every terminal:** `ct ps` lists them all, `ct go api` jumps back to one.
- **No daemon, no lag:** a few zsh hooks, 0.06 ms per prompt.
- **Nothing leaves your machine:** state lives in `~/.ct`; only install and
  update go online.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/Lang-Julian/ct/main/install.sh | bash
```

Then open a new terminal and run `ct doctor`.

The installer downloads the latest release and puts ct into `~/.ct`. It adds one line
to `~/.zshrc`, and it asks before two optional extras:

- **Pillow** draws the background images. If your `python3` lacks it, the installer
  offers a private copy in `~/.ct/venv`, so your system Python stays untouched.
- **iTerm2** asks before any program sets a background image, once per picture.
  ct can add its own icons (only files in `~/.ct/icons`) to iTerm2's allow list,
  [see below](#iterm2).

Prefer to read the script first? It is [`install.sh`](install.sh). Options:
`--yes`, `--no-images`, `--iterm-allow`, `--no-iterm`, `--uninstall`. Use
`CT_REF=v2.1.0` to pin a version.

<details>
<summary><b>With a plugin manager</b></summary>

| Manager | Add |
|---|---|
| [oh-my-zsh](https://ohmyz.sh) | `git clone https://github.com/Lang-Julian/ct ${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins/ct`, then add `ct` to `plugins=(…)` in `~/.zshrc` |
| [antidote](https://getantidote.github.io) | `Lang-Julian/ct` in `~/.zsh_plugins.txt` |
| [zinit](https://github.com/zdharma-continuum/zinit) | `zinit light Lang-Julian/ct` |

Plugin installs use your own `python3` for icons. If it has no Pillow, run
`python3 -m pip install --user Pillow`, or live without background images.
Update through the plugin manager.
</details>

<details>
<summary><b>From a clone</b></summary>

```bash
git clone https://github.com/Lang-Julian/ct.git
cd ct && ./install.sh
```
</details>

**Needs** zsh 5.4+ (the default shell on macOS). Python 3 is optional; without it
there are no background images and every custom task gets the same tab colour.
Works on macOS and Linux. The full visuals need [iTerm2](https://iterm2.com).

## Use

```bash
ct deploy            # tag this terminal and remember this directory
ct                   # task, git branch, directory, active time
ct go deploy         # cd back to the directory tagged "deploy" and tag again
ct ps                # every tagged terminal that is open right now
ct report            # active time per task this week (today, month, all, or N days)
ct log               # starts and ends
ct clear             # remove the tag
ct doctor            # check the setup
ct help              # everything
```

Any name works: `ct invoice-bug`, `ct "Q3 planning"`. `cw <name>` is a short form of
`ct go <name>`; if your shell already has a `cw` function, ct leaves it alone. Tab
completion covers commands, tasks and saved directories.

### See every terminal at once

```
$ ct ps

  Open tagged terminals

  ● API                    1h 12m  ~/code/shop-api                    ttys004   this terminal
    Frontend                  48m  ~/code/shop-web                    ttys007   running
    Infrastructure             9m  ~/code/terraform                   ttys011   idle 25m ago
```

### Where the time went

```
$ ct report

  Active time, last week  6h 41m across 3 tasks

  API                      3h 50m  ████████████████████████████
  Frontend                 2h 02m  ███████████████
  Infrastructure              49m  ██████

  Time per terminal: two terminals on one task both count.
```

## Active time

- **Time a command runs counts.** An hour inside `claude`, `vim` or a test run is an hour.
- **Time at the prompt counts**, unless you leave the prompt alone longer than
  `CT_IDLE` seconds (default 600). A terminal left open overnight adds nothing.
- **Tagging the same task again keeps the clock.** Jumping back with `ct go` does
  not reset it.

```
22:00  ct api               clock starts
22:04  claude               runs until 23:10 → +1h 10m
23:10  (prompt)             you go to bed
08:30  git push             14 h at the prompt → skipped
```

When a terminal closes, its end and active time go to `~/.ct/log`. If a shell dies
without closing cleanly (crash, `kill -9`), the next `ct ps` or `ct report` recovers
its last recorded time.

## iTerm2

iTerm2 shows ct's watermark, badge, tab colour and title.

**The background image prompt.** iTerm2 protects the background image: when a program
sets one, a bar asks *Set background image to "…/deploy.png"?* with **Yes** and
**More Actions** (which holds Always and Never). It remembers that answer per file, and every task
has its own file, so without help it asks once for each new task. Until you answer,
everything else works, but the watermark does not appear.

```bash
ct iterm allow       # ct adds its own icons to iTerm2's allow list as it draws them
ct iterm forget      # undo: removes exactly the entries ct added
```

`ct iterm allow` only ever adds files inside `~/.ct/icons`. It writes them to
the `AlwaysAllowBackgroundImage` list in iTerm2's settings: the same list the
**Always** button fills.

**Watermark too faint or too strong?** In iTerm2, open **Settings → Profiles → Window →
Background Image → Blending**.

## Icons

The first time you use a name, ct draws an icon for it and keeps it in `~/.ct/icons/`.
The drawing comes from the words in the name, matched against about 200 keywords
for 25 drawings:

```
ct deploy        → rocket            ct auth-flow     → padlock
ct fix-login     → bug               ct docker-setup  → container
ct db-migration  → database          ct perf-audit    → lightning
ct api-review    → connected nodes   ct git-rebase    → branch
```

A word matches if it is a keyword (`fix-login`), starts with one (`deploying`), or the
name ends with one (`mydb`). Short keywords never match inside other words, so
`mothership` is not a ship and `guide` is not `ui`. Names without a match get a
geometric shape. Colour and shape come from a SHA-256 of the name, so the same
name always looks the same.

Seven tasks have their own drawing and a fixed colour: `deploy` (red), `api` (blue),
`web` / `site` / `frontend` (green), `infra` (yellow), `security` (crimson),
`data` (orange) and `docs` (purple). To use your own picture, put a PNG at
`~/.ct/icons/<name>.png`.

## Terminal support

| Terminal | Watermark | Badge | Tab colour | Title | Time, log, report, ps |
|---|---|---|---|---|---|
| iTerm2 | ✓ | ✓ | ✓ | ✓ | ✓ |
| tmux inside iTerm2 | ✓ ¹ | ✓ ¹ | ✓ ¹ | ✓ | ✓ |
| WezTerm | ? ² | ? ² | ? ² | ✓ | ✓ |
| Terminal.app, Ghostty, Kitty, Alacritty, GNOME Terminal | | | | ✓ | ✓ |

¹ needs `set -g allow-passthrough on` in `~/.tmux.conf` (tmux 3.3 or newer).
² ct sends WezTerm the iTerm2 codes, but this is untested: WezTerm may ignore them.

Terminals without images show a short text banner when you tag.

## Configuration

Settings go in the environment or in `~/.ct/config.zsh`:

```zsh
CT_IDLE=300        # treat 5 idle minutes at the prompt as away (default 600)
CT_AUTO=1          # tag automatically when you cd into a directory you tagged before
CT_DIR=~/.ct       # where ct keeps its state (set before ct loads)

_CT_TASKS+=(       # fixed label and colour for your own tasks
    shop     "Shop;80;140;220;shop"
    staging  "Staging;220;160;40;staging"
)
```

With `CT_AUTO=1`, a new tab that opens in a tagged directory (or any directory below
it) is tagged right away. Your home directory is never auto-tagged.

## Integrations

ct publishes the current task for status bars, scripts and AI assistants.

| Where | What |
|---|---|
| `$CT_TASK`, `$CT_TASK_KEY` | in the tagged shell and everything started from it |
| `ct context` | `key=value` lines: task, key, dir, active, since, pid |
| `~/.ct/context` | the most recently tagged terminal |
| `~/.ct/sessions/<pid>` | one file per open tagged shell |
| `~/.ct/log` | one line per start and end: date, label, seconds, key, directory |

tmux status bar:

```tmux
set -g status-right '#(sed -n "s/^task=//p" ~/.ct/context 2>/dev/null)'
```

[Claude Code](https://docs.anthropic.com/en/docs/claude-code/hooks): add this
SessionStart hook to `~/.claude/settings.json` so each session knows which task its
terminal is on:

```json
{
  "hooks": {
    "SessionStart": [{ "hooks": [{
      "type": "command",
      "command": "[ -n \"$CT_TASK\" ] && echo \"Terminal task (ct): $CT_TASK in $PWD\" || true"
    }]}]
  }
}
```

## Troubleshooting

Start with `ct doctor`. It checks every piece and prints the command that fixes what
is missing.

**No watermark in iTerm2.** Either the prompt bar is waiting for an answer, or Pillow
is missing; [see above](#iterm2). Inside tmux, also turn on `allow-passthrough`.

**The title changes while a program runs.** Programs like `claude` or `vim` set their
own title; ct puts `◈ Task` back at the next prompt.

**bash or fish?** ct is zsh only: it relies on zsh's hooks.

**Does it slow the prompt?** The hook forks nothing unless the badge text changed
(about once a minute): 0.06 ms per prompt, measured over 500 prompts on an Apple M5.

## Update and uninstall

```bash
ct update                                                     # latest release
curl -fsSL https://raw.githubusercontent.com/Lang-Julian/ct/main/install.sh | bash -s -- --uninstall
```

Uninstall removes ct, its line in `~/.zshrc` (with a backup) and its iTerm2 allow
list entries. It keeps your history (`~/.ct/log`) and saved directories (`~/.ct/dirs`).

## How it works

```
ct.zsh          zsh: hooks, timer, badge, commands, completion
gen-icons.py    Python + Pillow: icon drawing, keyword matching, colours
ct.plugin.zsh   entry point for plugin managers
install.sh      install, update, uninstall
tests/          ./tests/run: zsh behaviour tests, installer tests, Python unit tests
```

- **No daemon.** Four zsh hooks do the work: `preexec` and `precmd` move the clock and
  refresh the badge, `chpwd` handles `CT_AUTO`, `zshexit` writes the end.
- **Visuals are escape sequences.** iTerm2's `1337` codes set the background image and
  badge; `6;1;bg` sets the tab colour. The title is a standard `OSC 0`.
- **Safe names.** Task names become `[a-z0-9_-]` before they touch a file name, and
  reach Python only as an argument, never inside code.
- **Tested.** CI runs every test on macOS and Ubuntu, plus the one-line install
  straight from GitHub.

## Contributing

Issues and pull requests are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md). Changes
are listed in [CHANGELOG.md](CHANGELOG.md).

## License

[MIT](LICENSE)
