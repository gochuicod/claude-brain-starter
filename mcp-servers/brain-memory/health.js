// health.js — shared health check logic for brain-memory MCP server
// All paths are configurable via environment variables set during install.
import fs from "node:fs";
import path from "node:path";

// These are set by the installer in Claude Code MCP env config.
// Fallback values assume default install locations.
export const VAULT_DIR =
  process.env.BRAIN_VAULT_DIR ||
  path.join(process.env.HOME || process.env.USERPROFILE || "", "Documents", "2nd Brain", "Claude Memory");

export const ECC_DIR =
  process.env.BRAIN_ECC_DIR ||
  path.join(process.env.HOME || process.env.USERPROFILE || "", ".claude", "projects", "default", "memory");

// Files to skip in staleness checks (system/meta files)
export const SKIP_VAULT = [
  "Claude Memory Index.md",
  "Memory Health.md",
  "User Profile.md",
];

export function safeRead(p) {
  try {
    return fs.readFileSync(p, "utf8");
  } catch {
    return null;
  }
}

export function parseFrontmatter(content) {
  const m = content.match(/^---\n([\s\S]*?)\n---\n/);
  if (!m) return { fm: {}, body: content };
  const fm = {};
  for (const line of m[1].split("\n")) {
    const mm = line.match(/^(\w[\w-]*):\s*(.*)$/);
    if (mm) fm[mm[1]] = mm[2].trim();
  }
  return { fm, body: content.slice(m[0].length) };
}

export function daysSince(dateStr) {
  const d = new Date(dateStr);
  if (isNaN(d)) return null;
  return Math.floor((Date.now() - d.getTime()) / 86400000);
}

export function listProjectFiles() {
  if (!fs.existsSync(VAULT_DIR)) return [];
  return fs
    .readdirSync(VAULT_DIR)
    .filter((f) => f.endsWith(".md"))
    .filter((f) => !SKIP_VAULT.includes(f));
}

export function extractSection(body, heading) {
  const re = new RegExp(
    `^##\\s+${heading}\\b.*?\\n([\\s\\S]*?)(?=\\n##\\s|$)`,
    "mi"
  );
  const m = body.match(re);
  return m ? m[1].trim() : null;
}

export function computeHealth() {
  const blocking = [], warnings = [], info = [];

  if (!fs.existsSync(VAULT_DIR)) {
    blocking.push(`VAULT_DIR not found: ${VAULT_DIR}`);
    return { blocking, warnings, info };
  }

  const projectFiles = listProjectFiles();
  const stale14 = [], stale30 = [], oversize = [];

  for (const f of projectFiles) {
    const content = safeRead(path.join(VAULT_DIR, f));
    if (!content) continue;
    const { fm } = parseFrontmatter(content);
    const age = fm.updated ? daysSince(fm.updated) : null;
    const lines = content.split("\n").length;

    if (age !== null) {
      if (age > 30) stale30.push(`${f} (${age}d)`);
      else if (age > 14) stale14.push(`${f} (${age}d)`);
    }
    if (lines > 150) oversize.push(`${f} (${lines} lines)`);
    else if (lines > 80) oversize.push(`${f} (${lines} lines — approaching limit)`);
  }

  if (stale30.length > 0) warnings.push(`Files >30d stale: ${stale30.join(", ")}`);
  if (stale14.length > 0) info.push(`Files >14d: ${stale14.join(", ")}`);
  if (oversize.length > 0) warnings.push(`Oversize files: ${oversize.join(", ")}`);

  return { blocking, warnings, info };
}
