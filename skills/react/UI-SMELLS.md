# UI Smells — Audit Before You Ship a Screen

Every flourish must tell the user where they are, what state things are in, or
what to do next. If it does none of those, it is decoration. Cut it.

## Contents

- Leaked context in copy
- Hype copy
- Fake status badges
- Eyebrow labels
- Card inside card
- Emoji as icons
- The default palettes
- Audit checklist
- Rules

## Leaked Context in Copy

What you were told while building is not what the user needs to read. Check
every string against the prompt, the ticket and the schema.

```tsx
// BAD — the build constraint, the client brief and a DB field, shown to users
<p>All files are processed locally in your browser.</p>
<h1>One campus. One app.</h1>
<Button>Save 3 contacts as known people</Button>   {/* relation: "known" */}
<p>Your upload is in the queue.</p>                 {/* the server's state */}

// GOOD — the user's task, in the user's words
<h1>Files</h1>
<Button>Save 3 contacts</Button>
<p>Your report will be ready in about a minute.</p>
```

## Hype Copy

```tsx
// BAD
<h1>Supercharge your team's velocity with next-gen issue tracking</h1>
<p>Welcome back, Alex! Ready to unleash today's potential?</p>
<Button>Add a reference</Button>
<p>Add a reference to something whose value you know, then type its value.</p>
<Button disabled>Select items to import</Button>

// GOOD
<h1>Open issues</h1>
<Button>Add a known value</Button>
<Button disabled>Import</Button>   {/* the empty selection explains itself */}
```

- Banned verbs: elevate, supercharge, unleash, unlock, empower, streamline, transform.
- Banned shape: "It's not just X — it's Y."
- A hint that repeats its button is noise. Rename the button instead.

## Fake Status Badges

A badge marks a state that is **not** the normal one. A pulse marks work in flight.

```tsx
// BAD — always true while logged in; pulsing for nothing
<span className="animate-pulse rounded-full bg-success" /> Active
<Badge>Live</Badge>      {/* on a page that never updates */}

// GOOD — shown only when it matters
{status === "offline" && <Badge variant="destructive">Disconnected</Badge>}
{pending > 0 && <Badge>Syncing ({pending} left)</Badge>}
```

## Eyebrow Labels

```tsx
// BAD — tiny mono caps above every heading
<p className="font-mono text-xs uppercase tracking-widest">01 // Configuration</p>
<h2>Project settings</h2>

// GOOD
<h2>Project settings</h2>
```

Mono text is for real code, ids and serial numbers.

## Card Inside Card

```tsx
// BAD — every block boxed, boxes in boxes, a dozen equal tiles
<Card><Card><Card>…</Card></Card></Card>

// GOOD — space, a divider or a heading separates; the main work area is biggest
<section className="space-y-6">
  <h2>Recent orders</h2>
  <OrdersTable />
</section>
```

## Emoji as Icons

```tsx
// BAD
<h3>🚀 Fast performance</h3>
<NavLink>✨ Workflows</NavLink>

// GOOD — one icon set, and only where the icon adds meaning
<NavLink><Workflow className="size-4" /> Workflows</NavLink>
```

## The Default Palettes

- **First default:** indigo/violet buttons (`#6366f1`, `#8b5cf6`), diagonal
  gradients, blurry glow blobs, glass blur.
- **Second default** (the fix that became a cliché): cream paper background,
  editorial serif with a mono font, terracotta or sage accents, `//` headings.

Use the repo's design tokens. With none, pick neutrals plus
one flat accent that suits the domain. A stock tracker is not a magazine.

## Audit Checklist

Before calling a screen done, read it once as the user and answer:

1. Does any string mention the stack, the prompt, the brief or a field name?
2. Does any heading or button sell instead of name?
3. Does any badge show a normal, permanent state? Does anything pulse while idle?
4. Is there a label above a heading that the heading already covers?
5. Is any box only there to group things that spacing would group?
6. Is there an emoji in a heading, button or nav item?
7. Is any gradient, blur or glow doing a job a flat colour could do?

Any "yes" is a fix, not a style choice.

## Rules

- **Always** run the audit checklist on a new or redesigned screen.
- **Never** put build details, prompt wording or schema names in user-facing text.
- **Never** show a badge for a normal state, or animate one for idle work.
- **Never** use emoji in headings, buttons or navigation.
- **Never** reach for purple gradients or the cream-and-serif look by default.
- **Prefer** spacing and type size over borders and cards to separate content.
