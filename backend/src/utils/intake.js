/**
 * Birth details a user gives before a chat/call or with an advance booking:
 * { name, gender, dob 'YYYY-MM-DD', tob 'HH:MM' | null, place, lat, lon, tz }
 * `age` is derived from dob. lat/lon/tz come from the place search (/api/kundli/places);
 * without them the astrologer still sees the details but "Open Kundli" cannot be computed.
 */
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const TIME_RE = /^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d)?$/;
const TZ_RE = /^[A-Za-z_]+(\/[A-Za-z0-9_+-]+){0,2}$/;

function ageFrom(dob, now = new Date()) {
  const d = new Date(`${dob}T00:00:00Z`);
  let age = now.getUTCFullYear() - d.getUTCFullYear();
  const m = now.getUTCMonth() - d.getUTCMonth();
  if (m < 0 || (m === 0 && now.getUTCDate() < d.getUTCDate())) age--;
  return age;
}

/** Returns [clean intake | null, error | null]. */
function cleanIntake(raw, { required = false } = {}) {
  if (raw == null || raw === '') return required ? [null, 'Please fill in your birth details'] : [null, null];
  if (typeof raw !== 'object') return [null, 'Invalid birth details'];
  const name = String(raw.name || '').trim().slice(0, 100);
  if (!name) return [null, 'Please enter the name'];
  const dob = String(raw.dob || '').trim();
  if (!DATE_RE.test(dob) || Number.isNaN(new Date(`${dob}T00:00:00Z`).getTime())) return [null, 'Please enter a valid date of birth'];
  const age = ageFrom(dob);
  if (age < 0 || age > 120) return [null, 'Please enter a valid date of birth'];
  let tob = raw.tob ? String(raw.tob).trim() : null;
  if (tob && !TIME_RE.test(tob)) return [null, 'Please enter a valid time of birth'];
  if (tob) tob = tob.slice(0, 5);
  const place = String(raw.place || '').trim().slice(0, 200);
  if (!place) return [null, 'Please enter the place of birth'];
  const gender = ['male', 'female', 'other'].includes(raw.gender) ? raw.gender : null;
  const out = { name, gender, dob, tob, age, place };
  const lat = Number(raw.lat);
  const lon = Number(raw.lon);
  if (raw.lat != null && raw.lon != null && Number.isFinite(lat) && Number.isFinite(lon) && Math.abs(lat) <= 90 && Math.abs(lon) <= 180) {
    out.lat = lat;
    out.lon = lon;
    out.tz = raw.tz && TZ_RE.test(String(raw.tz)) ? String(raw.tz) : 'Asia/Kolkata';
  }
  return [out, null];
}

module.exports = { cleanIntake, ageFrom };
