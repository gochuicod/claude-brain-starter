# Claude Brain Starter Kit

A portable setup that gives Claude Code a persistent memory across every session using Obsidian as the knowledge base. Claude reads your project context at session start, and at the end of each session you run `/handoff` to save progress back to Obsidian.

---

## How it works

```
Session starts
    → SessionStart hook runs session-start.sh
    → Detects your project from the working directory
    → Prints the Active Context from Obsidian to Claude's context window

You work with Claude
    → Claude reads/writes Obsidian notes via the obsidian MCP
    → Claude searches notes semantically via Smart Connections MCP
    → Claude saves research/patterns to the semantic cache

Session ends
    → You run /handoff
    → Claude updates Active Context + Last Session in the index
    → Claude updates the project memory file
    → Vault is committed and pushed to GitHub
```

---

## Quick Install

### Mac / Linux

```bash
git clone https://github.com/YOUR_USERNAME/claude-brain-starter.git
cd claude-brain-starter
chmod +x install-mac.sh
./install-mac.sh
```

### Windows (PowerShell)

```powershell
git clone https://github.com/YOUR_USERNAME/claude-brain-starter.git
cd claude-brain-starter
Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
.\install-windows.ps1
```

The installer will ask you a few questions and then set everything up.

---

## What the installer does

| Step | What happens |
|------|-------------|
| 1 | Checks Node.js 18+, git, Claude Code |
| 2 | Asks: vault location, vault name, username, Obsidian API key |
| 3 | Creates the Obsidian vault folder structure |
| 4 | Installs the `brain-memory` MCP server locally |
| 5 | Registers `obsidian`, `smart-connections`, `brain-memory` in Claude Code |
| 6 | Installs `/context` and `/handoff` skills |
| 7 | Adds `SessionStart` + `Stop` hooks to `~/.claude/settings.json` |
| 8 | Writes `~/.brain-config` (Mac) / `~/.brain-config.ps1` (Windows) |
| 9 | Optionally initialises a git repo for vault backup |

---

## Manual Installation (Step-by-Step)

If the automated installer doesn't fit your setup, follow these steps.

### Prerequisites

- **Node.js 18+** — https://nodejs.org
- **Git** — https://git-scm.com
- **Claude Code** — `npm install -g @anthropic-ai/claude-code`
- **Obsidian** — https://obsidian.md

### 1. Install Obsidian plugins

Open Obsidian → Settings → Community plugins → Browse:

#### A. Local REST API
- Search: `Local REST API`
- Install and enable
- Go to plugin settings, copy the **API Key**
- Note the port (default: `27124`)

#### B. Smart Connections
- Search: `Smart Connections`
- Install and enable
- Go to plugin settings → **MCP Server** tab → enable it
- Note the port (default: `3033`)

### 2. Create your vault structure

```
~/Documents/2nd Brain/              ← Obsidian vault root
└── YourName/
    └── Claude Memory/
        ├── Claude Memory Index.md  ← main index (copy from templates/)
        ├── Cache/
        │   ├── Patterns/           ← reusable code patterns
        │   └── Research/           ← saved research notes
        └── MyProject.md            ← per-project memory files
```

Copy the templates:
```bash
mkdir -p ~/Documents/2nd\ Brain/YourName/Claude\ Memory/Cache/{Patterns,Research}
cp templates/claude-memory-index.md ~/Documents/2nd\ Brain/YourName/Claude\ Memory/Claude\ Memory\ Index.md
```

Open Obsidian and point it at `~/Documents/2nd Brain` as the vault.

### 3. Install the brain-memory MCP server

```bash
mkdir -p ~/.claude/mcp-servers/brain-memory
cp -r mcp-servers/brain-memory/. ~/.claude/mcp-servers/brain-memory/
cd ~/.claude/mcp-servers/brain-memory
npm install
```

### 4. Register MCP servers in Claude Code

```bash
# Obsidian MCP (replace YOUR_API_KEY with the key from Local REST API plugin)
claude mcp add obsidian \
  -e OBSIDIAN_API_KEY=YOUR_API_KEY \
  -e OBSIDIAN_BASE_URL=https://127.0.0.1:27124 \
  -s user \
  -- npx -y obsidian-mcp-server

# Smart Connections MCP (requires the plugin to be running in Obsidian)
claude mcp add smart-connections -s user -- npx -y @yejianye/smart-connections-mcp

# brain-memory MCP (replace paths with your actual vault path)
claude mcp add brain-memory \
  -e BRAIN_VAULT_DIR="$HOME/Documents/2nd Brain/YourName/Claude Memory" \
  -e BRAIN_ECC_DIR="$HOME/.claude/projects/default/memory" \
  -s user \
  -- node ~/.claude/mcp-servers/brain-memory/server.js
```

Verify everything registered:
```bash
claude mcp list
```

### 5. Install skills

```bash
mkdir -p ~/.claude/skills/{context,handoff,obsidian-markdown/references}
cp skills/context/skill.md           ~/.claude/skills/context/
cp skills/handoff/SKILL.md           ~/.claude/skills/handoff/
cp skills/obsidian-markdown/SKILL.md ~/.claude/skills/obsidian-markdown/
```

### 6. Configure hooks

Copy the session hook:
```bash
mkdir -p ~/.claude/hooks
cp scripts/session-start.sh ~/.claude/hooks/session-start.sh
chmod +x ~/.claude/hooks/session-start.sh
```

Edit the project detection section — find the `case "$cwd_lower"` block and add your projects:
```bash
# In ~/.claude/hooks/session-start.sh:
case "$cwd_lower" in
  *my-app*)      detected_project="MyApp" ;;
  *my-website*)  detected_project="Website" ;;
  *)             detected_project="" ;;
esac
```

Add hooks to `~/.claude/settings.json`:
```json
{
  "hooks": {
    "SessionStart": [
      {
        "matcher": "",
        "hooks": [
          {
            "type": "command",
            "command": "\"$HOME/.claude/hooks/session-start.sh\""
          }
        ]
      }
    ],
    "Stop": [
      {
        "matcher": "",
        "hooks": [
          {
            "type": "command",
            "command": "echo 'Before ending this session, run /handoff to save your progress to Obsidian memory.'"
          }
        ]
      }
    ]
  }
}
```

### 7. Write ~/.brain-config

**Mac/Linux** (`~/.brain-config`):
```bash
export BRAIN_VAULT_DIR="$HOME/Documents/2nd Brain/YourName/Claude Memory"
export BRAIN_INDEX_FILE="$HOME/Documents/2nd Brain/YourName/Claude Memory/Claude Memory Index.md"
export BRAIN_VAULT_ROOT="$HOME/Documents/2nd Brain"
export BRAIN_GITHUB_REPO="yourusername/your-brain-repo"
```

**Windows** (`~/.brain-config.ps1`):
```powershell
$env:BRAIN_VAULT_DIR   = "$env:USERPROFILE\Documents\2nd Brain\YourName\Claude Memory"
$env:BRAIN_INDEX_FILE  = "$env:USERPROFILE\Documents\2nd Brain\YourName\Claude Memory\Claude Memory Index.md"
$env:BRAIN_VAULT_ROOT  = "$env:USERPROFILE\Documents\2nd Brain"
$env:BRAIN_GITHUB_REPO = "yourusername/your-brain-repo"
```

### 8. Set up vault backup (optional but recommended)

```bash
# Create a GitHub repo first, then:
cd ~/Documents/2nd\ Brain
git init
git add -A
git commit -m "chore: initial vault setup"
git remote add origin https://github.com/yourusername/your-brain-repo.git
git push -u origin main
```

---

## Your first session

1. Start Claude Code in any project directory:
   ```bash
   cd ~/Projects/my-app
   claude
   ```

2. The session hook auto-runs and prints context if your project is detected.

3. Ask Claude to load more context:
   ```
   /context MyApp
   ```

4. Work with Claude normally.

5. Before closing:
   ```
   /handoff
   ```
   Claude will update the Obsidian vault and push to GitHub.

---

## Adding a new project

1. Copy the template:
   ```bash
   cp templates/project-memory-template.md \
      ~/Documents/2nd\ Brain/YourName/Claude\ Memory/MyProject.md
   ```

2. Fill in the template (status, stack, repo, initial state).

3. Add it to `Claude Memory Index.md` in the Ecosystem table.

4. Add the project's folder pattern to `~/.claude/hooks/session-start.sh`:
   ```bash
   *myproject*)   detected_project="MyProject" ;;
   ```

---

## Available skills

| Command | What it does |
|---------|-------------|
| `/context [ProjectName]` | Load a project's Obsidian memory file mid-session |
| `/handoff [notes]` | Save session progress to Obsidian + push to GitHub |

---

## Available MCP tools

The `brain-memory` MCP exposes these tools to Claude:

| Tool | Description |
|------|-------------|
| `list_projects` | List all project memory files with staleness info |
| `get_project_memory` | Read a project memory file in full |
| `search_memories` | Search across all vault files |
| `list_gotchas` | Show all Gotchas sections from every project |
| `get_memory_status` | Health check — stale/oversize files |
| `save_cache` | Save a research note or pattern to the cache |
| `retrieve_cache` | List/read semantic cache entries |
| `run_health_check` | Full memory system health report |

---

## File structure

```
claude-brain-starter/
├── README.md                          ← You are here
├── install-mac.sh                     ← Mac/Linux installer
├── install-windows.ps1                ← Windows installer
├── scripts/
│   ├── session-start.sh               ← SessionStart hook (Mac/Linux)
│   └── session-start.ps1              ← SessionStart hook (Windows)
├── mcp-servers/
│   └── brain-memory/
│       ├── server.js                  ← MCP server
│       ├── health.js                  ← Health check logic
│       └── package.json
├── skills/
│   ├── context/skill.md               ← /context skill
│   ├── handoff/SKILL.md               ← /handoff skill
│   └── obsidian-markdown/SKILL.md     ← Obsidian markdown reference
└── templates/
    ├── claude-memory-index.md         ← Starter index template
    └── project-memory-template.md     ← Per-project memory template
```

---

## Troubleshooting

### Session hook doesn't run
- Check `~/.claude/settings.json` has the `SessionStart` hook
- Verify `~/.claude/hooks/session-start.sh` is executable: `chmod +x`
- Check `~/.brain-config` exists and has the right paths

### Obsidian MCP not connecting
- Obsidian must be open and running for the MCP to work
- Verify the Local REST API plugin is enabled and the port is `27124`
- Test: `curl -k https://127.0.0.1:27124/vault/ -H "Authorization: Bearer YOUR_KEY"`

### Smart Connections MCP not connecting
- Smart Connections plugin must have MCP Server enabled (check plugin settings)
- The default port is `3033` — verify it's not blocked

### brain-memory MCP error
```bash
# Test manually:
BRAIN_VAULT_DIR="your/vault/path" node ~/.claude/mcp-servers/brain-memory/server.js
```

### Windows: hook doesn't run
- Make sure PowerShell execution policy allows scripts:
  ```powershell
  Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
  ```
- Verify `~/.claude/hooks/session-start.ps1` exists
- Check `settings.json` hook command uses the full path

---

## Customisation

### Add projects to auto-detection

Edit `~/.claude/hooks/session-start.sh` (Mac) or `~/.claude/hooks/session-start.ps1` (Windows):

```bash
# Mac: add to the case statement
case "$cwd_lower" in
  *shopify-store*)  detected_project="ShopifyStore" ;;
  *api-backend*)    detected_project="APIBackend" ;;
  *)                detected_project="" ;;
esac
```

```powershell
# Windows: add to the ProjectMap hashtable
$ProjectMap = @{
    "shopify-store" = "ShopifyStore"
    "api-backend"   = "APIBackend"
}
```

### Change the staleness threshold

In `session-start.sh`, find:
```bash
if [[ $days_old -gt 14 ]]; then
```
Change `14` to any number of days.

### Disable the handoff reminder

Remove the `Stop` hook from `~/.claude/settings.json`.

---

## Requirements

| Tool | Version | Install |
|------|---------|---------|
| Node.js | 18+ | https://nodejs.org |
| Git | any | https://git-scm.com |
| Claude Code | latest | `npm install -g @anthropic-ai/claude-code` |
| Obsidian | latest | https://obsidian.md |
| Local REST API (plugin) | any | Obsidian community plugins |
| Smart Connections (plugin) | any | Obsidian community plugins |

---

## Contributing

PRs welcome. Please keep the installer scripts compatible with:
- macOS 13+ (bash 3.2+, zsh)
- Ubuntu 22.04+
- Windows 10/11 (PowerShell 5.1+, PowerShell 7+)
