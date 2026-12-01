/**
 * Turns the KundliPro tenant kundli (numbers and keys) into a display summary the apps show
 * as-is: names instead of numbers, current dashas, panchang, doshas, yogas, remedies.
 * Signs and nakshatras are 1-based in KundliPro.
 */
const SIGNS = ['Aries', 'Taurus', 'Gemini', 'Cancer', 'Leo', 'Virgo', 'Libra', 'Scorpio', 'Sagittarius', 'Capricorn', 'Aquarius', 'Pisces'];
const RASHI = ['Mesha', 'Vrishabha', 'Mithuna', 'Karka', 'Simha', 'Kanya', 'Tula', 'Vrishchika', 'Dhanu', 'Makara', 'Kumbha', 'Meena'];
const NAKSHATRAS = ['Ashwini', 'Bharani', 'Krittika', 'Rohini', 'Mrigashira', 'Ardra', 'Punarvasu', 'Pushya', 'Ashlesha', 'Magha',
  'Purva Phalguni', 'Uttara Phalguni', 'Hasta', 'Chitra', 'Swati', 'Vishakha', 'Anuradha', 'Jyeshtha', 'Mula', 'Purva Ashadha',
  'Uttara Ashadha', 'Shravana', 'Dhanishta', 'Shatabhisha', 'Purva Bhadrapada', 'Uttara Bhadrapada', 'Revati'];
const VARA_BY_LORD = { sun: 'Sunday', moon: 'Monday', mars: 'Tuesday', mercury: 'Wednesday', jupiter: 'Thursday', venus: 'Friday', saturn: 'Saturday' };
const DASHA_LEVELS = ['Mahadasha', 'Antardasha', 'Pratyantardasha', 'Sookshma', 'Prana'];
const VARGA_NAMES = { 1: 'Rashi (D1)', 2: 'Hora (D2)', 3: 'Drekkana (D3)', 4: 'Chaturthamsha (D4)', 7: 'Saptamsha (D7)', 9: 'Navamsha (D9)', 10: 'Dashamsha (D10)', 12: 'Dwadashamsha (D12)', 16: 'Shodashamsha (D16)', 20: 'Vimshamsha (D20)', 24: 'Chaturvimshamsha (D24)', 27: 'Bhamsha (D27)', 30: 'Trimshamsha (D30)', 40: 'Khavedamsha (D40)', 45: 'Akshavedamsha (D45)', 60: 'Shashtiamsha (D60)' };
const LIFE_AREAS = { career: 'Career', wealth: 'Wealth', love_marriage: 'Love & marriage', health: 'Health', family: 'Family', education: 'Education', travel: 'Travel', spirituality: 'Spirituality' };

const cap = (s) => (s ? String(s).replace(/_/g, ' ').replace(/\b\w/g, c => c.toUpperCase()) : s);
const sign = (n) => (n >= 1 && n <= 12 ? `${SIGNS[n - 1]} (${RASHI[n - 1]})` : null);
const signShort = (n) => (n >= 1 && n <= 12 ? SIGNS[n - 1] : null);
const nak = (n) => (n >= 1 && n <= 27 ? NAKSHATRAS[n - 1] : null);
const dms = (deg) => {
  if (deg == null) return null;
  const d = Math.floor(deg);
  const m = Math.floor((deg - d) * 60);
  return `${d}°${String(m).padStart(2, '0')}'`;
};
/** 'tithi.krishna_panchami' → 'Krishna Panchami' */
const fromKey = (k) => (k ? cap(String(k).split('.').pop()) : null);
const day = (iso) => (iso ? String(iso).slice(0, 10) : null);
const time = (iso) => {
  if (!iso) return null;
  const m = String(iso).match(/T(\d{2}):(\d{2})/);
  return m ? `${m[1]}:${m[2]}` : null;
};

function summarize(data, intake) {
  const c = data?.chart || {};
  const chart = c.chart || {};
  const report = data?.report || {};
  const planets = chart.planets || [];
  const moon = planets.find(p => p.planet === 'moon');
  const sun = planets.find(p => p.planet === 'sun');
  const L = chart.lagna || {};
  const now = Date.now();

  const pan = c.panchang_at_birth || {};
  const atBirth = (list) => {
    if (!Array.isArray(list) || !list.length) return null;
    // the element in force at the birth moment (fallback: first)
    const birth = chart.moment?.utc_datetime ? new Date(chart.moment.utc_datetime).getTime() : null;
    const hit = birth ? list.find(x => new Date(x.start).getTime() <= birth && birth < new Date(x.end).getTime()) : null;
    return fromKey((hit || list[0]).key);
  };

  const vimCur = c.dasha?.vimshottari_current?.periods || [];
  const yogCur = c.dasha?.yogini_current?.periods || [];

  return {
    person: intake ? { name: intake.name, gender: intake.gender, age: intake.age, dob: intake.dob, tob: intake.tob, place: intake.place } : null,
    basics: {
      lagna: sign(L.sign),
      lagna_degree: dms(L.degree_in_sign),
      lagna_lord: cap(L.sign_lord),
      lagna_nakshatra: nak(L.nakshatra) ? `${nak(L.nakshatra)} (pada ${L.pada})` : null,
      moon_sign: sign(moon?.sign),
      sun_sign: sign(sun?.sign),
      nakshatra: moon ? `${nak(moon.nakshatra)} (pada ${moon.pada})` : null,
      nakshatra_lord: cap(moon?.nakshatra_lord),
      ayanamsa: `${cap(chart.settings?.ayanamsa || 'lahiri')} ${dms(chart.ayanamsa_degrees) || ''}`.trim(),
      birth_time_known: !!intake?.tob,
    },
    planets: [
      { name: 'Ascendant', sign: signShort(L.sign), degree: dms(L.degree_in_sign), house: 1, nakshatra: nak(L.nakshatra), pada: L.pada, nakshatra_lord: cap(L.nakshatra_lord), retrograde: false, combust: false, dignity: null },
      ...planets.map(p => ({
        name: cap(p.planet), sign: signShort(p.sign), degree: dms(p.degree_in_sign), house: p.house,
        nakshatra: nak(p.nakshatra), pada: p.pada, nakshatra_lord: cap(p.nakshatra_lord),
        retrograde: !!p.retrograde, combust: !!p.combust, dignity: cap(p.dignity),
      })),
    ],
    houses: (chart.houses || []).map(h => ({ number: h.number, sign: signShort(h.sign), lord: cap(h.lord), occupants: (h.occupants || []).map(cap) })),
    dasha: {
      current: vimCur.slice(0, 3).map(p => ({ level: DASHA_LEVELS[p.level - 1] || `Level ${p.level}`, lord: cap(p.lord), start: day(p.start), end: day(p.end) })),
      mahadashas: (c.dasha?.vimshottari_mahadashas || []).map(p => ({
        lord: cap(p.lord), start: day(p.start), end: day(p.end),
        current: new Date(p.start).getTime() <= now && now < new Date(p.end).getTime(),
      })),
      yogini_current: yogCur.slice(0, 2).map(p => ({ level: DASHA_LEVELS[p.level - 1] || `Level ${p.level}`, name: cap(p.name), lord: cap(p.lord), start: day(p.start), end: day(p.end) })),
    },
    panchang: pan.date ? {
      vara: VARA_BY_LORD[pan.vara_lord] || cap(pan.vara_lord),
      paksha: cap(pan.paksha),
      tithi: atBirth(pan.tithis),
      nakshatra: atBirth(pan.nakshatras),
      yoga: atBirth(pan.yogas),
      karana: atBirth(pan.karanas),
      sunrise: time(pan.sunrise),
      sunset: time(pan.sunset),
      month: pan.month ? fromKey(pan.month.key || pan.month.name || pan.month) : null,
    } : null,
    summary: report.summary || null,
    sade_sati: report.summary?.sade_sati_text || null,
    doshas: (report.doshas || []).map(d => ({
      name: d.name, status: d.status, status_text: d.status_text, details: d.details || [],
      interpretation: d.rules?.find(r => r.interpretation)?.interpretation || null,
    })),
    yogas: (report.yogas || []).filter(g => g.present > 0).map(g => ({
      name: g.name, present: g.present,
      items: (g.rules || []).filter(r => !r.cancelled).map(r => ({ name: r.name, strength: r.strength_level, interpretation: r.interpretation })),
    })),
    life_areas: Object.entries(c.findings?.life_area_scores || {}).map(([k, v]) => ({ key: k, name: LIFE_AREAS[k] || cap(k), score: v })),
    remedies: (c.findings?.remedies || []).map(r => ({ kind: r.kind_name || cap(r.kind), for: r.for_text, text: r.text })),
    upcoming_events: (report.key_events || []).filter(e => !e.past).slice(0, 8).map(e => ({ title: e.title, text: e.text, start: e.start, end: e.end, intensity: e.intensity })),
    transits: (c.transits?.positions || []).map(p => ({ name: cap(p.planet), sign: signShort(p.sign), degree: dms(p.degree_in_sign), house_from_lagna: p.house_from_lagna, house_from_moon: p.house_from_moon, retrograde: !!p.retrograde })),
    ashtakavarga: (c.ashtakavarga?.sarvashtakavarga || []).map((v, i) => ({ sign: SIGNS[i], points: v })),
    vargas: (c.vargas || []).map(v => ({
      division: v.division, name: VARGA_NAMES[v.division] || `D${v.division}`, lagna: signShort(v.lagna?.sign),
      planets: (v.planets || []).map(p => ({ name: cap(p.planet), sign: signShort(p.sign), house: p.house })),
    })),
    disclaimer: [c.disclaimer, report.remedies_disclaimer].filter(Boolean).join(' '),
  };
}

module.exports = { summarize, VARGA_NAMES };
