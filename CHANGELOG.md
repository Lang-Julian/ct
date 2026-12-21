# Changelog

All notable changes to ct. Versions follow [Semantic Versioning](https://semver.org).

## [2.1.0] — 2026-12-21

### Added
- One-line install: `curl -fsSL https://raw.githubusercontent.com/Lang-Julian/ct/main/install.sh | bash`.
  It downloads the latest release (`CT_REF` pins a version), and its questions also work
  when the script arrives through a pipe.
- Pillow in a private venv (`~/.ct/venv`) when the system `python3` has none, offered by
  the installer, so nothing is installed into the system or Homebrew Python.
- `ct iterm allow` / `ct iterm forget`: ct adds the icons it draws (only files in
  `~/.ct/icons`) to iTerm2's `AlwaysAllowBackgroundImage` list, so iTerm2 stops asking
  once per new task. The installer offers it; `forget` removes exactly ct's entries.
- `ct doctor`: checks zsh, hooks, storage, terminal, tmux pass-through, Python, Pillow,
  iTerm2 and `cw`, and prints the command that fixes each problem.
- `ct update`: installs the latest release over the current one.
- Plugin manager support (`ct.plugin.zsh`): oh-my-zsh, antidote, zinit and others.
- Installer options `--yes`, `--no-images`, `--iterm-allow`, `--no-iterm`, `--update`,
  `--help`; `CT_DIR` and `CT_REPO` for custom locations and forks.
- Tests for the installer (checkout, pipe, update, custom `CT_DIR`, uninstall) and a CI
  job that runs the real one-line install from GitHub on macOS and Ubuntu.

### Changed
- `ct list` shows one row per drawing with aliases after the main key.
- `ct log` aligns its columns; usage messages match the rest of the output.
- Uninstall also removes ct's iTerm2 allow list entries and the Pillow venv.

## [2.0.0] — 2026-12-21

### Added
- `ct ps`: every tagged terminal that is open, with active time and state.
- `ct report [today|week|month|all|N]`: active time per task.
- `ct go <name>`; `cw` stays as a short form and is only defined when no other `cw` exists.
- `CT_AUTO=1`: tag on `cd` into a saved directory, and in new shells that start there.
- `exec zsh` keeps the tag; tmux pass-through; `ct icons refresh`.
- `./tests/run` and CI on macOS and Ubuntu.

### Changed
- Active time counts the time a command runs (`claude`, `vim`, a test run). Prompts
  left alone longer than `CT_IDLE` are still skipped.
- Tagging the same task again keeps the clock instead of resetting it.
- Log lines carry seconds, key and directory. Lines from 1.x still parse.
- Icons: bold drawing and label, the same stroke weight everywhere, placed right of centre.
- Short keywords no longer match inside words ("mothership" drew a rocket).
- The prompt hook forks only when the badge text changes: 0.06 ms per prompt, was 2.4 ms.

### Fixed
- The end of a task was only logged when switching tasks in the same shell; closing a
  terminal now logs it, and crashed shells are recovered.
- Log dates ended in a stray `}`.
- Durations like `35s` from 1.x logs were read as 5 seconds.

## [1.1.0] — 2026-05-31
- `cw <name>` jumps to the directory a task was tagged in.

## [1.0.0] — 2026-03-03
- First release: watermark, badge, tab colour and title for iTerm2, generated icons,
  focus timer, history log.

[2.1.0]: https://github.com/Lang-Julian/ct/compare/v2.0.0...v2.1.0
[2.0.0]: https://github.com/Lang-Julian/ct/releases/tag/v2.0.0
