# Per-workspace preferences owned by the plugin. Never source project files.
copilot_settings() {
  if command -v shasum >/dev/null 2>&1; then
    key=$(printf '%s' "$1" | shasum -a 256)
  else
    key=$(printf '%s' "$1" | sha256sum)
  fi
  printf '%s/morphix/copilot/%s' "${XDG_CONFIG_HOME:-$HOME/.config}" "${key%% *}"
}
