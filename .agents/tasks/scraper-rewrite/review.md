# Scraper Rewrite Review

**Commits reviewed:** `ec84fdc` (main rewrite), `b16286c` (genreParser fix)  
**Reference:** `.agents/tasks/hentaicop-new-design.md`

---

## Evidence summary

All six rewritten files were read in full and compared against the original versions from `git show 1367e76:src/scrapers/<file>`. Every caller (routes, wrapper parsers) was checked for key consumption.

### Selector correctness

All old selectors (`article.bs`, `.bixbox`, `.postbody`, `.typez`, `.epx`, `.sb`, `a.tip`, `a.img-link`, `.hc-sc-card`, `.hc-arc-chap-item`, `.pagination`) have been replaced in every rewritten file.

New selectors used match the investigation report exactly:

| File | Key selector changes | Match |
|---|---|---|
| homeParser.js | `section.ht-section` iteration; `.ht-section__title`; `.ht-section__more`; `article.ht-card`; `.ht-card__title a`; `.ht-card__media img`; `.ht-card__ep`; `.ht-badge.ht-badge--new`; `.ht-card__views`; `.ht-card__chs li` | ✓ |
| listingParser.js | `article.ht-card`; `nav.ht-pager a.page-numbers` | ✓ |
| mangaParser.js | `section.ht-section.ht-rail` (popular); `section.ht-section` text-filter for "Update terbaru"; `.ht-card__chs li`; `.ht-card__ch`; `time[datetime]`; `nav.ht-pager a.page-numbers` | ✓ |
| searchParser.js | `article.ht-card`; `nav.ht-pager a.page-numbers` | ✓ |
| genreParser.js | `article.ht-card`; `nav.ht-pager a.page-numbers` | ✓ |
| detailParser.js | New `section.ht-section` path for related cards with `.bixbox`/`article.bs` legacy fallback retained | ✓ |

### Return shape preservation

**homeParser** — `scrapeHome()` outer shape `{source, totalSections, sections}` is identical. Per-section object previously had `{section, type, tabs, data}` where `tabs` was only populated for the "Rekomendasi" tab structure (now gone from site). New shape `{section, type, seeMore, data}` removes `tabs` (correctly, the tab structure no longer exists) and adds `seeMore` (new field exposed by new design). No route or client accesses the `tabs` key. The route spreads the result directly.

Per-card shape for anime cards gains `meta` (new `.ht-card__meta` date field) and `views` (previously only `parseStyleFor` included it). Both are additive; the investigation report documents both fields as present in the new card HTML.

**listingParser** — `scrapeListing()` outer shape `{page, totalPages, hasNextPage, hasPrevPage, nextPage, prevPage, total, data}` is identical. Per-item `postId` is removed; investigation report documents it as completely gone from the new HTML. No route accesses `postId` from listingParser output.

**mangaParser** — `scrapeManga()` outer shape `{page, totalSections, sections}` is identical. Per-section shape `{section, total, pagination, seeMore, data}` preserves all original keys. Per-card items gain `views` and lose `typeUrl` and per-chapter `badge`. `typeUrl` removal is documented in the investigation report. The chapter `badge` field existed in the old `parseMangaCard` but was not documented in the investigation report's target chapter shape, and no consumer reads it. `views` is additive.

**searchParser** — Outer shape `{query, page, totalPages, hasNextPage, hasPrevPage, total, data}` is identical. Per-item `postId` removed (gone from HTML). `episode` key name preserved. No route accesses `postId` from search output.

**genreParser** — `scrapeGenreAnime()` outer shape `{genre, page, total, pagination, data}` is identical. Per-item `postId` removed; no route uses it. `lastEpisode` key name preserved.

### Nullable field handling

- `.ht-card__ep` → `cleanText(...) || null` — correct null fallback in all parsers.
- `.ht-badge.ht-badge--new` (status) → `cleanText(...) || null` — correct null fallback.
- Views stripping: `.ht-card__views.clone().find('.ht-sr, svg').remove().end().text()` — matches investigation report §4 edge case note (strips both `.ht-sr` span and SVG element).

### Function signatures

All exported functions (`scrapeHome`, `scrapeListing`, `scrapeManga`, `scrapeSearch`, `scrapeGenreList`, `scrapeGenreAnime`, `scrapeDetail`, `scrapeWatch`, `scrapeMangaDetail`) retain their existing signatures. All callers pass the same arguments.

### Scope creep

No new endpoints or routes were added in the rewritten files. The additive card fields (`meta`, `views` on home anime cards) are a direct consequence of representing new HTML fields that did not exist in the old design; they are not new features.

### Syntax

All six modified files are syntactically valid JavaScript. No unclosed blocks, missing braces, or obvious parse errors found.

---

## Verdict

**APPROVED** — no blockers.
