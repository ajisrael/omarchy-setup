# zsh on archeus, before oh-my-zsh loads (sourced by the shared dotfiles
# zshrc from ~/.config/zsh/pre-omz.zsh, HM-linked here).
#
# oh-my-zsh, Powerlevel10k and the two plugins are distro packages here
# (oh-my-zsh-git + zsh-theme-powerlevel10k from the AUR, the plugins from
# extra - see build/omarchy-setup.sh), so pacman owns their code under
# /usr/share. oh-my-zsh only finds custom themes/plugins under $ZSH_CUSTOM,
# so that is a user dir of HM-managed symlinks into those packages (see
# home.nix), and its cache moves out of the read-only package tree.
export ZSH=/usr/share/oh-my-zsh
export ZSH_CUSTOM="${XDG_DATA_HOME:-$HOME/.local/share}/oh-my-zsh-custom"
export ZSH_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/oh-my-zsh"
[[ -d "$ZSH_CACHE_DIR/completions" ]] || mkdir -p "$ZSH_CACHE_DIR/completions"

# pacman updates oh-my-zsh; its own git-based self-updater can't (and
# mustn't) write into the package tree.
zstyle ':omz:update' mode disabled
