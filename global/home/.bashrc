# Tool locations are session variables (global/xdg.nix). Bash presets
# HISTFILE to ~/.bash_history before reading this file, so assign it outright.
export HISTFILE="${XDG_STATE_HOME:-$HOME/.local/state}/bash/history"

mkdir -p \
    "${XDG_STATE_HOME:-$HOME/.local/state}"/{bash,less,node} \
    "${XDG_CONFIG_HOME:-$HOME/.config}/npm/config"

if [ -f "$HOME/.config/theme/palette.sh" ]; then
    . "$HOME/.config/theme/palette.sh"
fi

if [ -f "$HOME/.config/theme/man.sh" ]; then
    . "$HOME/.config/theme/man.sh"
fi

# Magenta is the theme's accent in kitty's palette, so the prompt follows
# theme switches in open shells too.
export PS1="\n\[\033[35m\][\u@\h:\w]\\$\[\033[0m\] "

alias publicip="dig +short myip.opendns.com @resolver1.opendns.com"

EZA_BASE="--icons --git --group-directories-first"
alias ls="eza $EZA_BASE"
alias l="eza -la $EZA_BASE"
alias ll="eza -l $EZA_BASE --time-style=relative"
alias la="eza -a $EZA_BASE"
alias lt="eza -la --icons --git --time-style=relative --sort modified"
alias ltr="eza -la --icons --git --time-style=relative --sort modified --reverse"
alias tree="eza --tree $EZA_BASE"
# Completion registers by typed name, not alias target, so rebind eza's spec.
if declare -F _comp_load >/dev/null; then
    _comp_load eza 2>/dev/null
    complete -o filenames -o bashdefault -F _eza tree ls l ll la lt ltr
fi

rm() {
    rmtrash "$@"
}

# Runs a command on the NVIDIA GPU. Hybrid hosts have nvidia-offload, which
# also lifts the offloadOnly restrictions (EGL and Vulkan limited to the iGPU).
gpu () {
    if command -v nvidia-offload >/dev/null; then
        nvidia-offload "$@"
    else
        __NV_PRIME_RENDER_OFFLOAD=1 \
        __GLX_VENDOR_LIBRARY_NAME=nvidia \
        "$@"
    fi
}

eval "$(direnv hook bash)"

# direnv's hook with two changes. A no-op SIGINT trap keeps the shell alive on
# Ctrl-C, so it applies direnv's partial diff and stops retrying the load at
# every prompt (docs/debt.md). Load output, nix included, prints in the
# theme's muted color mixed 55/45 into its background, a dimmer muted that
# follows theme switches. NO_COLOR swaps nix's colored progress bar for plain
# lines.
_direnv_hook() {
    local previous_exit_status=$? previous_sigint_trap vars gray=$'\e[90m' rgb= m b i
    [ -f "$HOME/.config/theme/palette.sh" ] && . "$HOME/.config/theme/palette.sh"
    if [[ $THEME_FG_MUTED == \#?????? && $THEME_BG == \#?????? ]]; then
        m=${THEME_FG_MUTED#\#} b=${THEME_BG#\#}
        for i in 0 2 4; do rgb+=";$(( (0x${m:i:2} * 55 + 0x${b:i:2} * 45) / 100 ))"; done
        gray=$'\e[38;2'"${rgb}m"
    fi
    previous_sigint_trap="$(trap -p SIGINT)"
    trap -- : SIGINT
    printf '%s' "$gray" >&2
    vars="$(NO_COLOR=1 DIRENV_LOG_FORMAT="${gray}direnv: %s" direnv export bash)"
    printf '\e[0m' >&2
    trap -- '' SIGINT
    eval "$vars"
    eval "${previous_sigint_trap:-trap - SIGINT}"
    return $previous_exit_status
}
