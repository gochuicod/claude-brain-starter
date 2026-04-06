#!/usr/bin/env bash
# session-start.sh — Claude Code SessionStart hook
# Auto-loads Obsidian vault context at the start of every Claude Code session.
#
# Configured by the installer. Paths are set via environment variables
# so this script works without modification on any machine.
#
# Required env vars (set in ~/.brain-config):
#   BRAIN_VAULT_DIR    — path to the Claude Memory folder in your Obsidian vault
#   BRAIN_INDEX_FILE   — path to Claude Memory Index.md

set -u

# Load config (written by installer)
CONFIG_FILE="${HOME}/.brain-config"
if [[ -f "$CONFIG_FILE" ]]; then
  # shellcheck source=/dev/null
  source "$CONFIG_FILE"
fi

VAULT_DIR="${BRAIN_VAULT_DIR:-}"
INDEX_FILE="${BRAIN_INDEX_FILE:-}"

if [[ -z "$VAULT_DIR" || ! -d "$VAULT_DIR" ]]; then
  echo "[brain] Vault directory not found. Check ~/.brain-config (BRAIN_VAULT_DIR)"
  exit 0
fi

if [[ ! -f "$INDEX_FILE" ]]; then
  echo "[brain] Claude Memory Index not found: ${INDEX_FILE}"
  exit 0
fi

# ── Project Detection (CWD -> project name) ──────────────────────────────
# Add your own projects here. The pattern matches against the lowercased CWD.
# Format:  *pattern*)  detected_project="ProjectName" ;;
detected_project=""
cwd_lower=$(echo "$PWD" | tr '[:upper:]' '[:lower:]')
case "$cwd_lower" in
  # ↓ Add your projects — duplicate/edit these lines
  *my-app*)         detected_project="MyApp" ;;
  *my-other-app*)   detected_project="MyOtherApp" ;;
  # Keep this catch-all last:
  *) detected_project="" ;;
esac

# ── Branch A: Project matched ─────────────────────────────────────────────
if [[ -n "$detected_project" ]] && [[ -f "${VAULT_DIR}/${detected_project}.md" ]]; then
  last_edit=""
  if command -v git >/dev/null 2>&1; then
    last_edit=$(cd "$VAULT_DIR" 2>/dev/null && git log -1 --format=%cs -- "${detected_project}.md" 2>/dev/null)
  fi
  echo "=== Project: ${detected_project} (CWD-matched) ==="
  if [[ -n "$last_edit" ]]; then
    echo "Vault file last updated: ${last_edit}"
  fi
  echo "Call mcp__brain-memory__get_project_memory(name=\"${detected_project}\") for full context."
  echo ""
else
  # ── Branch B: No project match — show Active Context from Index ──────────
  active_context=$(awk '/^## Active Context/{found=1; next} found && /^## /{exit} found{print}' "$INDEX_FILE")
  if [[ -n "$active_context" ]]; then
    echo "=== Active Context (no project matched CWD; from Obsidian) ==="
    echo "$active_context"
    echo ""
  fi
fi

# ── Vault Staleness Check ─────────────────────────────────────────────────
SKIP_FILES=("Claude Memory Index.md" "Memory Health.md" "User Profile.md")
[[ -n "$detected_project" ]] && SKIP_FILES+=("${detected_project}.md")

stale_files=()
today_sec=$(python3 -c "import time; print(int(time.time()))" 2>/dev/null)

if [[ -n "$today_sec" ]]; then
  while IFS= read -r md_file; do
    filename=$(basename "$md_file")
    skip=false
    for sf in "${SKIP_FILES[@]}"; do
      [[ "$filename" == "$sf" ]] && skip=true && break
    done
    [[ "$skip" == "true" ]] && continue

    updated=$(head -10 "$md_file" 2>/dev/null | grep -m1 '^updated:' | sed 's/updated: *//' | tr -d '\r ')
    [[ -z "$updated" ]] && continue

    file_sec=$(python3 -c "
import time, datetime
try:
    d = datetime.datetime.strptime('${updated}', '%Y-%m-%d')
    print(int(time.mktime(d.timetuple())))
except:
    pass
" 2>/dev/null)
    [[ -z "$file_sec" ]] && continue

    days_old=$(( (today_sec - file_sec) / 86400 ))
    if [[ $days_old -gt 14 ]]; then
      stale_files+=("$filename (${days_old}d old)")
    fi
  done < <(find "$VAULT_DIR" -maxdepth 1 -name "*.md" 2>/dev/null)
fi

if [[ ${#stale_files[@]} -gt 0 ]]; then
  echo "=== Vault Staleness Warning ==="
  echo "Project files not updated in >14 days — update during /handoff if touched:"
  for f in "${stale_files[@]}"; do
    echo "  - $f"
  done
  echo ""
fi

# ── Semantic Cache Announcement ───────────────────────────────────────────
CACHE_DIR="${VAULT_DIR}/Cache"
if [[ -d "$CACHE_DIR" ]]; then
  pat_count=$(find "$CACHE_DIR/Patterns" -name "*.md" 2>/dev/null | wc -l | tr -d " ")
  res_count=$(find "$CACHE_DIR/Research" -name "*.md" 2>/dev/null | wc -l | tr -d " ")
  if [[ "$pat_count" -gt 0 || "$res_count" -gt 0 ]]; then
    echo "[Semantic cache: ${pat_count} patterns / ${res_count} research entries available.]"
    echo "[Use mcp__smart-connections__lookup or mcp__brain-memory__retrieve_cache to access.]"
  fi
fi
