const db = require('../config/database');
const K = require('../utils/kundliPro');
const { cleanIntake } = require('../utils/intake');
const { summarize } = require('../utils/kundliSummary');

const fail = (res, err, where) => {
  if (err instanceof K.KundliError) return res.status(err.status).json({ success: false, code: err.code, message: err.message });
  console.error(`kundli ${where}:`, err);
  return res.status(500).json({ success: false, message: 'Server error' });
};
const lang = (req) => (/^[a-z]{2,3}$/.test(req.query.lang || '') ? req.query.lang : 'en');

/** Who may read a consultation's kundli: its user and its astrologer. */
async function consultationIntake(consultationId, userId) {
  const r = await db.query(
    `SELECT c.id, c.user_id, c.intake, a.user_id AS astro_user_id
     FROM consultations c JOIN astrologers a ON a.id = c.astrologer_id WHERE c.id = $1`,
    [consultationId]
  );
  const c = r.rows[0];
  if (!c || (c.user_id !== userId && c.astro_user_id !== userId)) return null;
  return c;
}

async function scheduledIntake(sessionId, userId) {
  const r = await db.query(
    `SELECT s.id, s.user_id, s.intake, a.user_id AS astro_user_id
     FROM scheduled_sessions s LEFT JOIN astrologers a ON a.id = s.astrologer_id WHERE s.id = $1`,
    [sessionId]
  );
  const s = r.rows[0];
  if (!s || (s.user_id !== userId && s.astro_user_id !== userId)) return null;
  return s;
}

/** GET /api/kundli/places?q= — birth place autocomplete (gives lat/lon/timezone). */
exports.places = async (req, res) => {
  try {
    const q = String(req.query.q || '').trim();
    if (q.length < 2) return res.json({ success: true, data: [] });
    const items = await K.searchPlaces(q.slice(0, 100), { lang: lang(req), limit: 10 });
    res.json({
      success: true,
      data: items.map(p => ({
        id: p.geoname_id,
        name: p.name,
        label: [p.name, p.admin1, p.country].filter(Boolean).join(', '),
        state: p.admin1,
        country: p.country,
        lat: p.latitude,
        lon: p.longitude,
        tz: p.timezone,
      })),
    });
  } catch (err) {
    fail(res, err, 'places');
  }
};

async function sendKundli(res, req, intake, tenantUser) {
  if (!intake) return res.status(404).json({ success: false, code: 'kundli_missing_birth', message: 'No birth details were shared for this session' });
  const data = await K.fullKundli(intake, { tenantUser, lang: lang(req) });
  // Apps show the summary; ?raw=1 adds the full engine output (≈400 KB, for tools/debugging)
  res.json({ success: true, data: { intake, summary: summarize(data, intake), ...(req.query.raw === '1' ? { kundli: data } : {}) } });
}

/** GET /api/kundli/consultation/:id — "Open Kundli" in a chat (user or astrologer of the session). */
exports.forConsultation = async (req, res) => {
  try {
    const c = await consultationIntake(req.params.id, req.user.id);
    if (!c) return res.status(404).json({ success: false, message: 'Consultation not found' });
    await sendKundli(res, req, c.intake, c.user_id);
  } catch (err) {
    fail(res, err, 'consultation');
  }
};

/** GET /api/kundli/scheduled/:id — kundli for an advance booking (its user or assigned astrologer). */
exports.forScheduled = async (req, res) => {
  try {
    const s = await scheduledIntake(req.params.id, req.user.id);
    if (!s) return res.status(404).json({ success: false, message: 'Booking not found' });
    await sendKundli(res, req, s.intake, s.user_id);
  } catch (err) {
    fail(res, err, 'scheduled');
  }
};

/** POST /api/kundli — kundli for birth details the caller sends (their own / family). */
exports.forDetails = async (req, res) => {
  try {
    const [intake, error] = cleanIntake(req.body?.intake || req.body, { required: true });
    if (error) return res.status(400).json({ success: false, message: error });
    await sendKundli(res, req, intake, req.user.id);
  } catch (err) {
    fail(res, err, 'details');
  }
};

/** GET /api/kundli/consultation/:id/image?division=1&style=north|south — chart SVG. */
exports.consultationImage = async (req, res) => {
  try {
    const c = await consultationIntake(req.params.id, req.user.id);
    if (!c) return res.status(404).json({ success: false, message: 'Consultation not found' });
    await sendImage(req, res, c.intake, c.user_id);
  } catch (err) {
    fail(res, err, 'image');
  }
};

exports.scheduledImage = async (req, res) => {
  try {
    const s = await scheduledIntake(req.params.id, req.user.id);
    if (!s) return res.status(404).json({ success: false, message: 'Booking not found' });
    await sendImage(req, res, s.intake, s.user_id);
  } catch (err) {
    fail(res, err, 'image');
  }
};

/** GET /api/kundli/image?name&dob&tob&place&lat&lon&tz&division&style&theme — chart SVG for any
 * birth details (Free Kundli in the user app; an image URL cannot carry a POST body). */
exports.detailsImage = async (req, res) => {
  try {
    const q = req.query || {};
    const [intake, error] = cleanIntake({ name: q.name || 'Kundli', dob: q.dob, tob: q.tob || null, place: q.place, lat: q.lat, lon: q.lon, tz: q.tz }, { required: true });
    if (error) return res.status(400).json({ success: false, message: error });
    await sendImage(req, res, intake, req.user.id);
  } catch (err) {
    fail(res, err, 'image');
  }
};

async function sendImage(req, res, intake, tenantUser) {
  if (!intake) return res.status(404).json({ success: false, message: 'No birth details were shared' });
  const division = [1, 2, 3, 4, 7, 9, 10, 12, 16, 20, 24, 27, 30, 40, 45, 60].includes(parseInt(req.query.division, 10)) ? parseInt(req.query.division, 10) : 1;
  const style = req.query.style === 'south' ? 'south' : 'north';
  const theme = req.query.theme === 'dark' ? 'dark' : 'light';
  const img = await K.chartImage(intake, { division, style, theme, tenantUser, lang: lang(req) });
  res.setHeader('Content-Type', 'image/svg+xml');
  res.setHeader('Cache-Control', 'private, max-age=3600');
  res.setHeader('Content-Security-Policy', "default-src 'none'; style-src 'unsafe-inline'; font-src data:");
  res.send(img.buffer);
}

/** PUT /api/kundli/consultation/:id/intake — the user adds/edits birth details during a session. */
exports.updateConsultationIntake = async (req, res) => {
  try {
    const [intake, error] = cleanIntake(req.body?.intake || req.body, { required: true });
    if (error) return res.status(400).json({ success: false, message: error });
    const r = await db.query(
      `UPDATE consultations SET intake = $3 WHERE id = $1 AND user_id = $2 AND status IN ('queued', 'active') RETURNING id, astrologer_id`,
      [req.params.id, req.user.id, JSON.stringify(intake)]
    );
    if (!r.rows.length) return res.status(404).json({ success: false, message: 'No live consultation found' });
    req.io?.emitToParties?.(req.params.id, 'consultation_intake', { consultation_id: req.params.id, intake });
    res.json({ success: true, data: intake });
  } catch (err) {
    fail(res, err, 'intake');
  }
};

/**
 * POST /api/kundli/matching — Kundli Matching in the user app: { boy: intake, girl: intake }.
 * Returns the Guna Milan score out of 36, the eight kootas with explanations, the verdict and
 * the Manglik check for both, in plain text from KundliPro.
 */
exports.matching = async (req, res) => {
  try {
    const [boy, e1] = cleanIntake(req.body?.boy, { required: true });
    if (e1) return res.status(400).json({ success: false, message: `Boy: ${e1}` });
    const [girl, e2] = cleanIntake(req.body?.girl, { required: true });
    if (e2) return res.status(400).json({ success: false, message: `Girl: ${e2}` });
    const m = await K.matching(girl, boy, { tenantUser: req.user.id, lang: lang(req) });
    const t = m.text || {};
    const manglik = (x, raw) => x && { status: x.status, severity: x.severity, present: !!raw?.present, manglik: !!raw?.manglik, cancellations: x.cancellation_texts || [] };
    res.json({
      success: true,
      data: {
        boy: { name: boy.name, dob: boy.dob, place: boy.place },
        girl: { name: girl.name, dob: girl.dob, place: girl.place },
        total: m.total,
        max_total: m.max_total,
        verdict: t.verdict,
        verdict_key: m.verdict_key,
        kootas: (t.kootas || []).map(k => ({ key: k.koota, name: k.name, points: k.points, max_points: k.max_points, explanation: k.explanation, cancellations: k.cancellation_texts || [] })),
        flags: t.flags || [],
        manglik: { girl: manglik(t.bride_manglik, m.bride_manglik), boy: manglik(t.groom_manglik, m.groom_manglik), both: t.manglik_both || null },
        disclaimer: m.disclaimer,
      },
    });
  } catch (err) {
    fail(res, err, 'matching');
  }
};
