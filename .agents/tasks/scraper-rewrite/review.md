# Scraper Rewrite Review

**Commit reviewed:** `ec84fdc` — "fix: rewrite scrapers for new ht- CSS design system"  
**Files in scope:** `homeParser.js`, `listingParser.js`, `mangaParser.js`, `searchParser.js`, `genreParser.js`, `detailParser.js`  
**Reference:** `.agents/tasks/hentaicop-new-design.md`

---

## Evidence Summary

### homeParser.js

All selectors match the investigation report. `section.ht-section` iteration replaces `.postbody .bixbox` loop. Card fields use correct new selectors: `.ht-card__title a`, `.ht-card__media img`, `.ht-card__ep`, `.ht-card__badges .ht-badge:first-child`, `.ht-badge.ht-badge--new`, `.ht-card__views`. SVG and `.ht-sr` stripped via `.clone().find('.ht-sr, svg').remove().end().text()`. `h2.ht-card__title a, h3.ht-card__title a` covers both listing and home card variants. `lastEpisode` and `status` fall back to `null` via `cleanText() || null`. `postId` removed (gone from site). Section heading uses `.ht-section__title`, see-more uses `.ht-section__more`. Manga detection by `.ht-card__chs` presence is correct. Return shape: `{ source, totalSections, sections }` where each section has `{ section, type, seeMore, data }`. No scope creep.

### listingParser.js

All selectors correct. `article.ht-card`, pagination via `nav.ht-pager a.page-numbers`. Title selector uses `h2.ht-card__title a, h3.ht-card__title a`. Return shape: `{ page, totalPages, hasNextPage, hasPrevPage, nextPage, prevPage, total, data }` with data items `{ title, thumbnail, url, lastEpisode, type, status }`. `postId` removed. No old selectors present. Fallback for `lastEpisode`, `status` to `null` correct.

### mangaParser.js

Correct two-section structure: `section.ht-section.ht-rail` (popular) + filter-by-heading for "Update terbaru" (paginated). Manga card parsing uses `.ht-card__chs li`, `.ht-card__ch`, `time` text. Pagination fallback from section-scoped to global pager is sound. Return shape: `{ page, totalSections, sections }` where each section has `{ section, total, pagination, seeMore, data }`. Chapter items: `{ chapter, url, date }`. Views text cleaned with `.ht-sr, svg`. `typeUrl` removed (gone). No `score` field (removed per spec). No old selectors.

### searchParser.js

Correct `article.ht-card` selectors. `nav.ht-pager a.page-numbers` pagination. Return shape: `{ query, page, totalPages, hasNextPage, hasPrevPage, total, data }`. Data item keys: `{ title, thumbnail, url, type, status, episode }`. No old selectors.

### detailParser.js

Related section uses new `section.ht-section` with `.ht-card` first; legacy `.bixbox`/`article.bs` retained as fallback only (runs when new selector yields zero results). This is a guarded fallback, not a live old-design call. All other selectors (`.entry-title`, `.spe span`, `.eplister`, `.genxed`) were not documented as changed in the investigation report and remain unchanged. Return shape preserved.

### genreParser.js — BLOCKER

`scrapeGenreList()` (line 36) uses `.postbody ul.taxindex li, .postbody .tagindex li, .genreindex li` as the primary selector. The investigation report explicitly states `.postbody` is gone from the new design. When this selector finds zero items, the fallback at line 51 (`$('a[href*="/genres/"]')`) runs — this may yield results, but it also picks up every genre link anywhere on the page (navigation, sidebar, breadcrumbs), producing duplicates or unrelated entries. The count field will be `null` for all fallback items. The comment and JSDoc (lines 20, 36) still reference the old `.postbody` structure, confirming this was not updated. This is a file included in the commit that was explicitly scoped for update.

**Triggering path:** Any call to `GET /api/genre` → `scrapeGenreList()` → primary selector yields zero results on new site → fallback `$('a[href*="/genres/"]')` runs → may return noisy/duplicate genre list with no count data, or may succeed unreliably depending on page content.

**Correction required:** Replace line 36 with the new genre list selector for the `ht-` design. The investigation report did not document the `/genre/` page HTML, so the coder must inspect that page and apply its actual structure. At minimum, the stale `.postbody` primary must be removed or replaced with a confirmed working selector.

---

## Selector Correctness — Pass/Fail by File

| File | Old selectors removed | New selectors correct | Verdict |
|---|---|---|---|
| homeParser.js | ✅ | ✅ | Pass |
| listingParser.js | ✅ | ✅ | Pass |
| mangaParser.js | ✅ | ✅ | Pass |
| searchParser.js | ✅ | ✅ | Pass |
| genreParser.js | ❌ `.postbody` in live code (line 36) | ✅ (scrapeGenreAnime only) | **Fail** |
| detailParser.js | ✅ (legacy fallback guarded) | ✅ | Pass |

## Return Shape Preservation

- `scrapeHome`: shape unchanged structurally (`source`, `totalSections`, `sections`). Key `seeMore` added to each section — this is **new** relative to the old parser. Acceptable because the old parser had no equivalent (old site had no "see all" links), and downstream callers spread `...data` without enumerating keys.
- `scrapeListing`: `postId` removed from items (was always present in old shape). Downstream consumers reading `data[n].postId` will get `undefined` instead of a value. Per the investigation report, `postId` is completely gone from the site HTML — this removal is required by the spec.
- `scrapeManga`: `typeUrl` and `score` removed from manga card items (gone per spec). Required.
- All function signatures unchanged.

## Edge Cases

- `lastEpisode` absent on JAV cards: `cleanText('') || null` → `null`. ✅
- `status` absent: `cleanText('') || null` → `null`. ✅
- Views text: `.clone().find('.ht-sr, svg').remove().end().text()` strips SVG and screen-reader span. ✅
- `toAbsoluteURL(null)` returns `null` safely. ✅

## Scope Creep

None. No new endpoints, fields, or unrequested refactors beyond the stated selector changes.

## Syntax

No syntax errors detected in any of the six modified files.

---

## Verdict

**CHANGES_REQUESTED**

One blocker: `genreParser.js` `scrapeGenreList()` retains `.postbody` primary selector (line 36) that is confirmed dead on the new site design, in a file explicitly included in this commit's scope.
