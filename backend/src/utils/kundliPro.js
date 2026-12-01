/**
 * KundliPro client (multi-tenant API, server-to-server).
 *   KUNDLI_PRO_URL            e.g. https://kundli.grahvarta.com  (no trailing /v1)
 *   KUNDLI_PRO_CLIENT_ID      the tenant's Client ID (kp_xxxxxxxx), from the KundliPro console's
 *   KUNDLI_PRO_CLIENT_SECRET  Tenants page (the secret is shown once there)
 * Older setups have one KUNDLI_PRO_API_KEY (kp_<id>_<secret>); it is split into the two.
 * The credentials never leave the backend; apps call /api/kundli/* which proxies here.
 */
const db = require('../config/database');

const BASE = () => (process.env.KUNDLI_PRO_URL || '').replace(/\/+$/, '');
function credentials() {
  const id = (process.env.KUNDLI_PRO_CLIENT_ID || '').trim();
  const secret = (process.env.KUNDLI_PRO_CLIENT_SECRET || '').trim();
  if (id && secret) return { id, secret };
  const m = /^(kp_[0-9a-f]{8})_(.+)$/.exec((process.env.KUNDLI_PRO_API_KEY || '').trim());
  return m ? { id: m[1], secret: m[2] } : null;
}
const TIMEOUT_MS = parseInt(process.env.KUNDLI_PRO_TIMEOUT_MS || '20000', 10);

class KundliError extends Error {
  constructor(message, status = 502, code = 'kundli_unavailable') {
    super(message);
    this.status = status;
    this.code = code;
  }
}

const configured = () => !!(BASE() && credentials());

async function call(path, { method = 'GET', body, tenantUser, lang = 'en', accept = 'application/json' } = {}) {
  if (!configured()) throw new KundliError('Kundli service is not configured', 503, 'kundli_not_configured');
  const creds = credentials();
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), TIMEOUT_MS);
  try {
    const res = await fetch(`${BASE()}${path}`, {
      method,
      headers: {
        'X-Client-Id': creds.id,
        'X-Client-Secret': creds.secret,
        // Same credentials in the older single-key form, so this works with a KundliPro that
        // still reads X-Api-Key (newer ones ignore it). Drop once every KundliPro is updated.
        'X-Api-Key': `${creds.id}_${creds.secret}`,
        ...(tenantUser ? { 'X-Tenant-User': String(tenantUser).replace(/[^A-Za-z0-9_.:@-]/g, '').slice(0, 64) } : {}),
        'Accept-Language': lang,
        Accept: accept,
        ...(body ? { 'Content-Type': 'application/json' } : {}),
      },
      body: body ? JSON.stringify(body) : undefined,
      signal: ctrl.signal,
    });
    if (!res.ok) {
      let detail = '';
      try { const j = await res.json(); detail = j.title || j.detail || ''; } catch { /* not json */ }
      console.error(`[kundli] ${method} ${path} → ${res.status} ${detail}`);
      if (res.status === 422) throw new KundliError('The birth details could not be used to make a kundli', 400, 'kundli_bad_birth');
      if (res.status === 429) throw new KundliError('Kundli service is busy, please try again in a minute', 503, 'kundli_busy');
      throw new KundliError('Kundli service is unavailable right now');
    }
    return accept === 'application/json' ? res.json() : { buffer: Buffer.from(await res.arrayBuffer()), type: res.headers.get('content-type') };
  } catch (err) {
    if (err instanceof KundliError) throw err;
    console.error(`[kundli] ${method} ${path} failed:`, err.name === 'AbortError' ? 'timeout' : err.message);
    throw new KundliError('Kundli service is unavailable right now');
  } finally {
    clearTimeout(t);
  }
}

/** Intake ({dob, tob, place, lat, lon, tz}) → KundliPro BirthDetails. */
function birthFromIntake(intake) {
  if (!intake?.dob) throw new KundliError('Date of birth is missing', 400, 'kundli_missing_birth');
  if (intake.lat == null || intake.lon == null) {
    throw new KundliError('We could not find the birth place on the map. Ask the user to check the place of birth in their profile.', 400, 'kundli_missing_place');
  }
  return {
    date: intake.dob,
    time: intake.tob ? (intake.tob.length === 5 ? `${intake.tob}:00` : intake.tob) : null,
    time_accuracy: intake.tob ? 'exact' : 'unknown',
    place: { name: intake.place || 'Birth place', latitude: Number(intake.lat), longitude: Number(intake.lon), timezone: intake.tz || 'Asia/Kolkata' },
  };
}

/**
 * Birth place typed as text (e.g. from the user's profile) has no location: look it up in
 * KundliPro's place search and use the best match. Tries the full text, then the part before
 * the first comma ("Jaipur, Rajasthan" → "Jaipur"). Remembered in memory per place text.
 */
const placeCache = new Map();
async function locate(intake) {
  if (!intake || (intake.lat != null && intake.lon != null) || !String(intake.place || '').trim()) return intake;
  const text = String(intake.place).trim();
  const keyText = text.toLowerCase();
  let hit = placeCache.get(keyText);
  if (hit === undefined) {
    hit = null;
    for (const q of [...new Set([text, text.split(',')[0].trim()])].filter(x => x.length >= 2)) {
      const items = await searchPlaces(q.slice(0, 100), { limit: 1 }).catch(() => []);
      if (items[0]?.latitude != null) {
        hit = { lat: items[0].latitude, lon: items[0].longitude, tz: items[0].timezone || 'Asia/Kolkata' };
        break;
      }
    }
    if (placeCache.size > 5000) placeCache.clear();
    placeCache.set(keyText, hit);
  }
  return hit ? { ...intake, ...hit } : intake;
}

/** The complete kundli (chart, vargas, dashas, panchang, transits, ashtakavarga, findings, report).
 * Always asks KundliPro (no Grahvarta-side cache), so every request shows in KundliPro's console. */
async function fullKundli(intake, { tenantUser, lang = 'en' } = {}) {
  const birth = birthFromIntake(await locate(intake));
  const out = await call('/v1/tenant/kundli', { method: 'POST', body: { birth, include_dasha_tree: true }, tenantUser, lang });
  return { ...out.data, meta: out.meta };
}

async function chartImage(intake, { division = 1, style = 'north', theme = 'light', tenantUser, lang = 'en' } = {}) {
  const birth = birthFromIntake(await locate(intake));
  return call('/v1/tenant/kundli/image', {
    method: 'POST', body: { birth, division, style, theme, format: 'svg' }, tenantUser, lang, accept: 'image/svg+xml',
  });
}

/**
 * Kundli matching (Ashtakoota Guna Milan out of 36, the eight kootas, verdict, Manglik) for two
 * births. KundliPro names them bride/groom. Always asks KundliPro (no Grahvarta-side cache).
 */
async function matching(girl, boy, { tenantUser, lang = 'en' } = {}) {
  const bride = birthFromIntake(await locate(girl));
  const groom = birthFromIntake(await locate(boy));
  const out = await call('/v1/tenant/matching', { method: 'POST', body: { bride, groom }, tenantUser, lang });
  return out.data;
}

/**
 * KundliPro's horoscope for a Moon sign (Vedic, from current transits): overall and per-area
 * scores, summary, lucky colour / number / time, dos and don'ts. period: daily | weekly | monthly.
 * Always asks KundliPro (no Grahvarta-side cache).
 */
async function horoscope(signKey, { period = 'daily', lang = 'en' } = {}) {
  const out = await call(`/v1/horoscope/${encodeURIComponent(signKey)}?period=${encodeURIComponent(period)}`, { lang });
  return out.data;
}

async function searchPlaces(q, { lang = 'en', limit = 10 } = {}) {
  const out = await call(`/v1/places/search?q=${encodeURIComponent(q)}&limit=${limit}`, { lang });
  return out.data?.items || [];
}

module.exports = { KundliError, configured, fullKundli, chartImage, matching, horoscope, searchPlaces, birthFromIntake, locate };
