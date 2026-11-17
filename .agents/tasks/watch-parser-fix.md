# Investigation Report: watchParser.js — Broken Selectors After Site Redesign

## Summary

hentaicop.com has fully redesigned its theme. Every CSS class and DOM structure used by
`watchParser.js` and `playerParser.js` has changed. The scraper returns a 404-like error
("Data halaman episode tidak ditemukan") because **all three primary selector groups fail**:
no `.entry-title`, no `.mirror option`, and no `table tr` with the old structure.
Both files need to be rewritten against the new DOM.

---

## 1. Source files read

| File | Purpose |
|------|---------|
| `src/scrapers/watchParser.js` | Scrapes episode page, returns title/series/servers/downloads/nav |
| `src/scrapers/playerParser.js` | Extracts HLS URL from an embed URL (play.php-based) |
| `src/routes/watch.js` | Route that calls both; maps `server.name → quality` |

---

## 2. Old selectors vs. new selectors

### 2.1 Episode title

| | Selector | Example output |
|---|---|---|
| **Old** | `.entry-title` | "Mouse Cursor … Episode 6" |
| **New** | `h1.ht-watch__title` | "Mouse Cursor … Episode 6" |

HTML evidence (line 430 of raw page):
```html
<h1 class="ht-watch__title">Mouse Cursor de Genjitsu o Sousa Dekiru You ni Natta no de, Onnanoko o Ippai Click Shima~su Episode 6</h1>
```

---

### 2.2 Series title + URL

| | Selector | Note |
|---|---|---|
| **Old title** | `.single-info.bixbox .infox h2` | No longer exists |
| **New title** | `.ht-seriesbox__body .ht-box__title a` | Inner `<a>` text is the series title |
| **Old URL** | `.naveps a[aria-label="Semua Episode"]` | No longer exists |
| **New URL** | `.ht-epnav__btn--all[href]` | The "Semua episode" nav button |

HTML evidence (line 542):
```html
<h2 class="ht-box__title" id="ht-sbox-t">
  <a href="https://hentaicop.com/series/mouse-cursor-.../"> Mouse Cursor … </a>
</h2>
```
HTML evidence (line 353):
```html
<a class="ht-epnav__btn ht-epnav__btn--all"
   href="https://hentaicop.com/series/mouse-cursor-.../"> … </a>
```

Alternative for series URL: also present in `.ht-watch__meta a[href]` (the breadcrumb-style link in the meta row, line 435).

---

### 2.3 Series thumbnail

| | Selector | Note |
|---|---|---|
| **Old** | `.single-info.bixbox .thumb img[src]` | No longer exists |
| **New** | `.ht-seriesbox__poster img` | The `<img>` inside the poster link |

HTML evidence (line 540):
```html
<a class="ht-seriesbox__poster" href="…">
  <img src="https://hentaicop.com/wp-content/uploads/2026/09/323983-214x300.webp" …/>
</a>
```
The `src` attribute is present (not lazy-loaded with `data-src`), so `.attr('src')` works directly.

---

### 2.4 Server / embed list

This is the most significant structural change.

**Old mechanism:** `<select class="mirror">` with `<option value="{base64}">` elements. Base64
decoded to an HTML fragment containing `<iframe src="…">`. Each option = one server.

**New mechanism:** `<a class="ht-server">` anchor elements inside `#ht-servers`, each with a
`data-src` attribute holding the same base64-encoded iframe HTML.

```
#ht-servers  →  a.ht-server[data-src="{base64}"][data-ht-name="{label}"]
```

HTML evidence (lines 340–341):
```html
<a class="ht-server is-active"
   href="…/v/1/"
   data-ht-server="1"
   data-src="PGlmcmFtZSB0aXRsZT0i…"
   data-ht-name="HC"
   data-badge="Utama">HC</a>
```

Decoded `data-src` value:
```html
<iframe title="Pemutar video — HC" src="/play/v/fd33d57152e8/?q=1080"
        width="100%" height="100%" frameborder="0" allowfullscreen></iframe>
```

The base64 → iframe src decode logic in `decodeServerOption()` is **reusable as-is** — just
change the selector from `.mirror option[value!=""]` to `a.ht-server[data-src]`, and read
`data-src` instead of `value`, and `data-ht-name` instead of option text.

**Active/default embed:**

| | Selector |
|---|---|
| **Old** | `.player-embed iframe[src]` |
| **New** | `#pembed iframe[src]` or `div.ht-player__frame iframe[src]` |

HTML evidence (lines 330–331):
```html
<div class="ht-player__frame" id="pembed">
  <iframe … src="/play/v/fd33d57152e8/?q=1080" …></iframe>
</div>
```

**New embed URL format:** `/play/v/{id}/?q={quality}` (relative path, no longer `/play.php?…`).
`toAbsoluteURL()` will correctly expand it to `https://hentaicop.com/play/v/…`.

---

### 2.5 Download table

| | Old | New |
|---|---|---|
| Container | `table > tbody > tr` (generic) | `.ht-dl__table tbody tr` |
| Server cell | `td[0]` — text without inner `<span>` badge | `td.ht-dl__host` — two `<span>` children: name + badge |
| Quality cell | `td[1]` — hidden span with `-Hentaicop-` | `td.ht-dl__q` — clean text, no hidden spans |
| Size cell | `td[2]` | `td.ht-dl__size` |
| Link cell | `td[3] a[href]` | `td.ht-dl__act a[href]` |
| Locked rows | (not in old HTML) | `tr.is-locked` — VIP-only rows; `<a href>` points to `/member/` not a file |

HTML evidence (lines 453–492):
```html
<table class="ht-dl__table">
  <thead><tr><th>Server</th><th>Kualitas</th><th>Ukuran</th><th>Tautan</th></tr></thead>
  <tbody>
    <tr class="is-locked">
      <td class="ht-dl__host"><span>HC</span> <span class="ht-badge ht-badge--locked">VIP ONLY</span></td>
      <td class="ht-dl__q">1080p</td>
      <td class="ht-dl__size">86.3 MB</td>
      <td class="ht-dl__act">
        <a href="https://hentaicop.com/member/">Upgrade</a>
      </td>
    </tr>
    <tr>
      <td class="ht-dl__host"><span>HC</span> <span class="ht-badge ht-badge--new">Cepat</span></td>
      <td class="ht-dl__q">720p</td>
      <td class="ht-dl__size">40.9 MB</td>
      <td class="ht-dl__act">
        <a href="/unduh/fd33d57152e8/?q=720">Download</a>
      </td>
    </tr>
    …
  </tbody>
</table>
```

Download URLs are now `/unduh/{id}/?q={quality}` (relative). `toAbsoluteURL()` will convert them.
Locked rows should be **skipped** (no usable download URL for free users).

---

### 2.6 Navigation (prev / next episode)

| | Old selector | New selector |
|---|---|---|
| **Prev** | `.naveps .nvs:first-child a[href]` (null if `.nolink`) | `a.ht-epnav__btn--prev[href]` (absent or `.is-disabled span` if no prev) |
| **Next** | `.naveps a[aria-label="next"][href]` | `a.ht-epnav__btn--next[href]` (absent or `.is-disabled span` if no next) |
| **All episodes** | `.naveps a[aria-label="Semua Episode"][href]` | `a.ht-epnav__btn--all[href]` |

HTML evidence (lines 349–357):
```html
<!-- has prev, no next -->
<a class="ht-epnav__btn ht-epnav__btn--prev"
   href="…episode-4/" rel="prev"> … Episode 4 … </a>

<a class="ht-epnav__btn ht-epnav__btn--all"
   href="…/series/…/"> … </a>

<!-- next is disabled: rendered as <span> not <a> -->
<span class="ht-epnav__btn ht-epnav__btn--next is-disabled"
      aria-disabled="true"> … Tidak ada … </span>
```

When a direction is unavailable, the site renders a `<span>` (not `<a>`) so `.attr('href')` on the
`<a>` selector simply returns `undefined` — no extra `.nolink` check needed.

---

## 3. playerParser.js — complete rewrite needed

The player format has **completely changed**. The old flow was:

1. Fetch `/play.php?…`
2. Find `var p = "…"` → reverse + base64 decode
3. Find `var kodeRHS = "…"` → base64 decode → parse jwplayer sources

The new `/play/v/{id}/?q={quality}` page exposes sources directly in a `window.HCV` JSON object
embedded in a `<script>` tag:

```js
window.HCV = {
  "id": "fd33d57152e8",
  "q": 720,
  "src": [
    {
      "q": 720,
      "src": "https://9385b44eef82e4b1ce998.site/hls/hc/umum/fd33d57152e8/…/index-v1-a1.m3u8?hcs=…&hce=…",
      "mp4": "https://9385b44eef82e4b1ce998.site/mp4/hc/umum/fd33d57152e8/….mp4?hcs=…&hce=…"
    },
    { "q": 480, "src": "…m3u8…", "mp4": "…" },
    { "q": 360, "src": "…m3u8…", "mp4": "…" }
  ],
  "lock": [1080],
  "member": "https://hentaicop.com/member/",
  …
}
```

Key observations:
- `src[].src` is the HLS `.m3u8` URL directly — no decoding required.
- `src[].mp4` is a direct MP4 URL.
- `lock` array lists quality levels locked behind VIP (1080p here).
- The `q` query param on the embed URL controls which quality the `<video>` element defaults to,
  but all qualities are present in the `src` array regardless.
- URLs are signed (`hcs` + `hce` params) and expire (the `hce` value is a Unix timestamp).

The `var p` / `var kodeRHS` patterns no longer exist. `extractStreamFromEmbed()` will always throw
`PARSE_ERROR` on the new player pages.

---

## 4. Impact on `watch.js` route

`watch.js` calls `scrapeWatch()` → gets `servers[]` → calls `extractStreamFromEmbed(server.embedUrl)`
for each server, then parses quality from `server.name` via `/(\d+p)/i` regex.

With the new design:
- There is **one server** ("HC") in the `ht-server` list; it encodes only the 1080p default iframe.
- All quality variants live inside the player page as the `window.HCV.src[]` array.
- Quality parsing from `server.name` ("HC") via `/(\d+p)/i` will always fail — there is no `p`-
  suffixed number in the name.

The correct new flow for `watch.js`:
1. `scrapeWatch()` extracts `servers` (one or more `a.ht-server` entries) and also returns the
   video ID (`fd33d57152e8`) extracted from the active iframe `src`.
2. Fetch `/play/v/{id}/` once → parse `window.HCV.src[]` → all quality streams are there.
3. The separate-per-quality embed fetching loop in `watch.js` is no longer needed (one fetch
   returns all qualities).

---

## 5. Selector change summary (all-at-a-glance)

| Data | Old selector | New selector |
|------|-------------|-------------|
| Episode title | `.entry-title` | `h1.ht-watch__title` |
| Series title | `.single-info.bixbox .infox h2` | `.ht-seriesbox__body .ht-box__title a` |
| Series URL | `.naveps a[aria-label="Semua Episode"]` | `a.ht-epnav__btn--all` |
| Series thumbnail | `.single-info.bixbox .thumb img` | `.ht-seriesbox__poster img` |
| Server list | `.mirror option[value!=""]` | `a.ht-server[data-src]` |
| Server label | `$(opt).text()` | `$(el).attr('data-ht-name')` or `$(el).text()` |
| Server base64 value | `$(opt).attr('value')` | `$(el).attr('data-src')` |
| Active embed iframe | `.player-embed iframe[src]` | `#pembed iframe[src]` or `.ht-player__frame iframe[src]` |
| Prev episode | `.naveps .nvs:first-child a[href]` | `a.ht-epnav__btn--prev[href]` |
| Next episode | `.naveps a[aria-label="next"][href]` | `a.ht-epnav__btn--next[href]` |
| Download table rows | `table tr` (skip i===0) | `.ht-dl__table tbody tr` (skip `.is-locked`) |
| DL server cell | `td[0]` text sans span | `td.ht-dl__host span:first-child` text |
| DL server badge | `td[0] span` text | `td.ht-dl__host .ht-badge` text |
| DL quality | `td[1]` (strip hidden span) | `td.ht-dl__q` text (clean, no stripping needed) |
| DL size | `td[2]` | `td.ht-dl__size` |
| DL link | `td[3] a[href]` | `td.ht-dl__act a[href]` (skip if href contains `/member/`) |
| Player HLS source | `var p` → `var kodeRHS` → jwplayer regex | `window.HCV.src[].src` (direct m3u8 in JSON) |

---

## 6. Recommendations

### watchParser.js — targeted changes

1. **Title:** replace `$('.entry-title').text()` with `$('h1.ht-watch__title').text()`.

2. **Series title:** replace `$info.find('.infox h2').text()` with
   `$('.ht-seriesbox__body .ht-box__title a').text()`.

3. **Series URL:** replace `$('.naveps a[aria-label="Semua Episode"]').attr('href')` with
   `$('a.ht-epnav__btn--all').attr('href')`.

4. **Series thumbnail:** replace `$info.find('.thumb img').attr('src')` with
   `$('.ht-seriesbox__poster img').attr('src') || $('.ht-seriesbox__poster img').attr('data-src')`.

5. **Server list:** replace the `.mirror option` loop with:
   ```js
   $('a.ht-server[data-src]').each((_, el) => {
     const b64   = $(el).attr('data-src');
     const label = $(el).attr('data-ht-name') || cleanText($(el).text());
     const server = decodeServerOption(label, b64);
     if (server) servers.push(server);
   });
   ```
   `decodeServerOption()` itself is unchanged.

6. **Active embed:** replace `$('.player-embed iframe').attr('src')` with
   `$('#pembed iframe, .ht-player__frame iframe').first().attr('src')`.

7. **Navigation:**
   - prev: `$('a.ht-epnav__btn--prev').attr('href')`
   - next: `$('a.ht-epnav__btn--next').attr('href')` (returns undefined when rendered as `<span>`)

8. **Download table:**
   - Replace `$('table tr').each(…)` with `$('.ht-dl__table tbody tr').each(…)`.
   - Skip locked rows: `if ($(row).hasClass('is-locked')) return;`
   - Server name: `cleanText($(row).find('td.ht-dl__host span').first().text())`
   - Server badge: `cleanText($(row).find('td.ht-dl__host .ht-badge').text())`
   - Quality: `cleanText($(row).find('td.ht-dl__q').text())` — no hidden-span stripping needed.
   - Size: `cleanText($(row).find('td.ht-dl__size').text())`
   - URL: `$(row).find('td.ht-dl__act a').attr('href')` — already filtered by skipping `.is-locked`.

9. **Error guard:** the existing check `if (!title && servers.length === 0 && downloads.length === 0)`
   can stay — it correctly throws 404 when all parsing fails.

### playerParser.js — rewrite `extractStreamFromEmbed`

The function signature and what it returns (`{ hlsUrl, sources }`) should stay the same so
`watch.js` needs minimal changes.

New internal logic:
```js
async function extractStreamFromEmbed(embedUrl) {
  const r = await axios.get(embedUrl, { headers: BROWSER_HEADERS, … });

  const hcvMatch = r.data.match(/window\.HCV\s*=\s*(\{[\s\S]*?\});?\s*<\/script>/);
  if (!hcvMatch) throw new Error('Format player tidak dikenali (window.HCV tidak ditemukan)');

  const hcv = JSON.parse(hcvMatch[1].replace(/\\u0026/g, '&').replace(/\\\//g, '/'));

  const sources = (hcv.src || []).map(s => ({
    quality: `${s.q}p`,
    type   : 'hls',
    file   : s.src,
    mp4    : s.mp4 || null,
  }));

  const hlsUrl = sources[0]?.file || null;
  return { hlsUrl, sources };
}
```

The `locked` quality list (`hcv.lock`) can optionally be surfaced to the caller so `watch.js` can
mark locked streams without trying to fetch them.

### watch.js — quality parsing adjustment

The current code parses quality from `server.name` via `/(\d+p)/i`. Since the new server name is
"HC" (no quality suffix), that will always fall back to the full name. The quality is now embedded
in the `window.HCV.src[].q` integer (e.g. `720`).

The simplest fix: after `extractStreamFromEmbed` returns `sources`, use `source.quality` directly
instead of re-parsing the server name. The `watch.js` mapping loop can be replaced with:

```js
// New: one embed URL returns all qualities
const result = await extractStreamFromEmbed(watchData.activeEmbed);
const streams = (result.sources || []).map(s => ({
  quality   : s.quality,  // "720p", "480p", etc.
  serverName: 'HC',
  hlsUrl    : s.file,
  sources   : [{ type: 'hls', file: s.file }, ...(s.mp4 ? [{ type: 'mp4', file: s.mp4 }] : [])],
}));
```

This eliminates the `Promise.allSettled` over multiple servers (now just one call), removes the
fragile quality-from-name regex, and returns all quality options from the single new player format.

---

## 7. Files to change

| File | Scope of change |
|------|----------------|
| `src/scrapers/watchParser.js` | All selector strings; download loop restructure; no logic changes to `decodeServerOption` or `toAbsoluteURL` |
| `src/scrapers/playerParser.js` | `extractStreamFromEmbed` body (complete rewrite of parsing logic); `getEmbedUrl` also needs selector update if it stays in use |
| `src/routes/watch.js` | Simplify the per-server loop to a single `extractStreamFromEmbed(watchData.activeEmbed)` call; remove quality-from-name regex |
