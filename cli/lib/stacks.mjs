export const STACKS = [
  { id: "react", name: "React front end", about: "a web UI in React", skills: ["react", "tanstack-query", "tanstack-router", "typescript-best-practices"] },
  { id: "express", name: "Express API", about: "a Node back end on Express", skills: ["express", "drizzle-orm", "sql", "typescript-best-practices"] },
  { id: "fastapi", name: "FastAPI", about: "a Python API on FastAPI", skills: ["fastapi", "sql"] },
  { id: "django", name: "Django", about: "a Python back end on Django REST", skills: ["drf-best-practices", "sql"] },
  { id: "astro", name: "Astro site", about: "a content site in Astro", skills: ["astro", "web-seo", "typescript-best-practices"] },
  { id: "docker", name: "Docker", about: "the app runs in containers", skills: ["docker-best-practices"] },
  { id: "core", name: "Core only", about: "no framework: scripts, CLIs, tooling", skills: [] },
];

// Only Foundations go into every project; a skill no stack claims goes nowhere by default.
export function isAlwaysSkill(skill) {
  return skill.category === "Foundations" && !STACKS.some((s) => s.skills.includes(skill.dirName));
}

export function installedStacks(manifest) {
  const have = new Set(manifest?.skills ?? []);
  return STACKS.filter((s) => s.skills.length > 0 && s.skills.every((n) => have.has(n)));
}

// Known to the last install but not kept means the user removed it; an old manifest without `known` knew everything.
function removedOnPurpose(manifest, ids, kept) {
  if (!manifest) return new Set();
  const known = new Set(manifest.known ?? ids);
  return new Set(ids.filter((id) => known.has(id) && !kept.includes(id)));
}

export function defaultSelection(catalog, manifest, pickedStacks) {
  const picked = new Set(pickedStacks.flatMap((s) => s.skills));
  const unticked = new Set(installedStacks(manifest).filter((s) => !pickedStacks.includes(s)).flatMap((s) => s.skills));
  const keptSkills = (manifest?.skills ?? []).filter((n) => picked.has(n) || !unticked.has(n));
  const droppedSkills = removedOnPurpose(manifest, catalog.skills.map((s) => s.dirName), keptSkills);
  const skillIds = new Set([...keptSkills, ...picked]);
  for (const s of catalog.skills) if (isAlwaysSkill(s) && !droppedSkills.has(s.dirName)) skillIds.add(s.dirName);

  const keptCommands = manifest?.commands ?? [];
  const droppedCommands = removedOnPurpose(manifest, catalog.commands.map((c) => c.fileName), keptCommands);
  return {
    skills: catalog.skills.filter((s) => skillIds.has(s.dirName)),
    commands: catalog.commands.filter((c) =>
      keptCommands.includes(c.fileName) || (!c.picker && !droppedCommands.has(c.fileName))),
  };
}

export function describeStacks(catalog) {
  const always = catalog.skills.filter(isAlwaysSkill).map((s) => s.dirName);
  const commands = defaultSelection(catalog, null, []).commands.map((c) => c.fileName.replace(/\.md$/, ""));
  const width = Math.max(...STACKS.map((s) => s.id.length));
  return [
    "Stacks (pass ids to --stacks):",
    ...STACKS.map((s) => `  ${s.id.padEnd(width)}  ${s.about}: ${s.skills.join(", ") || "nothing extra"}`),
    "",
    `Always: ${always.join(", ")}`,
    `Commands: ${commands.join(", ")}`,
  ].join("\n");
}
