import { execFileSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";

const INDEX = /(^|\/)index\.[cm]?[jt]sx?$/;
const LOCAL_REEXPORT = /^[ \t]*export\b[^'";]*?\bfrom\s*['"](\.|@\/|~\/)/m;
const SIBLING_IMPORT = /^[ \t]*import\b[^'";]*?\bfrom\s*['"]\.\//gm;
// An index merging this many of its own folder's modules (query-key factories do) reruns every test of each.
const AGGREGATE = 8;

function packageEntry(file) {
  for (const dir of [dirname(file), dirname(dirname(file))]) {
    const pkg = join(dir, "package.json");
    if (!existsSync(pkg)) continue;
    const { main, module, types, exports } = JSON.parse(readFileSync(pkg, "utf8"));
    return Boolean(main || module || types || exports);
  }
  return false;
}

// Drizzle requires schema/index.ts, and a published package needs its entry point.
function isBarrel(file) {
  if (!INDEX.test(file) || /(^|\/)schema\/index\.ts$/.test(file) || !existsSync(file)) return false;
  const text = readFileSync(file, "utf8");
  const merges = (text.match(SIBLING_IMPORT) ?? []).length >= AGGREGATE;
  return (LOCAL_REEXPORT.test(text) || merges) && !packageEntry(file);
}

const tracked = execFileSync("git", ["ls-files", "--cached", "--others", "--exclude-standard"], { encoding: "utf8" }).split("\n");
const found = tracked.filter((f) => !/(^|\/)node_modules\//.test(f) && isBarrel(f));
for (const f of found) console.log(f);
process.exit(found.length ? 1 : 0);
