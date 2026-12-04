const db = require('../config/database');

// Static horoscope content for demo (replace with AI/API in production)
const HOROSCOPE_TEMPLATES = {
  Aries: {
    daily: "The stars align in your favor today, Aries. Your natural leadership shines bright as Mars energizes your ambitions. Love blossoms unexpectedly.",
    weekly: "This week brings powerful energy for new beginnings. Mercury's influence sharpens your communication skills.",
    yearly: "2024 marks a transformative year for Aries. Jupiter's transit through your 2nd house promises financial growth.",
  },
  Taurus: {
    daily: "Venus blesses your day with beauty and harmony, Taurus. Financial opportunities arise through unexpected channels.",
    weekly: "The week ahead favors stability and practical matters. Focus on long-term investments.",
    yearly: "Saturn's influence brings discipline and rewards for your patience throughout this year.",
  },
  Gemini: {
    daily: "Mercury, your ruling planet, keeps your mind razor-sharp today. Social connections bring surprising news.",
    weekly: "Communication and travel highlighted this week. Embrace the dual nature of opportunities.",
    yearly: "A year of intellectual growth and expanding horizons. New relationships transform your perspective.",
  },
  Cancer: {
    daily: "The Moon's energy deeply resonates with your intuition today. Home and family bring comfort.",
    weekly: "Emotional intelligence guides you through relationship dynamics this week.",
    yearly: "Significant home and family changes create a new foundation for your future.",
  },
  Leo: {
    daily: "The Sun, your ruler, illuminates your path with confidence and creativity today, Leo.",
    weekly: "Your charisma attracts amazing opportunities. Romance and creative projects flourish.",
    yearly: "A spotlight year for Leo. Recognition and achievement follow your authentic expression.",
  },
  Virgo: {
    daily: "Detail-oriented Mercury helps you solve complex problems with elegance today, Virgo.",
    weekly: "Health and work routines benefit from your analytical approach this week.",
    yearly: "Practical wisdom guides major life decisions. Your diligence pays off remarkably.",
  },
  Libra: {
    daily: "Venus brings harmony to all your relationships today, Libra. Balance is your superpower.",
    weekly: "Partnership and diplomacy create win-win situations. Beauty surrounds you.",
    yearly: "Relationships transform and deepen. Finding true balance leads to lasting happiness.",
  },
  Scorpio: {
    daily: "Pluto's transformative energy runs deep today, Scorpio. Trust your powerful intuition.",
    weekly: "Deep investigation reveals hidden truths. Financial and intimate matters intensify.",
    yearly: "A year of profound personal transformation and spiritual evolution.",
  },
  Sagittarius: {
    daily: "Jupiter expands your horizons in unexpected ways today, Sagittarius. Adventure calls!",
    weekly: "Philosophy, travel, and higher learning create exciting new pathways.",
    yearly: "Freedom and expansion define this year. International connections bring blessings.",
  },
  Capricorn: {
    daily: "Saturn rewards your discipline today, Capricorn. Professional matters advance steadily.",
    weekly: "Career ambitions crystallize into concrete plans. Authority figures notice your worth.",
    yearly: "Peak career achievement possible this year. Your patience and hard work are recognized.",
  },
  Aquarius: {
    daily: "Uranus sparks innovative ideas today, Aquarius. Your humanitarian vision inspires others.",
    weekly: "Technology and community connections open revolutionary doors this week.",
    yearly: "A breakthrough year for Aquarius. Your unique vision changes everything around you.",
  },
  Pisces: {
    daily: "Neptune deepens your spiritual connection today, Pisces. Creativity flows abundantly.",
    weekly: "Dreams and intuition guide you toward meaningful experiences this week.",
    yearly: "Spiritual awakening and artistic achievement mark this transformative year.",
  },
};

async function templateHoroscope(req, res) {
  try {
    const { sign, period } = req.params;
    const validSign = sign.charAt(0).toUpperCase() + sign.slice(1).toLowerCase();
    const validPeriod = ['daily', 'weekly', 'monthly', 'yearly'].includes(period) ? period : 'daily';

    const today = new Date().toISOString().split('T')[0];

    // Check DB first
    let result = await db.query(
      `SELECT * FROM horoscopes WHERE zodiac_sign = $1 AND period_type = $2 AND period_date = $3`,
      [validSign, validPeriod, today]
    );

    if (result.rows.length > 0) {
      return res.json({ success: true, data: result.rows[0] });
    }

    // Generate and cache
    const template = HOROSCOPE_TEMPLATES[validSign];
    const content = template
      ? template[validPeriod] || template.daily
      : `The stars have a special message for ${validSign} today. Embrace the cosmic energy flowing through your life.`;

    const scores = {
      love_score: Math.floor(Math.random() * 30) + 60,
      friendship_score: Math.floor(Math.random() * 30) + 60,
      work_score: Math.floor(Math.random() * 30) + 60,
    };

    const inserted = await db.query(
      `INSERT INTO horoscopes (zodiac_sign, period_type, period_date, content, love_score, friendship_score, work_score, lucky_number, lucky_color)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9) RETURNING *`,
      [validSign, validPeriod, today, content, scores.love_score, scores.friendship_score, scores.work_score,
       Math.floor(Math.random() * 99) + 1, ['Gold', 'Orange', 'Red', 'Purple', 'Blue'][Math.floor(Math.random() * 5)]]
    );

    res.json({ success: true, data: inserted.rows[0] });
  } catch (err) {
    console.error('Horoscope error:', err);
    res.status(500).json({ success: false, message: 'Server error' });
  }
}

const K = require('../utils/kundliPro');
const { summarize } = require('../utils/kundliSummary');
const SIGN_KEYS = ['aries', 'taurus', 'gemini', 'cancer', 'leo', 'virgo', 'libra', 'scorpio', 'sagittarius', 'capricorn', 'aquarius', 'pisces'];

/** The user's Moon sign (rashi) from KundliPro, from the profile's birth details; null if unknown.
 * Asked of KundliPro every time (no cache). */
async function moonSignFor(userId) {
  const r = await db.query('SELECT name, date_of_birth, time_of_birth, birth_place FROM users WHERE id = $1', [userId]);
  const u = r.rows[0];
  if (!u?.date_of_birth || !String(u.birth_place || '').trim()) return null;
  const dob = new Date(u.date_of_birth);
  const dobStr = Number.isNaN(dob.getTime()) ? String(u.date_of_birth).slice(0, 10)
    : `${dob.getFullYear()}-${String(dob.getMonth() + 1).padStart(2, '0')}-${String(dob.getDate()).padStart(2, '0')}`;
  const tob = /^\d{2}:\d{2}/.test(String(u.time_of_birth || '')) ? String(u.time_of_birth).slice(0, 5) : null;
  const intake = { name: u.name || 'Me', dob: dobStr, tob, place: String(u.birth_place).trim() };
  const data = await K.fullKundli(intake, { tenantUser: userId });
  const moon = String(summarize(data, intake)?.basics?.moon_sign || '').split(' ')[0].toLowerCase();
  return SIGN_KEYS.includes(moon) ? moon : null;
}

/**
 * GET /api/horoscope/my?period=daily|weekly|monthly — the signed-in user's horoscope from
 * KundliPro: by Moon sign when the profile has birth date + place (Vedic), else by Sun sign.
 * Falls back to the old template horoscope if KundliPro is unavailable.
 */
/** KundliPro horoscope -> the API shape the apps and website read. */
function shapeHoroscope(h, basis) {
  const area = (k) => (h.areas || []).find(a => a.area === k);
  const lt = h.lucky?.time_window;
  return {
    source: 'kundlipro',
    sign_basis: basis, // 'moon' (rashi, Vedic) | 'sun' | 'sign' (picked by the user)
    zodiac_sign: h.moon_sign_name,
    period_type: h.period,
    content: h.summary,
    overall_score: h.overall_score,
    overall_band: h.overall_band,
    areas: (h.areas || []).map(a => ({ key: a.area, name: a.name, score: a.score, band: a.band, text: a.text })),
    dos: h.dos || [],
    donts: h.donts || [],
    lucky_color: h.lucky?.colour || null,
    lucky_number: h.lucky?.number ?? null,
    lucky_time: lt ? `${String(lt.start).slice(0, 5)}–${String(lt.end).slice(0, 5)}` : null,
    // Older app versions show three rings: real KundliPro area scores now
    love_score: area('love_marriage')?.score ?? null,
    friendship_score: area('family')?.score ?? null,
    work_score: area('career')?.score ?? null,
    disclaimer: h.disclaimer,
  };
}

// Same for everyone with that sign, so keep each sign+period for an hour (per day)
const signCache = new Map();
const SIGN_TTL_MS = 60 * 60 * 1000;

/**
 * GET /api/horoscope/:sign/:period — horoscope for any sign (the Kundli tab's sign grid),
 * from KundliPro. Falls back to the old template text if KundliPro is unavailable.
 */
exports.getHoroscope = async (req, res) => {
  const signKey = String(req.params.sign || '').toLowerCase();
  const period = ['daily', 'weekly', 'monthly'].includes(req.params.period) ? req.params.period : 'daily';
  if (!SIGN_KEYS.includes(signKey)) return res.status(400).json({ success: false, message: 'Unknown zodiac sign' });
  const key = `${signKey}|${period}|${new Date().toISOString().slice(0, 10)}`;
  const hit = signCache.get(key);
  if (hit && Date.now() - hit.at < SIGN_TTL_MS) return res.json({ success: true, data: hit.data });
  try {
    if (!K.configured()) throw new Error('kundli not configured');
    const data = shapeHoroscope(await K.horoscope(signKey, { period }), 'sign');
    signCache.set(key, { at: Date.now(), data });
    if (signCache.size > 200) signCache.delete(signCache.keys().next().value);
    return res.json({ success: true, data });
  } catch (err) {
    console.error('[horoscope] KundliPro unavailable for sign, using templates:', err.message);
    return templateHoroscope(req, res);
  }
};

exports.getUserHoroscope = async (req, res) => {
  const period = ['daily', 'weekly', 'monthly'].includes(req.query.period) ? req.query.period : 'daily';
  try {
    if (!K.configured()) throw new Error('kundli not configured');
    let basis = 'moon';
    let signKey = await moonSignFor(req.user.id).catch(() => null);
    if (!signKey) {
      basis = 'sun';
      signKey = SIGN_KEYS.includes(String(req.user.sun_sign || '').toLowerCase()) ? String(req.user.sun_sign).toLowerCase() : 'aries';
    }
    const h = await K.horoscope(signKey, { period });
    return res.json({ success: true, data: shapeHoroscope(h, basis) });
  } catch (err) {
    console.error('[horoscope] KundliPro unavailable, using templates:', err.message);
    req.params = { sign: req.user.sun_sign || 'Aries', period };
    return templateHoroscope(req, res);
  }
};

exports.getAllSigns = async (req, res) => {
  try {
    const result = await db.query('SELECT * FROM zodiac_signs ORDER BY id');
    res.json({ success: true, data: result.rows });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.getCompatibility = async (req, res) => {
  try {
    const { sign1, sign2 } = req.params;

    const ELEMENTS = {
      Fire: ['Aries', 'Leo', 'Sagittarius'],
      Earth: ['Taurus', 'Virgo', 'Capricorn'],
      Air: ['Gemini', 'Libra', 'Aquarius'],
      Water: ['Cancer', 'Scorpio', 'Pisces'],
    };

    let score = 50;
    let description = '';

    const getElement = (sign) => Object.keys(ELEMENTS).find(el => ELEMENTS[el].includes(sign));
    const el1 = getElement(sign1);
    const el2 = getElement(sign2);

    if (el1 === el2) { score = 90; description = 'Exceptional compatibility! Same element signs deeply understand each other.'; }
    else if ((el1 === 'Fire' && el2 === 'Air') || (el1 === 'Air' && el2 === 'Fire')) { score = 85; description = 'Fire and Air create an exciting, stimulating connection.'; }
    else if ((el1 === 'Earth' && el2 === 'Water') || (el1 === 'Water' && el2 === 'Earth')) { score = 85; description = 'Earth and Water create a nurturing, stable partnership.'; }
    else if ((el1 === 'Fire' && el2 === 'Earth') || (el1 === 'Earth' && el2 === 'Fire')) { score = 60; description = 'Fire and Earth can work with patience and understanding.'; }
    else { score = 55; description = 'This pairing requires conscious effort and communication.'; }

    res.json({
      success: true,
      data: {
        sign1, sign2,
        element1: el1, element2: el2,
        compatibility_score: score,
        description,
        love: score + Math.floor(Math.random() * 10) - 5,
        friendship: score + Math.floor(Math.random() * 10) - 5,
        work: score + Math.floor(Math.random() * 10) - 5,
      }
    });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};
