# session-start.ps1 — Claude Code SessionStart hook (Windows version)
# Auto-loads Obsidian vault context at the start of every Claude Code session.
#
# Requires: ~/.brain-config.ps1 written by the installer
# Set-Content $env:USERPROFILE\.brain-config.ps1 with BRAIN_VAULT_DIR and BRAIN_INDEX_FILE

$ConfigFile = Join-Path $env:USERPROFILE ".brain-config.ps1"
if (Test-Path $ConfigFile) {
    . $ConfigFile
}

$VaultDir = $env:BRAIN_VAULT_DIR
$IndexFile = $env:BRAIN_INDEX_FILE

if (-not $VaultDir -or -not (Test-Path $VaultDir)) {
    Write-Output "[brain] Vault directory not found. Check $ConfigFile (BRAIN_VAULT_DIR)"
    exit 0
}

if (-not (Test-Path $IndexFile)) {
    Write-Output "[brain] Claude Memory Index not found: $IndexFile"
    exit 0
}

# ── Project Detection (CWD -> project name) ──────────────────────────────
$DetectedProject = ""
$CwdLower = $PWD.Path.ToLower()

# Add your own projects here.
$ProjectMap = @{
    "my-app"       = "MyApp"
    "my-other-app" = "MyOtherApp"
}

foreach ($pattern in $ProjectMap.Keys) {
    if ($CwdLower -like "*$pattern*") {
        $DetectedProject = $ProjectMap[$pattern]
        break
    }
}

# ── Branch A: Project matched ─────────────────────────────────────────────
$ProjectFile = Join-Path $VaultDir "$DetectedProject.md"
if ($DetectedProject -and (Test-Path $ProjectFile)) {
    Write-Output "=== Project: $DetectedProject (CWD-matched) ==="
    Write-Output "Call mcp__brain-memory__get_project_memory(name=`"$DetectedProject`") for full context."
    Write-Output ""
} else {
    # ── Branch B: Show Active Context from Index ──────────────────────────
    $IndexContent = Get-Content $IndexFile -Raw
    $ActiveContext = ""
    $InSection = $false
    foreach ($line in ($IndexContent -split "`n")) {
        if ($line -match "^## Active Context") {
            $InSection = $true
            continue
        }
        if ($InSection -and $line -match "^## ") { break }
        if ($InSection) { $ActiveContext += "$line`n" }
    }
    if ($ActiveContext.Trim()) {
        Write-Output "=== Active Context (no project matched CWD; from Obsidian) ==="
        Write-Output $ActiveContext.Trim()
        Write-Output ""
    }
}

# ── Vault Staleness Check ─────────────────────────────────────────────────
$SkipFiles = @("Claude Memory Index.md", "Memory Health.md", "User Profile.md")
if ($DetectedProject) { $SkipFiles += "$DetectedProject.md" }

$StaleFiles = @()
$Today = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()

Get-ChildItem -Path $VaultDir -Filter "*.md" -File | ForEach-Object {
    $FileName = $_.Name
    if ($SkipFiles -contains $FileName) { return }

    $FirstLines = Get-Content $_.FullName -TotalCount 10
    $UpdatedLine = $FirstLines | Where-Object { $_ -match "^updated:" } | Select-Object -First 1
    if (-not $UpdatedLine) { return }

    $DateStr = ($UpdatedLine -replace "updated:\s*", "").Trim()
    try {
        $FileDate = [datetime]::ParseExact($DateStr, "yyyy-MM-dd", $null)
        $FileSec = [DateTimeOffset]::new($FileDate).ToUnixTimeSeconds()
        $DaysOld = [int](($Today - $FileSec) / 86400)
        if ($DaysOld -gt 14) {
            $StaleFiles += "$FileName ($DaysOld`d old)"
        }
    } catch { }
}

if ($StaleFiles.Count -gt 0) {
    Write-Output "=== Vault Staleness Warning ==="
    Write-Output "Project files not updated in >14 days — update during /handoff if touched:"
    foreach ($f in $StaleFiles) { Write-Output "  - $f" }
    Write-Output ""
}

# ── Semantic Cache Announcement ───────────────────────────────────────────
$CacheDir = Join-Path $VaultDir "Cache"
if (Test-Path $CacheDir) {
    $PatCount = (Get-ChildItem -Path (Join-Path $CacheDir "Patterns") -Filter "*.md" -ErrorAction SilentlyContinue).Count
    $ResCount = (Get-ChildItem -Path (Join-Path $CacheDir "Research") -Filter "*.md" -ErrorAction SilentlyContinue).Count
    if ($PatCount -gt 0 -or $ResCount -gt 0) {
        Write-Output "[Semantic cache: $PatCount patterns / $ResCount research entries available.]"
        Write-Output "[Use mcp__smart-connections__lookup or mcp__brain-memory__retrieve_cache to access.]"
    }
}
