export EDITOR=nvim

# Load secrets right up front
if [ -f ~/.dotfiles/.zsh_secrets ]; then
  source ~/.dotfiles/.zsh_secrets
fi

# source aliases
if [ -f ~/.dotfiles/.zsh_alias ]; then
  source ~/.dotfiles/.zsh_alias
fi

# fnm manages node. ~/.zshrc may only set up brew after sourcing this file, so look for fnm there too
if ! command -v fnm >/dev/null; then
  for fnm_dir in /opt/homebrew/bin /home/linuxbrew/.linuxbrew/bin ~/.local/share/fnm; do
    [ -x "$fnm_dir/fnm" ] && export PATH="$PATH:$fnm_dir" && break
  done
  unset fnm_dir
fi

# Switch node to the nearest .nvmrc or .node-version on shell start and every cd; back to default when leaving one
if command -v fnm >/dev/null; then
  eval "$(fnm env --use-on-cd --version-file-strategy=recursive --shell zsh)"
fi

# go stuff
export PATH=$PATH:/usr/local/go/bin

if [[ "$(uname)" == "Darwin" ]]; then
  # LibPQ was not happy
  export PATH="/opt/homebrew/opt/libpq/bin:$PATH"
else
  # macOS sets this prompt in /etc/zshrc; Linux (and WSL) falls back to zsh's bare "%m%# "
  PROMPT='%n@%m %1~ %# '
fi

# this was needed for claude? 
export PATH="$HOME/.local/bin:$PATH"
