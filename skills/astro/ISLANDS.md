# Islands — Hydration and Cross-Island State

How interactivity works in Astro, what it costs, and why React instincts about shared state do not apply.

## Contents

- The model
- Client directives
- Why islands cannot share React Context
- Props cross a serialization boundary
- Nesting frameworks and the one-way boundary
- Sizing islands
- Vanilla `<script>` for trivial behaviour
- Rules

## The Model

Astro renders every component to HTML on the server. A framework component stays static HTML **unless** it has a `client:*` directive. The directive is the only thing that creates a client bundle.

An island is an independent React root mounted into static HTML. Ten islands on a page means ten roots, each with its own tree and state.

## Client Directives

| Directive | Hydrates | Options | Use for |
|---|---|---|---|
| `client:load` | Immediately on page load | — | Above-the-fold controls |
| `client:idle` | After load, via `requestIdleCallback` | `{{timeout: 500}}` | Lower-priority UI |
| `client:visible` | When it enters the viewport | `{{rootMargin: "200px"}}` | Below-the-fold or expensive widgets — **the default choice** |
| `client:media` | When a media query matches | `"(max-width: 50em)"` | Mobile-only drawers |
| `client:only` | Client only — **skips SSR** | `="react"` (required) | Components that touch `window` at module scope |

```astro
---
import SearchFilter from '../features/search/components/SearchFilter.tsx';
import StoreMap from '../features/map/components/StoreMap.tsx';
import MobileMenu from '../shared/components/MobileMenu.tsx';
---

<SearchFilter client:load items={items} />
<StoreMap client:visible={{ rootMargin: "200px" }} locations={locations} />
<MobileMenu client:media="(max-width: 50em)" />
```

### `client:only` Is a Last Resort

It renders nothing on the server. Crawlers see an empty shell.

```astro
<!-- Acceptable: a map library that reads `window` on import -->
<StoreMap client:only="react">
  <div slot="fallback">Loading map…</div>
</StoreMap>

<!-- BAD: this is the content you want ranked -->
<ProductList client:only="react" products={products} />
```

Give it a `slot="fallback"` so users see something during load.

## Why Islands Cannot Share React Context

Each island is a separate root. A provider in island A is not an ancestor of island B.

```astro
<!-- BAD: AddToCartButton is NOT inside the provider's tree -->
<CartProvider client:load />
<AddToCartButton client:load />
```

### Fix 1 — Collapse Into One Island (preferred)

If two pieces of UI need the same state, they are one concern.

```astro
<!-- One root; Context works normally inside it -->
<CheckoutPanel client:load cart={cart} />
```

### Fix 2 — nanostores for Genuine Cross-Island State

When islands sit far apart (a header badge and a product grid), keep the state outside React. Astro's docs recommend nanostores for this.

```ts
// src/features/cart/stores/cart.ts
import { atom, computed } from 'nanostores';

export interface CartItem {
  id: string;
  name: string;
  price: number;
}

export const items = atom<CartItem[]>([]);
export const total = computed(items, (list) => list.reduce((sum, i) => sum + i.price, 0));

export function addItem(item: CartItem) {
  items.set([...items.get(), item]);
}
```

```tsx
// src/features/cart/components/CartBadge.tsx
import { useStore } from '@nanostores/react';
import { items } from '../stores/cart';

export default function CartBadge() {
  const list = useStore(items);
  return <span>{list.length}</span>;
}
```

```tsx
// src/features/cart/components/AddToCartButton.tsx
import { addItem, type CartItem } from '../stores/cart';

export default function AddToCartButton({ item }: { item: CartItem }) {
  return <button onClick={() => addItem(item)}>Add to cart</button>;
}
```

Both islands stay in sync through a store that lives outside React.

## Props Cross a Serialization Boundary

Supported: plain objects, `number`, `string`, arrays, `Map`, `Set`, `RegExp`, `Date`, `BigInt`, `URL`, `Uint8Array`/`Uint16Array`/`Uint32Array`, `Infinity`.
**Not supported: functions.**

```astro
<!-- BAD -->
<PriceList client:load prices={prices} format={(p) => formatMoney(p, currency)} />

<!-- GOOD: the island owns its formatting -->
<PriceList client:load prices={prices} locale={locale} currency={currency} />
```

Every prop is serialized into the HTML. Passing 5,000 records to an island inflates the document — filter on the server and pass only what the widget needs.

## Nesting Frameworks and the One-Way Boundary

A `.astro` file can nest components from different frameworks. A `.tsx` file stays pure React.

```astro
<SidebarReact client:load>
  <ButtonSvelte client:idle />
</SidebarReact>
```

Children arrive as `children` in React/Preact/Solid and as `<slot>` in Svelte/Vue.

```tsx
// BAD — a .tsx file cannot import a .astro component
import Card from '../components/Card.astro';
```

Render the `.astro` markup on the Astro side and pass it in as children or a named slot.

## Sizing Islands

- **One concern per island.** A filter panel is an island. A page is not.
- **Push state down.** If only a button needs `useState`, hydrate the button, not its container.
- **Static wrapper, hydrated core.** Render the card, heading, price and image in `.astro`; hydrate only the control inside it.
- **Count your directives.** More than three or four on a content page means the design is drifting back to an SPA.

## Vanilla `<script>` for Trivial Behaviour

A `<script>` in a `.astro` file is bundled, deduped, and costs no framework runtime.

```astro
<button id="show-more" aria-expanded="false">Show more</button>
<div id="details" hidden>…</div>

<script>
  const button = document.getElementById('show-more')!;
  const details = document.getElementById('details')!;
  button.addEventListener('click', () => {
    details.hidden = !details.hidden;
    button.setAttribute('aria-expanded', String(!details.hidden));
  });
</script>
```

Use it for toggles, accordions and scroll behaviour. Save islands for real state.

## Rules

1. Prefer `client:visible`; use `client:load` only above the fold.
2. Always pass the framework name to `client:only`, and give it a fallback slot.
3. Never use `client:only` for indexable content.
4. Collapse UI that shares state into one island before reaching for a store.
5. Use nanostores, never Context, for state across islands.
6. Pass only serializable, pre-filtered data as island props.
7. Never import `.astro` into `.tsx`.
8. Use a plain `<script>` for toggles and accordions.
