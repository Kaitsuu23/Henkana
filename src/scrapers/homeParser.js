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
 * Parse anime/JAV card — article.ht-card without .ht-card__chs
 */
function parseHtCard($, el) {
  const $el = $(el);
  const $titleLink = $el.find('h2.ht-card__title a, h3.ht-card__title a').first();
  const url        = toAbsoluteURL($titleLink.attr('href') || null);
  const title      = cleanText($titleLink.text()) || null;
  const thumbnail  = $el.find('.ht-card__media img').first().attr('src') || null;
  const lastEpisode = cleanText($el.find('.ht-card__ep').text()) || null;
  const type       = cleanText($el.find('.ht-card__badges .ht-badge').first().text()) || null;
  const status     = cleanText($el.find('.ht-badge.ht-badge--new').text()) || null;
  const views      = cleanText(
    $el.find('.ht-card__views').clone().find('.ht-sr, svg').remove().end().text()
  ) || null;
  const meta       = cleanText($el.find('.ht-card__meta').text()) || null;

  return { title, thumbnail, url, lastEpisode, type, status, views, meta };
}

/**
 * Parse manga card — article.ht-card with .ht-card__chs
 */
function parseHtMangaCard($, el) {
  const $el = $(el);
  const $titleLink = $el.find('h2.ht-card__title a, h3.ht-card__title a').first();
  const url        = toAbsoluteURL($titleLink.attr('href') || null);
  const title      = cleanText($titleLink.text()) || null;
  const thumbnail  = $el.find('.ht-card__media img').first().attr('src') || null;
  const type       = cleanText($el.find('.ht-card__badges .ht-badge').first().text()) || null;
  const views      = cleanText(
    $el.find('.ht-card__views').clone().find('.ht-sr, svg').remove().end().text()
  ) || null;

  const latestChapters = [];
  $el.find('.ht-card__chs li').each((_, li) => {
    const $a   = $(li).find('a');
    const chUrl = toAbsoluteURL($a.attr('href') || null);
    const chTxt = cleanText($a.find('.ht-card__ch').text()) || null;
    const date  = cleanText($a.find('time').text()) ||
                  $a.find('time').attr('datetime') || null;
    if (chTxt && chUrl) latestChapters.push({ chapter: chTxt, url: chUrl, date });
  });

  return { title, thumbnail, url, type, views, latestChapters };
}

/**
 * Scrape halaman utama hentaicop.com
 * @returns {Promise<Object>}
 */
async function scrapeHome() {
  const html = await fetchHTML(BASE_URL);
  const $    = cheerio.load(html);

  const sectionMap = new Map();

  $('section.ht-section').each((domIdx, el) => {
    const $sec    = $(el);
    const heading = cleanText($sec.find('.ht-section__title').text()) || null;
    const seeMore = toAbsoluteURL($sec.find('.ht-section__more').attr('href') || null);

    // Detect section type by presence of chapter list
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

  const sections = [...sectionMap.values()];

  if (sections.length === 0) {
    const err = new Error('Tidak ada data ditemukan di halaman utama');
    err.statusCode = 404;
    err.code = 'NOT_FOUND';
    throw err;
  }

  return {
    source: BASE_URL,
    totalSections: sections.length,
    sections,
  };
}

module.exports = { scrapeHome };
