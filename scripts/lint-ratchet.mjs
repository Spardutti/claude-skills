#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { appendFileSync, existsSync, realpathSync } from "node:fs";
import { relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { brokenRules, loadEditRules, projectFiles, textFindings } from "./text-rules.mjs";
import { forget, mergeBaseline, readBaseline, writeBaseline } from "./ratchet-baseline.mjs";
import { canRun, findLinters, lintRun } from "./lint-runners.mjs";
import { RULES } from "./lint-rules.mjs";
import { BARREL_IMPORT, WEAK_ASSERTS, checklist } from "./test-checks.mjs";

const ROOT = realpathSync(process.cwd());
const BASELINE = resolve(ROOT, ".lint-baseline");
const LINTERS = findLinters(ROOT, projectFiles(ROOT));
const SELF = relative(ROOT, fileURLToPath(import.meta.url));
let TEXT = [];
let LESSONS = [];

// skills/ is where this repo keeps the skills it ships; a consumer has them under .claude/skills/.
const hasSkill = (name) =>
  existsSync(resolve(ROOT, ".claude/skills", name, "SKILL.md")) || existsSync(resolve(ROOT, "skills", name, "SKILL.md"));
const LINT = RULES.filter((r) => r.skills.some(hasSkill));
const JS_LINT = LINT.filter((r) => !r.code);

function lintFindings(found) {
  return found.filter((f) => RULES.find((r) => r.id === f.rule)?.applies(f.rel));
}

// Two linters count a rule differently, so debt counted by the other one is not judged.
const recount = (was) =>
  LINTERS.jsName && was.linter !== LINTERS.jsName && JS_LINT.some((r) => was.rules.has(r.id)) ? forget(was, JS_LINT.map((r) => r.id)) : was;

function countBy(list) {
  const counts = new Map();
  for (const f of list) {
    const key = `${f.rule} ${f.rel}`;
    counts.set(key, (counts.get(key) ?? 0) + 1);
  }
  return counts;
}

function baseline(only, newOnly) {
  const read = readBaseline(BASELINE);
  const switched = read.exists && recount(read) !== read && (!only || JS_LINT.some((r) => r.id === only));
  const was = switched ? recount(read) : read;
  const pick = (r) => (switched && JS_LINT.includes(r)) || (only ? r.id === only : !newOnly || !was.rules.has(r.id));
  const lint = LINT.filter((r) => canRun(LINTERS, r) && pick(r));
  const text = TEXT.filter(pick);
  if (newOnly && was.exists && lint.length + text.length === 0) return 0;
  if (LINTERS.noRuff && LINT.some((r) => r.code)) console.log("NOTE — ruff is not installed, so the Python lint rules did not run. Add it as a dev dependency.");
  if (newOnly && lint.length + text.length) console.log(`  Recording old code as baseline debt for: ${[...lint, ...text].map((r) => r.id).join(" ")}`);
  const { found: lintFound, ran, name } = lintRun(LINTERS, lint, ".");
  if (!lintFound) {
    console.error(`lint-ratchet: ${name} gave no JSON; baseline not written.`);
    return 1;
  }
  if (switched) console.log(`  Re-counting lint debt with ${LINTERS.jsName}; ${read.linter} counted it before.`);
  const cannot = lint.filter((r) => !ran.includes(r)).map((r) => r.id);
  if (cannot.length) console.log(`lint-ratchet: ESLint could not run ${cannot.join(" ")}; its plugin is not in the ESLint config.`);
  if (newOnly && was.exists && ran.length + text.length === 0) return 0;
  const found = [...lintFindings(lintFound), ...projectFiles(ROOT).flatMap((rel) => textFindings(text, ROOT, rel))];
  const judged = new Set([...ran, ...text].map((r) => r.id));
  const linter = ran.some((r) => !r.code) ? LINTERS.jsName : LINTERS.jsName && read.linter;
  const n = writeBaseline(BASELINE, mergeBaseline(was, countBy(found), judged), new Set([...was.rules, ...judged]), linter);
  console.log(`lint-ratchet: baseline written — ${n} rule/file pair(s) accepted as debt.`);
  return 0;
}

function scan(rel) {
  const lint = LINT.filter((r) => r.applies(rel));
  const { found, ran, name } = lintRun(LINTERS, lint, rel);
  if (!found) console.log(`NOTE — ${name} crashed or printed no JSON, so ${lint.map((r) => r.id).join(" ")} did not run on ${rel}. Run it on that file to see why.`);
  const text = TEXT.filter((r) => r.applies(rel));
  return {
    rules: [...(found ? ran : []), ...text],
    found: [...lintFindings(found ?? []), ...textFindings(text, ROOT, rel)],
  };
}

// A count per file hides a new long function that replaces a fixed one; its start line gives it away.
function addedLines(rel) {
  const diff = spawnSync("git", ["diff", "-U0", "--no-color", "HEAD", "--", rel], { cwd: ROOT, encoding: "utf8" });
  const lines = new Set();
  if (diff.status !== 0) return lines;
  for (const [, start, n = "1"] of diff.stdout.matchAll(/^@@ -\S+ \+(\d+)(?:,(\d+))? @@/gm)) {
    for (let i = Number(start); i < Number(start) + Number(n); i++) lines.add(i);
  }
  return lines;
}

function checkFile(path) {
  const abs = resolve(ROOT, path);
  const rel = relative(ROOT, existsSync(abs) ? realpathSync(abs) : abs);
  if (rel.startsWith("..") || spawnSync("git", ["check-ignore", "-q", "--", rel], { cwd: ROOT }).status === 0) return 0;
  const { rules, found } = scan(rel);
  const was = recount(readBaseline(BASELINE));
  const added = addedLines(rel);
  let failed = 0;
  for (const rule of rules) {
    const hits = found.filter((f) => f.rule === rule.id);
    const before = was.counts.get(`${rule.id} ${rel}`) ?? 0;
    const fresh = LINT.includes(rule) && before > 0 ? hits.filter((h) => added.has(h.line)) : [];
    if (hits.length > before && !was.rules.has(rule.id)) {
      console.log(`NOTE — ${rule.id} has no baseline yet, so its ${hits.length} finding(s) in ${rel} do not block. Run node ${SELF} --baseline-new to record old code.`);
    } else if (hits.length > before) {
      failed = 1;
      if (process.env.LINT_RATCHET_BLOCKED) appendFileSync(process.env.LINT_RATCHET_BLOCKED, `${rule.id}\n`);
      console.log(`LINT — ${rel}: ${hits.length} × ${rule.id}, was ${before}. Fix the new one(s):`);
      for (const h of hits) console.log(`  ${rel}:${h.line}  ${h.message}`);
    } else if (fresh.length) {
      failed = 1;
      if (process.env.LINT_RATCHET_BLOCKED) appendFileSync(process.env.LINT_RATCHET_BLOCKED, `${rule.id}\n`);
      console.log(`LINT — ${rel}: ${rule.id} starts on a line this change added; the file's old debt does not cover it. Fix:`);
      for (const h of fresh) console.log(`  ${rel}:${h.line}  ${h.message}`);
    } else if (hits.length > 0) {
      console.log(`NOTE — ${rel} has ${hits.length} old ${rule.id} finding(s). Fix them if this change allows.`);
    } else if (before > 0) {
      console.log(`NOTE — ${rel}: ${rule.id} debt paid down. Run node ${SELF} --baseline ${rule.id} to bank it.`);
    }
  }
  for (const lesson of LESSONS.filter((l) => l.applies(rel))) console.log(`LESSON — ${lesson.message}`);
  if (hasSkill("testing-best-practices")) for (const line of checklist(ROOT, rel, projectFiles(ROOT))) console.log(line);
  return failed;
}

function selftest() {
  const broken = brokenRules(TEXT);
  for (const b of broken) console.log(`RULE — ${b}`);
  if (broken.length === 0) console.log(`lint-ratchet: ${TEXT.length} text rule(s) catch their bad example and pass their good one.`);
  return broken.length ? 1 : 0;
}

function debt(paths) {
  const { counts } = readBaseline(BASELINE);
  for (const path of paths) {
    const rel = relative(ROOT, resolve(ROOT, path));
    for (const [key, n] of counts) {
      const [rule, file] = [key.slice(0, key.indexOf(" ")), key.slice(key.indexOf(" ") + 1)];
      if (file === rel) console.log(`${rel}: ${n} × ${rule}`);
    }
  }
  return 0;
}

function main(mode, arg) {
  if (mode === "--debt") return debt(process.argv.slice(3));
  const { text, lessons, skipped } = loadEditRules(ROOT);
  [TEXT, LESSONS] = [text, lessons];
  if (mode !== "--file") for (const s of skipped) console.log(`NOTE — shared rule ${s}, so it is skipped.`);
  if (hasSkill("testing-best-practices")) TEXT = [...WEAK_ASSERTS, BARREL_IMPORT, ...TEXT];
  if (mode === "--baseline") return baseline(arg, false);
  if (mode === "--baseline-new") return baseline(undefined, true);
  if (mode === "--file") return checkFile(arg ?? "");
  if (mode === "--selftest") return selftest();
  console.error("usage: lint-ratchet.mjs --baseline [rule-id] | --baseline-new | --file <path> | --debt <path...> | --selftest");
  return 1;
}

const [mode, arg] = process.argv.slice(2);
try {
  process.exit(main(mode, arg));
} catch (err) {
  console.log(`NOTE — .edit-rules.json could not be used, so its rules did not run: ${err.message}`);
  process.exit(mode === "--file" ? 0 : 1);
}
