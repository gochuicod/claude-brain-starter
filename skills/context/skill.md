---
name: context
description: Load project context from Obsidian vault mid-session. Reads the project's memory file on demand — gotchas, current state, active tickets, key decisions.
argument-hint: "[project-name]"
---

# Project Context Loader

Load the Obsidian memory file for the current project, mid-session, on demand.

## Step 1 — Identify the project

If `<args>` is provided, use it as the project name directly (e.g., `MyApp`, `Website`).

If no args, detect from the current working directory. Match the folder name to a project name using your own mapping (edit `scripts/session-start.sh` with your projects).

If CWD doesn't match any pattern, ask the user which project to load.

## Step 2 — Read the Obsidian file

Read using `mcp__obsidian__obsidian_read_note`:
```
Claude Memory/<ProjectName>.md
```

If the Obsidian MCP is unavailable, use `mcp__brain-memory__get_project_memory(name="<ProjectName>")`.

## Step 3 — Surface the context

Present with a brief header:

> **Context loaded: [ProjectName]**
> *(Obsidian vault — may lag codebase by ~1 session. Verify stale entries against live files.)*

Draw the user's attention to:
- **Gotchas** section first — most immediately useful for avoiding known pitfalls
- **Current State** + **Active Tickets** — where things stand
- **Decisions** — architectural choices already made

After presenting, say: "Anything specific you need from this context, or ready to dive in?"
