#!/usr/bin/env bash
set -euo pipefail

source_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
template_dir=${OPENCODE_DOCKER_TEMPLATE_DIR:-$config_home/dockercode/templates}
legacy_dir=$config_home/oc-docker/templates

install_default() {
  local source=$1 target=$2

  if [[ ! -e "$target" && ! -L "$target" ]]; then
    install -Dm 600 -- "$source" "$target"
  fi
}

mkdir -p -- "$template_dir/opencode/skills" "$template_dir/opencode/themes" "$template_dir/docker" "$template_dir/git"

for file in cli.json opencode.jsonc safe-opencode.json; do
  source="$source_dir/templates/opencode/$file"

  # Import an older template only when the new location is empty.
  if [[ -f "$template_dir/$file" ]]; then
    source="$template_dir/$file"
  elif [[ -f "$legacy_dir/$file" ]]; then
    source="$legacy_dir/$file"
  fi

  install_default "$source" "$template_dir/opencode/$file"
done

for file in Dockerfile .dockerignore; do
  source="$source_dir/templates/docker/$file"

  if [[ -f "$template_dir/$file" ]]; then
    source="$template_dir/$file"
  elif [[ -f "$legacy_dir/$file" ]]; then
    source="$legacy_dir/$file"
  fi

  install_default "$source" "$template_dir/docker/$file"
done

source="$source_dir/templates/git/.gitignore"
if [[ -f "$legacy_dir/git/.gitignore" ]]; then
  source="$legacy_dir/git/.gitignore"
fi
install_default "$source" "$template_dir/git/.gitignore"

# Migrate a previously installed launcher to the dockercode name.
if [[ ! -e "$HOME/.local/bin/dockercode" && -e "$HOME/.local/bin/oc-docker" ]]; then
  ln -s -- dockercode "$HOME/.local/bin/dockercode" 2>/dev/null \
    || cp -- "$HOME/.local/bin/oc-docker" "$HOME/.local/bin/dockercode"
fi

install -Dm 755 -- "$source_dir/dockercode" "$HOME/.local/bin/dockercode"

printf 'Installed launcher: %s\n' "$HOME/.local/bin/dockercode"
printf 'Project templates: %s\n' "$template_dir"
