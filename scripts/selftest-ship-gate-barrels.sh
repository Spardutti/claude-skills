#!/usr/bin/env bash
[ -n "${SELFTEST_SANDBOX:-}" ] || { echo "$(basename "$0"): run it through scripts/gauntlet-selftest.sh, never on its own" >&2; exit 1; }
# ship-gate cases for folder index barrels. Sourced by gauntlet-selftest.sh.

barrels() {  # barrels <label> <every flagged file, or "none"> <exit code>
  N=$((N+1))
  out=$(bash "$SG" 2>&1); rc=$?
  got=$(printf '%s\n' "$out" | sed -n '/^BARRELS — /,/^  A change behind/p' | sed '1d;$d' | sed 's/^  //' | sort)
  [ -z "$got" ] && got=none
  want=$(printf '%s\n' "$2" | sort)
  if [ "$got" = "$want" ] && [ "$rc" = "$3" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else FAIL=$((FAIL+1)); printf '  FAIL %s\n       want exit %s:\n%s\n       got exit %s:\n%s\n' "$1" "$3" "$want" "$rc" "$got"
  fi
}

echo "ship-gate barrels"
newrepo sg_barrels
echo "GAUNTLET_MUTATE='true'" > .claude/gauntlet.conf
echo '{}' > package.json
mkdir -p src/features/cart/components src/lib/keys src/lib/small src/db/schema packages/ui/src
echo "export const Cart = 1" > src/features/cart/components/Cart.tsx
echo "export { Cart } from './components/Cart'" > src/features/cart/index.ts
echo "export const users = 1" > src/db/schema/users.ts
echo "export * from './users'" > src/db/schema/index.ts
echo '{"name":"ui","main":"src/index.ts"}' > packages/ui/package.json
echo "export * from './button'" > packages/ui/src/index.ts
for k in a b c d e f g h; do echo "export const $k = 1" > "src/lib/keys/$k.ts"; done
{ for k in a b c d e f g h; do echo "import { $k } from './$k'"; done; echo "export const keys = { a, b, c, d, e, f, g, h }"; } > src/lib/keys/index.ts
{ for k in a b c d e f g h; do echo "import { $k } from '@/lib/keys/$k'"; done; echo "export const page = [a, b, c, d, e, f, g, h]"; } > src/lib/small/index.ts
git add -A; git commit -qm legacy; git branch develop
git checkout -qb feature
echo "export const Cart = 2" > src/features/cart/components/Cart.tsx
barrels "an old barrel and an old merging index fail a diff that never touched them" \
"src/features/cart/index.ts
src/lib/keys/index.ts" 1

git rm -q src/features/cart/index.ts src/lib/keys/index.ts; git commit -qm unbarrel
echo "export const Cart = 3" > src/features/cart/components/Cart.tsx
barrels "Drizzle's schema index, a package entry and a route page importing 8 modules from elsewhere pass" none 0
