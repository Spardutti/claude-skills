---
name: web-seo
category: Frontend
description: "MUST USE when writing or editing a public page, a layout, or anything in <head>; a sitemap or robots.txt; JSON-LD structured data; or anything that changes what Google sees or how fast a page loads. Covers one layout owning <head>, titles and meta descriptions per page and locale, canonical URLs, hreflang with self and return links and x-default, sitemaps (lastmod, not changefreq/priority), robots.txt vs noindex, picking a structured data type Google still supports (and the retired ones), Core Web Vitals budgets (LCP, CLS, INP), the LCP hero image, font loading, and the zero-JS default. Astro is the worked example."
metadata:
  gate-paths: "**/*.astro, **/robots.txt, **/sitemap*"
---

# Web SEO and Performance

A public page ranks on what Google can read without running your JavaScript and on how fast it loads on a phone. The framework skill (`astro`, `react`) covers how a page renders; this one covers what Google sees. The gate fires on Astro files; the rules hold for any server-rendered stack.

## 1. One Layout Owns `<head>`

Pages pass data; one layout writes every tag. A page that writes its own `<meta>` drifts.

```astro
<!-- BAD: each page hand-writes its head, canonical forgotten on half of them -->
<head>
  <title>Pricing</title>
  <link rel="canonical" href="/pricing" />   <!-- relative -->
</head>
```

```astro
---
// GOOD: src/layouts/Base.astro — the only place <head> is written
interface Props {
  title: string;
  description: string;
  lang: string;                           // BCP 47, e.g. 'en', 'es', 'pt-BR'
  alternates: Record<string, string>;     // locale -> path of this page in that locale
  defaultLocale: string;
  image?: string;
  noindex?: boolean;
}
const { title, description, lang, alternates, defaultLocale, image, noindex = false } = Astro.props;
const abs = (path: string) => new URL(path, Astro.site).href;
const canonical = abs(alternates[lang]);
---
<html lang={lang}>
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>{title}</title>
    <meta name="description" content={description} />
    <link rel="canonical" href={canonical} />
    {Object.entries(alternates).map(([code, path]) => (
      <link rel="alternate" hreflang={code} href={abs(path)} />
    ))}
    <link rel="alternate" hreflang="x-default" href={abs(alternates[defaultLocale])} />
    {noindex && <meta name="robots" content="noindex" />}
    <meta property="og:title" content={title} />
    <meta property="og:description" content={description} />
    <meta property="og:url" content={canonical} />
    {image && <meta property="og:image" content={abs(image)} />}
    <meta name="twitter:card" content="summary_large_image" />
    <slot name="head" />
  </head>
  <body><slot /></body>
</html>
```

`Astro.site` is undefined unless `site` is set in `astro.config`; without it every canonical breaks. Open Graph and `twitter:*` tags are for link previews in social apps, not for Google ranking.

## 2. Canonical URLs

```html
<!-- BAD: relative, or pointing at the other-language version -->
<link rel="canonical" href="/es/precios" />
<link rel="canonical" href="https://example.com/en/pricing" />  <!-- on the /es page -->

<!-- GOOD: absolute, self-referencing, same language -->
<link rel="canonical" href="https://example.com/es/precios" />
```

- Every indexable page has a canonical. Use absolute URLs.
- A translated page is canonical to **itself**, never to another locale. Locales are alternates, not duplicates.
- Pick one host and one trailing-slash form; redirect the others to it.
- `rel="canonical"` is a strong hint, not a command. Internal links and the sitemap must point at the same URL, or Google may pick another.
- Do not use robots.txt or `noindex` to pick a canonical among duplicates.

## 3. hreflang

```html
<!-- BAD: /en lists only /es; /es lists nothing back. Google ignores both. -->
<link rel="alternate" hreflang="es" href="https://example.com/es/" />

<!-- GOOD: the identical set on /en AND /es — itself included, plus x-default -->
<link rel="alternate" hreflang="en" href="https://example.com/en/" />
<link rel="alternate" hreflang="es" href="https://example.com/es/" />
<link rel="alternate" hreflang="x-default" href="https://example.com/en/" />
```

- Each version lists **itself and every other** version.
- Links go both ways. Without the return link, Google ignores the pair.
- Fully qualified URLs, with `https://`.
- Codes: ISO 639-1 language (`es`), optionally plus ISO 3166-1 alpha-2 region (`es-MX`). A region alone (`mx`) is invalid; `en-UK` is wrong, it is `en-GB`. Codes outside those standards, like `es-419`, are unsupported.
- `x-default` is the page for users whose language matches none: a language picker or your default locale.
- HTML `<link>`, HTTP header, and sitemap are equivalent. One is enough; mixing is allowed but adds nothing.
- Only tag a locale that is really translated. A page whose main content is untranslated counts as a duplicate.

## 4. Titles and Descriptions

```astro
<!-- BAD: same title on every page; description copied from the other locale -->
<Base title="Acme" description="Acme is the best tool for teams." lang="es" ... />

<!-- GOOD: unique, says what this page is, written in this page's language -->
<Base
  title="Precios del plan Equipo | Acme"
  description="Compara el plan Equipo y el plan Empresa: precio por usuario, límites y soporte. Prueba gratis 14 días."
  lang="es" ... />
```

- Every page gets a unique title and description, per locale, written by a person who speaks it.
- Google sets no character limit on either. It truncates them to fit the device width, so put the words that matter first.
- Brand goes at the start or the end, after a separator. Do not stuff keywords or repeat the brand.
- One `<h1>` per page, about the same subject as the title.

## 5. Sitemap and robots.txt

```js
// BAD: Google ignores changefreq and priority; a build-time lastmod lies on every deploy
sitemap({ changefreq: 'weekly', priority: 0.7, lastmod: new Date() })

// GOOD: list canonical URLs only; lastmod only if it is the content's real last change
sitemap({
  filter: (page) => !page.includes('/admin/'),
})  // hreflang already lives in <head>; no i18n here
```

- A sitemap lists only canonical, indexable URLs: no redirects, no `noindex` pages, no duplicates.
- Absolute URLs. Max 50,000 URLs or 50 MB uncompressed per file; split with a sitemap index past that.
- `lastmod` helps only when it is consistently accurate. A wrong date teaches Google to ignore it.
- `@astrojs/sitemap` lists prerendered pages. On-demand pages (`prerender = false`) need their own endpoint, e.g. `src/pages/sitemap-items.xml.ts`, built from the data source.
- Deleted or unpublished items leave the sitemap and return 404 or 410.

```txt
# public/robots.txt
User-agent: *
Disallow: /admin/
Sitemap: https://example.com/sitemap-index.xml
Sitemap: https://example.com/sitemap-items.xml
```

```html
<!-- BAD: Disallow /drafts/ in robots.txt AND noindex on the page.
     Google never fetches the page, never sees noindex, and can still index the bare URL. -->

<!-- GOOD: let it be crawled, and say noindex -->
<meta name="robots" content="noindex" />
```

robots.txt controls **crawling**, not indexing. To keep a page out of results, use `noindex` and leave it crawlable.

## 6. Structured Data — Use a Type Google Still Supports

Google shows rich results only for the types in its Search Gallery. Valid schema.org that is not in the gallery (e.g. `Service`) is legal but earns nothing in Search. Google also retires types; check the gallery before you build one.

Retired by Google — do not build these for rich results:

- **Vehicle listing, Course info, Claim review, Estimated salary, Learning video, Special announcement** — phased out from June 2025.
- **Practice problem** — docs removed 6 January 2026. (Dataset markup now serves only Dataset Search, not Google Search.)
- **FAQ** — no longer shown for any site since 7 May 2026. **HowTo** — gone since 2023.

Leftover markup does no harm; it just earns nothing.

Worked decision: a listing page where the buyer **contacts the seller** and cannot check out (a used item, a property, a classified ad).

- Not **merchant listing**: it requires that the user can buy the product on that page.
- Not **vehicle listing**: retired.
- **Product snippet** fits: `name` plus one of `offers`, `review`, or `aggregateRating`.

```astro
---
// BAD: interpolation breaks on a quote; plain JSON.stringify still lets `</script>` close the tag
---
<script type="application/ld+json">{`{"name": "${item.name}"}`}</script>
```

```astro
---
// GOOD
const jsonLd = {
  '@context': 'https://schema.org',
  '@type': 'Product',
  name: item.name,
  description: item.summary,
  image: item.photos.map((p) => p.large),
  brand: { '@type': 'Brand', name: item.maker },
  offers: {
    '@type': 'Offer',
    price: item.price,
    priceCurrency: item.currency,
    itemCondition: 'https://schema.org/UsedCondition',
    availability: 'https://schema.org/InStock',
    url: canonical,
  },
};
---
<script type="application/ld+json" set:html={JSON.stringify(jsonLd).replace(/</g, '\\u003c')} slot="head" />
```

- JSON-LD is Google's recommended format.
- Mark up only what the page visibly shows. "Price on request" means no `offers`; a stale feed price is a policy violation.
- `Organization` (name, logo, url) goes on the home page or one about page, not every page.
- Test each new template once in the Rich Results Test, then watch Search Console's enhancement reports.

## 7. Core Web Vitals Budget

| Metric | Good (75th percentile, mobile and desktop) | Usual cause when it fails |
|---|---|---|
| LCP | 2.5 s or less | lazy or unsized hero image, slow server response, render-blocking CSS/fonts |
| CLS | 0.1 or less | `<img>` without dimensions, late web font, banner injected above content |
| INP | 200 ms or less | hydrated framework code, long tasks in event handlers |

INP replaced FID as a Core Web Vital in March 2024. Field data (CrUX, Search Console) is what Google uses; Lighthouse is a lab check.

### The LCP Image

```html
<!-- BAD: the hero is lazy, so the browser discovers it late -->
<img src="/hero.jpg" loading="lazy" alt="..." />

<!-- GOOD: eager, high priority, sized, responsive -->
<img src="/hero-1200.avif" srcset="/hero-800.avif 800w, /hero-1200.avif 1200w"
     sizes="100vw" width="1200" height="600"
     fetchpriority="high" alt="..." />
```

```astro
<!-- Astro: priority sets loading="eager", decoding="sync", fetchpriority="high" -->
<Image src={hero} alt="..." priority layout="full-width" />
```

- Never lazy-load the LCP image. Only it gets `fetchpriority="high"`; everything below the fold is lazy.
- The LCP image must be in the server HTML, not set by JavaScript or a CSS background found late.
- Every `<img>` has `width` and `height` (or an `aspect-ratio`) so space is reserved.

### Fonts

```astro
<!-- BAD: a third-party CSS link, every weight, nothing preloaded -->
<link href="https://fonts.example.com/css?family=Inter:100..900" rel="stylesheet" />
```

```js
// GOOD: astro.config — Astro downloads, self-hosts, and generates fallbacks
import { defineConfig, fontProviders } from 'astro/config';
export default defineConfig({
  fonts: [{ provider: fontProviders.google(), name: 'Inter', cssVariable: '--font-body',
            weights: [400, 700], styles: ['normal'] }],
});
```

```astro
---
import { Font } from 'astro:assets';
---
<Font cssVariable="--font-body" preload={[{ weight: '400', subset: 'latin' }]} />
```

- Self-host fonts and load only the weights and subsets you use.
- Preload only the one face used above the fold.
- Use `font-display: swap` with a `size-adjust`ed fallback, or `optional` to rule out re-layout.

### Zero JavaScript by Default

```astro
<!-- BAD: a framework island to toggle a menu — hydration cost on every page -->
<MobileMenu client:load />

<!-- GOOD: a few lines in a <script>; no framework runtime ships -->
<button data-menu-toggle>Menu</button>
<script>
  document.querySelector('[data-menu-toggle]')?.addEventListener('click', () => {
    document.body.classList.toggle('menu-open');
  });
</script>
```

- A page whose job is to rank ships no framework code unless a feature truly needs it.
- Content Google must index is in the server HTML, never fetched after load.
- Run Lighthouse on mobile for the home page and one template of each type before shipping a layout change.

## Rules

1. **Always** write `<head>` through one layout; a page never writes its own `<meta>`.
2. **Always** emit an absolute, self-referencing canonical on every indexable page.
3. **Always** list every locale, itself included, plus `x-default`, with return links on every version.
4. **Never** tag a locale that is not really translated, and never canonical across locales.
5. **Always** write a unique title and description per page and per locale.
6. **Never** set `changefreq`, `priority`, or a build-time `lastmod` in a sitemap.
7. **Always** list on-demand pages in a sitemap endpoint; drop deleted ones.
8. **Never** block a page in robots.txt to keep it out of the index; use `noindex`.
9. **Always** pick a structured data type from Google's current Search Gallery; never a retired one.
10. **Always** build JSON-LD with `JSON.stringify` and escape `<` as `\u003c`; never mark up content the page does not show.
11. **Never** lazy-load the LCP image; give every image `width` and `height`.
12. **Always** self-host fonts and preload only the above-the-fold face.
13. **Never** ship a framework island on a page whose job is to rank when a `<script>` will do.
