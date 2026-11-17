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
 * Parse manga card — article.ht-card with .ht-card__chs chapter list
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
 * Parse card tanpa chapter list (popular rail)
 */
function parseHtCard($, el) {
  const $el = $(el);
  const $titleLink = $el.find('h2.ht-card__title a, h3.ht-card__title a').first();
  const url        = toAbsoluteURL($titleLink.attr('href') || null);
  const title      = cleanText($titleLink.text()) || null;
  const thumbnail  = $el.find('.ht-card__media img').first().attr('src') || null;
  const type       = cleanText($el.find('.ht-card__badges .ht-badge').first().text()) || null;
  const views      = cleanText(
    $el.find('.ht-card__views').clone().find('.ht-sr, svg').remove().end().text()
  ) || null;

  return { title, thumbnail, url, type, views, latestChapters: [] };
}

/**
 * Scrape halaman /manga/ dengan dua section:
 *   - section.ht-section.ht-rail → "Paling banyak dibaca" (popular, no pagination)
 *   - section.ht-section         → "Update terbaru" (paginated, cards with chapters)
 *
 * @param {number} page - nomor halaman untuk "Update terbaru" (default: 1)
 */
async function scrapeManga(page = 1) {
  const pageNum = parseInt(page) || 1;
  const url = pageNum > 1
    ? `${BASE_URL}/manga/page/${pageNum}/`
    : `${BASE_URL}/manga/`;

  const html = await fetchHTML(url);
  const $    = cheerio.load(html);

  const sections = [];

  // ── Popular rail (ht-section.ht-rail) ─────────────────────
  const $popularSection = $('section.ht-section.ht-rail').first();
  if ($popularSection.length > 0) {
    const popularHeading = cleanText($popularSection.find('.ht-section__title').text()) || null;
    const popularSeeMore = toAbsoluteURL($popularSection.find('.ht-section__more').attr('href') || null);
    const popularCards   = [];

    $popularSection.find('article.ht-card').each((_, card) => {
      const parsed = parseHtCard($, card);
      if (parsed.url) popularCards.push(parsed);
    });

    if (popularCards.length > 0) {
      sections.push({
        section   : popularHeading,
        total     : popularCards.length,
        pagination: null,
        seeMore   : popularSeeMore,
        data      : popularCards,
      });
    }
  }

  // ── Update terbaru section (paginated, manga cards with chapters) ──
  const $updateSection = $('section.ht-section').filter((_, el) =>
    $(el).find('.ht-section__title').text().includes('Update terbaru')
  );

  if ($updateSection.length > 0) {
    const updateHeading = cleanText($updateSection.find('.ht-section__title').text()) || null;
    const updateSeeMore = toAbsoluteURL($updateSection.find('.ht-section__more').attr('href') || null);
    const updateCards   = [];

    $updateSection.find('article.ht-card').each((_, card) => {
      const parsed = parseHtMangaCard($, card);
      if (parsed.url) updateCards.push(parsed);
    });

    // Pagination within this section, fallback to global pager
    let totalPages = pageNum;
    const $pager = $updateSection.find('nav.ht-pager a.page-numbers').length > 0
      ? $updateSection.find('nav.ht-pager a.page-numbers')
      : $('nav.ht-pager a.page-numbers');

    $pager.each((_, a) => {
      const m = $(a).attr('href')?.match(/\/page\/(\d+)\//);
      if (m) {
        const n = parseInt(m[1]);
        if (n > totalPages) totalPages = n;
      }
    });

    const pagination = {
      currentPage: pageNum,
      totalPages,
      hasNextPage: pageNum < totalPages,
      hasPrevPage: pageNum > 1,
      nextPage   : pageNum < totalPages ? `${BASE_URL}/manga/page/${pageNum + 1}/` : null,
      prevPage   : pageNum > 1 ? (pageNum - 1 === 1 ? `${BASE_URL}/manga/` : `${BASE_URL}/manga/page/${pageNum - 1}/`) : null,
    };

    if (updateCards.length > 0) {
      sections.push({
        section   : updateHeading,
        total     : updateCards.length,
        pagination,
        seeMore   : updateSeeMore,
        data      : updateCards,
      });
    }
  }

  if (sections.length === 0 && pageNum === 1) {
    const err = new Error('Data manga tidak ditemukan');
    err.statusCode = 404;
    err.code = 'NOT_FOUND';
    throw err;
  }

  return {
    page         : pageNum,
    totalSections: sections.length,
    sections,
  };
}

module.exports = { scrapeManga };
