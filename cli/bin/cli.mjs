#!/usr/bin/env node

import chalk from "chalk";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join, resolve } from "node:path";
import { homedir } from "node:os";
import { fetchSkills, fetchCommands, fetchAgents } from "../lib/github.mjs";
import {
  promptSkillSelection, promptCommandSelection, promptRemoval, promptStacks, confirmSelection,
} from "../lib/prompt.mjs";
import { STACKS, installedStacks, isAlwaysSkill, defaultSelection, describeStacks } from "../lib/stacks.mjs";
import { installSkills, installCommands, installRequiredAgents, withRequiredCommands } from "../lib/install.mjs";
import { makeLocalSource } from "../lib/local.mjs";
import { runPostInstall } from "../lib/post-install.mjs";
import { runSync, runSyncAll } from "../lib/sync.mjs";
import { YES, confirmOrDefault, stacksFromArgs } from "../lib/answers.mjs";
import {
  readManifest, writeManifest, computeOrphans, computeRemovals, scanInstalled, removeArtifacts,
  catalogIds, MANIFEST_FILE,
} from "../lib/manifest.mjs";

const __dirname = dirname(fileURLToPath(import.meta.url));
const pkg = JSON.parse(readFileSync(join(__dirname, "..", "package.json"), "utf-8"));
const CWD = process.cwd();

async function main() {
  const argStacks = stacksFromArgs(process.argv);
  const isSync = process.argv.includes("--sync");
  // --sync-all[=dir] syncs every project under dir (default: home) from one catalog fetch.
  const syncAllArg = process.argv.find((a) => a === "--sync-all" || a.startsWith("--sync-all="));
  const syncAllRoot = syncAllArg ? resolve(syncAllArg.split("=")[1] || homedir()) : null;

  // --local[=path] reads the catalog from a working copy instead of GitHub, so an
  // unreleased change can be installed and tried without publishing it first.
  const localArg = process.argv.find((a) => a === "--local" || a.startsWith("--local="));
  const localRoot = localArg ? (localArg.split("=")[1] || join(__dirname, "..", "..")) : null;

  console.log(`\n  ${chalk.bold.cyan("Claude Skills Installer")} ${chalk.dim(`v${pkg.version}`)}\n`);

  let fetchers = { fetchSkills, fetchCommands, fetchAgents };
  if (localRoot) {
    fetchers = makeLocalSource(localRoot);
    console.log(`  ${chalk.yellow("LOCAL")} ${chalk.dim(`reading the catalog from ${localRoot}`)}\n`);
  } else {
    console.log(chalk.dim("  Fetching available skills, commands, and agents...\n"));
  }
  const [skills, commands, agents] = await Promise.all([
    fetchers.fetchSkills(), fetchers.fetchCommands(), fetchers.fetchAgents(),
  ]);
  const catalog = { skills, commands, agents };
  if (process.argv.includes("--list")) return console.log(describeStacks(catalog) + "\n");
  if (syncAllRoot) return runSyncAll(syncAllRoot, catalog, pkg.version);
  if (isSync) return runSync(CWD, catalog, pkg.version);
  const manifest = await readManifest(CWD);

  // --- Prune items renamed or removed from the catalog upstream ---
  const orphans = computeOrphans(manifest, catalog);
  const orphanNames = [...orphans.skills, ...orphans.commands, ...orphans.agents];
  if (orphanNames.length > 0) {
    console.log(`  ${chalk.yellow("!")} ${orphanNames.length} installed item(s) are no longer in the catalog (renamed or removed):`);
    for (const n of orphanNames) console.log(`    ${chalk.dim("-")} ${n}`);
    if (await confirmOrDefault({ message: "Delete these stale items?", default: true })) {
      await removeArtifacts(CWD, orphans);
      console.log(`  ${chalk.green("✔")} Removed ${orphanNames.length} stale item(s).`);
    }
    console.log();
  }

  // --- Legacy projects (no manifest): offer to clean content not in the catalog ---
  if (!manifest) {
    const disk = await scanInstalled(CWD);
    const catSkills = new Set(skills.map((s) => s.dirName));
    const catCommands = new Set(commands.map((c) => c.fileName));
    const strayS = disk.skills.filter((d) => !catSkills.has(d));
    const strayC = disk.commands.filter((f) => !catCommands.has(f));
    if (strayS.length + strayC.length > 0) {
      console.log(`  ${chalk.yellow("!")} Untracked items in .claude/ that aren't in the catalog — possibly stale, possibly your own:`);
      const toRemove = YES ? [] : await promptRemoval(
        [...strayS, ...strayC],
        "Select any to delete (leave unchecked to keep):",
        false,
      );
      if (toRemove.length > 0) {
        await removeArtifacts(CWD, {
          skills: toRemove.filter((n) => strayS.includes(n)),
          commands: toRemove.filter((n) => strayC.includes(n)),
        });
        console.log(`  ${chalk.green("✔")} Removed ${toRemove.length} item(s).`);
      }
      console.log();
    }
  }

  const always = defaultSelection(catalog, manifest, []).skills.filter(isAlwaysSkill);
  const picked = argStacks
    ? [...new Set([...installedStacks(manifest), ...argStacks])]
    : await promptStacks(STACKS, installedStacks(manifest), always);
  let { skills: selectedSkills, commands: selectedCommands } = defaultSelection(catalog, manifest, picked);
  if (!YES && !(await confirmSelection(selectedSkills, selectedCommands))) {
    selectedSkills = await promptSkillSelection(skills, selectedSkills.map((s) => s.dirName));
    console.log();
    const keptHidden = selectedCommands.filter((c) => c.picker === "hidden");
    selectedCommands = [...await promptCommandSelection(
      commands.filter((c) => c.picker !== "hidden"), selectedCommands.map((c) => c.fileName)), ...keptHidden];
  }
  selectedCommands = withRequiredCommands(selectedCommands, commands);

  if (selectedSkills.length > 0) {
    console.log();
    await installSkills(selectedSkills);
  }

  let installedAgents = [];
  if (selectedCommands.length > 0) {
    console.log();
    await installCommands(selectedCommands);
    const { installed, missing } = await installRequiredAgents(selectedCommands, agents, CWD);
    installedAgents = installed;
    if (missing.length > 0) {
      console.log(`  ${chalk.yellow("!")} Missing agents referenced by commands: ${missing.join(", ")}`);
    }
  }

  // --- Remove items the user deselected (were installed, still in the catalog, now unchecked) ---
  const removals = computeRemovals(manifest, catalog, {
    skills: selectedSkills.map((s) => s.dirName),
    commands: selectedCommands.map((c) => c.fileName),
    agents: installedAgents.map((a) => a.fileName),
  });
  const removalCount = removals.skills.length + removals.commands.length + removals.agents.length;
  if (removalCount > 0) {
    await removeArtifacts(CWD, removals);
    console.log(`\n  ${chalk.dim(`Removed ${removalCount} deselected item(s): ${[...removals.skills, ...removals.commands].join(", ")}`)}`);
  }

  if (selectedSkills.length === 0 && selectedCommands.length === 0 && removalCount === 0) {
    console.log("\n  Nothing selected.");
    process.exit(0);
  }

  await runPostInstall({ CWD, selectedSkills, selectedCommands });

  // --- Record what is now installed ---
  await writeManifest(CWD, {
    catalogVersion: pkg.version,
    skills: selectedSkills.map((s) => s.dirName),
    commands: selectedCommands.map((c) => c.fileName),
    agents: installedAgents.map((a) => a.fileName),
    known: catalogIds(catalog),
  });

  const parts = [];
  if (selectedSkills.length > 0) parts.push(`${selectedSkills.length} skill(s)`);
  if (selectedCommands.length > 0) parts.push(`${selectedCommands.length} command(s)`);
  if (installedAgents.length > 0) parts.push(`${installedAgents.length} agent(s)`);
  console.log(`\n  ${chalk.green("✔")} ${chalk.bold(`${parts.join(", ")} installed.`)} ${chalk.dim(`Tracked in .claude/${MANIFEST_FILE}`)}\n`);
}

main().catch((err) => {
  if (err.name === "ExitPromptError") {
    console.log("\n  Cancelled.\n");
    process.exit(0);
  }
  console.error(`\n  ${chalk.red("Error:")} ${err.message}\n`);
  process.exit(1);
});
