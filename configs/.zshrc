export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="robbyrussell"

plugins=(git zsh-autosuggestions)

source $ZSH/oh-my-zsh.sh

eval "$(starship init zsh)"
eval "$(zoxide init zsh)"

# Claude Code on another provider; set up in Settings → Agent.
claude-ds() { ~/script/misc/claude-ds.sh "$@"; }
claude-glm() { ~/script/misc/claude-glm.sh "$@"; }
