#!/bin/sh
set -eu

if [ "$(id -u)" -eq 0 ]; then
    printf '%s\n' 'Run this installer as the workspace user.' >&2
    exit 1
fi

export HOME=/config
export PATH="$HOME/.local/bin:$PATH"

if [ -x "$HOME/.local/bin/claude" ]; then
    "$HOME/.local/bin/claude" --version
    exit 0
fi

installer=$(mktemp)
trap 'rm -f "$installer"' EXIT HUP INT TERM
curl --fail --silent --show-error --location --retry 2 \
    https://claude.ai/install.sh -o "$installer"
bash "$installer" stable
"$HOME/.local/bin/claude" --version
