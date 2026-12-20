import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { basename, dirname, join, relative, resolve } from "node:path";

const bin = (dir, name) => resolve(dir, "node_modules/.bin", name);

function runJson(cmd, args, cwd) {
  const run = spawnSync(cmd, args, { cwd, encoding: "utf8", maxBuffer: 1 << 28 });
  try {
    return JSON.parse(run.stdout);
  } catch {
    return null;
  }
}

function eslintOnce(root, dir, rules, target) {
  const args = ["-f", "json"];
  for (const r of rules) args.push("--rule", JSON.stringify({ [r.id]: r.config }));
  const results = runJson(bin(dir, "eslint"), [...args, target], dir);
  if (!Array.isArray(results)) return null;
  return results.flatMap((file) =>
    file.messages.map((m) => ({ rel: relative(root, file.filePath), rule: m.ruleId, line: m.line, message: m.message })),
  );
}

// A plugin rule the project's config cannot load makes ESLint crash, so retry without it.
function eslint(root, dir, rules, target) {
  const found = eslintOnce(root, dir, rules, target);
  const core = rules.filter((r) => !r.id.includes("/"));
  if (found || core.length === rules.length) return { found, ran: rules };
  return { found: core.length ? eslintOnce(root, dir, core, target) : [], ran: core };
}

const oxlintName = (id) => id.replace(/^@typescript-eslint\//, "typescript/");

// oxlint reports "eslint(max-lines-per-function)" and "typescript(explicit-module-boundary-types)".
function eslintId(code) {
  const [, plugin, rule] = /^([\w-]+)\((.+)\)$/.exec(code) ?? [];
  if (plugin === "eslint") return rule;
  if (plugin === "typescript") return `@typescript-eslint/${rule}`;
  return code;
}

// oxlint takes rule options only from a config file; "correctness" is the category it turns on by default.
function oxlint(root, dir, rules, target) {
  const tmp = mkdtempSync(join(tmpdir(), "lint-ratchet-"));
  const config = join(tmp, "oxlintrc.json");
  const ruleMap = Object.fromEntries(rules.map((r) => [oxlintName(r.id), r.config]));
  writeFileSync(config, JSON.stringify({ plugins: ["typescript"], categories: { correctness: "off" }, rules: ruleMap }));
  try {
    const out = runJson(bin(dir, "oxlint"), ["-c", config, "-f", "json", target], dir);
    if (!Array.isArray(out?.diagnostics)) return { found: null, ran: rules };
    const found = out.diagnostics.map((d) => ({
      rel: relative(root, resolve(dir, d.filename)),
      rule: eslintId(d.code),
      line: d.labels?.[0]?.span?.line,
      message: d.message,
    }));
    return { found, ran: rules };
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
}

// --no-cache keeps ruff from writing .ruff_cache into the project on every edit.
function ruff(cmd, root, rules, target) {
  const args = ["check", "--output-format", "json", "--no-cache", "--preview", "--select", rules.map((r) => r.code).join(",")];
  for (const r of rules) if (r.config) args.push("--config", r.config);
  const out = runJson(cmd, [...args, target], root);
  if (!Array.isArray(out)) return { found: null, ran: rules };
  const found = out.map((d) => ({
    rel: relative(root, resolve(root, d.filename)),
    rule: `ruff/${d.code}`,
    line: d.location?.row,
    message: d.message,
  }));
  return { found, ran: rules };
}

function jsLinterAt(root, rel) {
  const dir = resolve(root, rel);
  if (existsSync(bin(dir, "oxlint"))) return { name: "oxlint", dir: rel, run: (rules, t) => oxlint(root, dir, rules, t) };
  if (existsSync(bin(dir, "eslint"))) return { name: "ESLint", dir: rel, run: (rules, t) => eslint(root, dir, rules, t) };
  return null;
}

const onPath = (name) => (process.env.PATH ?? "").split(":").filter(Boolean).map((d) => join(d, name)).find(existsSync);

function ruffFor(root, files) {
  const dirs = [".", ...files.filter((f) => basename(f) === "pyproject.toml").map(dirname)];
  const cmd = dirs.map((d) => resolve(root, d, ".venv/bin/ruff")).find(existsSync) ?? onPath("ruff");
  return cmd ? { name: "ruff", run: (rules, t) => ruff(cmd, root, rules, t) } : null;
}

// Each JS project in a monorepo has its own node_modules, so each runs its own linter.
export function findLinters(root, files) {
  const dirs = new Set([".", ...files.filter((f) => basename(f) === "package.json").map(dirname)]);
  const js = [...dirs].map((d) => jsLinterAt(root, d)).filter(Boolean);
  const jsName = js.length ? [...new Set(js.map((l) => l.name))].sort().join("+") : null;
  const hasPy = files.some((f) => f.endsWith(".py"));
  const py = hasPy ? ruffFor(root, files) : null;
  return { js, py, jsName, noRuff: hasPy && !py };
}

export function jsOwner(linters, rel) {
  const owns = (l) => l.dir === "." || rel.startsWith(`${l.dir}/`);
  return linters.js.filter(owns).sort((a, b) => b.dir.length - a.dir.length)[0];
}

const NONE = { found: [], ran: [] };
export const canRun = (linters, rule) => (rule.code ? Boolean(linters.py) : linters.js.length > 0);

function runJs(linters, rules, rel) {
  if (!rules.length) return NONE;
  if (rel !== ".") {
    const l = jsOwner(linters, rel);
    return l ? { ...l.run(rules, relative(l.dir, rel)), name: l.name } : NONE;
  }
  const found = [];
  let ran = rules;
  for (const l of linters.js) {
    const out = l.run(rules, ".");
    if (!out.found) return { found: null, ran: rules, name: l.name };
    found.push(...out.found.filter((f) => jsOwner(linters, f.rel) === l));
    ran = ran.filter((r) => out.ran.includes(r));
  }
  return { found, ran };
}

// rel "." lints the whole project; any other value is one file.
export function lintRun(linters, rules, rel) {
  const py = rules.filter((r) => r.code);
  const parts = [runJs(linters, rules.filter((r) => !r.code), rel), py.length && linters.py ? { ...linters.py.run(py, rel), name: "ruff" } : NONE];
  const broken = parts.find((p) => !p.found);
  if (broken) return { found: null, ran: [], name: broken.name };
  return { found: parts.flatMap((p) => p.found), ran: parts.flatMap((p) => p.ran) };
}
