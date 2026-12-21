# ct: context tag

**Tag terminals, not tabs.**

You have eight terminals open. You switch to one. Which project was this again?

```
ct deploy
```

The terminal gets a watermark of the task, a matching tab colour, a badge with
directory and active time, and the title `◈ Deploy`. All of it stays while you
scroll, run commands and `cd` around.

![Generated watermarks for deploy, api, frontend, security, fix-login, db-migration, docker-setup and perf-audit](screenshots/icons.png)

<sub>Watermarks as ct draws them, shown here at 2.4× their real opacity. In the
terminal they sit faintly behind your text, right of centre.</sub>

## Install

```bash
git clone https://github.com/Lang-Julian/ct.git
cd ct && ./install.sh
```

Needs zsh. Background images also need Python 3 with
[Pillow](https://pypi.org/project/Pillow/) (`python3 -m pip install --user Pillow`);
without it the badge, tab colour, title and timer still work.

Running `./install.sh` again upgrades in place. `./install.sh --uninstall` removes ct
and keeps your history.

## Use

```bash
ct deploy            # tag this terminal and remember this directory
ct                   # task, git branch, directory, active time
ct go deploy         # cd back to the directory tagged "deploy" and tag again
ct ps                # every tagged terminal that is open right now
ct report            # active time per task this week (today, month, all, or N days)
ct log               # starts and ends
ct clear             # remove the tag
ct help              # everything
```

`cw <name>` is a short form of `ct go <name>`. If your shell already has a `cw`
function, ct leaves it alone.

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

Active time counts what you actually spend in the terminal:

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

## Icons

Any name works. The first time you use a name, ct draws an icon for it and keeps
it in `~/.ct/icons/`.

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
`data` (orange) and `docs` (purple).

After an upgrade, `ct icons refresh` redraws icons an older ct made. Pictures you
placed in `~/.ct/icons/` yourself are left alone.

## Terminal support

| Terminal | Watermark | Badge | Tab colour | Title | Time, log, report, ps |
|---|---|---|---|---|---|
| iTerm2 | ✓ | ✓ | ✓ | ✓ | ✓ |
| tmux inside iTerm2 | ✓ ¹ | ✓ ¹ | ✓ ¹ | ✓ | ✓ |
| WezTerm | ? ² | ? ² | ? ² | ✓ | ✓ |
| Terminal.app, Kitty, Alacritty, Ghostty | | | | ✓ | ✓ |

¹ needs `set -g allow-passthrough on` in `~/.tmux.conf` (tmux 3.3 or newer).
² ct sends WezTerm the iTerm2 codes, but this is untested: WezTerm may ignore them.

Other terminals show a one-time text banner instead of the watermark.

**iTerm2 asks before showing a watermark.** Because a program is setting the
background image, iTerm2 shows a bar: *Set background image to "…/deploy.png"?*
Click **Yes**. The bar's **More Actions** menu has further choices. Until you answer,
the badge, tab colour and title work, but the watermark does not appear.

## Configuration

Settings go in the environment or in `~/.ct/config.zsh`:

```zsh
CT_IDLE=300        # treat 5 idle minutes at the prompt as away (default 600)
CT_AUTO=1          # tag automatically when you cd into a directory you tagged before

_CT_TASKS+=(       # fixed label and colour for your own tasks
    shop     "Shop;80;140;220;shop"
    staging  "Staging;220;160;40;staging"
)
```

With `CT_AUTO=1`, a new tab that opens in a tagged directory (or any directory
below it) is tagged right away. Your home directory is never auto-tagged.

To make the watermark stronger or fainter in iTerm2: **Settings → Profiles → Window →
Background Image → Blending**.

## Integrations

ct publishes the current task for other tools: status bars, scripts, AI assistants.

| Where | What |
|---|---|
| `$CT_TASK`, `$CT_TASK_KEY` | in the tagged shell and everything started from it |
| `ct context` | `key=value` lines: task, key, dir, active, since, pid |
| `~/.ct/context` | the most recently tagged terminal |
| `~/.ct/sessions/<pid>` | one file per open tagged shell |
| `~/.ct/log` | `date\|start\|end`, label, seconds, key, directory |

tmux status bar:

```tmux
set -g status-right '#(sed -n "s/^task=//p" ~/.ct/context 2>/dev/null)'
```

Claude Code, so a session knows which task its terminal is on (a
[SessionStart hook](https://docs.anthropic.com/en/docs/claude-code/hooks) in
`~/.claude/settings.json`):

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

## How it works

```
ct.zsh        zsh: hooks, timer, badge, commands, completion
gen-icons.py  Python + Pillow: icon drawing, keyword matching, colours
install.sh    install, upgrade, uninstall
tests/        ./tests/run (zsh behaviour tests + Python unit tests; CI on macOS and Linux)
```

- **No daemon.** Four zsh hooks do the work: `preexec` and `precmd` move the clock and
  refresh the badge, `chpwd` handles `CT_AUTO`, `zshexit` writes the end.
- **Cheap prompts.** The prompt hook forks nothing unless the badge text changed (about
  once a minute): 0.06 ms per prompt, down from 2.4 ms in v1 (measured on an Apple M5,
  500 prompts).
- **Visuals are escape sequences.** iTerm2's `1337` codes set the background image and
  badge; `6;1;bg` sets the tab colour. Everything else is a plain title.
- **Safe names.** Task names become `[a-z0-9_-]` before they touch a file name, and
  reach Python only as an argument, never inside code.

## Uninstall

```bash
./install.sh --uninstall
```

## License

MIT
