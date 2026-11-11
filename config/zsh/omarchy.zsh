# zsh on archeus, after the shared dotfiles config (sourced by the shared
# zshrc from ~/.config/zsh/local.zsh, HM-linked here). Gives zsh what
# Omarchy's bash rc ($OMARCHY_PATH/default/bash/rc) gives bash, minus
# starship (Powerlevel10k is the prompt) and bash-only pieces (shopt,
# inputrc, bash-completion).

# Omarchy env: OMARCHY_PATH + PATH (env-bootstrap), BROWSER, BAT_THEME,
# MANPAGER, locale for non-login sessions, ~/.local/bin. Plain sh, so run it
# under sh emulation. EDITOR keeps the shared config's nvim (envs only sets
# it when unset).
emulate sh -c 'source /usr/share/omarchy/default/bash/envs'

# Omarchy's init, zsh flavour.
command -v mise >/dev/null && eval "$(mise activate zsh)"
command -v zoxide >/dev/null && eval "$(zoxide init zsh)"
[[ -r /usr/share/fzf/key-bindings.zsh ]] && source /usr/share/fzf/key-bindings.zsh
if command -v try >/dev/null; then
  try() {
    unset -f try
    eval "$(SHELL=/bin/zsh command try init ~/Work/tries)"
    try "$@"
  }
fi

# Omarchy's aliases and functions (eza ls, zoxide cd/zd, ff, tdl/tsl tmux
# layouts, ga/gd worktrees, ssh reconnect, ...) - plain shell that zsh runs
# as-is. Loaded after oh-my-zsh, so where both define a name Omarchy's wins,
# as it does in bash. One zsh trap: an existing alias expands inside a
# function definition, so `ga() {...}` is a parse error while oh-my-zsh's git
# plugin aliases `ga` (git add). Drop any alias shadowing a function a file
# is about to define, then source it.
__omarchy_source() {
  local name
  for name in ${(f)"$(sed -nE 's/^([A-Za-z0-9_.-]+)[[:space:]]*\(\).*/\1/p' "$1")"}; do
    unalias "$name" 2>/dev/null
  done
  source "$1"
}
__omarchy_source "$OMARCHY_PATH/default/bash/aliases"
for __omarchy_fn in "$OMARCHY_PATH"/default/bash/fns/*; do __omarchy_source "$__omarchy_fn"; done
unset -f __omarchy_source
unset __omarchy_fn

# `omarchy <tab>` completion is written for bash; zsh runs it through
# bashcompinit (compinit already ran inside oh-my-zsh).
autoload -U +X bashcompinit && bashcompinit
source "$OMARCHY_PATH/default/bash/completions"

# opencode: load MCP server secrets (this repo's .env, decrypted by
# build/decrypt-secrets.sh) into the session env, then launch. Replaces the
# shared config's alias, which points at the Mac's secrets file. `command`
# bypasses this function; the source is guarded for fresh clones.
unalias opencode 2>/dev/null
opencode() {
  local env_file="${${(%):-%x}:A:h:h:h}/.env"
  if [[ -f "$env_file" ]]; then
    set -a
    source "$env_file"
    set +a
  fi
  command opencode "$@"
}
