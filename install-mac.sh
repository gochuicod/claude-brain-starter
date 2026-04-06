#!/usr/bin/env bash
# ============================================================
# Claude Brain Starter — Mac Installer
# ============================================================
# Sets up the Claude Code + Obsidian memory system:
#   1. Validates prerequisites
#   2. Collects configuration from you
#   3. Creates the Obsidian vault structure
#   4. Installs the brain-memory MCP server
#   5. Registers MCP servers in Claude Code
#   6. Installs skills (/context, /handoff)
#   7. Configures SessionStart + Stop hooks
#   8. Creates ~/.brain-config
# ============================================================

set -euo pipefail

RED='\033[0;31m'; YELLOW='\033[1;33m'; GREEN='\033[0;32m'; CYAN='\033[0;36m'; NC='\033[0m'
info()    { echo -e "${CYAN}[info]${NC} $*"; }
success() { echo -e "${GREEN}[ok]${NC}   $*"; }
warn()    { echo -e "${YELLOW}[warn]${NC} $*"; }
error()   { echo -e "${RED}[error]${NC} $*"; exit 1; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Claude Brain Starter — Mac Installer"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# ── Step 1: Prerequisites ─────────────────────────────────────────────────

info "Checking prerequisites..."

# Node.js
if ! command -v node >/dev/null 2>&1; then
  error "Node.js not found. Install it from https://nodejs.org (v18+ required) or: brew install node"
fi
NODE_VER=$(node --version | sed 's/v//' | cut -d. -f1)
if [[ "$NODE_VER" -lt 18 ]]; then
  error "Node.js v18+ required (found v${NODE_VER}). Upgrade at https://nodejs.org"
fi
success "Node.js $(node --version)"

# Python3
if ! command -v python3 >/dev/null 2>&1; then
  warn "python3 not found — staleness checks will be skipped in session-start hook"
fi

# git
if ! command -v git >/dev/null 2>&1; then
  error "git not found. Install: xcode-select --install"
fi
success "git $(git --version | awk '{print $3}')"

# Claude Code
if ! command -v claude >/dev/null 2>&1; then
  info "Claude Code not found — installing..."
  npm install -g @anthropic-ai/claude-code
  success "Claude Code installed"
else
  success "Claude Code $(claude --version 2>/dev/null | head -1)"
fi

# ── Step 2: Configuration ─────────────────────────────────────────────────

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Configuration"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "Answer the questions below. Press Enter to accept defaults."
echo ""

# Vault parent directory
DEFAULT_VAULT_PARENT="${HOME}/Documents"
read -rp "Where should the Obsidian vault be created? [${DEFAULT_VAULT_PARENT}]: " VAULT_PARENT
VAULT_PARENT="${VAULT_PARENT:-$DEFAULT_VAULT_PARENT}"
VAULT_PARENT="${VAULT_PARENT/#\~/$HOME}"

# Vault name
DEFAULT_VAULT_NAME="2nd Brain"
read -rp "Vault name? [${DEFAULT_VAULT_NAME}]: " VAULT_NAME
VAULT_NAME="${VAULT_NAME:-$DEFAULT_VAULT_NAME}"

# Memory subfolder name (usually the GitHub username or display name)
DEFAULT_USERNAME="$(whoami)"
read -rp "Your name / GitHub username (used for the memory subfolder): [${DEFAULT_USERNAME}]: " USERNAME
USERNAME="${USERNAME:-$DEFAULT_USERNAME}"

# Obsidian Local REST API key
echo ""
echo "The Obsidian MCP server requires the 'Local REST API' plugin."
echo "After installing Obsidian and enabling the plugin, copy the API key here."
echo "(You can leave this blank now and run: claude mcp add obsidian ... later)"
read -rp "Obsidian Local REST API key (or blank to skip): " OBSIDIAN_API_KEY

# GitHub repo for vault backup
echo ""
read -rp "GitHub repo for vault backup (e.g. myuser/my-brain, or blank to skip): " GITHUB_REPO

echo ""

# ── Computed paths ────────────────────────────────────────────────────────
VAULT_PATH="${VAULT_PARENT}/${VAULT_NAME}"
MEMORY_DIR="${VAULT_PATH}/${USERNAME}/Claude Memory"
INDEX_FILE="${MEMORY_DIR}/Claude Memory Index.md"
MCP_SERVER_DIR="${HOME}/.claude/mcp-servers/brain-memory"
HOOKS_DIR="${HOME}/.claude/hooks"
SKILLS_DIR="${HOME}/.claude/skills"
RULES_DIR="${HOME}/.claude/rules"
CONFIG_FILE="${HOME}/.brain-config"
SETTINGS_FILE="${HOME}/.claude/settings.json"

info "Vault path: ${VAULT_PATH}"
info "Memory dir: ${MEMORY_DIR}"
info "MCP server: ${MCP_SERVER_DIR}"
echo ""

# ── Step 3: Vault Structure ───────────────────────────────────────────────

info "Creating Obsidian vault structure..."
mkdir -p "${MEMORY_DIR}/Cache/Patterns"
mkdir -p "${MEMORY_DIR}/Cache/Research"

# Claude Memory Index (only create if it doesn't exist)
if [[ ! -f "$INDEX_FILE" ]]; then
  TODAY=$(date +%Y-%m-%d)
  sed "s/YYYY-MM-DD/$TODAY/g" "${SCRIPT_DIR}/templates/claude-memory-index.md" > "$INDEX_FILE"
  success "Created: Claude Memory Index.md"
else
  warn "Skipped (already exists): Claude Memory Index.md"
fi

# Also create the main Obsidian vault .obsidian folder so it's recognized
mkdir -p "${VAULT_PATH}/.obsidian"
success "Vault structure ready at: ${VAULT_PATH}"

# ── Step 4: brain-memory MCP Server ──────────────────────────────────────

info "Installing brain-memory MCP server..."
mkdir -p "$MCP_SERVER_DIR"
cp -r "${SCRIPT_DIR}/mcp-servers/brain-memory/." "$MCP_SERVER_DIR/"
cd "$MCP_SERVER_DIR" && npm install --silent
success "brain-memory MCP server installed at: ${MCP_SERVER_DIR}"

# ── Step 5: Claude Code MCP Registration ─────────────────────────────────

info "Registering MCP servers with Claude Code..."

# obsidian-mcp-server (requires Local REST API plugin in Obsidian)
if [[ -n "$OBSIDIAN_API_KEY" ]]; then
  claude mcp add obsidian \
    -e OBSIDIAN_API_KEY="${OBSIDIAN_API_KEY}" \
    -e OBSIDIAN_BASE_URL="https://127.0.0.1:27124" \
    -s user \
    -- npx -y obsidian-mcp-server
  success "MCP registered: obsidian"
else
  warn "Skipped obsidian MCP (no API key provided). Run this later:"
  echo ""
  echo "  claude mcp add obsidian \\"
  echo "    -e OBSIDIAN_API_KEY=<your-key> \\"
  echo "    -e OBSIDIAN_BASE_URL=https://127.0.0.1:27124 \\"
  echo "    -s user \\"
  echo "    -- npx -y obsidian-mcp-server"
  echo ""
fi

# smart-connections (requires Smart Connections plugin running in Obsidian)
claude mcp add smart-connections -s user -- npx -y @yejianye/smart-connections-mcp 2>/dev/null || \
  warn "smart-connections MCP add failed — install Smart Connections plugin in Obsidian first, then re-run"
success "MCP registered: smart-connections (enable in Obsidian plugin settings)"

# brain-memory (local custom server)
claude mcp add brain-memory \
  -e BRAIN_VAULT_DIR="${MEMORY_DIR}" \
  -e BRAIN_ECC_DIR="${HOME}/.claude/projects/default/memory" \
  -s user \
  -- node "${MCP_SERVER_DIR}/server.js"
success "MCP registered: brain-memory"

# ── Step 6: Skills ────────────────────────────────────────────────────────

info "Installing skills..."
mkdir -p "${SKILLS_DIR}/context" "${SKILLS_DIR}/handoff" "${SKILLS_DIR}/obsidian-markdown/references"

cp "${SCRIPT_DIR}/skills/context/skill.md"      "${SKILLS_DIR}/context/skill.md"
cp "${SCRIPT_DIR}/skills/handoff/SKILL.md"       "${SKILLS_DIR}/handoff/SKILL.md"
cp "${SCRIPT_DIR}/skills/obsidian-markdown/SKILL.md" "${SKILLS_DIR}/obsidian-markdown/SKILL.md"

# If the starter kit includes obsidian-markdown references, copy them
if [[ -d "${SCRIPT_DIR}/skills/obsidian-markdown/references" ]]; then
  cp "${SCRIPT_DIR}/skills/obsidian-markdown/references/"* \
     "${SKILLS_DIR}/obsidian-markdown/references/" 2>/dev/null || true
fi

success "Skills installed: /context, /handoff, /obsidian-markdown"

# ── Step 7: Hooks ─────────────────────────────────────────────────────────

info "Configuring hooks..."
mkdir -p "$HOOKS_DIR"

# Write session-start.sh
SESSION_HOOK="${HOOKS_DIR}/session-start.sh"
cp "${SCRIPT_DIR}/scripts/session-start.sh" "$SESSION_HOOK"

# Patch the project detection section with the username's memory path
# (The script reads BRAIN_VAULT_DIR from ~/.brain-config at runtime, so no patching needed)
chmod +x "$SESSION_HOOK"
success "Hook installed: ${SESSION_HOOK}"

# Patch settings.json to add hooks
if [[ ! -f "$SETTINGS_FILE" ]]; then
  cat > "$SETTINGS_FILE" <<'EOF'
{
  "permissions": {
    "defaultMode": "default"
  },
  "hooks": {}
}
EOF
fi

python3 - "$SETTINGS_FILE" "$SESSION_HOOK" <<'PYEOF'
import json, sys

settings_path = sys.argv[1]
hook_path = sys.argv[2]

with open(settings_path) as f:
    settings = json.load(f)

hooks = settings.setdefault("hooks", {})

# SessionStart hook
session_hooks = hooks.setdefault("SessionStart", [])
hook_cmd = f'"{hook_path}"'
already = any(h.get("command") == hook_cmd for entry in session_hooks for h in entry.get("hooks", []))
if not already:
    session_hooks.append({
        "matcher": "",
        "hooks": [{"type": "command", "command": hook_cmd}]
    })

# Stop hook (handoff reminder)
stop_hooks = hooks.setdefault("Stop", [])
reminder = "echo 'Before ending this session, run /handoff to save your progress to Obsidian memory.'"
already_stop = any(h.get("command") == reminder for entry in stop_hooks for h in entry.get("hooks", []))
if not already_stop:
    stop_hooks.append({
        "matcher": "",
        "hooks": [{"type": "command", "command": reminder}]
    })

with open(settings_path, "w") as f:
    json.dump(settings, f, indent=2)
    f.write("\n")

print("settings.json updated")
PYEOF
success "Hooks configured in settings.json"

# ── Step 8: ~/.brain-config ────────────────────────────────────────────────

info "Writing ~/.brain-config..."
cat > "$CONFIG_FILE" <<EOF
# Claude Brain config — sourced by session-start.sh
# Edit this file to change vault paths after install.
export BRAIN_VAULT_DIR="${MEMORY_DIR}"
export BRAIN_INDEX_FILE="${INDEX_FILE}"
export BRAIN_VAULT_ROOT="${VAULT_PATH}"
export BRAIN_GITHUB_REPO="${GITHUB_REPO}"
EOF
success "Config written: ${CONFIG_FILE}"

# ── Step 9: Git init for vault backup ────────────────────────────────────

if [[ -n "$GITHUB_REPO" ]]; then
  info "Initialising vault git repo..."
  cd "$VAULT_PATH"
  if [[ ! -d ".git" ]]; then
    git init -q
    git add -A
    git commit -q -m "chore: initial vault setup"
    git remote add origin "https://github.com/${GITHUB_REPO}.git" 2>/dev/null || true
    success "Git repo initialised (remote: https://github.com/${GITHUB_REPO})"
    warn "Create the GitHub repo first, then run: git push -u origin main"
  else
    warn "Git repo already exists in vault — skipping init"
  fi
fi

# ── Done ──────────────────────────────────────────────────────────────────

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo -e "  ${GREEN}Installation complete!${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "What was installed:"
echo "  ✓ Obsidian vault structure at:  ${VAULT_PATH}"
echo "  ✓ brain-memory MCP server at:   ${MCP_SERVER_DIR}"
echo "  ✓ MCP servers registered:       brain-memory, smart-connections"
if [[ -n "$OBSIDIAN_API_KEY" ]]; then
echo "  ✓ MCP servers registered:       obsidian"
fi
echo "  ✓ Skills installed:             /context, /handoff, /obsidian-markdown"
echo "  ✓ Hooks configured:             SessionStart, Stop"
echo "  ✓ Config written:               ${CONFIG_FILE}"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  NEXT STEPS (manual)"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "1. Install Obsidian: https://obsidian.md"
echo "   - Open the vault at: ${VAULT_PATH}"
echo ""
echo "2. Install Obsidian plugins (Settings → Community plugins):"
echo "   a. Local REST API  — copy the API key, then run:"
echo "      claude mcp add obsidian \\"
echo "        -e OBSIDIAN_API_KEY=<your-key> \\"
echo "        -e OBSIDIAN_BASE_URL=https://127.0.0.1:27124 \\"
echo "        -s user \\"
echo "        -- npx -y obsidian-mcp-server"
echo ""
echo "   b. Smart Connections — enable MCP Server in plugin settings (port 3033)"
echo ""
echo "3. Edit the project detection in the session hook:"
echo "   nano ~/.claude/hooks/session-start.sh"
echo "   (add your project folder patterns)"
echo ""
echo "4. Create your first project memory file:"
echo "   Copy the template: ${SCRIPT_DIR}/templates/project-memory-template.md"
echo "   to: ${MEMORY_DIR}/MyProject.md"
echo "   and add it to Claude Memory Index.md"
echo ""
echo "5. Authenticate Claude Code: claude"
echo ""
echo "Then start a new Claude Code session and it will auto-load your context!"
echo ""
