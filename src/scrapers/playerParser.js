const axios   = require('axios');
const cheerio = require('cheerio');

const BASE_URL = process.env.BASE_URL || 'https://hentaicop.com';
const UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Safari/537.36';

// Header browser-like. Player menolak request tanpa header browser standar.
const BROWSER_HEADERS = {
  'User-Agent'               : UA,
  Accept                     : 'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
  'Accept-Language'          : 'en-US,en;q=0.9,id;q=0.8',
  Connection                 : 'keep-alive',
  'Upgrade-Insecure-Requests': '1',
  Referer                    : BASE_URL,
};

// ─────────────────────────────────────────────────────────────
// Main: extract stream via HTTP
// ─────────────────────────────────────────────────────────────

/**
 * Ekstrak semua quality stream dari embed URL baru (/play/v/{id}/).
 * Player menyimpan konfigurasi di window.HCV JSON object.
 *
 * @param {string} embedUrl
 * @returns {{ hlsUrl: string|null, sources: Array }}
 */
async function extractStreamFromEmbed(embedUrl) {
  if (!embedUrl) {
    const err = new Error('Embed URL tidak ditemukan');
    err.statusCode = 404;
    err.code = 'NOT_FOUND';
    throw err;
  }

  const r = await axios.get(embedUrl, {
    timeout: 15000,
    headers: BROWSER_HEADERS,
    maxRedirects: 5,
  });

  const hcvMatch = r.data.match(/window\.HCV\s*=\s*(\{[\s\S]*?\});?\s*<\/script>/);
  if (!hcvMatch) {
    const err = new Error('Format player tidak dikenali (window.HCV tidak ditemukan)');
    err.statusCode = 502;
    err.code = 'PARSE_ERROR';
    throw err;
  }

  let hcv;
  try {
    hcv = JSON.parse(hcvMatch[1].replace(/\\u0026/g, '&').replace(/\\\//g, '/'));
  } catch (e) {
    const err = new Error('Gagal parse window.HCV JSON: ' + e.message);
    err.statusCode = 502;
    err.code = 'PARSE_ERROR';
    throw err;
  }

  const lockedSet = new Set((hcv.lock || []).map(Number));
  const sources = (hcv.src || []).map(s => ({
    quality: `${s.q}p`,
    type   : 'hls',
    file   : s.src,
    mp4    : s.mp4 || null,
    locked : lockedSet.has(Number(s.q)),
  }));

  const hlsUrl = sources.find(s => !s.locked)?.file || sources[0]?.file || null;
  return { hlsUrl, sources };
}

/**
 * Ekstrak HLS stream dari halaman episode (dengan quality selector).
 *
 * @param {string} episodeUrl
 * @param {string} quality - e.g. '720p'
 */
async function extractStreamUrl(episodeUrl, quality = '720p') {
  // Fetch episode page to get the active embed URL
  const pageR = await axios.get(episodeUrl, {
    timeout: 15000,
    headers: BROWSER_HEADERS,
    maxRedirects: 5,
  });
  const $ = cheerio.load(pageR.data);
  const rawEmbed = $('#pembed iframe, .ht-player__frame iframe').first().attr('src');
  const embedUrl = rawEmbed
    ? (rawEmbed.startsWith('http') ? rawEmbed : `${BASE_URL}${rawEmbed}`)
    : null;

  const result = await extractStreamFromEmbed(embedUrl);

  if (!result.hlsUrl) {
    const err = new Error('HLS URL tidak ditemukan di player config');
    err.statusCode = 404;
    err.code = 'NOT_FOUND';
    throw err;
  }

  const targetSource = result.sources.find(s => s.quality === quality && !s.locked)
    || result.sources.find(s => !s.locked)
    || result.sources[0];

  return {
    method : 'http',
    quality: targetSource?.quality || quality,
    hlsUrl : targetSource?.file || result.hlsUrl,
    sources: result.sources,
    note   : 'URL HLS bersifat signed dan akan expired dalam beberapa jam',
  };
}

module.exports = { extractStreamUrl, extractStreamFromEmbed };
