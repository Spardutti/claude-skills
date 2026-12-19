---
name: code-structure
category: Foundations
description: "Use when creating or editing any code file in any language: where a new file goes (feature folders), how to split files and functions, and whether to extract a shared helper. Covers the feature-folder layout, one job per unit, and the Rule of Three. Size limits are enforced by the ship gate and lint, not here."
---

# Code Structure

Scripts check every number: file length (ship gate), function length, parameters and nesting (lint).
This skill covers what no script can judge: where code goes, and when to split or extract.

## Where a new file goes

Group by feature first, then by kind. Never sort the whole app by kind.

```
src/
  features/
    orders/
      components/OrderRow.tsx
      components/OrderRow.test.tsx   # a test sits beside the file it tests
      hooks/useOrderTotals.ts
      queries/orders.ts
      api/orders.ts
      schemas/order.ts
    billing/
      ...
  shared/
    components/Button.tsx            # used by two or more features
```

- **Kind folders:** `components/ hooks/ queries/ api/ schemas/ types/ utils/ stores/`. A backend adds `routes/ controllers/ services/ middleware/ models/`.
- **A feature's root holds only its entry file.** Everything else sits in a kind folder.
- **Shared code** goes in `shared/<kind>/`, and only once a second feature uses it.
- **No barrels.** Import each file directly; never re-export a folder through `index`.
- **Python services:** `<domain>/routers/ services/ schemas/ models/`; tests live under `tests/`, mirroring the app.
- **Python feature imports** are checked only when `pyproject.toml` has an import-linter contract. Add one; put accepted old imports in `ignore_imports`.

```toml
[tool.importlinter]
root_package = "app"

[[tool.importlinter.contracts]]
name = "Features are independent"
type = "independence"
modules = ["app.orders", "app.billing"]
```
- **A new top-level folder for code** needs a reason. The gate rejects it unless `GAUNTLET_LAYOUT` in `.claude/gauntlet.conf` allows it.

## When to split

Describe the unit in one sentence. If it needs "and", it has two jobs.

```
"fetches the orders"                              → one job
"fetches the orders AND formats them for export"  → two jobs, split
```

Keep code together when both parts always change together, for the same reason.

## When to extract

Similar-looking code is not a reason to extract. A shared helper must:

1. Appear **3 or more times** with the same intent, not just the same shape.
2. Be nameable for **what** it does (`calculateTax`, not `processWithFlags`).
3. Fit every caller **without a boolean or mode parameter**.

```python
# BAD: one function bent by a flag
def send(user, kind): ...

# GOOD: two purpose-named functions
def send_welcome(user): ...
def send_password_reset(user): ...
```

## Rules

1. **Always group by feature, then by kind** — never a top-level `components/` or `services/` for the whole app.
2. **Always put a test beside the file it tests** (Python: under `tests/`, mirroring the app).
3. **Never re-export through an index file** — import each file directly.
4. **Never move code to `shared/`** until a second feature uses it.
5. **One job per unit** — if the one-sentence description needs "and", split it.
6. **Separate computation from side effects** — a function either decides or does.
7. **Never extract on the second copy** — wait for the third, with the same intent.
8. **Never add a boolean or mode parameter** to make a helper fit a new caller — write two functions.
9. **Never wrap one call in a helper used once** — a named step or component with one caller is fine.
10. **Inline a wrong abstraction** before patching it with more parameters.

For worked examples, read AVOID-ABSTRACTIONS.md (extraction) or SINGLE-RESPONSIBILITY.md (splitting).
