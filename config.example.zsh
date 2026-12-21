# ct config. Copy to ~/.ct/config.zsh; it is read every time ct loads.

# CT_IDLE=600      # seconds at an untouched prompt before it counts as away
# CT_AUTO=1        # tag automatically when you cd into a directory you tagged before
# CT_ITERM_ALLOW=1 # let iTerm2 show ct's own icons without asking (set by: ct iterm allow)

# Your own tasks with a fixed label and colour.
# Format: key  "Label;R;G;B;icon"   (icon = ~/.ct/icons/<icon>.png, drawn on first use;
# put your own PNG there to use a picture instead)
_CT_TASKS+=(
    # shop     "Shop;80;140;220;shop"
    # staging  "Staging;220;160;40;staging"
)
