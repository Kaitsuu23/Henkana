const cheerio = require('cheerio');
const { fetchHTML } = require('../utils/fetcher');

const BASE_URL = process.env.BASE_URL || 'https://hentaicop.com';

function cleanText(text) {
  return text ? text.replace(/\s+/g, ' ').trim() : null;
}

function toAbsoluteURL(url) {
  if (!url) return null;
  if (url.startsWith('http')) return url;
  return `${BASE_URL}${url.startsWith('/') ? '' : '/'}${url}`;
}

/**
 * Decode base64 value dari a.ht-server[data-src] lalu ekstrak iframe src
 * Format decoded: "<iframe ... src="URL" ...></iframe>"
 *
 * Di hentaicop.com embed URL bisa berupa path relatif (/play/v/...)
 * sehingga perlu di-convert ke absolute.
 *
 * @param {string} label - nama server dari data-ht-name atau teks elemen
 * @param {string} b64   - base64 string dari attribute data-src
 * @returns {{ name: string, embedUrl: string } | null}
 */
function decodeServerOption(label, b64) {
  try {
    const decoded  = Buffer.from(b64, 'base64').toString('utf8');
    const match    = decoded.match(/src=["']([^"']+)["']/);
    if (!match) return null;

    const embedUrl = toAbsoluteURL(match[1]);
    return {
      name    : cleanText(label) || 'Unknown',
      embedUrl,
    };
  } catch {
    return null;
  }
}

/**
 * Scrape halaman watch/episode hentaicop.com
 *
 * Selector yang digunakan:
 *   title         : h1.ht-watch__title
 *   series title  : .ht-seriesbox__body .ht-box__title a
 *   series url    : a.ht-epnav__btn--all[href]
 *   series thumb  : .ht-seriesbox__poster img[src|data-src]
 *   servers       : a.ht-server[data-src] → base64 decode → iframe src
 *   active embed  : #pembed iframe[src] | .ht-player__frame iframe[src]
 *   prev episode  : a.ht-epnav__btn--prev[href]  (absent when no prev)
 *   next episode  : a.ht-epnav__btn--next[href]  (absent when no next)
 *
 * @param {string} url - URL halaman episode
 */
async function scrapeWatch(url) {
  const html = await fetchHTML(url);
  const $    = cheerio.load(html);

  // ── Episode title ──────────────────────────────────────────
  const title = cleanText($('h1.ht-watch__title').text()) || null;

  // ── Series info ────────────────────────────────────────────
  const seriesTitle = cleanText($('.ht-seriesbox__body .ht-box__title a').text()) || null;
  const seriesUrl   = toAbsoluteURL(
    $('a.ht-epnav__btn--all').attr('href') || null
  );
  const seriesThumb =
    $('.ht-seriesbox__poster img').attr('src') ||
    $('.ht-seriesbox__poster img').attr('data-src') ||
    null;

  // ── Server list dari a.ht-server ──────────────────────────
  const servers = [];
  $('a.ht-server[data-src]').each((_, el) => {
    const b64   = $(el).attr('data-src');
    const label = $(el).attr('data-ht-name') || cleanText($(el).text());
    const server = decodeServerOption(label, b64);
    if (server) servers.push(server);
  });

  // ── Active/default embed ───────────────────────────────────
  const rawEmbed =
    $('#pembed iframe, .ht-player__frame iframe').first().attr('src') ||
    servers[0]?.embedUrl ||
    null;
  const activeEmbed = toAbsoluteURL(rawEmbed);

  // ── Navigasi prev / next ───────────────────────────────────
  // Ketika tidak ada episode, site merender <span> bukan <a>,
  // sehingga selector a. akan mengembalikan undefined secara otomatis.
  const prevUrl = toAbsoluteURL($('a.ht-epnav__btn--prev').attr('href') || null);
  const nextUrl = toAbsoluteURL($('a.ht-epnav__btn--next').attr('href') || null);

  // ── Download table ─────────────────────────────────────────
  const downloads = [];
  $('.ht-dl__table tbody tr').each((_, row) => {
    // Skip baris VIP-locked
    if ($(row).hasClass('is-locked')) return;

    const serverName  = cleanText($(row).find('td.ht-dl__host span').first().text()) || null;
    const serverBadge = cleanText($(row).find('td.ht-dl__host .ht-badge').text()) || null;
    const quality     = cleanText($(row).find('td.ht-dl__q').text()) || null;
    const size        = cleanText($(row).find('td.ht-dl__size').text()) || null;
    const dlUrl       = toAbsoluteURL($(row).find('td.ht-dl__act a').attr('href') || null);

    if (serverName && dlUrl) {
      downloads.push({
        server : serverBadge ? `${serverName} (${serverBadge})` : serverName,
        quality,
        size,
        url    : dlUrl,
      });
    }
  });

  if (!title && servers.length === 0 && downloads.length === 0) {
    const err = new Error('Data halaman episode tidak ditemukan');
    err.statusCode = 404;
    err.code = 'NOT_FOUND';
    throw err;
  }

  return {
    title,
    series: {
      title    : seriesTitle,
      url      : seriesUrl,
      thumbnail: seriesThumb,
    },
    activeEmbed,
    servers,
    downloads,
    navigation: {
      prev: prevUrl,
      next: nextUrl,
    },
  };
}

module.exports = { scrapeWatch };
