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
 * Scrape hasil pencarian berdasarkan keyword
 *
 * URL format: /?s=keyword atau /page/N/?s=keyword
 *
 * @param {string} query  - keyword pencarian
 * @param {number} page   - nomor halaman (default: 1)
 */
async function scrapeSearch(query, page = 1) {
  const pageNum = parseInt(page) || 1;

  const searchURL =
    pageNum > 1
      ? `${BASE_URL}/page/${pageNum}/?s=${encodeURIComponent(query)}`
      : `${BASE_URL}/?s=${encodeURIComponent(query)}`;

  const html = await fetchHTML(searchURL);
  const $ = cheerio.load(html);

  const results = [];

  $('article.ht-card').each((_, card) => {
    const $c = $(card);

    const $titleLink = $c.find('h2.ht-card__title a, h3.ht-card__title a').first();
    const url        = toAbsoluteURL($titleLink.attr('href') || null);
    const title      = cleanText($titleLink.text()) || null;
    const thumbnail  = $c.find('.ht-card__media img').first().attr('src') || null;
    const type       = cleanText($c.find('.ht-card__badges .ht-badge').first().text()) || null;
    // On search pages .ht-card__ep may carry status text
    const status     = cleanText($c.find('.ht-badge.ht-badge--new').text()) || null;
    const episode    = cleanText($c.find('.ht-card__ep').text()) || null;

    if (title && url) {
      results.push({ title, thumbnail, url, type, status, episode });
    }
  });

  // Pagination
  let totalPages = pageNum;
  $('nav.ht-pager a.page-numbers').each((_, a) => {
    const match = $(a).attr('href')?.match(/\/page\/(\d+)\//);
    if (match) {
      const n = parseInt(match[1]);
      if (n > totalPages) totalPages = n;
    }
  });

  if (results.length === 0 && pageNum === 1) {
    const err = new Error(`Tidak ada hasil pencarian untuk "${query}"`);
    err.statusCode = 404;
    err.code = 'NOT_FOUND';
    throw err;
  }

  return {
    query,
    page: pageNum,
    totalPages,
    hasNextPage: pageNum < totalPages,
    hasPrevPage: pageNum > 1,
    total: results.length,
    data: results,
  };
}

module.exports = { scrapeSearch };
