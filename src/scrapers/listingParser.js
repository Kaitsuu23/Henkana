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
 * Generic scraper untuk halaman listing hentaicop.com:
 * /hentai/, /2d/, /jav/, /uncensored/, /series/
 *
 * @param {string} slug  - path segment, contoh: 'hentai', '2d', 'jav', 'uncensored', 'series'
 * @param {number} page  - nomor halaman (default: 1)
 */
async function scrapeListing(slug, page = 1) {
  const pageNum = parseInt(page) || 1;
  const url = pageNum > 1
    ? `${BASE_URL}/${slug}/page/${pageNum}/`
    : `${BASE_URL}/${slug}/`;

  const html = await fetchHTML(url);
  const $    = cheerio.load(html);

  const items = [];

  $('article.ht-card').each((_, card) => {
    const $c = $(card);

    const $titleLink  = $c.find('h2.ht-card__title a, h3.ht-card__title a').first();
    const cardUrl     = toAbsoluteURL($titleLink.attr('href') || null);
    const title       = cleanText($titleLink.text()) || null;
    const lastEpisode = cleanText($c.find('.ht-card__ep').text()) || null;
    const thumbnail   = $c.find('.ht-card__media img').first().attr('src') || null;
    const type        = cleanText($c.find('.ht-card__badges .ht-badge').first().text()) || null;
    const status      = cleanText($c.find('.ht-badge.ht-badge--new').text()) || null;

    if (title && cardUrl) {
      items.push({ title, thumbnail, url: cardUrl, lastEpisode, type, status });
    }
  });

  if (items.length === 0 && pageNum === 1) {
    const err = new Error(`Data ${slug} tidak ditemukan`);
    err.statusCode = 404;
    err.code = 'NOT_FOUND';
    throw err;
  }

  // ── Pagination ─────────────────────────────────────────────
  let totalPages = pageNum;
  $('nav.ht-pager a.page-numbers').each((_, a) => {
    const m = $(a).attr('href')?.match(/\/page\/(\d+)\//);
    if (m) {
      const n = parseInt(m[1]);
      if (n > totalPages) totalPages = n;
    }
  });

  const baseUrl = `${BASE_URL}/${slug}`;

  return {
    page       : pageNum,
    totalPages,
    hasNextPage: pageNum < totalPages,
    hasPrevPage: pageNum > 1,
    nextPage   : pageNum < totalPages ? `${baseUrl}/page/${pageNum + 1}/` : null,
    prevPage   : pageNum > 1 ? (pageNum - 1 === 1 ? `${baseUrl}/` : `${baseUrl}/page/${pageNum - 1}/`) : null,
    total      : items.length,
    data       : items,
  };
}

module.exports = { scrapeListing };
