# Powerlevel10k config on archeus (HM-linked to ~/.p10k.zsh): the user's
# shared p10k.zsh from the vendored dotfiles, then overrides so every colour
# is one of the 16 ANSI colours - those come from the terminal palette that
# `omarchy theme set` rewrites, so the prompt follows the theme. The shared
# file's fixed xterm-256 greys (232-255) would not.
source "${${(%):-%x}:A:h:h:h}/vendor/dotfiles/home/p10k.zsh"

typeset -g POWERLEVEL9K_MULTILINE_FIRST_PROMPT_GAP_FOREGROUND=8   # was 244
typeset -g POWERLEVEL9K_OS_ICON_FOREGROUND=0                      # was 232
typeset -g POWERLEVEL9K_DIR_FOREGROUND=15                         # was 254
typeset -g POWERLEVEL9K_DIR_SHORTENED_FOREGROUND=7                # was 250
typeset -g POWERLEVEL9K_DIR_ANCHOR_FOREGROUND=15                  # was 255
typeset -g POWERLEVEL9K_TIMEWARRIOR_FOREGROUND=15                 # was 255
typeset -g POWERLEVEL9K_GO_VERSION_FOREGROUND=15                  # was 255
typeset -g POWERLEVEL9K_RVM_BACKGROUND=8                          # was 240

(( ! $+functions[p10k] )) || p10k reload
