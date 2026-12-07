# Content Collections — Build-Time and Live

Type-safe, schema-validated content from files or remote sources. Build-time collections live in `src/content.config.ts`; live collections in `src/live.config.ts`.

## Contents

- Defining collections
- Loaders
- Querying and rendering
- Generating pages from a collection
- Schema patterns (zod 4)
- References between collections
- Live collections — per-request data
- When a collection is the wrong tool
- Rules

## Defining Collections

Every collection needs a **loader**. The schema is optional, but always write one — it turns a frontmatter typo into a build error instead of a broken page.

```ts
// src/content.config.ts
import { defineCollection } from 'astro:content';
import { z } from 'astro/zod';
import { glob, file } from 'astro/loaders';

const guides = defineCollection({
  loader: glob({ pattern: '**/*.{md,mdx}', base: './src/content/guides' }),
  schema: z.object({
    title: z.string(),
    description: z.string(),
    pubDate: z.coerce.date(),
    featured: z.boolean().default(false),
  }),
});

const authors = defineCollection({
  loader: file('./src/data/authors.json'),   // each entry needs a unique `id`
  schema: z.object({
    id: z.string(),
    name: z.string(),
    website: z.url(),
  }),
});

export const collections = { guides, authors };
```

## Loaders

| Loader | Reads | Notes |
|---|---|---|
| `glob({ pattern, base })` | A directory of `.md`, `.mdx`, `.json`, `.yaml`, `.toml` | `id` comes from the file path |
| `file(path)` | One JSON/YAML/TOML file holding many entries | Every entry **must** have a unique `id` |
| Custom loader | An API, a database, a feed | Runs at build; output is schema-validated |

## Querying and Rendering

```astro
---
import { getCollection, getEntry, render } from 'astro:content';

const all = await getCollection('guides');
const featured = await getCollection('guides', ({ data }) => data.featured);
const intro = await getEntry('guides', 'getting-started');

const { Content, headings } = await render(intro);
---

<h1>{intro.data.title}</h1>
<Content />
```

```ts
// BAD — removed in v6
const { Content } = await entry.render();

// GOOD
import { render } from 'astro:content';
const { Content } = await render(entry);
```

## Generating Pages From a Collection

```astro
---
// src/pages/guides/[slug].astro
import { getCollection, render } from 'astro:content';
import Base from '../../layouts/Base.astro';

export async function getStaticPaths() {
  const guides = await getCollection('guides');
  return guides.map((guide) => ({
    params: { slug: guide.id },
    props: { guide },
  }));
}

const { guide } = Astro.props;
const { Content } = await render(guide);
---

<Base title={guide.data.title}>
  <h1>{guide.data.title}</h1>
  <Content />
</Base>
```

Pass the entry through `props` so the page does not query again.

## Schema Patterns (zod 4)

Astro 7 ships zod 4 via `astro/zod`. String formats are top-level: `z.email()`, `z.url()`, `z.uuid()`.

```ts
// BAD — zod 3 style, deprecated in zod 4
email: z.string().email(),

// GOOD
email: z.email(),
```

```ts
schema: z.object({
  startDate: z.coerce.date(),                       // frontmatter string → Date
  level: z.enum(['beginner', 'intermediate', 'advanced']),
  tags: z.array(z.string()).default([]),
  priceFrom: z.number(),
  priceTo: z.number(),
}).refine((d) => d.priceFrom <= d.priceTo, {
  error: 'priceFrom cannot exceed priceTo',
  path: ['priceFrom'],
}),
```

Use `image()` from the schema context for a local image path. It gives `<Image />` an optimizable `ImageMetadata`, not a bare string.

```ts
const products = defineCollection({
  loader: glob({ pattern: '**/*.md', base: './src/content/products' }),
  schema: ({ image }) => z.object({
    name: z.string(),
    cover: image(),
  }),
});
```

## References Between Collections

```ts
import { defineCollection, reference } from 'astro:content';

const guides = defineCollection({
  loader: glob({ pattern: '**/*.md', base: './src/content/guides' }),
  schema: z.object({
    title: z.string(),
    author: reference('authors'),             // validated at build
    related: z.array(reference('guides')).default([]),
  }),
});
```

```astro
---
const guide = await getEntry('guides', 'getting-started');
const author = await getEntry(guide.data.author);
---
```

## Live Collections — Per-Request Data

Data that must be fresh on every request goes in `src/live.config.ts` with `defineLiveCollection()`. The loader runs at request time, so the route must be on-demand.

```ts
// src/live.config.ts
import { defineLiveCollection } from 'astro:content';
import { inventoryLoader } from './features/inventory/loader';

const stock = defineLiveCollection({ loader: inventoryLoader() });

export const collections = { stock };
```

Live queries **return** errors instead of throwing.

```astro
---
export const prerender = false;
import { getLiveEntry } from 'astro:content';
import { LiveEntryNotFoundError } from 'astro/content/runtime';

const { entry, error } = await getLiveEntry('stock', Astro.params.id!);

if (error instanceof LiveEntryNotFoundError) return Astro.rewrite('/404');
if (error) throw error;
---
```

`getLiveCollection(name, filter)` returns `{ entries, error }`. Keep slow-changing content in build-time collections; use live collections only for data like stock or availability.

## When a Collection Is the Wrong Tool

Collections suit hundreds to low thousands of file-backed entries. They are **not** a database. Use a real datastore when you need:

- Tens of thousands of rows
- Query-time filtering across many fields
- Writes from users or a scheduled job
- Joins

A common split: collections for editorial content, a database (or an API) for transactional data, queried in `getStaticPaths` or per request.

## Rules

1. Always give a collection a zod schema.
2. Import `z` from `astro/zod`; use zod 4 top-level formats (`z.email()`, `z.url()`).
3. Use `z.coerce.date()` for frontmatter dates.
4. Use `image()` for local images so `<Image />` can optimize them.
5. Use `reference()` instead of raw ids — it validates the target exists.
6. Import `render` from `astro:content`; `entry.render()` no longer exists.
7. Filter inside `getCollection`'s callback.
8. Check `error` on every live query; never assume `entry` is defined.
9. Do not model high-volume transactional data as a collection.
