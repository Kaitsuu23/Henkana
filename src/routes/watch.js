const express = require('express');
const router  = express.Router();
const { scrapeWatch }              = require('../scrapers/watchParser');
const { extractStreamFromEmbed }   = require('../scrapers/playerParser');
const { validateTargetURL }        = require('../utils/validator');

/**
 * GET /api/watch?url=https://hentaicop.com/kanojo-saimin-episode-1/
 *
 * Mengambil data halaman episode + semua stream quality sekaligus.
 * Tidak ada mode — selalu return HLS untuk semua quality yang tersedia.
 *
 * Flow:
 *   1. Scrape halaman episode → dapat servers[] (semua embed URL per quality)
 *   2. Extract HLS dari semua embed paralel
 *   3. Return data lengkap + streams[]
 */
router.get('/', async (req, res, next) => {
  try {
    const { url } = req.query;

    const validation = validateTargetURL(url);
    if (!validation.valid) {
      return res.status(400).json({
        success: false,
        error: { code: 'BAD_REQUEST', message: validation.message },
      });
    }

    // Step 1: Scrape halaman episode
    const watchData = await scrapeWatch(url);

    // Step 2: Extract all quality streams from the active embed (one call returns all qualities)
    let streams = [];
    if (watchData.activeEmbed) {
      try {
        const result = await extractStreamFromEmbed(watchData.activeEmbed);
        streams = (result.sources || [])
          .filter(s => !s.locked)
          .flatMap(s => {
            const items = [];
            // HLS stream — proxied
            if (s.file) {
              items.push({
                quality   : s.quality,
                serverName: 'HC',
                hlsUrl    : s.file,   // proxied by Flutter via /api/proxy/hls
                type      : 'hls',
                sources   : [{ type: 'hls', file: s.file }],
              });
            }
            // MP4 stream — proxied via /api/proxy/mp4
            if (s.mp4) {
              items.push({
                quality   : `${s.quality} MP4`,
                serverName: 'HC',
                hlsUrl    : s.mp4,    // proxied by Flutter via /api/proxy/mp4
                type      : 'mp4',
                sources   : [{ type: 'mp4', file: s.mp4 }],
              });
            }
            return items;
          });
      } catch (streamErr) {
        // Non-fatal: return watch data without streams rather than failing the whole request
        console.warn('[watch] Stream extraction failed:', streamErr.message);
      }
    }

    return res.status(200).json({
      success: true,
      data   : {
        ...watchData,
        streams, // array semua quality yang berhasil di-extract
      },
    });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
