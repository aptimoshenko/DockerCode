#!/bin/sh
set -eu
umask 077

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
