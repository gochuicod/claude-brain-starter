---
name: handoff
description: Update Obsidian memory at the end of a session. Auto-generates the Last Session handoff, updates Active Context, and refreshes the relevant project file. Use before ending any productive session.
argument-hint: "[optional notes]"
---

# Session Handoff Protocol

Save session progress to Obsidian memory so the next session starts exactly where this one left off.

## Step 1: Analyze the Session

Review the current conversation to identify:
- **Completed work** — features built, files created/modified, research done
- **Deferred items** — things discussed but not done (blocked, waiting on X)
- **Next actions** — what should happen next session
- **Decisions made** — architectural choices, tool selections

If `$ARGUMENTS` is provided, incorporate those notes into the handoff.

Then run a semantic lookup to surface related vault notes that may need updating:
```
mcp__smart-connections__lookup(query: "<project or topic of this session>", limit: 5)
```

## Step 2: Update the Claude Memory Index

Read the current Index from your vault:
```
Claude Memory/Claude Memory Index.md
```

Update TWO sections:

### Active Context (replace entirely)
Write 2-3 lines capturing what's in focus, what's next, any blockers.
Include today's date: `## Active Context (updated YYYY-MM-DD)`

### Last Session (replace entirely)
```markdown
## Last Session (YYYY-MM-DD)
- Completed: [bullet list of what was done]
- Updated: [modified files with relative paths]
- Deferred: [what wasn't done and why]
- Decisions: [any notable decisions made]
- Next action: [what the next session should start with]
```

## Step 3: Update the Project File

If work was done on a specific project, update that project's memory file:
```
Claude Memory/<ProjectName>.md
```

**Staleness check:** If `updated` date is >30 days ago OR file is >80 lines, consolidate entries older than 60 days into a `## History (compressed)` section before appending.

**Always** set the `updated` date in frontmatter to today's date (`YYYY-MM-DD`).

Follow the save rules:
- Save WHAT and WHY, skip HOW (unless surprising or non-obvious)
- One line per feature/change
- Remove known issues that were fixed this session
- Use `[[wikilinks]]` for internal vault links

## Step 4: Check for Cacheable Patterns

Scan the session for non-obvious solutions worth caching. Save to `Claude Memory/Cache/Patterns/` if:
- Solution took multiple attempts or was counterintuitive
- Pattern is a library/tool/API quirk worth remembering
- Reusable across projects

Format: `Cache/Patterns/YYYY-MM-DD_short-kebab-slug.md`

For expensive research (>3k tokens of synthesis), save to `Cache/Research/YYYY-MM-DD_slug.md`.

Use `mcp__brain-memory__save_cache` or write the file directly.

## Step 5: Backup to GitHub

After all files are updated, commit and push the vault:

```bash
cd "/path/to/your/vault"
git add -A
git commit -m "chore: session handoff $(date +%Y-%m-%d)"
git push
```

If push fails, switch to HTTPS:
```bash
git remote set-url origin https://github.com/<your-username>/<vault-repo>.git
git push
```

## Step 6: Report to User

```
Session handoff saved.

Active Context updated:
- [2-3 lines]

Last Session recorded:
- Completed: [count] items
- Deferred: [count] items
- Next: [next action]

Project file updated: [ProjectName].md
```

## Rules
- Keep the handoff concise — future Claude reads this at session start
- Use absolute dates (2026-03-19), never relative ("today", "yesterday")
- Don't save low-level details (CSS tweaks, line-by-line fixes)
- Don't save things already captured in git history
- If no meaningful work was done, say so — don't fabricate a handoff
- Token budget: project files should stay under ~80 lines. Consolidate before writing if needed.
