---
name: design-variants
category: Foundations
description: "Use when asked to design, redesign or explore a UI, screen, panel or component and the user wants options — 'give me some designs', 'redesign this', 'what could this look like', /design-variants. Three blind designer agents each sketch one fast, clearly different design from the same brief; one artifact page shows them side by side; the user picks a base and the parts to steal, and one designer polishes that into a finished design with every state (empty, full, long names, loading, error)."
---

# Design Variants — Three Fast Sketches, Then One Polish

Exploring and finishing are two jobs. Sketches must be fast and far apart, so
the user can react to real options. Only the one they pick gets the full work:
every state, accessibility, stress data.

## Contents

1. Files
2. Step 1 — Brief
3. Step 2 — Directions
4. Step 3 — Sketch
5. Step 4 — Compare page
6. Step 5 — Stop
7. Step 6 — Polish
8. Rules

## 1. Files

- `DESIGNER.md` — the designer's instructions, sketch mode and polish mode.
- `UX-FLOOR.md` — the rules the polished design meets. Sketches skip it.

`<skill-dir>` below is the directory holding this file.

## 2. Step 1 — Brief

Write the brief in the work folder (the session scratchpad if one is listed,
else `.claude/design-variants/<slug>/`) as `brief.txt`. It is the **only**
context designers get, so it must stand alone:

```markdown
# Brief: Map layers panel
**What it is:** Side panel listing map layers for a mission area; toggle, locate, manage.
**Who uses it:** Analysts on desktop, often with 10–50 layers.
**Main task:** Find one layer and show only it.
**Must change:** More layers visible at once; names not truncated.
**Content:** (the real list, verbatim — never "some layers")
**Look today:** bg #141b2a, panel #1a2233, text #e8edf5, accent #f0a030, 8px radius.
**Out of scope:** The map itself.
```

- Copy real content from screenshots or code. Invented data is a last resort.
- If the main task or the user is unknowable, ask one question. Otherwise go.

## 3. Step 2 — Directions

Write all three directions **in one pass**. Each one is a **bet** (what the page
is really for) plus a **look** (how it should feel). Make the three far apart on
both — the point of this round is range, not polish.

```markdown
## A — Spreadsheet
Bet: power users scan and compare many layers at once.
Look: today's look, tighter. Dense rows, small type, no decoration.

## B — Map legend
Bet: a layer belongs to a place; people find it by where it is.
Look: break today's look. Large type, generous space, colour carries meaning.

## C — Quick switcher
Bet: people know the name; they want one layer, now.
Look: break today's look. One big search field, results as cards.
```

```markdown
## B — BAD: same look as A, only the list body differs
Bet: a layer belongs to a place.
Look: today's look.
```

- At most **one** direction keeps today's look. The others break it on purpose.
- Two directions that would lead to the same page are one. Rewrite one.
- Never say where a control goes. The designer decides the layout.
- Ban, unless today's look uses them: purple-to-blue gradients, Inter as the
  only face, emoji markers, everything centred, cream paper with a serif.

## 4. Step 3 — Sketch

Spawn **three** `general-purpose` agents in **one message**, one per direction.
Each prompt holds only:

1. "Read `<skill-dir>/DESIGNER.md` and follow **Sketch mode**."
2. The brief's path.
3. Its one direction — never the other two.
4. Its output path: `A.html` (`B.html`, `C.html`) in the work folder.

Never pass the conversation, your favourite, or why the user wants it.

## 5. Step 4 — Compare page

Write `index.html` in the work folder and publish it as **one** artifact with
the three sketches as supporting files.

- One card per direction: its name, bet and look, then an
  `<iframe src="A.html" title="Design A">` at the real component size, the
  designer's one-line idea and tradeoff, and an "open full size" link.
- No ranking and no scores. The user judges.

## 6. Step 5 — Stop

Stop and ask: which sketch is the base, and which parts to steal from the
others. Never pick for the user. If none fit, write three new directions from
what they said and sketch again.

## 7. Step 6 — Polish

Spawn **one** fresh `general-purpose` agent. Its prompt holds only:

1. "Read `<skill-dir>/DESIGNER.md` and follow **Polish mode**. Your UX floor is
   `<skill-dir>/UX-FLOOR.md`."
2. The brief's path, the base file, each named part and the file it comes from.
3. The output path: `final.html` in the work folder.

Open `final.html` and click through every state yourself. Send real problems
back once. Then republish the artifact with `final.html` on top.

## 8. Rules

- Always write the brief to a file before spawning anyone.
- Always write the three directions in one pass, each a bet plus a look, far apart.
- Always let at least two directions break today's look.
- Always spawn the three sketchers in one message, blind to each other.
- Never ask a sketch for states, stress data or accessibility work — that is polish.
- Always publish one compare page, not three artifacts.
- Never design a variant yourself — you hold the context they must not have.
- Never rank the sketches or pick the base for the user.
