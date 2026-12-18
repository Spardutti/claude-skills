import { existsSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

export const SHARED_RULES_FILE = "edit-rules.shared.json";

// npm pack copies rules/ beside lib/; a clone falls back to the repo's own rules/.
function rulesDir() {
  const packaged = fileURLToPath(new URL("../rules/", import.meta.url));
  return existsSync(packaged) ? packaged : fileURLToPath(new URL("../../rules/", import.meta.url));
}

// general.json always ships; every other file is named after the skill that brings it.
export function writeSharedRules(dir) {
  const merged = { text: [], lessons: [] };
  for (const name of readdirSync(rulesDir()).filter((f) => f.endsWith(".json")).sort()) {
    const area = name.replace(/\.json$/, "");
    if (area !== "general" && !existsSync(join(dir, ".claude", "skills", area, "SKILL.md"))) continue;
    const rules = JSON.parse(readFileSync(join(rulesDir(), name), "utf8"));
    merged.text.push(...(rules.text ?? []));
    merged.lessons.push(...(rules.lessons ?? []));
  }
  writeFileSync(join(dir, ".claude", SHARED_RULES_FILE), JSON.stringify(merged, null, 2) + "\n");
}

// Before the edit hook is registered, so code that predates it never blocks an edit.
// Only rules never baselined are recorded: re-recording a known one would bank growth.
export function writeBaselines(dir, hooksDir) {
  const gitRoot = spawnSync("git", ["-C", dir, "rev-parse", "--show-toplevel"], { encoding: "utf8" }).stdout?.trim();
  const root = gitRoot || dir;
  if (!existsSync(join(root, ".line-limit-baseline"))) {
    spawnSync("bash", [join(hooksDir, "line-limit.sh"), "--baseline"],
      { cwd: root, env: { ...process.env, LINE_LIMIT_ROOT: root }, stdio: "ignore" });
  }
  spawnSync(process.execPath, [join(hooksDir, "lint-ratchet.mjs"), "--baseline-new"],
    { cwd: dir, stdio: ["ignore", "inherit", "ignore"], timeout: 600_000 });
}
