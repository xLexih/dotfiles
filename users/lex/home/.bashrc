if [[ -n $SSH_CLIENT || -n $SSH_TTY || -n $SSH_CONNECTION ]]; then
  PS1_DEFAULT='\[\033[90m\][\[\033[95m\]\u@\h\[\033[90m\]:\[\033[35m\]\w\[\033[90m\]]\[\033[95m\]\$\[\033[0m\] '
else
  PS1_DEFAULT='\[\033[90m\][\[\033[35m\]\u\[\033[90m\]:\[\033[32m\]\w\[\033[90m\]]\[\033[95m\]\$\[\033[0m\] '
fi

# direnv exports PS1CUSTOM but filters PS1.
_ps1_sync() {
  PS1="${PS1CUSTOM:-$PS1_DEFAULT}"
}
_ps1_sync
PROMPT_COMMAND="${PROMPT_COMMAND:+$PROMPT_COMMAND; }_ps1_sync"

source "{{pkgs.bash-preexec}}/share/bash/bash-preexec.sh"
eval "$(atuin init bash --disable-up-arrow)"
alias history="atuin history list"
alias kilo="kilocode"
