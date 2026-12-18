export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="robbyrussell"

plugins=(git zsh-autosuggestions)

source $ZSH/oh-my-zsh.sh

export EDITOR=nvim VISUAL=nvim

eval "$(starship init zsh)"
eval "$(zoxide init zsh)"

claude-ds() { ~/script/misc/claude-ds.sh "$@"; }
claude-glm() { ~/script/misc/claude-glm.sh "$@"; }
