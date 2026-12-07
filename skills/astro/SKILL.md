---
name: astro
category: Frontend
description: "MUST USE when writing or editing Astro files (.astro), pages, layouts, components, islands, or astro.config; when adding React components to an Astro site; or when working on content collections, live collections, static vs on-demand rendering, the prerender export, adapters, the Node standalone server, astro:env, server islands, route caching, Astro Actions, i18n routing, or astro:assets images. Covers Astro 7.4 (Vite 8, Rust compiler, JSX whitespace, Sätteri Markdown, removed @astrojs/db, reserved src/fetch.ts), every client:* directive, why islands cannot share React Context and the nanostores answer, server-only frontmatter, serializable props, content.config.ts loaders with zod 4, static-by-default rendering, real 404s, and image optimization."
tracks: astro@7.4, @astrojs/node@11
metadata:
  gate-paths: "**/*.astro, **/astro.config.*"
---

# Astro — Islands, Content, Rendering

Content-first web framework. Static HTML by default, JavaScript only where you opt in. Baseline is **Astro 7.4** (Vite 8, Rust compiler, zod 4) with `@astrojs/node` 11.

Astro fits content-driven sites where first load matters. It does **not** fit app-shaped surfaces (dashboards, collaborative tools). If a surface is truly app-shaped, make it one island or a separate SPA.

Titles, canonicals, hreflang, sitemaps, JSON-LD and Core Web Vitals live in the `web-seo` skill.

## Quick Reference — When to Load What

| Working on… | Read |
|---|---|
| `client:*` directives, hydration cost, state across islands | ISLANDS.md |
| `content.config.ts`, loaders, zod schemas, `render()`, live collections | CONTENT-COLLECTIONS.md |
| Static vs on-demand, `prerender`, `getStaticPaths`, 404s, server islands, route cache, i18n | RENDERING.md |
| `@astrojs/node`, standalone server, Docker, `astro:env`, cache headers | NODE.md |
| Forms, mutations, `defineAction`, progressive enhancement | ACTIONS.md |
| `<Image />`, `<Picture />`, `layout`, `priority`, remote images | IMAGES.md |

## Critical Gotchas

### 1. Framework Components Are Static by Default

No `client:*` directive means **zero JavaScript ships**. The component renders to HTML and its `onClick` silently does nothing.

```astro
---
import SearchFilter from '../features/search/components/SearchFilter.tsx';
---

<!-- BAD: renders, but every handler is inert -->
<SearchFilter items={items} />

<!-- GOOD: opt in to hydration -->
<SearchFilter client:visible items={items} />
```

If interactivity "doesn't work", check for a missing directive first.

### 2. Reach for `<script>` Before a React Island

A menu toggle or a gallery arrow is ten lines of `<script>` in the `.astro` file. Astro bundles and dedupes it. A React island for the same thing ships React to every visitor.

```astro
<button id="menu-toggle" aria-expanded="false">Menu</button>
<script>
  const toggle = document.getElementById('menu-toggle')!;
  toggle.addEventListener('click', () => {
    const open = toggle.getAttribute('aria-expanded') === 'true';
    toggle.setAttribute('aria-expanded', String(!open));
  });
</script>
```

### 3. Islands Cannot Share React Context

Each island is a **separate React root**. A provider in one island does not wrap another.

```astro
<!-- BAD: two isolated roots — the provider does not wrap the consumer -->
<CartProvider client:load />
<AddToCartButton client:load />
```

Fix in order: **(a)** make it one island whose root owns the state, or **(b)** use nanostores for state shared by islands far apart on the page. See ISLANDS.md.

### 4. Frontmatter Runs on the Server

The `---` fence runs at build (prerendered page) or per request (on-demand page). No `window`, no `document`, no re-run on interaction.

```astro
---
const posts = await getPosts();      // server only

// BAD: no window here — the build crashes
const width = window.innerWidth;
---
```

Browser-only code belongs in an island or a `<script>` tag.

### 5. Island Props Must Be Serializable

Props cross a server→client boundary. Plain objects, strings, numbers, arrays, `Map`, `Set`, `Date`, `URL`, `RegExp`, `BigInt` and typed arrays pass. **Functions do not.**

```astro
<!-- BAD -->
<EventList client:load events={events} onSelect={(e) => book(e)} />

<!-- GOOD: pass data; keep behaviour inside the island -->
<EventList client:load events={events} />
```

### 6. `.tsx` Cannot Import `.astro`

The boundary is one-way. A `.astro` file may render a `.tsx` component, never the reverse. Pass Astro markup down as children or slots.

### 7. Static Is the Default — On-Demand Is Opt-In Per Route

`output: 'static'` (the default) prerenders everything. A route rendered per request needs **an adapter** plus an explicit opt-out.

```astro
---
// src/pages/search.astro
export const prerender = false;
---
```

Keep indexable pages static. See RENDERING.md.

### 8. `client:only` Skips SSR and Needs the Framework Name

```astro
<!-- BAD: Astro cannot infer the renderer -->
<StoreMap client:only />

<!-- GOOD -->
<StoreMap client:only="react" />
```

Only for components that touch `window` at module scope. It ships an empty shell to crawlers — never use it for indexable content.

### 9. A Missing Item Is a Real 404

```astro
---
export const prerender = false;
const product = await getProduct(Astro.params.slug!);

// BAD: empty page with status 200 — indexed as a soft 404
// GOOD
if (!product) return Astro.rewrite('/404');
---
```

### 10. Content Config Lives at `src/content.config.ts` With a Loader

```ts
import { defineCollection } from 'astro:content';
import { z } from 'astro/zod';
import { glob } from 'astro/loaders';

const posts = defineCollection({
  loader: glob({ pattern: '**/*.md', base: './src/content/posts' }),
  schema: z.object({ title: z.string(), date: z.coerce.date() }),
});

export const collections = { posts };
```

`render(entry)` is a standalone import from `astro:content` — `entry.render()` is gone. See CONTENT-COLLECTIONS.md.

### 11. v7 — The Rust Compiler Is Strict About HTML

Unclosed tags now **error**. Invalid nesting (a `<div>` inside a `<p>`) is no longer auto-corrected; it reaches the browser as written.

### 12. v7 — Whitespace Follows JSX Rules

`compressHTML` now defaults to `'jsx'`: whitespace and line breaks **between** elements are removed.

```astro
<!-- BAD in v7: renders "helloworld" -->
<span>hello</span>
<span>world</span>

<!-- GOOD -->
<span>hello</span>{' '}
<span>world</span>
```

A space between two elements on the same line is kept. `compressHTML: true` restores the v6 behaviour site-wide.

### 13. v7 — Removed APIs and Reserved Filenames

| Gone in v7 | Use instead |
|---|---|
| `@astrojs/db` | `node:sqlite`, Drizzle, or your own data layer |
| remark/rehype as the default | Sätteri; for unified plugins install `@astrojs/markdown-remark` **and** set `markdown.processor: unified({...})` |
| `TRANSITION_*` constants and `isTransition*Event` helpers | event name strings (`'astro:after-swap'`) |

`src/fetch.ts` is **reserved** for advanced routing. Rename an unrelated file, or set `fetchFile` in config.

Remove the now-stable flags `experimental.queuedRendering`, `rustCompiler` and `advancedRouting`; move `experimental.logger` to top-level `logger`.

Astro 7 needs **Node v22.23.4 or newer**, even-numbered majors only — v23 is unsupported. Pin it in CI and the container image.

### 14. Env Vars Go Through `astro:env`

```ts
// BAD: untyped, unvalidated, adapter-specific
const url = process.env.API_URL;

// GOOD: declared in env.schema, validated at startup
import { API_URL } from 'astro:env/server';
```

See NODE.md.

## When to Use What

| Decision | Use |
|---|---|
| Page that must rank | `.astro` page, static |
| Toggle, accordion, menu | `<script>` in the `.astro` file |
| Interactive widget on an indexable page | React island, `client:visible` |
| Above-the-fold control | `client:load` |
| Only interactive on mobile | `client:media="(max-width: 50em)"` |
| Touches `window` at module scope | `client:only="react"` — never indexable content |
| Per-user fragment on a static page | Server island — `server:defer` + fallback slot |
| Many pages from one data source | `getStaticPaths()` |
| Markdown/MDX/JSON/YAML content | Content collection, `glob()` or `file()` |
| Data that changes per request | `prerender = false` + adapter, or a live collection |
| Form submission / mutation | Astro Action + `Astro.getActionResult` |
| State across two islands | nanostores — never React Context |

## Project Structure

```
src/
  pages/                    # routes only — thin: fetch, then hand to a feature component
  layouts/                  # Base.astro owns <html> and <head>
  features/
    <feature>/
      components/           # .astro (zero JS) and .tsx (islands)
      api/                  # fetch + zod parse at the edge
      schemas/
  shared/components/        # Header.astro, Footer.astro
  i18n/                     # one typed strings object per locale
  actions/index.ts          # Astro Actions barrel
  content.config.ts
  middleware.ts
```

Area first, kind second. The extension tells you the cost: `.astro` ships zero JS, `.tsx` with a directive is an island. Keep every file under 200 lines — split a long page into feature components.

## Rules

1. **Always** default to `.astro` components; use `<script>` before a React island.
2. **Always** add an explicit `client:*` to a framework component that must be interactive; prefer `client:visible`.
3. **Never** use `client:only` for content that must be indexed.
4. **Never** rely on React Context across islands. One island, or nanostores.
5. **Never** pass functions as island props.
6. **Never** touch `window` / `document` / `localStorage` in frontmatter.
7. **Never** import a `.astro` component inside a `.tsx` file.
8. **Always** keep indexable pages static; add `prerender = false` only where per-request data is required, with an adapter installed.
9. **Always** return a real 404 for a missing item — never an empty 200.
10. **Always** define collections in `src/content.config.ts` with a loader and a zod schema; use `render(entry)`.
11. **Always** render images through `<Image />` / `<Picture />` with a `layout`; allowlist remote hosts.
12. **Always** use Astro Actions for mutations, so forms work without JavaScript.
13. **Always** read env vars from `astro:env`, never `process.env`.
14. **Always** parse external API responses with zod at the fetch edge.
15. **Never** write a file over 200 lines; split pages into feature components.
16. **v7:** close every tag, expect JSX whitespace, never create an unrelated `src/fetch.ts`, never reach for `@astrojs/db`.

## Reference Files

- **ISLANDS.md** — read when adding interactivity or deciding what ships to the browser. Covers every `client:*` directive and its options, the hydration cost model, why islands are isolated roots, nanostores with `useStore`, nesting frameworks, slots across the boundary, island sizing, and vanilla `<script>`.
- **CONTENT-COLLECTIONS.md** — read when modelling or querying content. Covers `content.config.ts`, the `glob()` and `file()` loaders, zod 4 schema patterns, `image()`, `reference()`, `getCollection`/`getEntry`/`render()`, live collections with their `{ entry, error }` shape, and when a database is the right tool.
- **RENDERING.md** — read when deciding how a route renders. Covers `static` vs `server` output, the `prerender` export, adapters, `getStaticPaths` with `paginate()`, on-demand routes and real 404s, endpoints, server islands, route caching (`cache` + `routeRules`), redirects, and i18n routing with `getRelativeLocaleUrl`.
- **NODE.md** — read when deploying to a Node server or adding env vars. Covers `@astrojs/node` standalone vs middleware, `HOST`/`PORT`, a container build, `astro:env` with `envField` and `getSecret`, and `Cache-Control` on on-demand pages.
- **ACTIONS.md** — read when writing a form or mutation. Covers `defineAction`, zod `input`, `accept: 'form'`, the `{ data, error }` shape, `isInputError`, `ActionError` codes, `Astro.getActionResult` with POST-redirect-GET, and namespacing.
- **IMAGES.md** — read when rendering images. Covers `<Image />` vs `<Picture />`, `layout` modes and generated `srcset`, `priority`, `src/` vs `public/` vs remote, `image.domains`/`remotePatterns` and `inferSize`, the runtime `/_image` cost on on-demand pages, and `getImage()`.
