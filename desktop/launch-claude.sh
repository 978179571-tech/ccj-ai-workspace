#!/bin/sh
set -eu
export HOME=/config
export PATH="$HOME/.local/bin:$PATH"
cd /workspace

if [ ! -x "$HOME/.local/bin/claude" ]; then
    printf '%s\n' 'Installing the official Claude Code client...'
    if ! /usr/local/bin/ccj-install-claude; then
        printf '%s\n' 'Installation failed. Check your network and try again.'
        printf '%s' 'Press Enter to close.'
        read -r answer
        exit 1
    fi
fi

exec "$HOME/.local/bin/claude" "$@"
