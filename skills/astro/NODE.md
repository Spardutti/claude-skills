# Node Adapter and Environment

Running Astro's on-demand routes on a Node server with `@astrojs/node`, and reading config through `astro:env`.

## Contents

- Standalone vs middleware
- Host and port
- Container build
- Env vars through `astro:env`
- Cache headers on on-demand pages
- Rules

## Standalone vs Middleware

```js
// astro.config.mjs
import { defineConfig } from 'astro/config';
import node from '@astrojs/node';

export default defineConfig({
  site: 'https://example.com',
  adapter: node({ mode: 'standalone' }),
});
```

| Mode | Builds | Use when |
|---|---|---|
| `standalone` | A server that starts when `dist/server/entry.mjs` runs | Astro is the whole server — the usual case |
| `middleware` | A handler you mount in Express, Fastify, etc. | Another Node server already owns the port |

Prerendered pages are still built to static files; the server serves them alongside on-demand routes.

## Host and Port

```sh
HOST=0.0.0.0 PORT=4321 node ./dist/server/entry.mjs
```

- Inside a container, set `HOST=0.0.0.0`, or the platform's router cannot reach the server.
- Most platforms inject `PORT`. Read it from the environment; never hard-code it.

## Container Build

```dockerfile
FROM node:lts-slim AS build
WORKDIR /app
COPY package*.json ./
RUN npm ci
COPY . .
RUN npm run build && npm prune --omit=dev

FROM node:lts-slim
WORKDIR /app
ENV NODE_ENV=production HOST=0.0.0.0
COPY --from=build /app/dist ./dist
COPY --from=build /app/node_modules ./node_modules
COPY --from=build /app/package.json ./
CMD ["node", "./dist/server/entry.mjs"]
```

Build in one stage, ship only `dist/` and production dependencies in the next. See the `docker-best-practices` skill if installed.

## Env Vars Through `astro:env`

Declare every variable in `env.schema`. Astro validates them and generates typed imports.

```js
// astro.config.mjs
import { defineConfig, envField } from 'astro/config';

export default defineConfig({
  env: {
    schema: {
      API_URL: envField.string({ context: 'server', access: 'public' }),
      API_TOKEN: envField.string({ context: 'server', access: 'secret' }),
      PUBLIC_SITE_NAME: envField.string({ context: 'client', access: 'public', default: 'Example' }),
      CACHE_SECONDS: envField.number({ context: 'server', access: 'public', default: 60 }),
    },
  },
});
```

```ts
// BAD: untyped string | undefined, and adapter-specific
const url = process.env.API_URL;

// GOOD
import { API_URL, API_TOKEN, CACHE_SECONDS } from 'astro:env/server';
import { PUBLIC_SITE_NAME } from 'astro:env/client';
```

| `context` / `access` | Readable from | For |
|---|---|---|
| `server` / `secret` | `astro:env/server`, at runtime | Tokens, keys, DB URLs |
| `server` / `public` | `astro:env/server` | Non-secret server config |
| `client` / `public` | `astro:env/client` | Values the browser may see |

There is no `client` + `secret` — a secret never reaches the browser. For a key not known at build, use `getSecret('NAME')` from `astro:env/server` instead of `process.env`.

### Fetch Through a Typed Edge

```ts
// src/features/products/api/products.ts
import { API_URL } from 'astro:env/server';
import { productSchema } from '../schemas/product';

export async function getProduct(slug: string) {
  const res = await fetch(`${API_URL}/products/${slug}`);
  if (res.status === 404) return null;
  if (!res.ok) throw new Error(`API ${res.status} for product ${slug}`);
  return productSchema.parse(await res.json());
}
```

Parse every response with zod here. A page that renders `undefined` ships a broken page.

## Cache Headers on On-Demand Pages

On-demand pages send no `Cache-Control` by default. Set one on pages that are the same for every visitor.

```astro
---
export const prerender = false;

const product = await getProduct(Astro.params.slug!);
if (!product) return Astro.rewrite('/404');

Astro.response.headers.set('Cache-Control', 'public, max-age=60, stale-while-revalidate=300');
---
```

Set the header only after the not-found check, so a 404 is never cached. Never cache a page that reads cookies or shows per-user data. For server-side caching, use route caching (`cache` + `routeRules`).

## Rules

1. Use `standalone` mode unless another Node server already owns the port.
2. Set `HOST=0.0.0.0` in containers; read `PORT` from the environment.
3. Ship only `dist/` and production dependencies in the runtime image.
4. Declare every env var in `env.schema`; import it from `astro:env/server` or `astro:env/client`.
5. Never read `process.env` in pages or components; use `getSecret()` for dynamic keys.
6. Never mark a secret as `client` context.
7. Parse every external response with zod at the fetch edge.
8. Set `Cache-Control` on shared on-demand pages, after the 404 check.
