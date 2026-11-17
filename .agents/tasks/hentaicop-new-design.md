# hentaicop.com — New Design Investigation Report

**Date investigated:** Live site as of session date  
**Pages fetched:** `/`, `/series/?order=update&type=hentai`, `/manga/`, `/hentai/`

---

## Summary

The site has been completely redesigned. Every `bs`/`bixbox`/`stylefor`/`styleegg`/`hc-sc-`/`hc-arc-` class is gone. The new theme uses a uniform `ht-` prefix design system. All three scrapers (`homeParser.js`, `listingParser.js`, `mangaParser.js`) are broken and return zero results against the live HTML. Every selector must be rewritten.

---

## 1. New HTML Structure — Home Page (`/`)

### Overall layout

```
<div class="ht-container ht-home">
  <div class="ht-home__layout">
    <div class="ht-home__main">
      <section class="ht-section" aria-labelledby="ht-latest-t">         ← Baru ditambahkan
      <section class="ht-section ht-sclist" aria-labelledby="ht-ch-e047fd22">  ← Hentai
      <section class="ht-section ht-sclist" aria-labelledby="ht-chm-f6b746bd"> ← Komik Hentai
      <section class="ht-section ht-sclist" aria-labelledby="ht-ch-f30763ea">  ← JAV
      <section class="ht-section ht-rail" aria-labelledby="ht-popweek-t">      ← Populer minggu ini
    </div>
    <div class="ht-home__sticky">   ← sidebar
      <section class="ht-box ht-popular" data-ht-tabs>  ← Paling banyak dilihat
```

**Gone:** `.postbody`, `.bixbox`, `.nav-tabs`, `.tab-pane`, `article.bs`, `article.stylefor`, `article.bs.styleegg`, `.hc-manga-sc`, `.hc-sc-card`  
**Gone:** The old "Rekomendasi" tab section no longer exists on the home page.

### Section heading selector
```
section.ht-section .ht-section__title   → section title text
section.ht-section .ht-section__more    → "Lihat semua" link (href)
```

### Sections identified

| `aria-labelledby` | Heading text | Section class |
|---|---|---|
| `ht-latest-t` | Baru ditambahkan | `ht-section` |
| `ht-ch-e047fd22` | Hentai | `ht-section ht-sclist` |
| `ht-chm-f6b746bd` | Komik Hentai | `ht-section ht-sclist` |
| `ht-ch-f30763ea` | JAV | `ht-section ht-sclist` |
| `ht-popweek-t` | Populer minggu ini | `ht-section ht-rail` |

---

## 2. New Card HTML Structure

### 2a. Anime / JAV card (`article.ht-card` — video content)

All video content (Hentai, JAV, TV, 2D) uses the same `article.ht-card` structure. No more `article.bs`, `article.stylefor`, `article.bs.styleegg`.

```html
<article class="ht-card">
  <div class="ht-card__media">
    <img src="https://…webp" alt="Series Title" width="214" height="300">
    <div class="ht-card__badges">
      <span class="ht-badge ht-badge--hentai">Hentai</span>   ← type
      <span class="ht-badge ht-badge--sub">Sub</span>          ← subtitle badge
      <span class="ht-badge ht-badge--new">Ongoing</span>      ← status (optional)
    </div>
    <span class="ht-card__ep">Ep 6</span>                      ← latest episode (optional, absent for JAV)
    <span class="ht-card__views">…4.2K</span>                  ← view count
  </div>
  <h3 class="ht-card__title">
    <a href="https://hentaicop.com/series/…">Title Here</a>
  </h3>
  <span class="ht-card__meta">17 jam lalu</span>               ← relative date
</article>
```

**Note:** On listing pages (`/hentai/`, `/series/`) the title uses `h2.ht-card__title` instead of `h3.ht-card__title`. Use `'h2.ht-card__title a, h3.ht-card__title a'` to cover both.

### Cheerio selectors — video card fields

| Field | Old selector | New selector |
|---|---|---|
| `url` | `a.tip[href]` | `.ht-card__title a` → `attr('href')` |
| `title` | `.tt` text node / `.tt h2` / `.eggtitle` | `.ht-card__title a` → `text()` |
| `thumbnail` | `img[src\|data-src]` | `.ht-card__media img` → `attr('src')` |
| `lastEpisode` | `.epx` / `span i` | `.ht-card__ep` → `text()` (nullable) |
| `type` | `[class*="typez"]` / `ht-badge--jav` css class | `.ht-card__badges .ht-badge:first-child` → `text()` |
| `status` | `.sb` | `.ht-badge.ht-badge--new` → `text()` (nullable — "Ongoing") |
| `views` | `.anime-views` | `.ht-card__views` → `text()`, strip SVG/`ht-sr` text |
| `postId` | `a.tip[rel]` | **Gone** — no equivalent |
| `meta` (date) | n/a | `.ht-card__meta` → `text()` |

**Type badge classes:** `ht-badge--hentai`, `ht-badge--jav`, `ht-badge--tv`, `ht-badge--manga`, `ht-badge--preview`, `ht-badge--sub`

### 2b. Manga card (`article.ht-card` — with chapter list)

Same `article.ht-card` wrapper. Manga cards add a `.ht-card__chs` chapter list after the title.

```html
<article class="ht-card">
  <div class="ht-card__media">
    <img src="https://…webp" alt="Manga Title" width="214" height="300">
    <div class="ht-card__badges">
      <span class="ht-badge ht-badge--manga">Manga</span>
    </div>
    <span class="ht-card__views">…521</span>
  </div>
  <h3 class="ht-card__title">
    <a href="https://hentaicop.com/manga/ane-haha-kankei/">Ane Haha Kankei</a>
  </h3>
  <ul class="ht-card__chs" aria-label="Chapter terbaru …">
    <li>
      <a href="https://hentaicop.com/manga/ane-haha-kankei/?chapter=chapter-8">
        <span class="ht-card__ch">Chapter 8</span>
        <time datetime="2026-11-17T09:25:51+07:00" data-ht-rel>17 Nov 2026</time>
      </a>
    </li>
    <li>…</li>
  </ul>
</article>
```

### Cheerio selectors — manga card fields

| Field | Old selector | New selector |
|---|---|---|
| `url` | `a.img-link[href]` | `.ht-card__title a` → `attr('href')` |
| `title` | `.tt h4 a[title]` or `.tt h3 a[title]` | `.ht-card__title a` → `text()` |
| `thumbnail` | `img[src\|data-src]` | `.ht-card__media img` → `attr('src')` |
| `type` | `a.type` → text | `.ht-badge:first-child` → `text()` (e.g. "Manga", "Manhwa") |
| `typeUrl` | `a.type[href]` | **Gone** — no type link on new cards |
| chapter `url` | `.hc-arc-chap-item a[href]` / `.hc-sc-chap-item a[href]` | `.ht-card__chs li a` → `attr('href')` |
| chapter `text` | `.hc-arc-chap-item a` text (strip badge) | `.ht-card__chs li a .ht-card__ch` → `text()` |
| chapter `date` | `.hc-arc-chap-date` | `.ht-card__chs li a time` → `attr('datetime')` or `text()` |
| `views` | `.tt div span` text filter | `.ht-card__views` → `text()` |
| `score` | `.tt div span` text filter | **Gone** — no score on new cards |

---

## 3. Listing Pages (`/hentai/`, `/jav/`, `/2d/`, `/uncensored/`)

### New structure

```
<div class="ht-container ht-listpage">
  <nav aria-label="Breadcrumb">…</nav>
  <h1 class="ht-listpage__title">Hentai</h1>
  <div class="ht-listpage__content">
    <div class="ht-sclist">
      <div class="ht-grid">
        <article class="ht-card">…</article>
        …
      </div>
      <nav class="ht-pager" aria-label="Halaman">
        <span class="page-numbers current">1</span>
        <a class="page-numbers" href="…/hentai/page/2/">2</a>
        …
        <a class="page-numbers" href="…/hentai/page/125/">125</a>
        <a class="next page-numbers" href="…/hentai/page/2/">Berikutnya ›</a>
      </nav>
    </div>
  </div>
</div>
```

**Gone:** `.bixbox`, `article.bs`, `.typez`, `.epx`, `.sb`, `.tt`, `a.tip`, `a.img-link`  
**Gone:** `.pagination a.page-numbers` path pattern — now `nav.ht-pager a.page-numbers`  
**New pagination URL pattern:** `/hentai/page/2/` (same path shape, still works) but href now **doesn't** match old regex `/\/page\/(\d+)\//` for the base page.

### Pagination selector change

| | Old | New |
|---|---|---|
| Pagination container | `.pagination` | `nav.ht-pager` |
| Page links | `.pagination a.page-numbers` | `nav.ht-pager a.page-numbers` |
| Current page | n/a | `.page-numbers.current` → `text()` |
| Next page | n/a | `a.next.page-numbers` → `attr('href')` |

The page href regex `\/page\/(\d+)\/` still works on the hrefs themselves — just the container changed.

---

## 4. `/series/?...` Listing Page (New "Daftar Series" page)

This page is new — it replaces the old per-type listing concept with a single unified archive.

```
<div class="ht-container ht-…">
  <div class="ht-archive__head">
    <h1 class="ht-archive__title">Semua Series</h1>
    <span class="ht-archive__count">1,244 judul</span>
  </div>
  <details class="ht-filterbox" id="ht-filter">
    <form method="get" action="https://hentaicop.com/series/">
      <!-- filter fields: s, genre, type, status, order, etc. -->
    </form>
  </details>
  <ul class="ht-chips" aria-label="Filter aktif">
    <!-- active filter chips -->
  </ul>
  <div class="ht-grid">
    <article class="ht-card">…</article>
    …
  </div>
  <nav class="ht-pager" aria-label="Halaman">
    <span class="page-numbers current">1</span>
    <a class="page-numbers" href="…/series/page/2/?type=hentai&order=update">2</a>
    …
    <a class="page-numbers" href="…/series/page/42/?type=hentai&order=update">42</a>
    <a class="next page-numbers" href="…/series/page/2/?type=hentai&order=update">Berikutnya ›</a>
  </nav>
```

Cards are identical `article.ht-card` — same selectors as above.  
Pagination uses `nav.ht-pager a.page-numbers` — same selector, page href pattern is `/page/N/` still.

---

## 5. Manga Listing Page (`/manga/`)

### New structure

The old multi-section `.bixbox` layout is replaced with two sections:

```
<section class="ht-section ht-rail" aria-labelledby="ht-mangapop-t">
  <!-- "Paling banyak dibaca" — 12 cards, no chapter list, horizontal scroll rail -->
</section>
<section class="ht-section" aria-labelledby="ht-mangalist-t">
  <!-- "Update terbaru" — paginated grid, cards WITH chapter list -->
  <div class="ht-grid">
    <article class="ht-card">…</article>  ← includes ht-card__chs
  </div>
  <nav class="ht-pager" aria-label="Halaman komik">
    <a class="page-numbers" href="…/manga/page/2/">2</a>
    …
    <a class="page-numbers" href="…/manga/page/44/">44</a>
  </nav>
</section>
```

**Gone:** Old multi-section structure (PALING POPULER, LATEST UPDATE, DOUJINSHI & MANGA, MANHWA as separate `.bixbox` blocks)  
**Gone:** `.hc-arc-chap-item`, `.hc-arc-chap-date`, `a.img-link`, `a.type`, `.tt h4`, `.tt h3`  
**New:** Single "Update terbaru" section with unified pagination at `nav.ht-pager[aria-label="Halaman komik"] a.page-numbers` matching `/manga/page/N/`

The old "see more" button (`.btn-see-more`) and sub-section structure are entirely gone.

---

## 6. Sidebar — "Paling banyak dilihat" (`ht-box ht-popular`)

This is a new sidebar widget with JS-driven tabs (Hentai / Komik / JAV). Data is rendered server-side per tab panel.

```html
<section class="ht-box ht-popular" aria-labelledby="ht-pop-t" data-ht-tabs>
  <h2 class="ht-box__title" id="ht-pop-t">Paling banyak dilihat</h2>
  <div class="ht-tabs" role="tablist" hidden data-ht-tablist>
    <button … id="ht-pop-tab-hentai" aria-controls="ht-pop-p-hentai">Hentai</button>
    <button … id="ht-pop-tab-komik" aria-controls="ht-pop-p-komik">Komik</button>
    <button … id="ht-pop-tab-jav" aria-controls="ht-pop-p-jav">JAV</button>
  </div>
  <div role="tabpanel" id="ht-pop-p-hentai" …>
    <ol class="ht-popular__list">
      <li>
        <a class="ht-popular__item" href="https://hentaicop.com/series/imaria/">
          <span class="ht-popular__rank">1</span>
          <img … class="ht-popular__img">
          <span class="ht-popular__body">
            <span class="ht-popular__title">Imaria</span>
            <span class="ht-popular__views">983K dilihat</span>
          </span>
        </a>
      </li>
    </ol>
  </div>
  <!-- id="ht-pop-p-komik" and id="ht-pop-p-jav" panels follow -->
</section>
```

---

## 7. Complete Selector Diff — What Changed

### homeParser.js

| Concern | Old | New |
|---|---|---|
| Container iteration | `.postbody` children, filter `.bixbox` / `.hc-manga-sc` | `section.ht-section` elements |
| Section heading | `.bixbox h2, h3` | `.ht-section__title` |
| "See all" link | n/a | `.ht-section__more[href]` |
| Cards container | `.bixbox .tab-pane` / `.bixbox` itself | `section.ht-section .ht-grid` |
| Card element | `article.bs`, `article.stylefor` | `article.ht-card` |
| Dispatch by card type | class includes `stylefor` → parseStyleFor; `styleegg` → parseStyleEgg; else → parseStyleTwo | **Unified** — all cards are `article.ht-card`, no dispatch needed |
| URL | `a.tip[href]` | `.ht-card__title a[href]` |
| Title | `.tt` clone / `.tt h2` / `.eggtitle` | `.ht-card__title a` text |
| Thumbnail | `img[src\|data-src]` | `.ht-card__media img[src]` |
| Episode | `.epx` / `span i` | `.ht-card__ep` text (optional) |
| Type | `[class*="typez"]` / `[class*="eggtype"]` | `.ht-card__badges .ht-badge:first-child` text |
| Status | `.sb` | `.ht-badge.ht-badge--new` text (optional) |
| Tab detection | `.nav-tabs` presence | **Tabs gone** — no tabs on home sections |
| Manga section trigger | class includes `hc-manga-sc` | `section` has `aria-labelledby` matching manga heading, or use `.ht-card__chs` presence |
| Manga card | `div.hc-sc-card` | `article.ht-card` (same as anime, detect by `.ht-card__chs` presence) |
| Manga chapter URL | `.hc-sc-chap-item a[href]` | `.ht-card__chs li a[href]` |
| Manga chapter text | `.hc-sc-chap-item a` text | `.ht-card__ch` text |
| Manga chapter date | `.hc-sc-chap-date` | `time[datetime]` or `time` text |
| Manga type | `a.type` text | `.ht-badge:first-child` text |
| postId | `a.tip[rel]` | **Removed** — no longer in HTML |

### listingParser.js

| Concern | Old | New |
|---|---|---|
| Card selector | `article.bs` | `article.ht-card` |
| URL | `a.tip[href]` / `a[first]` | `.ht-card__title a[href]` |
| postId | `a.tip[rel]` | **Removed** |
| Title | `.tt` clone / `h2` | `.ht-card__title a` text |
| Episode | `.epx` | `.ht-card__ep` text |
| Thumbnail | `img[src\|data-src]` | `.ht-card__media img[src]` |
| Type | `[class*="typez"]` text/class | `.ht-card__badges .ht-badge:first-child` text |
| Status | `.sb` | `.ht-badge.ht-badge--new` text |
| Pagination container | `.pagination` | `nav.ht-pager` |
| Pagination links | `.pagination a.page-numbers` | `nav.ht-pager a.page-numbers` |
| Total pages regex | href match `/\/page\/(\d+)\//` | Same regex still works on href values |
| URL for /series/ endpoint | n/a (new) | Cards container is `div.ht-grid` within the page |

### mangaParser.js

| Concern | Old | New |
|---|---|---|
| Section container | `.bixbox` | `section.ht-section` |
| Card selector | `article.bs` | `article.ht-card` |
| URL | `a.img-link[href]` | `.ht-card__title a[href]` |
| Title | `.tt h4 a[title]` | `.ht-card__title a` text |
| Thumbnail | `img[src\|data-src]` | `.ht-card__media img[src]` |
| Type | `a.type` text | `.ht-badge:first-child` text |
| typeUrl | `a.type[href]` | **Removed** |
| Chapter item | `.hc-arc-chap-item` | `.ht-card__chs li` |
| Chapter link | `.hc-arc-chap-item a[href]` | `.ht-card__chs li a[href]` |
| Chapter text | `.hc-arc-chap-item a` text (strip inner span) | `.ht-card__ch` text |
| Chapter date | `.hc-arc-chap-date` | `time` text or `time[datetime]` attr |
| Pagination container | `.pagination` | `nav.ht-pager` |
| Pagination links | `.pagination a.page-numbers` | `nav.ht-pager a.page-numbers` |
| See-more button | `.btn-see-more` | **Gone** — sub-sections no longer exist |
| Multi-section structure | Multiple `.bixbox` → loop, detect pagination type per box | Two `section.ht-section` elements: `ht-rail` (popular, no pagination) + main `ht-section` (paginated update list) |
| Total pages | parse from `.pagination a.page-numbers` href | parse from `nav.ht-pager a.page-numbers` href, same `/page/N/` regex |

---

## 8. Recommended New Cheerio Selectors

### Shared card parser (replaces parseStyleTwo / parseStyleFor / parseStyleEgg)

```js
function parseHtCard($, el) {
  const $el = $(el);
  const $titleLink = $el.find('.ht-card__title a').first();
  const url       = toAbsoluteURL($titleLink.attr('href') || null);
  const title     = cleanText($titleLink.text()) || null;
  const thumbnail = $el.find('.ht-card__media img').first().attr('src') || null;
  const lastEpisode = cleanText($el.find('.ht-card__ep').text()) || null;

  // Type: first badge (ht-badge--hentai → "Hentai", ht-badge--jav → "JAV", etc.)
  const type   = cleanText($el.find('.ht-card__badges .ht-badge').first().text()) || null;
  // Status: ht-badge--new badge (e.g. "Ongoing"), absent when no status badge
  const status = cleanText($el.find('.ht-badge.ht-badge--new').text()) || null;
  const views  = cleanText(
    $el.find('.ht-card__views').clone().find('.ht-sr').remove().end().text()
  ) || null;
  const meta   = cleanText($el.find('.ht-card__meta').text()) || null;

  return { title, thumbnail, url, lastEpisode, type, status, views, meta };
}
```

### Shared manga card parser (replaces parseHcMangaCard / parseMangaCard)

```js
function parseHtMangaCard($, el) {
  const $el = $(el);
  const $titleLink = $el.find('.ht-card__title a').first();
  const url       = toAbsoluteURL($titleLink.attr('href') || null);
  const title     = cleanText($titleLink.text()) || null;
  const thumbnail = $el.find('.ht-card__media img').first().attr('src') || null;
  const type      = cleanText($el.find('.ht-card__badges .ht-badge').first().text()) || null;
  const views     = cleanText(
    $el.find('.ht-card__views').clone().find('.ht-sr').remove().end().text()
  ) || null;

  const chapters = [];
  $el.find('.ht-card__chs li').each((_, li) => {
    const $a    = $(li).find('a');
    const chUrl = toAbsoluteURL($a.attr('href') || null);
    const chTxt = cleanText($a.find('.ht-card__ch').text()) || null;
    const date  = cleanText($a.find('time').text()) ||
                  $a.find('time').attr('datetime') || null;
    if (chTxt && chUrl) chapters.push({ chapter: chTxt, url: chUrl, date });
  });

  return { title, thumbnail, url, type, views, latestChapters: chapters };
}
```

### homeParser.js — new scrapeHome logic

```js
// Replace the .postbody children loop with section iteration
$('section.ht-section').each((domIdx, el) => {
  const $sec    = $(el);
  const heading = cleanText($sec.find('.ht-section__title').text()) || null;
  const seeMore = toAbsoluteURL($sec.find('.ht-section__more').attr('href') || null);

  // Detect if this section has manga cards (ht-card__chs present)
  const hasMangaCards = $sec.find('.ht-card__chs').length > 0;

  const cards = [];
  $sec.find('article.ht-card').each((_, card) => {
    const parsed = hasMangaCards
      ? parseHtMangaCard($, card)
      : parseHtCard($, card);
    if (parsed.url) cards.push(parsed);
  });

  if (cards.length === 0) return;

  const type = hasMangaCards ? 'manga' : 'anime';
  sectionMap.set(domIdx, { section: heading, type, seeMore, data: cards });
});
```

### listingParser.js — updated selectors

```js
// Article selector: article.ht-card (was: article.bs)
$('article.ht-card').each((_, card) => {
  const $c = $(card);
  const $titleLink  = $c.find('.ht-card__title a').first();
  const cardUrl     = toAbsoluteURL($titleLink.attr('href') || null);
  const title       = cleanText($titleLink.text()) || null;
  const lastEpisode = cleanText($c.find('.ht-card__ep').text()) || null;
  const thumbnail   = $c.find('.ht-card__media img').first().attr('src') || null;
  const type        = cleanText($c.find('.ht-card__badges .ht-badge').first().text()) || null;
  const status      = cleanText($c.find('.ht-badge.ht-badge--new').text()) || null;
  if (title && cardUrl) items.push({ title, thumbnail, url: cardUrl, lastEpisode, type, status });
});

// Pagination: nav.ht-pager (was: .pagination)
$('nav.ht-pager a.page-numbers').each((_, a) => {
  const m = $(a).attr('href')?.match(/\/page\/(\d+)\//);
  if (m) { const n = parseInt(m[1]); if (n > totalPages) totalPages = n; }
});
```

### mangaParser.js — updated structure

The `/manga/` page no longer has multiple `.bixbox` sections. It has:
- `section.ht-section.ht-rail` — popular, no pagination (can skip or parse separately)
- `section.ht-section` with `aria-labelledby="ht-mangalist-t"` — "Update terbaru", paginated

```js
// Find the update section by its heading id or position
const $updateSection = $('section.ht-section').filter((_, el) =>
  $(el).find('.ht-section__title').text().includes('Update terbaru')
);

$updateSection.find('article.ht-card').each((_, card) => {
  const parsed = parseHtMangaCard($, card);
  if (parsed.url) cards.push(parsed);
});

// Pagination
let totalPages = pageNum;
$updateSection.find('nav.ht-pager a.page-numbers').each((_, a) => {
  const m = $(a).attr('href')?.match(/\/page\/(\d+)\//);
  if (m) { const n = parseInt(m[1]); if (n > totalPages) totalPages = n; }
});
```

---

## 9. Edge Cases and Notes

1. **`ht-card__ep` is absent on JAV cards** (and some Hentai cards) — `.ht-card__ep` will return empty string; `cleanText()` → null is correct behavior.
2. **`ht-badge--new` badge text** — observed only "Ongoing" so far. May also carry "Completed" or "Hiatus" on other pages — treat it as a free-text status string.
3. **`ht-badge--preview`** — a third badge type seen on some Hentai cards meaning "preview only." This is a type variant, not a status. The first `.ht-badge` is always the content type (Hentai/JAV/Manga/TV); subsequent badges are sub/preview/status.
4. **Views text cleanup** — `.ht-card__views` contains an SVG and a `.ht-sr` span ("Dilihat ") before the number. Use `.clone().find('.ht-sr, svg').remove().end().text()` to get just the number string.
5. **`postId` / `a.tip[rel]`** — completely gone. If any downstream code depends on `postId`, it will receive `null` and must be updated.
6. **`/series/` pagination URL shape** — page N at `/series/page/N/?type=hentai&order=update`. Query params are preserved in the href. The existing `/page\/(\d+)\/` regex extracts the page number correctly.
7. **`/hentai/page/N/` URL shape** — unchanged path structure, still `/hentai/page/2/`.
8. **Manga `/manga/page/N/`** — unchanged path structure.
9. **The old `Rekomendasi` tab section** is gone. The closest equivalent is the sidebar `.ht-box.ht-popular` widget with per-type ranked lists, but it has a completely different structure.
10. **`scrapeListing` slug-based routing** still works for `/hentai/`, `/jav/`, `/2d/`, `/uncensored/` — same URL paths, just different card and pagination selectors.
