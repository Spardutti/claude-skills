import { spawnSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { resolve } from "node:path";

const readRules = (file) => (existsSync(file) ? JSON.parse(readFileSync(file, "utf8")) : {});

// A shared rule names a file's role as {routes}; the project maps each role to a regex once.
function withRole(rule, roles, skipped) {
  let files = rule.files;
  for (const [, role] of rule.files.matchAll(/\{([\w-]+)\}/g)) {
    if (!roles[role]) {
      skipped.push(`${rule.id}: no {${role}} role in .edit-rules.json`);
      return null;
    }
    files = files.replaceAll(`{${role}}`, `(?:${roles[role]})`);
  }
  return { ...rule, files };
}

export function loadEditRules(root) {
  const own = readRules(resolve(root, ".edit-rules.json"));
  const shared = readRules(resolve(root, ".claude/edit-rules.shared.json"));
  const ownIds = new Set([...(own.text ?? []), ...(own.lessons ?? [])].map((r) => r.id));
  const off = new Set([...(own.off ?? []), ...ownIds]);
  const skipped = [];
  const pick = (kind) => [
    ...(shared[kind] ?? []).filter((r) => !off.has(r.id)).map((r) => withRole(r, own.roles ?? {}, skipped)).filter(Boolean),
    ...(own[kind] ?? []),
  ].map((r) => ({ ...r, applies: (f) => new RegExp(r.files).test(f) }));
  return { text: pick("text"), lessons: pick("lessons"), skipped };
}

function matchLines(rule, content) {
  const re = new RegExp(rule.pattern, `g${(rule.flags ?? "").replace("g", "")}`);
  return [...content.matchAll(re)].map((m) => content.slice(0, m.index).split("\n").length);
}

export function textFindings(rules, root, rel) {
  const own = rules.filter((r) => r.applies(rel));
  const path = resolve(root, rel);
  if (own.length === 0 || !existsSync(path)) return [];
  const content = readFileSync(path, "utf8");
  return own.flatMap((r) => (r.find ? r.find(root, rel, content) : matchLines(r, content)).map((line) => ({ rel, rule: r.id, line, message: r.message })));
}

export function projectFiles(root) {
  const args = ["ls-files", "--cached", "--others", "--exclude-standard"];
  const run = spawnSync("git", args, { cwd: root, encoding: "utf8", maxBuffer: 1 << 28 });
  if (run.status !== 0) return walk(root, "");
  return run.stdout.split("\n").filter((f) => f && statSync(resolve(root, f), { throwIfNoEntry: false })?.isFile());
}

function walk(root, dir) {
  return readdirSync(resolve(root, dir), { withFileTypes: true }).flatMap((e) => {
    if (e.name === "node_modules" || e.name === ".git") return [];
    const rel = dir ? `${dir}/${e.name}` : e.name;
    return e.isDirectory() ? walk(root, rel) : [rel];
  });
}

export function brokenRules(rules) {
  const broken = [];
  for (const r of rules.filter((rule) => !rule.find)) {
    if (/\s/.test(r.id ?? "")) broken.push(`${r.id}: its id has whitespace, which .lint-baseline cannot store`);
    if (matchLines(r, r.bad ?? "").length === 0) broken.push(`${r.id}: its bad example is not caught`);
    if (matchLines(r, r.good ?? "").length > 0) broken.push(`${r.id}: its good example is flagged`);
  }
  return broken;
}
