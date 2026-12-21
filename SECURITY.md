# Security

ct runs inside your shell, so security reports matter. Please report a vulnerability
privately through [GitHub's security advisories](https://github.com/Lang-Julian/ct/security/advisories/new),
not in a public issue.

What ct does, for review:

- It writes only to `~/.ct` (or `$CT_DIR`) and, with your consent, adds files from
  `~/.ct/icons` to iTerm2's `AlwaysAllowBackgroundImage` setting.
- Task names are reduced to `[a-z0-9_-]` before they become file names, and reach
  Python only as arguments.
- It makes no network requests, except `install.sh` and `ct update`. These download
  the release from GitHub and, if you agree, Pillow from PyPI.
