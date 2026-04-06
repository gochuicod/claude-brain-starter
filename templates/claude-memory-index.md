---
tags: [claude, memory, index]
created: YYYY-MM-DD
updated: YYYY-MM-DD
---

# Claude Memory Index

Persistent memory for Claude Code across all projects. One file per project — each file is self-contained with full context and wiring.

## Active Context (updated YYYY-MM-DD)
- **[Project Name]** — Brief status: what's in progress, what's blocked, what's next.
- **Next** — Immediate next action for the next session.

## Last Session (YYYY-MM-DD)
- Completed: *(list what was done)*
- Updated: *(list modified files)*
- Deferred: *(what wasn't done and why)*
- Decisions: *(any notable decisions made)*
- Next action: *(where to pick up next session)*

## How I Use This
1. **New conversation**: context loads passively via the SessionStart hook. No manual recall needed.
2. **When project identified**: run `/context` or read the Obsidian project file on demand.
3. **After meaningful work**: run `/handoff` to update Active Context, Last Session, and the project file.
4. **New project**: create a new `.md` file from the template, add it to the Ecosystem table below.

## Ecosystem

| Project | Status | Stack | Notes |
|---------|--------|-------|-------|
| My App | Active | Next.js | Example project |

## Active Projects

- [[My App]] — brief description

<!-- Add new project links here as you create them -->

<!-- BOOTSTRAP END — content below is deferred context, loaded on-demand -->

## Tracking
- [[Active Tickets]] — Open tickets by project

## User
- [[User Profile]] — background, preferences, working style
