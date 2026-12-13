# Interactive login shells (SSH, `bash -l`) read this instead of ~/.bashrc.
case $- in *i*)
    if [ -n "$BASH_VERSION" ] && [ -f "$HOME/.bashrc" ]; then
        . "$HOME/.bashrc"
    fi
esac
