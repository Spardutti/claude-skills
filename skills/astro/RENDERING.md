# Rendering — Static, On-Demand, Server Islands, i18n

Astro is static by default. Everything rendered per request is an explicit, per-route opt-in.

## Contents

- Output modes
- Adapters
- `getStaticPaths` and pagination
- On-demand routes and real 404s
- Endpoints
- Server islands
- Route caching
- Redirects
- i18n routing
- Rules

## Output Modes

| Config | Default | Opt out per route with |
|---|---|---|
| `output: 'static'` *(default)* | Every page prerendered at build | `export const prerender = false` |
| `output: 'server'` | Every page rendered per request | `export const prerender = true` |

For a content site, stay on `'static'` and opt single routes in. `'server'` inverts the default and makes it easy to ship a slow, uncached page by accident.

## Adapters

On-demand rendering needs an adapter. Official ones: **Node**, **Cloudflare**, **Netlify**, **Vercel**.

```js
// astro.config.mjs
import { defineConfig } from 'astro/config';
import node from '@astrojs/node';
import react from '@astrojs/react';

export default defineConfig({
  site: 'https://example.com',
  adapter: node({ mode: 'standalone' }),
  integrations: [react()],
});
```

Installing an adapter does **not** make pages dynamic — it only makes `prerender = false` possible.

## `getStaticPaths` and Pagination

```astro
---
// src/pages/products/[slug].astro
export async function getStaticPaths() {
  const products = await listProducts();
  return products.map((p) => ({
    params: { slug: p.slug },
    props: { product: p },
  }));
}

const { product } = Astro.props;
---
```

`getStaticPaths` runs once at build, on prerendered routes only — it is ignored when `prerender = false`.

```astro
---
// src/pages/products/[...page].astro
export async function getStaticPaths({ paginate }) {
  const products = await listProducts();
  return paginate(products, { pageSize: 24 });
}

const { page } = Astro.props;
---

{page.data.map((p) => <ProductCard product={p} />)}
{page.url.prev && <a href={page.url.prev}>Previous</a>}
{page.url.next && <a href={page.url.next}>Next</a>}
```

`page` has `data`, `currentPage`, `lastPage`, `total`, `url.prev`, `url.next`. Render real `<a>` links so crawlers can walk the set.

```
src/pages/products/[slug].astro        → /products/blue-mug
src/pages/docs/[...path].astro         → /docs/guides/setup   (rest param)
```

## On-Demand Routes and Real 404s

```astro
---
// src/pages/products/[slug].astro
export const prerender = false;

const product = await getProduct(Astro.params.slug!);
if (!product) return Astro.rewrite('/404');
---
```

```astro
---
// BAD: renders an empty template with status 200 — a soft 404
const product = await getProduct(Astro.params.slug!);
---
<h1>{product?.name}</h1>
```

`Astro.rewrite('/404')` renders your 404 page without a browser redirect. `return new Response(null, { status: 404 })` works too, with an empty body. Check the status once in the network tab.

Use on-demand rendering for search with arbitrary queries, authenticated pages, anything reading cookies, and content edited in a CMS that must show on the next request.

## Endpoints

```ts
// src/pages/api/stock/[id].ts
import type { APIRoute } from 'astro';

export const prerender = false;

export const GET: APIRoute = async ({ params }) => {
  const stock = await getStock(params.id!);
  if (!stock) return new Response(null, { status: 404 });

  return Response.json(stock, {
    headers: { 'Cache-Control': 'public, max-age=300' },
  });
};
```

An endpoint is how an island fetches fresh data on top of a prerendered page.

## Server Islands

`server:defer` turns an Astro component into a server island: the page ships static and cacheable, and the island is fetched separately per request.

```astro
---
import StockBadge from '../features/stock/components/StockBadge.astro';
---

<h1>{product.name}</h1>
<p>{product.description}</p>   <!-- static, indexed -->

<StockBadge server:defer productId={product.id}>
  <span slot="fallback">Checking stock…</span>
</StockBadge>
```

- **Props must be serializable** — no functions, no circular references.
- **Props are encrypted into the island's URL.** If the URL passes 2048 bytes, Astro switches to POST, which browsers do not cache. Pass an id, not an object.
- **The island does not see the page URL.** `Astro.url` is `/_server-islands/...`; read the `Referer` header for the page address.
- Requires an adapter.

## Route Caching

Stable since v7.0. Cache on-demand responses on the server by route pattern.

```js
// astro.config.mjs
import { defineConfig, memoryCache } from 'astro/config';

export default defineConfig({
  cache: { provider: memoryCache() },
  routeRules: {
    '/products/[...slug]': { maxAge: 300, swr: 60 },
  },
});
```

```js
// BAD — v6 experimental location, rejected in v7
experimental: { cache: { … }, routeRules: { … } }
```

Patterns use `[param]` / `[...rest]`, not globs. Per request, call `Astro.cache.set()` in a page or `context.cache.set()` in middleware and endpoints. Add the cache when a measurement shows the data source is the slow part, not before.

## Redirects

```js
// astro.config.mjs
export default defineConfig({
  redirects: {
    '/old-page': '/new-page',
    '/blog/[slug]': '/articles/[slug]',
    '/legacy': { status: 302, destination: '/current' },
  },
});
```

Without an adapter, a static build emits `<meta http-equiv="refresh">` pages with no status code. With an adapter you get real `301`s (`308` for non-GET). An existing page file always wins over a redirect of the same path.

## i18n Routing

```js
// astro.config.mjs
export default defineConfig({
  i18n: {
    locales: ['en', 'es'],
    defaultLocale: 'en',
    routing: { prefixDefaultLocale: false },
  },
});
```

```
src/pages/index.astro                 → /
src/pages/products/[slug].astro       → /products/blue-mug
src/pages/es/index.astro              → /es
src/pages/es/productos/[slug].astro   → /es/productos/blue-mug
```

```astro
---
import { getRelativeLocaleUrl } from 'astro:i18n';
const lang = Astro.currentLocale ?? 'en';
---

<!-- BAD: breaks when routing config changes -->
<a href={`/${lang}/contact`}>…</a>

<!-- GOOD -->
<a href={getRelativeLocaleUrl(lang, 'contact')}>…</a>
```

Keep UI strings in one typed object per locale under `src/i18n/` and route every string through a `t()` helper. Content fetched from an API should arrive already in the requested locale. hreflang tags belong to the `web-seo` skill.

## Rules

1. Keep `output: 'static'` and opt routes into on-demand rendering one at a time.
2. Install an adapter before adding `prerender = false`.
3. Use `getStaticPaths` to enumerate routes; it does nothing on on-demand routes.
4. Render real `<a href>` pagination links.
5. Return a real 404 for a missing item — never an empty 200.
6. Prefer a server island over making a whole page on-demand when only one fragment is dynamic.
7. Pass ids to server islands, not objects.
8. Set explicit `Cache-Control` on endpoints; short-lived data wants a short TTL, not `no-store`.
9. Put `cache` and `routeRules` at the top level of the config.
10. Build locale links with `getRelativeLocaleUrl`, never string concatenation.
