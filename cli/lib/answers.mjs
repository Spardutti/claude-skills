import { confirm } from "@inquirer/prompts";
import { STACKS } from "./stacks.mjs";

export const YES = process.argv.includes("--yes");

export function confirmOrDefault(options) {
  return YES ? options.default : confirm(options);
}

export function stacksFromArgs(argv) {
  const arg = argv.find((a) => a.startsWith("--stacks="));
  if (!arg) return null;
  const ids = arg.slice("--stacks=".length).split(",").filter(Boolean);
  const unknown = ids.filter((id) => !STACKS.some((s) => s.id === id));
  if (unknown.length > 0) {
    throw new Error(`Unknown stack: ${unknown.join(", ")}. Known: ${STACKS.map((s) => s.id).join(", ")}`);
  }
  return STACKS.filter((s) => ids.includes(s.id));
}
