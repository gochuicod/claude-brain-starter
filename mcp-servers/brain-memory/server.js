#!/usr/bin/env node
// brain-memory MCP server — tool-based access to Obsidian vault memory.
// Portable starter kit version. All paths configurable via environment variables.
// Set BRAIN_VAULT_DIR and BRAIN_ECC_DIR when adding this MCP server in Claude Code.

import { Server } from "@modelcontextprotocol/sdk/server/index.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import {
  CallToolRequestSchema,
  ListToolsRequestSchema,
} from "@modelcontextprotocol/sdk/types.js";
import fs from "node:fs";
import path from "node:path";
import { execSync } from "node:child_process";
import {
  VAULT_DIR,
  ECC_DIR,
  safeRead,
  parseFrontmatter,
  daysSince,
  listProjectFiles,
  extractSection,
  computeHealth,
} from "./health.js";

const VAULT_ROOT = path.dirname(VAULT_DIR);
const CACHE_DIR = path.join(VAULT_DIR, "Cache");

// ── Tool Implementations ──────────────────────────────────────────────────
const tools = {
  list_projects: {
    description:
      "List all Obsidian project memory files with their updated dates and line counts.",
    inputSchema: { type: "object", properties: {}, additionalProperties: false },
    handler: async () => {
      const rows = [];
      for (const f of listProjectFiles()) {
        const content = safeRead(path.join(VAULT_DIR, f));
        if (!content) continue;
        const { fm } = parseFrontmatter(content);
        const lines = content.split("\n").length;
        const age = fm.updated ? daysSince(fm.updated) : null;
        rows.push({
          project: f.replace(/\.md$/, ""),
          updated: fm.updated || "unknown",
          days_old: age,
          lines,
        });
      }
      rows.sort((a, b) => (a.days_old ?? 999) - (b.days_old ?? 999));
      return {
        content: [{ type: "text", text: JSON.stringify(rows, null, 2) }],
      };
    },
  },

  get_project_memory: {
    description:
      "Read a single Obsidian project memory file in full. Use list_projects first to see available project names.",
    inputSchema: {
      type: "object",
      properties: {
        name: {
          type: "string",
          description: "Project name matching the .md filename (e.g. 'MyApp')",
        },
      },
      required: ["name"],
    },
    handler: async ({ name }) => {
      const filePath = path.join(VAULT_DIR, `${name}.md`);
      const content = safeRead(filePath);
      if (!content) {
        return {
          content: [
            {
              type: "text",
              text: `Project memory not found: ${name}.md\nAvailable: ${listProjectFiles().join(", ")}`,
            },
          ],
          isError: true,
        };
      }
      const { fm } = parseFrontmatter(content);
      const age = fm.updated ? daysSince(fm.updated) : null;
      const header =
        age !== null && age > 14
          ? `[STALE: ${age} days old — verify claims before acting]\n\n`
          : "";
      return { content: [{ type: "text", text: header + content }] };
    },
  },

  search_memories: {
    description:
      "Search across Obsidian vault memory files for text matches. Returns matching lines with file+line context.",
    inputSchema: {
      type: "object",
      properties: {
        query: { type: "string", description: "Text or regex to search for" },
        scope: {
          type: "string",
          enum: ["vault", "ecc", "all"],
          description:
            "vault=Obsidian only, ecc=Claude Code memory only, all=both (default)",
        },
        limit: {
          type: "number",
          description: "Max matches to return (default 30)",
        },
      },
      required: ["query"],
    },
    handler: async ({ query, scope = "all", limit = 30 }) => {
      const results = [];
      const searchDir = (dir, label) => {
        if (!fs.existsSync(dir)) return;
        try {
          const out = execSync(
            `grep -rn --include="*.md" -i ${JSON.stringify(query)} ${JSON.stringify(dir)} 2>/dev/null`,
            { encoding: "utf8", maxBuffer: 1024 * 1024 }
          );
          for (const line of out.split("\n").slice(0, limit)) {
            if (line.trim()) results.push(`[${label}] ${line}`);
          }
        } catch {
          // grep exits non-zero when no matches — ignore
        }
      };
      if (scope !== "ecc") searchDir(VAULT_DIR, "vault");
      if (scope !== "vault" && ECC_DIR) searchDir(ECC_DIR, "ecc");
      return {
        content: [
          {
            type: "text",
            text:
              results.length > 0
                ? results.join("\n")
                : `No matches for: ${query}`,
          },
        ],
      };
    },
  },

  list_gotchas: {
    description:
      "List all Gotcha sections from Obsidian project files. Quick way to surface all known pitfalls.",
    inputSchema: { type: "object", properties: {}, additionalProperties: false },
    handler: async () => {
      const out = [];
      for (const f of listProjectFiles()) {
        const content = safeRead(path.join(VAULT_DIR, f));
        if (!content) continue;
        const { body } = parseFrontmatter(content);
        const gotchas = extractSection(body, "Gotchas");
        if (gotchas) out.push(`## ${f.replace(/\.md$/, "")}\n${gotchas}`);
      }
      return {
        content: [
          {
            type: "text",
            text: out.length > 0 ? out.join("\n\n---\n\n") : "No gotchas found.",
          },
        ],
      };
    },
  },

  get_memory_status: {
    description:
      "Return vault health: stale files, oversize files, missing ECC memory dir.",
    inputSchema: { type: "object", properties: {}, additionalProperties: false },
    handler: async () => {
      const { blocking, warnings, info } = computeHealth();
      const lines = [
        `VAULT_DIR: ${VAULT_DIR}`,
        `ECC_DIR: ${ECC_DIR}`,
        "",
        blocking.length > 0
          ? `BLOCKING:\n${blocking.map((x) => `  - ${x}`).join("\n")}`
          : "No blocking issues.",
        warnings.length > 0
          ? `WARNINGS:\n${warnings.map((x) => `  - ${x}`).join("\n")}`
          : "No warnings.",
        info.length > 0
          ? `INFO:\n${info.map((x) => `  - ${x}`).join("\n")}`
          : "",
      ].filter(Boolean);
      return { content: [{ type: "text", text: lines.join("\n") }] };
    },
  },

  save_cache: {
    description:
      "Save a research note or pattern to the semantic cache in the Obsidian vault.",
    inputSchema: {
      type: "object",
      properties: {
        type: {
          type: "string",
          enum: ["research", "pattern"],
          description: "Cache bucket",
        },
        slug: {
          type: "string",
          description: "Short kebab-case filename slug (e.g. shopify-auth-flow)",
        },
        content: { type: "string", description: "Full markdown content to save" },
      },
      required: ["type", "slug", "content"],
    },
    handler: async ({ type, slug, content }) => {
      const bucket = type === "pattern" ? "Patterns" : "Research";
      const dir = path.join(CACHE_DIR, bucket);
      if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
      const date = new Date().toISOString().slice(0, 10);
      const file = path.join(dir, `${date}_${slug}.md`);
      fs.writeFileSync(file, content, "utf8");
      return {
        content: [{ type: "text", text: `Saved to Cache/${bucket}/${date}_${slug}.md` }],
      };
    },
  },

  retrieve_cache: {
    description: "List or read entries from the semantic cache.",
    inputSchema: {
      type: "object",
      properties: {
        type: {
          type: "string",
          enum: ["research", "pattern", "all"],
          description: "Which bucket to list (default: all)",
        },
        slug_contains: {
          type: "string",
          description: "Optional filter — only show entries whose filename contains this",
        },
      },
    },
    handler: async ({ type = "all", slug_contains }) => {
      const buckets =
        type === "all"
          ? ["Patterns", "Research"]
          : [type === "pattern" ? "Patterns" : "Research"];
      const entries = [];
      for (const bucket of buckets) {
        const dir = path.join(CACHE_DIR, bucket);
        if (!fs.existsSync(dir)) continue;
        for (const f of fs.readdirSync(dir).filter((x) => x.endsWith(".md"))) {
          if (slug_contains && !f.includes(slug_contains)) continue;
          const content = safeRead(path.join(dir, f));
          entries.push(`### Cache/${bucket}/${f}\n\n${content}`);
        }
      }
      return {
        content: [
          {
            type: "text",
            text:
              entries.length > 0
                ? entries.join("\n\n---\n\n")
                : "No cache entries found.",
          },
        ],
      };
    },
  },

  run_health_check: {
    description: "Run a full health check of the memory system.",
    inputSchema: { type: "object", properties: {}, additionalProperties: false },
    handler: async () => {
      const { blocking, warnings, info } = computeHealth();
      const score = blocking.length > 0 ? "BLOCKED" : warnings.length > 0 ? "DEGRADED" : "HEALTHY";
      return {
        content: [
          {
            type: "text",
            text: [
              `Health: ${score}`,
              blocking.map((x) => `[BLOCK] ${x}`).join("\n"),
              warnings.map((x) => `[WARN]  ${x}`).join("\n"),
              info.map((x) => `[INFO]  ${x}`).join("\n"),
            ]
              .filter(Boolean)
              .join("\n"),
          },
        ],
      };
    },
  },
};

// ── Server Bootstrap ──────────────────────────────────────────────────────
const server = new Server(
  { name: "brain-memory", version: "1.0.0" },
  { capabilities: { tools: {} } }
);

server.setRequestHandler(ListToolsRequestSchema, async () => ({
  tools: Object.entries(tools).map(([name, t]) => ({
    name,
    description: t.description,
    inputSchema: t.inputSchema,
  })),
}));

server.setRequestHandler(CallToolRequestSchema, async (req) => {
  const tool = tools[req.params.name];
  if (!tool) {
    return {
      content: [{ type: "text", text: `Unknown tool: ${req.params.name}` }],
      isError: true,
    };
  }
  try {
    return await tool.handler(req.params.arguments ?? {});
  } catch (err) {
    return {
      content: [{ type: "text", text: `Error: ${err.message}` }],
      isError: true,
    };
  }
});

const transport = new StdioServerTransport();
await server.connect(transport);
