// Draft palm reading for an astrologer. The astrologer's app decrypts the
// user's palm photos (they arrive end-to-end encrypted in chat) and sends them
// here only when the astrologer asks for a draft. Nothing is stored: the photos
// go to Gemini for this one request and the text comes back to the astrologer,
// who edits it and decides whether to send it to the user.
const axios = require('axios');
const db = require('../config/database');

const MODEL = process.env.PALM_READING_MODEL || 'gemini-3.6-flash';
const FALLBACK_MODEL = process.env.PALM_READING_FALLBACK_MODEL || 'gemini-3.5-flash-lite';
const MAX_IMAGE_BYTES = 4 * 1024 * 1024;
const MIME_TYPES = ['image/jpeg', 'image/png', 'image/webp', 'image/heic', 'image/heif'];

// A few drafts per astrologer per hour is plenty for real chats.
const LIMIT_PER_HOUR = 30;
const recent = new Map(); // astrologer user id -> [timestamps]
function overLimit(userId) {
  const now = Date.now();
  const list = (recent.get(userId) || []).filter(t => now - t < 3600e3);
  if (list.length >= LIMIT_PER_HOUR) return true;
  list.push(now);
  recent.set(userId, list);
  return false;
}

const sideLabel = s => (s === 'left' ? 'left hand' : s === 'right' ? 'right hand' : 'hand');

function buildPrompt({ hands, name, language }) {
  const who = name ? `${name}` : 'the person';
  const photos = hands.map((h, i) => `Photo ${i + 1}: ${sideLabel(h.side)}.`).join(' ');
  return `You are an experienced Indian palmist helping an astrologer prepare a reading for ${who}. ${photos}

Study the palm${hands.length > 1 ? 's' : ''} and write the reading the astrologer can send to ${who}, speaking to them directly as "you".

Use exactly these section headings, in this order, based on what is actually visible in the photo${hands.length > 1 ? 's' : ''}:
Hand shape (overall impression)
Heart line (emotions and relationships)
Head line (thinking style and career approach)
Life line (energy and life direction; never predict death, illness or lifespan)
Fate and Sun lines (career and recognition; say if they are not visible)
Mounts and marks
${hands.length > 1 ? 'Left and right hand (what the difference suggests: inborn nature vs. what they have built)\n' : ''}Guidance (gentle and practical)
The words in brackets are for you only; do not include them in the headings.

Rules:
- Write in ${language || 'English'}.
- Plain text only, no markdown symbols (#, *, **). Start each section with its name on its own line, followed by 2-4 sentences.
- 250-400 words in total. Warm, positive and specific; no fear, no guarantees, no medical or legal claims.
- If a line is unclear in the photo, say so briefly instead of inventing detail.
- If a photo does not clearly show a palm, reply with only: "The photo is not clear enough for a palm reading. Please ask for a well-lit photo of the open palm."`;
}

async function callGemini(model, parts) {
  const r = await axios.post(
    `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
    { contents: [{ parts }], generationConfig: { temperature: 0.7, maxOutputTokens: 4096 } },
    { headers: { 'Content-Type': 'application/json', 'x-goog-api-key': process.env.GEMINI_API_KEY }, timeout: 90000 }
  );
  const text = (r.data?.candidates?.[0]?.content?.parts || []).map(p => p.text || '').join('').trim();
  if (!text) throw new Error('empty response');
  return text;
}

// Model output is plain text by instruction; strip any stray markdown anyway.
function clean(text) {
  return text
    .replace(/^#+\s*/gm, '')
    .replace(/\*\*(.+?)\*\*/g, '$1')
    .replace(/^\s*[*-]\s+/gm, '• ')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}

exports.generate = async (req, res) => {
  try {
    const astro = await db.query('SELECT id FROM astrologers WHERE user_id = $1', [req.user.id]);
    if (!astro.rows.length) return res.status(403).json({ success: false, message: 'Astrologer profile not found' });

    const images = Array.isArray(req.body?.images) ? req.body.images : [];
    if (!images.length || images.length > 2) {
      return res.status(400).json({ success: false, message: 'Send one or two palm photos' });
    }
    const hands = [];
    for (const img of images) {
      const mime = String(img?.mime || 'image/jpeg').toLowerCase();
      const data = typeof img?.data === 'string' ? img.data.replace(/^data:[^,]+,/, '') : '';
      if (!MIME_TYPES.includes(mime) || !data) return res.status(400).json({ success: false, message: 'Unsupported photo' });
      if (Buffer.byteLength(data, 'base64') > MAX_IMAGE_BYTES) {
        return res.status(413).json({ success: false, message: 'Photo is too large' });
      }
      hands.push({ side: img.side === 'left' || img.side === 'right' ? img.side : null, mime, data });
    }

    if (!process.env.GEMINI_API_KEY) {
      return res.status(503).json({ success: false, message: 'Palm reading drafts are not available right now' });
    }
    if (overLimit(req.user.id)) {
      return res.status(429).json({ success: false, message: 'Too many drafts. Please try again later.' });
    }

    const name = typeof req.body.name === 'string' ? req.body.name.trim().slice(0, 60) : '';
    const language = typeof req.body.language === 'string' ? req.body.language.trim().slice(0, 30) : '';
    const parts = [
      { text: buildPrompt({ hands, name, language }) },
      ...hands.map(h => ({ inline_data: { mime_type: h.mime, data: h.data } })),
    ];

    let text;
    try {
      text = await callGemini(MODEL, parts);
    } catch (err) {
      console.warn(`[palm] ${MODEL} failed (${err.response?.status || err.message}), trying ${FALLBACK_MODEL}`);
      text = await callGemini(FALLBACK_MODEL, parts);
    }
    res.json({ success: true, data: { text: clean(text) } });
  } catch (err) {
    console.error('[palm] draft failed:', err.response?.status || '', err.response?.data?.error?.message || err.message);
    res.status(502).json({ success: false, message: 'Could not prepare the palm reading. Please try again.' });
  }
};
