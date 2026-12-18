#!/usr/bin/env node
import { readdirSync, readFileSync } from "node:fs";
import { join, relative } from "node:path";
import { fileURLToPath } from "node:url";

const RULES = fileURLToPath(new URL("../rules/", import.meta.url));
const SKIP = new Set(["node_modules", ".git", ".stryker-tmp", "mutants", "dist", "build"]);

function ruleFiles(dir, depth = 0) {
  if (depth > 5) return [];
  return readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    if (e.isFile() && e.name === ".edit-rules.json") return [join(dir, e.name)];
    return e.isDirectory() && !SKIP.has(e.name) ? ruleFiles(join(dir, e.name), depth + 1) : [];
  });
}

const all = (file) => {
  const r = JSON.parse(readFileSync(file, "utf8"));
  return [...(r.text ?? []).map((x) => ({ ...x, kind: "text" })), ...(r.lessons ?? []).map((x) => ({ ...x, kind: "lesson" }))];
};

function main(root, everything) {
  if (!root) {
    console.error("usage: harvest-rules.mjs <folder> [--all]   lists share:true rules that rules/ does not have");
    return 1;
  }
  const known = new Set(readdirSync(RULES).filter((f) => f.endsWith(".json")).flatMap((f) => all(join(RULES, f)).map((r) => r.id)));
  const byId = new Map();
  for (const file of ruleFiles(root)) {
    for (const rule of all(file).filter((r) => (everything || r.share) && !known.has(r.id))) {
      byId.set(rule.id, [...(byId.get(rule.id) ?? []), { rule, from: relative(root, file) }]);
    }
  }
  for (const [id, hits] of [...byId].sort((a, b) => b[1].length - a[1].length)) {
    const { rule } = hits[0];
    console.log(`${id} (${rule.kind}, ${hits.length} repo(s): ${hits.map((h) => h.from).join(", ")})`);
    console.log(`  files: ${rule.files}${rule.pattern ? `\n  pattern: ${rule.pattern}` : ""}\n  ${rule.message}\n`);
  }
  console.log(`${byId.size} rule(s) to review.`);
  return 0;
}

process.exit(main(process.argv[2], process.argv.includes("--all")));
