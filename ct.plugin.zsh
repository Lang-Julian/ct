# ct as a zsh plugin (oh-my-zsh, antidote, zinit, zplug, sheldon, …).
# Loads ct.zsh from this checkout; data stays in ~/.ct (or $CT_DIR).
source "${${(%):-%x}:A:h}/ct.zsh"
