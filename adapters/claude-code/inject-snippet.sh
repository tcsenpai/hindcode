# hindcode:start
# --- hindsight-memory activation reinforcement ---
# If bootstrap.sh wrote a pending marker, inject a directive so the skill
# fires reliably on the model's first turn. Does NOT delete the marker --
# that's user-prompt-check.sh's job (fallback for if this still misses).
HM_REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)"
if [ -n "$HM_REPO_ROOT" ]; then
    HM_ENCODED="$(echo "$HM_REPO_ROOT" | sed 's|/|-|g')"
    HM_MARKER="/tmp/.claude-hm-pending${HM_ENCODED}"
    if [ -f "$HM_MARKER" ]; then
        echo "=== hindsight-memory activation (from $HM_MARKER) ==="
        cat "$HM_MARKER"
        echo ""
        echo "ACTION REQUIRED: invoke the hindsight-memory skill at the start of your first turn. Run the bootstrap flow (verify banks exist, recall on first task)."
    fi
fi
# hindcode:end
