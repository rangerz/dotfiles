# shellcheck shell=bash
# Sourced from ~/.zshenv (shell/install.sh), so every zsh gets it, including non-interactive ssh
# commands such as mosh-server, which exits without a UTF-8 locale. Keep it fast and silent.
# Many Linux installs have no en_US.UTF-8 (perl, apt etc. then warn); C.UTF-8 is built into glibc 2.35+
# $OSTYPE, not uname: this runs in every zsh, so skip the fork
if [[ "$OSTYPE" != linux* ]] || locale -a 2>/dev/null | grep -qixE 'en_US\.utf-?8'; then
    export LC_ALL=en_US.UTF-8
    export LANG=en_US.UTF-8
else
    export LC_ALL=C.UTF-8
    export LANG=C.UTF-8
fi
