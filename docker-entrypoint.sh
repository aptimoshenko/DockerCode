#!/bin/sh
set -eu
umask 077

# Safe mode: the launcher runs us as an unprivileged user (1001:1001) and
# mounts a read-only system config at /etc/opencode/opencode.json. Give the
# agent its own HOME layout, bridge the model server over the mounted unix
# socket, and exec opencode directly (no root-owned defaults to install).
if [ ! -e /usr/local/bin/node ] && [ -f /etc/opencode/opencode.json ]; then
    mkdir -p "$HOME/.config" "$HOME/.local/share" "$HOME/.cache"
    if [ -S /run/lemonade.sock ]; then
        socat UNIX-CONNECT:/run/lemonade.sock \
            TCP-LISTEN:13305,bind=127.0.0.1,fork,reuseaddr &
    fi
    exec "$@"
fi

defaults=/opt/opencode-defaults
config_dir="$XDG_CONFIG_HOME/opencode"

if [ -f "$defaults/cli.json" ]; then
    install -m 600 -- "$defaults/cli.json" "$config_dir/cli.json"
fi

if [ -d "$defaults/themes" ]; then
  mkdir -p -- "$config_dir/themes"
  cp -R -- "$defaults/themes/." "$config_dir/themes/"
fi

exec "$@"
