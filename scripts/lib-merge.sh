#!/usr/bin/env bash
# hindcode merge helpers. Idempotent, additive edits to existing config.
# Sourced by install.sh / uninstall.sh.

# hc_settings_merge_hooks <settings.json> <hooks-fragment.json>
# Merges the SessionStart + UserPromptSubmit hook entries from the fragment
# into the settings file WITHOUT dropping existing hooks. Idempotent: an entry
# is only appended if no existing command string already references the same
# hindsight script. Backs up to <settings>.hindcode.bak before writing.
hc_settings_merge_hooks() {
  local settings="$1" fragment="$2"
  command -v jq >/dev/null 2>&1 || { echo "hindcode: jq required for settings merge" >&2; return 1; }

  # Ensure the settings file exists and is valid JSON; start from {} if absent.
  if [ ! -f "$settings" ]; then
    echo '{}' > "$settings"
  fi
  if ! jq empty "$settings" >/dev/null 2>&1; then
    echo "hindcode: $settings is not valid JSON, refusing to edit" >&2
    return 1
  fi

  cp "$settings" "${settings}.hindcode.bak"

  # The merge runs entirely in jq. For each event in the fragment, append the
  # fragment's entries to settings.hooks[event], skipping any entry whose set of
  # command strings is already present (matched by the hindsight script names).
  local merged
  merged=$(jq -s '
    def cmds(entry): [entry.hooks[]?.command // empty];
    def has_hindsight(entry): any(cmds(entry)[]; test("hindsight-memory/(bootstrap|user-prompt-check)\\.sh"));
    def already(arr; entry):
      any(arr[]?; (cmds(.) | sort) == (cmds(entry) | sort));

    .[0] as $settings | .[1] as $frag |
    $settings
    | .hooks = (.hooks // {})
    | reduce ($frag | keys_unsorted[]) as $event (.;
        .hooks[$event] = (.hooks[$event] // [])
        | reduce ($frag[$event][]) as $entry (.;
            if (has_hindsight($entry) | not) then .
            elif already(.hooks[$event]; $entry) then .
            else .hooks[$event] += [$entry] end
          )
      )
  ' "$settings" "$fragment")

  if [ -z "$merged" ] || ! echo "$merged" | jq empty >/dev/null 2>&1; then
    echo "hindcode: merge produced invalid JSON, leaving $settings untouched (backup at ${settings}.hindcode.bak)" >&2
    return 1
  fi
  echo "$merged" > "$settings"
}

# hc_settings_remove_hooks <settings.json>
# Strips any hook entry that references a hindsight-memory script. Used by uninstall.
hc_settings_remove_hooks() {
  local settings="$1"
  [ -f "$settings" ] || return 0
  command -v jq >/dev/null 2>&1 || { echo "hindcode: jq required" >&2; return 1; }
  jq empty "$settings" >/dev/null 2>&1 || { echo "hindcode: $settings not valid JSON" >&2; return 1; }

  cp "$settings" "${settings}.hindcode.bak"
  local cleaned
  cleaned=$(jq '
    def cmds(entry): [entry.hooks[]?.command // empty];
    def is_hindsight(entry): any(cmds(entry)[]; test("hindsight-memory/(bootstrap|user-prompt-check)\\.sh"));
    if .hooks then
      .hooks |= with_entries(.value |= map(select(is_hindsight(.) | not)))
      | .hooks |= with_entries(select(.value | length > 0))
    else . end
  ' "$settings")
  echo "$cleaned" > "$settings"
}

# hc_append_marked <target-file> <snippet-file> <start-marker>
# Appends snippet to target only if start-marker is not already present.
# Creates target (with a shebang) if it does not exist.
hc_append_marked() {
  local target="$1" snippet="$2" marker="$3"
  if [ -f "$target" ] && grep -qF "$marker" "$target"; then
    return 0  # already present
  fi
  if [ ! -f "$target" ]; then
    printf '#!/bin/bash\n# Created by hindcode.\n\n' > "$target"
    chmod +x "$target"
  fi
  printf '\n' >> "$target"
  cat "$snippet" >> "$target"
}

# hc_remove_marked <target-file> <start-marker> <end-marker>
# Removes the block between start and end markers (inclusive). Used by uninstall.
hc_remove_marked() {
  local target="$1" start="$2" end="$3"
  [ -f "$target" ] || return 0
  grep -qF "$start" "$target" || return 0
  cp "$target" "${target}.hindcode.bak"
  awk -v s="$start" -v e="$end" '
    index($0, s) { skip=1 }
    skip { if (index($0, e)) skip=0; next }
    { print }
  ' "${target}.hindcode.bak" > "$target"
}
