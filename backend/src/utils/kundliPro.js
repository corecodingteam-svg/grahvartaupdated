/**
 * KundliPro client (multi-tenant API, server-to-server).
 *   KUNDLI_PRO_URL      e.g. https://kundli.grahvarta.com  (no trailing /v1)
 *   KUNDLI_PRO_API_KEY  the tenant key from `scripts/tenant.py create grahvarta "GrahVarta"`
 * The key never leaves the backend; apps call /api/kundli/* which proxies here.
 */
const crypto = require('crypto');
const db = require('../config/database');

const BASE = () => (process.env.KUNDLI_PRO_URL || '').replace(/\/+$/, '');
const KEY = () => process.env.KUNDLI_PRO_API_KEY || '';
const TIMEOUT_MS = parseInt(process.env.KUNDLI_PRO_TIMEOUT_MS || '20000', 10);
const CACHE_HOURS = 24;

class KundliError extends Error {
  constructor(message, status = 502, code = 'kundli_unavailable') {
    super(message);
    this.status = status;
    this.code = code;
  }
}

const configured = () => !!(BASE() && KEY());

async function call(path, { method = 'GET', body, tenantUser, lang = 'en', accept = 'application/json' } = {}) {
  if (!configured()) throw new KundliError('Kundli service is not configured', 503, 'kundli_not_configured');
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), TIMEOUT_MS);
  try {
    const res = await fetch(`${BASE()}${path}`, {
      method,
      headers: {
        'X-Api-Key': KEY(),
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
    throw new KundliError('Birth place was not picked from the list, so its location is unknown. Ask the user to pick the place again.', 400, 'kundli_missing_place');
  }
  return {
    date: intake.dob,
    time: intake.tob ? (intake.tob.length === 5 ? `${intake.tob}:00` : intake.tob) : null,
    time_accuracy: intake.tob ? 'exact' : 'unknown',
    place: { name: intake.place || 'Birth place', latitude: Number(intake.lat), longitude: Number(intake.lon), timezone: intake.tz || 'Asia/Kolkata' },
  };
}

/** The complete kundli (chart, vargas, dashas, panchang, transits, ashtakavarga, findings, report). Cached for a day. */
async function fullKundli(intake, { tenantUser, lang = 'en' } = {}) {
  const birth = birthFromIntake(intake);
  const key = crypto.createHash('sha256').update(JSON.stringify({ birth, lang, v: 1 })).digest('hex');
  const hit = await db.query(`SELECT data FROM kundli_cache WHERE cache_key = $1 AND created_at > NOW() - make_interval(hours => $2)`, [key, CACHE_HOURS]).catch(() => ({ rows: [] }));
  if (hit.rows.length) return hit.rows[0].data;
  const out = await call('/v1/tenant/kundli', { method: 'POST', body: { birth, include_dasha_tree: true }, tenantUser, lang });
  const data = { ...out.data, meta: out.meta };
  await db.query(
    `INSERT INTO kundli_cache (cache_key, data) VALUES ($1, $2)
     ON CONFLICT (cache_key) DO UPDATE SET data = EXCLUDED.data, created_at = NOW()`,
    [key, JSON.stringify(data)]
  ).catch(err => console.error('[kundli] cache write:', err.message));
  return data;
}

async function chartImage(intake, { division = 1, style = 'north', theme = 'light', tenantUser, lang = 'en' } = {}) {
  const birth = birthFromIntake(intake);
  return call('/v1/tenant/kundli/image', {
    method: 'POST', body: { birth, division, style, theme, format: 'svg' }, tenantUser, lang, accept: 'image/svg+xml',
  });
}

async function searchPlaces(q, { lang = 'en', limit = 10 } = {}) {
  const out = await call(`/v1/places/search?q=${encodeURIComponent(q)}&limit=${limit}`, { lang });
  return out.data?.items || [];
}

module.exports = { KundliError, configured, fullKundli, chartImage, searchPlaces, birthFromIntake };
