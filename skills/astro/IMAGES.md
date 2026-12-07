# Images

Image optimization with `astro:assets`. Meta tags, OG images strategy, sitemaps and JSON-LD live in the `web-seo` skill.

## Contents

- `<Image />` and `<Picture />`
- Layout modes and `priority`
- Where images live
- Remote images
- Images on on-demand pages
- `getImage()`
- Rules

## `<Image />` and `<Picture />`

```astro
---
import { Image, Picture } from 'astro:assets';
import hero from '../assets/hero.jpg';
---

<!-- One optimized image; dimensions inferred, so no layout shift -->
<Image src={hero} alt="Ceramic mug on a wooden desk" layout="constrained" width={800} />

<!-- Several formats with a fallback -->
<Picture src={hero} formats={['avif', 'webp']} alt="Ceramic mug on a desk" layout="constrained" width={800} />
```

`alt` is required. Write a real description in the page's language; use `alt=""` only for decorative images.

```astro
<!-- BAD: no optimization, no dimensions, layout shift -->
<img src="/images/hero.jpg" />
```

## Layout Modes and `priority`

Setting `layout` makes Astro generate `srcset` and `sizes`.

| Mode | Behaviour |
|---|---|
| `constrained` | Scales down to fit, never above the given size — **the usual choice** |
| `full-width` | Scales to the container width; hero images |
| `fixed` | Keeps the given dimensions; no fluid scaling |

Set a site-wide default with `image.layout` in `astro.config`; the prop overrides it.

```astro
<!-- Works, but you set each attribute yourself -->
<Image src={hero} alt="…" loading="eager" fetchpriority="high" />

<!-- PREFER: sets loading, decoding and fetchpriority together -->
<Image src={hero} alt="…" layout="full-width" priority />
```

Only the main above-the-fold image gets `priority`. Everything else stays lazy, the default.

## Where Images Live

| Location | Processed? | Use for |
|---|---|---|
| `src/` | **Yes** — imported, optimized, hashed, dimensions inferred | Everything you control |
| `public/` | **No** — served byte for byte; `width` and `height` required | `favicon.ico`, files that need a fixed URL |
| Remote | Only if the host is allowlisted | CMS and CDN imagery |

## Remote Images

An unlisted remote host is **not** optimized. It still renders, with the original bytes.

```js
// astro.config.mjs
export default defineConfig({
  image: {
    domains: ['images.example-cms.com'],
    remotePatterns: [{ protocol: 'https', hostname: '**.example-cdn.com' }],
  },
});
```

`domains` takes exact hosts, no wildcards. `remotePatterns` takes wildcards.

A remote image needs `width` and `height`, or `inferSize` to fetch them. `inferSize` only works for allowlisted hosts.

```astro
<Image src={product.imageUrl} alt={product.imageAlt} inferSize layout="constrained" />
```

## Images on On-Demand Pages

On a prerendered page, images are processed once at build. On an on-demand page, Astro processes them at request time through the `/_image` endpoint — on every uncached request, on your server.

When images come from a CMS or upload pipeline, make the sizes once, at upload, and store each image's width and height. Then render a plain `<img>`:

```astro
---
interface Props {
  photo: { alt: string; width: number; height: number; urls: { 480: string; 960: string; 1600: string } };
}
const { photo } = Astro.props;
---
<img
  src={photo.urls[960]}
  srcset={`${photo.urls[480]} 480w, ${photo.urls[960]} 960w, ${photo.urls[1600]} 1600w`}
  sizes="(max-width: 768px) 100vw, 60vw"
  width={photo.width}
  height={photo.height}
  alt={photo.alt}
  loading="lazy"
  decoding="async"
/>
```

`width` and `height` keep layout shift at zero. Images under `src/assets/` still go through `<Image />` — they are optimized at build. For large remote catalogs, a dedicated image CDN is the other option.

## `getImage()`

For a processed image outside a template — an OG image URL, an API response:

```astro
---
import { getImage } from 'astro:assets';
import hero from '../assets/hero.jpg';

const og = await getImage({ src: hero, width: 1200, height: 630, format: 'jpg' });
---
<meta property="og:image" content={new URL(og.src, Astro.site)} />
```

## Rules

1. Always import images from `src/` and render them through `<Image />` / `<Picture />`.
2. Always set `layout` so Astro generates `srcset` and `sizes`.
3. Prefer `priority` on the one main above-the-fold image over hand-set `loading`/`fetchpriority`.
4. Always write a real `alt` in the page's language.
5. Allowlist remote hosts in `image.domains` or `image.remotePatterns`, or they are not optimized.
6. Give remote images `width` and `height`, or `inferSize`.
7. Prefer images pre-sized at upload over `<Image />` on on-demand pages.
8. Never ship an island just to render an image.
