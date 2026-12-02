#!/usr/bin/env bash
set -euo pipefail

source_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
template_dir=${OPENCODE_DOCKER_TEMPLATE_DIR:-$config_home/oc-docker/templates}

install_default() {
  local source=$1 target=$2

  if [[ ! -e "$target" && ! -L "$target" ]]; then
    install -m 600 -- "$source" "$target"
  fi
}

mkdir -p -- "$template_dir/opencode/skills" "$template_dir/opencode/themes" "$template_dir/docker" "$template_dir/git"

for file in cli.json opencode.jsonc; do
  source="$source_dir/templates/opencode/$file"

  # Import an older template only when the new location is empty.
  if [[ -f "$template_dir/$file" ]]; then
    source="$template_dir/$file"
  fi

  install_default "$source" "$template_dir/opencode/$file"
done

for file in Dockerfile .dockerignore; do
  source="$source_dir/templates/docker/$file"

  if [[ -f "$template_dir/$file" ]]; then
    source="$template_dir/$file"
  fi

  install_default "$source" "$template_dir/docker/$file"
done

install_default "$source_dir/templates/git/.gitignore" "$template_dir/git/.gitignore"

install -Dm 755 -- "$source_dir/oc-docker" "$HOME/.local/bin/oc-docker"

printf 'Installed launcher: %s\n' "$HOME/.local/bin/oc-docker"
printf 'Project templates: %s\n' "$template_dir"
