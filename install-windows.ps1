# ============================================================
# Claude Brain Starter — Windows Installer (PowerShell)
# ============================================================
# Run from PowerShell as: .\install-windows.ps1
# Requires PowerShell 5.1+ or PowerShell 7+
# ============================================================

#Requires -Version 5.1

$ErrorActionPreference = "Stop"

function Info    { param($msg) Write-Host "[info]  $msg" -ForegroundColor Cyan }
function Success { param($msg) Write-Host "[ok]    $msg" -ForegroundColor Green }
function Warn    { param($msg) Write-Host "[warn]  $msg" -ForegroundColor Yellow }
function Err     { param($msg) Write-Host "[error] $msg" -ForegroundColor Red; exit 1 }

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

Write-Host ""
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor White
Write-Host "  Claude Brain Starter — Windows Installer" -ForegroundColor White
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor White
Write-Host ""

# ── Step 1: Prerequisites ─────────────────────────────────────────────────

Info "Checking prerequisites..."

# Node.js
try {
    $NodeVersion = (node --version 2>&1).ToString().TrimStart('v')
    $NodeMajor = [int]($NodeVersion.Split('.')[0])
    if ($NodeMajor -lt 18) { Err "Node.js v18+ required (found v$NodeVersion). Get it at https://nodejs.org" }
    Success "Node.js v$NodeVersion"
} catch {
    Err "Node.js not found. Install it from https://nodejs.org (v18+ required)"
}

# Git
try {
    $GitVersion = (git --version 2>&1).ToString()
    Success $GitVersion
} catch {
    Err "git not found. Install from https://git-scm.com/download/win"
}

# Claude Code
$claudeExists = $null -ne (Get-Command claude -ErrorAction SilentlyContinue)
if (-not $claudeExists) {
    Info "Claude Code not found — installing..."
    npm install -g @anthropic-ai/claude-code
    Success "Claude Code installed"
} else {
    $ClaudeVer = (claude --version 2>&1 | Select-Object -First 1).ToString()
    Success "Claude Code $ClaudeVer"
}

# ── Step 2: Configuration ─────────────────────────────────────────────────

Write-Host ""
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor White
Write-Host "  Configuration" -ForegroundColor White
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor White
Write-Host ""
Write-Host "Answer the questions below. Press Enter to accept defaults." -ForegroundColor Gray
Write-Host ""

$DefaultVaultParent = Join-Path $env:USERPROFILE "Documents"
$VaultParentInput = Read-Host "Where should the Obsidian vault be created? [$DefaultVaultParent]"
$VaultParent = if ($VaultParentInput.Trim()) { $VaultParentInput.Trim() } else { $DefaultVaultParent }

$DefaultVaultName = "2nd Brain"
$VaultNameInput = Read-Host "Vault name? [$DefaultVaultName]"
$VaultName = if ($VaultNameInput.Trim()) { $VaultNameInput.Trim() } else { $DefaultVaultName }

$DefaultUsername = $env:USERNAME
$UsernameInput = Read-Host "Your name / GitHub username (used for memory subfolder) [$DefaultUsername]"
$Username = if ($UsernameInput.Trim()) { $UsernameInput.Trim() } else { $DefaultUsername }

Write-Host ""
Write-Host "The Obsidian MCP server requires the 'Local REST API' plugin." -ForegroundColor Gray
Write-Host "After installing Obsidian and enabling the plugin, copy the API key here." -ForegroundColor Gray
Write-Host "(Leave blank to skip and configure later)" -ForegroundColor Gray
$ObsidianApiKey = Read-Host "Obsidian Local REST API key (or blank to skip)"

Write-Host ""
$GitHubRepo = Read-Host "GitHub repo for vault backup (e.g. myuser/my-brain, or blank to skip)"

Write-Host ""

# ── Computed paths ────────────────────────────────────────────────────────
$VaultPath   = Join-Path $VaultParent $VaultName
$MemoryDir   = Join-Path $VaultPath $Username "Claude Memory"
$IndexFile   = Join-Path $MemoryDir "Claude Memory Index.md"
$McpDir      = Join-Path $env:USERPROFILE ".claude" "mcp-servers" "brain-memory"
$HooksDir    = Join-Path $env:USERPROFILE ".claude" "hooks"
$SkillsDir   = Join-Path $env:USERPROFILE ".claude" "skills"
$ConfigFile  = Join-Path $env:USERPROFILE ".brain-config.ps1"
$SettingsFile = Join-Path $env:USERPROFILE ".claude" "settings.json"

Info "Vault path: $VaultPath"
Info "Memory dir: $MemoryDir"
Info "MCP server: $McpDir"
Write-Host ""

# ── Step 3: Vault Structure ───────────────────────────────────────────────

Info "Creating Obsidian vault structure..."
New-Item -ItemType Directory -Force -Path (Join-Path $MemoryDir "Cache" "Patterns") | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $MemoryDir "Cache" "Research") | Out-Null

if (-not (Test-Path $IndexFile)) {
    $Today = Get-Date -Format "yyyy-MM-dd"
    $Template = Get-Content (Join-Path $ScriptDir "templates" "claude-memory-index.md") -Raw
    $Template = $Template -replace "YYYY-MM-DD", $Today
    Set-Content -Path $IndexFile -Value $Template -Encoding UTF8
    Success "Created: Claude Memory Index.md"
} else {
    Warn "Skipped (already exists): Claude Memory Index.md"
}

New-Item -ItemType Directory -Force -Path (Join-Path $VaultPath ".obsidian") | Out-Null
Success "Vault structure ready at: $VaultPath"

# ── Step 4: brain-memory MCP Server ──────────────────────────────────────

Info "Installing brain-memory MCP server..."
New-Item -ItemType Directory -Force -Path $McpDir | Out-Null

# Copy MCP server files
$McpSource = Join-Path $ScriptDir "mcp-servers" "brain-memory"
Copy-Item -Path "$McpSource\*" -Destination $McpDir -Recurse -Force

# npm install
Push-Location $McpDir
npm install --silent
Pop-Location
Success "brain-memory MCP server installed at: $McpDir"

# ── Step 5: MCP Registration ──────────────────────────────────────────────

Info "Registering MCP servers with Claude Code..."

# Obsidian MCP
if ($ObsidianApiKey.Trim()) {
    & claude mcp add obsidian `
        -e "OBSIDIAN_API_KEY=$ObsidianApiKey" `
        -e "OBSIDIAN_BASE_URL=https://127.0.0.1:27124" `
        -s user `
        -- npx -y obsidian-mcp-server
    Success "MCP registered: obsidian"
} else {
    Warn "Skipped obsidian MCP (no API key). Run this after installing Obsidian:"
    Write-Host ""
    Write-Host "  claude mcp add obsidian ``" -ForegroundColor Gray
    Write-Host "    -e `"OBSIDIAN_API_KEY=<your-key>`" ``" -ForegroundColor Gray
    Write-Host "    -e `"OBSIDIAN_BASE_URL=https://127.0.0.1:27124`" ``" -ForegroundColor Gray
    Write-Host "    -s user ``" -ForegroundColor Gray
    Write-Host "    -- npx -y obsidian-mcp-server" -ForegroundColor Gray
    Write-Host ""
}

# Smart Connections
try {
    & claude mcp add smart-connections -s user -- npx -y @yejianye/smart-connections-mcp
    Success "MCP registered: smart-connections"
} catch {
    Warn "smart-connections MCP registration failed — install Smart Connections plugin in Obsidian first"
}

# brain-memory
$McpEntryPoint = Join-Path $McpDir "server.js"
& claude mcp add brain-memory `
    -e "BRAIN_VAULT_DIR=$MemoryDir" `
    -e "BRAIN_ECC_DIR=$(Join-Path $env:USERPROFILE '.claude' 'projects' 'default' 'memory')" `
    -s user `
    -- node $McpEntryPoint
Success "MCP registered: brain-memory"

# ── Step 6: Skills ────────────────────────────────────────────────────────

Info "Installing skills..."
New-Item -ItemType Directory -Force -Path (Join-Path $SkillsDir "context") | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $SkillsDir "handoff") | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $SkillsDir "obsidian-markdown" "references") | Out-Null

Copy-Item -Path (Join-Path $ScriptDir "skills" "context" "skill.md") `
          -Destination (Join-Path $SkillsDir "context" "skill.md") -Force
Copy-Item -Path (Join-Path $ScriptDir "skills" "handoff" "SKILL.md") `
          -Destination (Join-Path $SkillsDir "handoff" "SKILL.md") -Force
Copy-Item -Path (Join-Path $ScriptDir "skills" "obsidian-markdown" "SKILL.md") `
          -Destination (Join-Path $SkillsDir "obsidian-markdown" "SKILL.md") -Force

$ObsRefSrc = Join-Path $ScriptDir "skills" "obsidian-markdown" "references"
if (Test-Path $ObsRefSrc) {
    Copy-Item -Path "$ObsRefSrc\*" -Destination (Join-Path $SkillsDir "obsidian-markdown" "references") -Force
}
Success "Skills installed: /context, /handoff, /obsidian-markdown"

# ── Step 7: Hooks ─────────────────────────────────────────────────────────

Info "Configuring hooks..."
New-Item -ItemType Directory -Force -Path $HooksDir | Out-Null

# Copy the PowerShell hook
$SessionHook = Join-Path $HooksDir "session-start.ps1"
Copy-Item -Path (Join-Path $ScriptDir "scripts" "session-start.ps1") -Destination $SessionHook -Force
Success "Hook installed: $SessionHook"

# Update settings.json
if (-not (Test-Path $SettingsFile)) {
    $InitSettings = '{"permissions":{"defaultMode":"default"},"hooks":{}}'
    Set-Content -Path $SettingsFile -Value $InitSettings -Encoding UTF8
}

$Settings = Get-Content $SettingsFile -Raw | ConvertFrom-Json

# Ensure hooks object exists
if (-not $Settings.PSObject.Properties.Name.Contains("hooks")) {
    $Settings | Add-Member -MemberType NoteProperty -Name "hooks" -Value ([PSCustomObject]@{})
}

$HookCmd = "powershell -NoProfile -File `"$SessionHook`""
$StopReminder = "echo 'Before ending this session, run /handoff to save your progress to Obsidian memory.'"

# SessionStart hook
if (-not $Settings.hooks.PSObject.Properties.Name.Contains("SessionStart")) {
    $Settings.hooks | Add-Member -MemberType NoteProperty -Name "SessionStart" -Value @()
}
$SessionEntry = [PSCustomObject]@{
    matcher = ""
    hooks = @([PSCustomObject]@{ type = "command"; command = $HookCmd })
}
$Settings.hooks.SessionStart = @($SessionEntry)

# Stop hook
if (-not $Settings.hooks.PSObject.Properties.Name.Contains("Stop")) {
    $Settings.hooks | Add-Member -MemberType NoteProperty -Name "Stop" -Value @()
}
$StopEntry = [PSCustomObject]@{
    matcher = ""
    hooks = @([PSCustomObject]@{ type = "command"; command = $StopReminder })
}
$Settings.hooks.Stop = @($StopEntry)

$Settings | ConvertTo-Json -Depth 10 | Set-Content -Path $SettingsFile -Encoding UTF8
Success "Hooks configured in settings.json"

# ── Step 8: ~/.brain-config.ps1 ──────────────────────────────────────────

Info "Writing $ConfigFile..."
$ConfigContent = @"
# Claude Brain config — loaded by session-start.ps1
# Edit this file to change vault paths after install.
`$env:BRAIN_VAULT_DIR   = "$MemoryDir"
`$env:BRAIN_INDEX_FILE  = "$IndexFile"
`$env:BRAIN_VAULT_ROOT  = "$VaultPath"
`$env:BRAIN_GITHUB_REPO = "$GitHubRepo"
"@
Set-Content -Path $ConfigFile -Value $ConfigContent -Encoding UTF8
Success "Config written: $ConfigFile"

# ── Step 9: Git init ──────────────────────────────────────────────────────

if ($GitHubRepo.Trim()) {
    Info "Initialising vault git repo..."
    Push-Location $VaultPath
    if (-not (Test-Path ".git")) {
        git init -q
        git add -A
        git commit -q -m "chore: initial vault setup"
        git remote add origin "https://github.com/$GitHubRepo.git" 2>$null
        Success "Git repo initialised (remote: https://github.com/$GitHubRepo)"
        Warn "Create the GitHub repo first, then run: git push -u origin main"
    } else {
        Warn "Git repo already exists in vault — skipping init"
    }
    Pop-Location
}

# ── Done ──────────────────────────────────────────────────────────────────

Write-Host ""
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor White
Write-Host "  Installation complete!" -ForegroundColor Green
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor White
Write-Host ""
Write-Host "What was installed:" -ForegroundColor White
Write-Host "  + Obsidian vault structure at:  $VaultPath"
Write-Host "  + brain-memory MCP server at:   $McpDir"
Write-Host "  + MCP servers registered:       brain-memory, smart-connections"
if ($ObsidianApiKey.Trim()) { Write-Host "  + MCP servers registered:       obsidian" }
Write-Host "  + Skills installed:             /context, /handoff, /obsidian-markdown"
Write-Host "  + Hooks configured:             SessionStart, Stop"
Write-Host "  + Config written:               $ConfigFile"
Write-Host ""
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor White
Write-Host "  NEXT STEPS (manual)" -ForegroundColor White
Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor White
Write-Host ""
Write-Host "1. Install Obsidian: https://obsidian.md" -ForegroundColor Yellow
Write-Host "   - Open vault at: $VaultPath"
Write-Host ""
Write-Host "2. Install Obsidian community plugins (Settings > Community plugins):" -ForegroundColor Yellow
Write-Host "   a. Local REST API  — copy the API key, then run:"
Write-Host "      claude mcp add obsidian ``" -ForegroundColor Gray
Write-Host "        -e `"OBSIDIAN_API_KEY=<your-key>`" ``" -ForegroundColor Gray
Write-Host "        -e `"OBSIDIAN_BASE_URL=https://127.0.0.1:27124`" ``" -ForegroundColor Gray
Write-Host "        -s user ``" -ForegroundColor Gray
Write-Host "        -- npx -y obsidian-mcp-server" -ForegroundColor Gray
Write-Host ""
Write-Host "   b. Smart Connections — enable MCP Server in plugin settings (port 3033)" -ForegroundColor Gray
Write-Host ""
Write-Host "3. Edit project detection in the session hook:" -ForegroundColor Yellow
Write-Host "   notepad $SessionHook"
Write-Host ""
Write-Host "4. Authenticate Claude Code:" -ForegroundColor Yellow
Write-Host "   claude"
Write-Host ""
Write-Host "Then start a new Claude Code session — it will auto-load your context!" -ForegroundColor Green
Write-Host ""
