/**
 * Dec 2026 feature batch:
 *  - store products (cached proxy of the shops.grahvarta.com catalogue)
 *  - tutorial videos (admin-managed, per audience)
 *  - user referrals (invite code, admin-set reward paid on the friend's first qualifying recharge)
 *  - astrologer coupon codes (shown on the profile and in chats)
 *  - astrologer's own coupon code for pooja + store (utils/astrologerCoupons)
 *  - astrologer "approach user" messages with an optional remedy
 *  - the pinned card on top of a chat (pooja + shop product chosen by the astrologer)
 *  - pooja feedback (after completion) and support requests (any time)
 */
const crypto = require('crypto');
const db = require('../config/database');
const C = require('../utils/coupons');
const AC = require('../utils/astrologerCoupons');
const { sendPushNotification } = require('./liveController');

let ioRef = null;
exports.setIo = (io) => { ioRef = io; };

const SHOP_BASE = (process.env.SHOP_BASE_URL || 'https://shops.grahvarta.com').replace(/\/+$/, '');
const SITE_BASE = (process.env.PUBLIC_SITE_URL || 'https://grahvarta.com').replace(/\/+$/, '');

const err500 = (res, label, e) => {
  console.error(`${label}:`, e);
  res.status(500).json({ success: false, message: 'Server error' });
};

async function astrologerOf(userId) {
  const r = await db.query('SELECT id, display_name FROM astrologers WHERE user_id = $1', [userId]);
  return r.rows[0] || null;
}

// ── Settings ─────────────────────────────────────────────────────────────────

const REFERRAL_DEFAULTS = { enabled: true, percent: 10, min_recharge: 100, max_reward: 100 };

async function getSetting(key, defaults, q = db) {
  const r = await q.query('SELECT value FROM app_settings WHERE key = $1', [key]);
  return { ...defaults, ...(r.rows[0]?.value || {}) };
}
exports.getReferralSettings = (q) => getSetting('referral', REFERRAL_DEFAULTS, q);

function referralRules(s) {
  return [
    'Your friend must be a new GrahVarta user and sign up with your invite code.',
    `You get ${s.percent}% of your friend's first recharge of ₹${s.min_recharge} or more${s.max_reward ? `, up to ₹${s.max_reward}` : ''}.`,
    'The reward is added to your wallet as soon as your friend\'s recharge succeeds.',
    'You are rewarded once per friend. Wallet rewards can be used for consultations, not withdrawn.',
    'GrahVarta may withhold rewards for fake or duplicate accounts.',
  ];
}

// ── Store products ───────────────────────────────────────────────────────────

const storeCache = new Map(); // key → { at, data }
const STORE_TTL_MS = 10 * 60 * 1000;

function shopProduct(p) {
  const img = (p.images || []).find(i => i.isPrimary) || (p.images || [])[0];
  return {
    id: p.id,
    slug: p.slug,
    name: p.name,
    price: Number(p.basePrice) || 0,
    compare_at_price: p.compareAtPrice != null ? Number(p.compareAtPrice) : null,
    image: img?.media?.url || null,
    rating: p.averageRating || 0,
    in_stock: (p.availableCount ?? 1) > 0,
    url: `${SHOP_BASE}/p/${encodeURIComponent(p.slug)}`,
  };
}

/** GET /api/store/products?limit=10&q= — products from shops.grahvarta.com (cached 10 min). */
exports.storeProducts = async (req, res) => {
  const limit = Math.min(Math.max(parseInt(req.query.limit, 10) || 10, 1), 40);
  const q = typeof req.query.q === 'string' ? req.query.q.trim().slice(0, 60) : '';
  const key = `${limit}|${q}`;
  const hit = storeCache.get(key);
  if (hit && Date.now() - hit.at < STORE_TTL_MS) {
    return res.json({ success: true, data: hit.data, shop_url: SHOP_BASE });
  }
  try {
    const url = new URL(`${SHOP_BASE}/api/v1/products`);
    url.searchParams.set('limit', String(limit));
    if (q) url.searchParams.set('q', q);
    const r = await fetch(url, { signal: AbortSignal.timeout(8000) });
    if (!r.ok) throw new Error(`shop responded ${r.status}`);
    const body = await r.json();
    const data = (body.data || []).filter(p => p.status === 'APPROVED' || !p.status).map(shopProduct);
    storeCache.set(key, { at: Date.now(), data });
    res.json({ success: true, data, shop_url: SHOP_BASE });
  } catch (e) {
    console.warn('[store] products fetch failed:', e.message);
    if (hit) return res.json({ success: true, data: hit.data, shop_url: SHOP_BASE, stale: true });
    res.json({ success: true, data: [], shop_url: SHOP_BASE, unavailable: true });
  }
};

/**
 * POST /api/store/session — signs the GrahVarta user into the shop (single sign-on).
 * We vouch for the signed-in user to the shop API with the shared SHOP_SSO_SECRET;
 * the shop finds or creates the linked customer and returns its normal session,
 * which the app then uses to call the shop API directly (cart, checkout, orders).
 */
exports.storeSession = async (req, res) => {
  const secret = process.env.SHOP_SSO_SECRET || '';
  if (secret.length < 32) {
    return res.status(503).json({ success: false, message: 'Shopping is not available right now' });
  }
  try {
    const u = (await db.query('SELECT id, email, name, phone FROM users WHERE id = $1', [req.user.id])).rows[0];
    const r = await fetch(`${SHOP_BASE}/api/v1/auth/customer/sso`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-SSO-Secret': secret },
      body: JSON.stringify({
        externalUserId: u.id,
        email: u.email,
        name: String(u.name || '').trim() || 'GrahVarta user',
        ...(u.phone ? { phone: String(u.phone).slice(0, 20) } : {}),
      }),
      signal: AbortSignal.timeout(10000),
    });
    const body = await r.json().catch(() => ({}));
    if (!r.ok) {
      console.warn('[store] sso failed:', r.status, body?.message || body?.error?.message || '');
      const blocked = r.status === 403;
      return res.status(blocked ? 403 : 502).json({
        success: false,
        message: blocked ? 'Your shop account is not active. Please contact support.' : 'Could not open the shop. Please try again.',
      });
    }
    const d = body.data || body;
    res.json({
      success: true,
      data: {
        access_token: d.accessToken,
        refresh_token: d.refreshToken,
        expires_in: d.expiresIn,
        customer: d.customer,
        api_base: `${SHOP_BASE}/api/v1`,
        shop_url: SHOP_BASE,
      },
    });
  } catch (e) {
    console.warn('[store] sso error:', e.message);
    res.status(502).json({ success: false, message: 'Could not open the shop. Please try again.' });
  }
};

// ── Tutorial videos ──────────────────────────────────────────────────────────

function youTubeId(url) {
  const m = String(url || '').match(/(?:youtu\.be\/|youtube\.com\/(?:watch\?(?:.*&)?v=|embed\/|shorts\/|live\/))([\w-]{11})/);
  return m ? m[1] : null;
}
function publicTutorial(t) {
  const yt = youTubeId(t.video_url);
  return {
    id: t.id,
    audience: t.audience,
    title: t.title,
    description: t.description,
    video_url: t.video_url,
    youtube_id: yt,
    thumbnail_url: t.thumbnail_url || (yt ? `https://img.youtube.com/vi/${yt}/hqdefault.jpg` : null),
    sort_order: t.sort_order,
  };
}

/** GET /api/tutorials?audience=user|astrologer */
exports.listTutorials = async (req, res) => {
  try {
    const audience = req.query.audience === 'astrologer' ? 'astrologer' : 'user';
    const r = await db.query(
      'SELECT * FROM tutorial_videos WHERE audience = $1 AND is_active ORDER BY sort_order ASC, id ASC',
      [audience]
    );
    res.json({ success: true, data: r.rows.map(publicTutorial) });
  } catch (e) { err500(res, 'list tutorials', e); }
};

function parseTutorial(b, partial) {
  const v = {};
  const has = k => Object.prototype.hasOwnProperty.call(b, k);
  if (!partial || has('audience')) {
    if (!['user', 'astrologer'].includes(b.audience)) return [null, 'Choose who the video is for'];
    v.audience = b.audience;
  }
  if (!partial || has('title')) {
    v.title = String(b.title || '').trim();
    if (!v.title || v.title.length > 150) return [null, 'Enter a title (up to 150 characters)'];
  }
  if (!partial || has('video_url')) {
    v.video_url = String(b.video_url || '').trim();
    if (!/^https?:\/\/\S+$/i.test(v.video_url)) return [null, 'Enter a valid video link (https://…)'];
  }
  if (has('description')) v.description = b.description ? String(b.description).trim() : null;
  if (has('thumbnail_url')) {
    v.thumbnail_url = b.thumbnail_url ? String(b.thumbnail_url).trim() : null;
    if (v.thumbnail_url && !/^https?:\/\/\S+$/i.test(v.thumbnail_url)) return [null, 'Thumbnail must be a link (https://…)'];
  }
  if (has('sort_order')) v.sort_order = parseInt(b.sort_order, 10) || 0;
  if (has('is_active')) v.is_active = !!b.is_active;
  return [v, null];
}

exports.adminListTutorials = async (req, res) => {
  try {
    const r = await db.query('SELECT * FROM tutorial_videos ORDER BY audience, sort_order ASC, id ASC');
    res.json({ success: true, data: r.rows.map(t => ({ ...t, ...publicTutorial(t), is_active: t.is_active })) });
  } catch (e) { err500(res, 'admin list tutorials', e); }
};

exports.adminCreateTutorial = async (req, res) => {
  try {
    const [v, error] = parseTutorial(req.body || {}, false);
    if (error) return res.status(400).json({ success: false, message: error });
    const cols = Object.keys(v);
    const r = await db.query(
      `INSERT INTO tutorial_videos (${cols.join(', ')}) VALUES (${cols.map((_, i) => `$${i + 1}`).join(', ')}) RETURNING *`,
      cols.map(k => v[k])
    );
    res.status(201).json({ success: true, data: r.rows[0] });
  } catch (e) { err500(res, 'admin create tutorial', e); }
};

exports.adminUpdateTutorial = async (req, res) => {
  try {
    const [v, error] = parseTutorial(req.body || {}, true);
    if (error) return res.status(400).json({ success: false, message: error });
    const cols = Object.keys(v);
    if (!cols.length) return res.status(400).json({ success: false, message: 'Nothing to update' });
    const r = await db.query(
      `UPDATE tutorial_videos SET ${cols.map((k, i) => `${k} = $${i + 1}`).join(', ')}, updated_at = NOW()
       WHERE id = $${cols.length + 1} RETURNING *`,
      [...cols.map(k => v[k]), req.params.id]
    );
    if (!r.rows.length) return res.status(404).json({ success: false, message: 'Video not found' });
    res.json({ success: true, data: r.rows[0] });
  } catch (e) { err500(res, 'admin update tutorial', e); }
};

exports.adminDeleteTutorial = async (req, res) => {
  try {
    const r = await db.query('DELETE FROM tutorial_videos WHERE id = $1 RETURNING id', [req.params.id]);
    if (!r.rows.length) return res.status(404).json({ success: false, message: 'Video not found' });
    res.json({ success: true });
  } catch (e) { err500(res, 'admin delete tutorial', e); }
};

// ── App onboarding (welcome) slides ──────────────────────────────────────────

const ONBOARDING_APPS = ['user', 'astrologer'];
const MAX_SLIDES = 6;
const publicSlide = (s) => ({ id: s.id, icon: s.icon, title: s.title, subtitle: s.subtitle, pills: s.pills || [], sort_order: s.sort_order });

/** GET /api/onboarding?app=user|astrologer — active slides in order (public; the apps cache them). */
exports.listOnboarding = async (req, res) => {
  try {
    const app = ONBOARDING_APPS.includes(req.query.app) ? req.query.app : 'user';
    const r = await db.query('SELECT * FROM onboarding_slides WHERE app = $1 AND is_active ORDER BY sort_order ASC, id ASC', [app]);
    res.json({ success: true, data: r.rows.map(publicSlide) });
  } catch (e) { err500(res, 'list onboarding', e); }
};

function parseSlide(b, partial) {
  const v = {};
  const has = k => Object.prototype.hasOwnProperty.call(b, k);
  if (!partial || has('app')) {
    if (!ONBOARDING_APPS.includes(b.app)) return [null, 'Choose the app'];
    v.app = b.app;
  }
  if (!partial || has('title')) {
    v.title = String(b.title || '').replace(/\r/g, '').trim();
    if (!v.title || v.title.length > 80) return [null, 'Enter a title (up to 80 characters)'];
    if (v.title.split('\n').length > 2) return [null, 'The title can have at most 2 lines'];
  }
  if (!partial || has('subtitle')) {
    v.subtitle = String(b.subtitle || '').replace(/\s+/g, ' ').trim();
    if (v.subtitle.length > 300) return [null, 'Keep the description under 300 characters'];
  }
  if (has('icon')) {
    v.icon = String(b.icon || '').trim() || '✨';
    if ([...v.icon].length > 4) return [null, 'Use a single emoji as the icon'];
  }
  if (has('pills')) {
    const list = Array.isArray(b.pills) ? b.pills : String(b.pills || '').split(',');
    v.pills = list.map(p => String(p).trim()).filter(Boolean);
    if (v.pills.length > 4) return [null, 'Up to 4 tags'];
    if (v.pills.some(p => p.length > 24)) return [null, 'Keep each tag under 24 characters'];
  }
  if (has('sort_order')) v.sort_order = parseInt(b.sort_order, 10) || 0;
  if (has('is_active')) v.is_active = !!b.is_active;
  return [v, null];
}

/** True if hiding/removing slide `id` would leave its app with no visible slide. */
async function lastVisibleSlide(id) {
  const cur = await db.query('SELECT app FROM onboarding_slides WHERE id = $1', [id]);
  if (!cur.rows.length) return null;
  const left = await db.query('SELECT COUNT(*)::int AS n FROM onboarding_slides WHERE app = $1 AND is_active AND id <> $2', [cur.rows[0].app, id]);
  return left.rows[0].n === 0;
}

exports.adminListOnboarding = async (req, res) => {
  try {
    const r = await db.query('SELECT * FROM onboarding_slides ORDER BY app, sort_order ASC, id ASC');
    res.json({ success: true, data: r.rows });
  } catch (e) { err500(res, 'admin list onboarding', e); }
};

exports.adminCreateOnboarding = async (req, res) => {
  try {
    const [v, error] = parseSlide(req.body || {}, false);
    if (error) return res.status(400).json({ success: false, message: error });
    const n = await db.query('SELECT COUNT(*)::int AS n FROM onboarding_slides WHERE app = $1', [v.app]);
    if (n.rows[0].n >= MAX_SLIDES) return res.status(400).json({ success: false, message: `An app can have at most ${MAX_SLIDES} slides` });
    const cols = Object.keys(v);
    const r = await db.query(
      `INSERT INTO onboarding_slides (${cols.join(', ')}) VALUES (${cols.map((_, i) => `$${i + 1}`).join(', ')}) RETURNING *`,
      cols.map(k => v[k])
    );
    res.status(201).json({ success: true, data: r.rows[0] });
  } catch (e) { err500(res, 'admin create onboarding', e); }
};

exports.adminUpdateOnboarding = async (req, res) => {
  try {
    const [v, error] = parseSlide(req.body || {}, true);
    if (error) return res.status(400).json({ success: false, message: error });
    delete v.app; // a slide stays with its app
    const cols = Object.keys(v);
    if (!cols.length) return res.status(400).json({ success: false, message: 'Nothing to update' });
    if (v.is_active === false && await lastVisibleSlide(req.params.id)) {
      return res.status(400).json({ success: false, message: 'Keep at least one slide visible' });
    }
    const r = await db.query(
      `UPDATE onboarding_slides SET ${cols.map((k, i) => `${k} = $${i + 1}`).join(', ')}, updated_at = NOW()
       WHERE id = $${cols.length + 1} RETURNING *`,
      [...cols.map(k => v[k]), req.params.id]
    );
    if (!r.rows.length) return res.status(404).json({ success: false, message: 'Slide not found' });
    res.json({ success: true, data: r.rows[0] });
  } catch (e) { err500(res, 'admin update onboarding', e); }
};

exports.adminDeleteOnboarding = async (req, res) => {
  try {
    const last = await lastVisibleSlide(req.params.id);
    if (last === null) return res.status(404).json({ success: false, message: 'Slide not found' });
    if (last) return res.status(400).json({ success: false, message: 'Keep at least one slide visible' });
    await db.query('DELETE FROM onboarding_slides WHERE id = $1', [req.params.id]);
    res.json({ success: true });
  } catch (e) { err500(res, 'admin delete onboarding', e); }
};

// ── Referrals ────────────────────────────────────────────────────────────────

const { ensureReferralCode } = require('../utils/referralCode');

/**
 * Links a newly registered user to the inviter whose code they entered.
 * Returns false (and changes nothing) for an unknown code or the user's own code.
 */
exports.applyReferralCode = async (userId, code) => {
  const c = String(code || '').trim().toUpperCase();
  if (!c) return false;
  const r = await db.query('SELECT id FROM users WHERE UPPER(referral_code) = $1', [c]);
  const referrer = r.rows[0];
  if (!referrer || String(referrer.id) === String(userId)) return false;
  const u = await db.query(
    'UPDATE users SET referred_by = $2 WHERE id = $1 AND referred_by IS NULL RETURNING id',
    [userId, referrer.id]
  );
  return u.rows.length > 0;
};

/** POST /api/referrals/check {code} — is this invite code valid (sign-up form). Public. */
exports.checkReferralCode = async (req, res) => {
  try {
    const c = String(req.body?.code || '').trim().toUpperCase();
    if (!c) return res.status(400).json({ success: false, message: 'Enter an invite code' });
    const r = await db.query('SELECT name FROM users WHERE UPPER(referral_code) = $1', [c]);
    if (!r.rows.length) return res.status(404).json({ success: false, message: 'This invite code is not valid' });
    const first = String(r.rows[0].name || '').trim().split(/\s+/)[0] || 'a friend';
    res.json({ success: true, data: { code: c, invited_by: first } });
  } catch (e) { err500(res, 'check referral code', e); }
};

/**
 * Called inside creditOrder's transaction after a recharge is credited. Pays the inviter once
 * (referral_rewards.referee_id is unique) when the recharge meets the admin's minimum.
 * Returns {referrerId, reward} or null.
 */
exports.rewardReferrer = async (client, { refereeId, orderId, amountPaid }) => {
  const s = await exports.getReferralSettings(client);
  if (!s.enabled) return null;
  const u = await client.query('SELECT referred_by FROM users WHERE id = $1', [refereeId]);
  const referrerId = u.rows[0]?.referred_by;
  if (!referrerId) return null;
  const paid = Number(amountPaid) || 0;
  if (paid < Number(s.min_recharge || 0)) return null;
  let reward = Math.round(paid * Number(s.percent || 0)) / 100;
  if (Number(s.max_reward) > 0) reward = Math.min(reward, Number(s.max_reward));
  reward = Math.round(reward * 100) / 100;
  if (reward <= 0) return null;

  const ins = await client.query(
    `INSERT INTO referral_rewards (referrer_id, referee_id, order_id, recharge_amount, percent, reward_amount)
     VALUES ($1, $2, $3, $4, $5, $6) ON CONFLICT (referee_id) DO NOTHING RETURNING id`,
    [referrerId, refereeId, orderId, paid, s.percent, reward]
  );
  if (!ins.rows.length) return null; // already rewarded for this friend

  await client.query('INSERT INTO wallets (user_id) VALUES ($1::uuid) ON CONFLICT (user_id) DO NOTHING', [referrerId]);
  const w = await client.query('SELECT id, balance FROM wallets WHERE user_id = $1::uuid FOR UPDATE', [referrerId]);
  const before = parseFloat(w.rows[0].balance || 0);
  await client.query('UPDATE wallets SET balance = balance + $1, updated_at = NOW() WHERE user_id = $2::uuid', [reward, referrerId]);
  await client.query(
    `INSERT INTO wallet_transactions (wallet_id, user_id, type, amount, balance_before, balance_after, description,
                                      reference_id, reference_type, status)
     VALUES ($1, $2::uuid, 'bonus', $3, $4, $5, $6, $7, 'referral', 'success')`,
    [w.rows[0].id, referrerId, reward, before, before + reward, 'Referral reward: a friend you invited recharged', String(ins.rows[0].id)]
  );
  return { referrerId, reward };
};

exports.notifyReferralReward = (r) => {
  if (!r) return;
  sendPushNotification([r.referrerId], '🎉 Referral reward!', `₹${r.reward} added to your wallet. A friend you invited just recharged.`, { type: 'referral_reward', amount: String(r.reward) })
    .catch(() => {});
};

/** GET /api/referrals/me — invite code, link, rules and earnings. */
exports.myReferral = async (req, res) => {
  try {
    const code = await ensureReferralCode(req.user.id);
    const s = await exports.getReferralSettings();
    const [invited, rewards] = await Promise.all([
      db.query('SELECT COUNT(*)::int AS n FROM users WHERE referred_by = $1', [req.user.id]),
      db.query(
        `SELECT r.reward_amount, r.created_at, u.name
         FROM referral_rewards r JOIN users u ON u.id = r.referee_id
         WHERE r.referrer_id = $1 ORDER BY r.created_at DESC LIMIT 50`,
        [req.user.id]
      ),
    ]);
    const earned = rewards.rows.reduce((t, r) => t + parseFloat(r.reward_amount), 0);
    const link = `${SITE_BASE}/register?ref=${encodeURIComponent(code)}`;
    res.json({
      success: true,
      data: {
        code,
        link,
        share_text: `Talk to trusted astrologers on GrahVarta! Sign up with my invite code ${code} and get started: ${link}`,
        settings: { enabled: !!s.enabled, percent: Number(s.percent), min_recharge: Number(s.min_recharge), max_reward: Number(s.max_reward) },
        rules: referralRules(s),
        stats: { invited: invited.rows[0].n, rewarded: rewards.rows.length, earned: Math.round(earned * 100) / 100 },
        rewards: rewards.rows.map(r => ({
          friend: String(r.name || 'Friend').trim().split(/\s+/)[0],
          amount: parseFloat(r.reward_amount),
          created_at: r.created_at,
        })),
      },
    });
  } catch (e) { err500(res, 'my referral', e); }
};

exports.adminGetReferral = async (req, res) => {
  try {
    const s = await exports.getReferralSettings();
    const [totals, top] = await Promise.all([
      db.query(`SELECT COUNT(*)::int AS rewards, COALESCE(SUM(reward_amount), 0)::float AS paid,
                       (SELECT COUNT(*)::int FROM users WHERE referred_by IS NOT NULL) AS referred
                FROM referral_rewards`),
      db.query(`SELECT u.id, u.name, u.email, u.referral_code, COUNT(r.id)::int AS rewards, COALESCE(SUM(r.reward_amount), 0)::float AS earned
                FROM referral_rewards r JOIN users u ON u.id = r.referrer_id
                GROUP BY u.id ORDER BY earned DESC LIMIT 20`),
    ]);
    res.json({ success: true, data: { settings: s, rules: referralRules(s), totals: totals.rows[0], top_referrers: top.rows } });
  } catch (e) { err500(res, 'admin referral', e); }
};

exports.adminUpdateReferral = async (req, res) => {
  try {
    const b = req.body || {};
    const cur = await exports.getReferralSettings();
    const next = { ...cur };
    if (b.enabled !== undefined) next.enabled = !!b.enabled;
    if (b.percent !== undefined) {
      const p = Number(b.percent);
      if (!Number.isFinite(p) || p < 0 || p > 100) return res.status(400).json({ success: false, message: 'Percent must be between 0 and 100' });
      next.percent = p;
    }
    if (b.min_recharge !== undefined) {
      const m = Number(b.min_recharge);
      if (!Number.isFinite(m) || m < 0) return res.status(400).json({ success: false, message: 'Minimum recharge must be 0 or more' });
      next.min_recharge = m;
    }
    if (b.max_reward !== undefined) {
      const m = b.max_reward === null || b.max_reward === '' ? 0 : Number(b.max_reward);
      if (!Number.isFinite(m) || m < 0) return res.status(400).json({ success: false, message: 'Maximum reward must be 0 (no cap) or more' });
      next.max_reward = m;
    }
    await db.query(
      `INSERT INTO app_settings (key, value, updated_by, updated_at) VALUES ('referral', $1, $2, NOW())
       ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_by = EXCLUDED.updated_by, updated_at = NOW()`,
      [next, req.admin?.email || req.admin?.username || 'admin']
    );
    res.json({ success: true, data: { settings: next, rules: referralRules(next) } });
  } catch (e) { err500(res, 'admin update referral', e); }
};

// ── Astrologer coupon codes ──────────────────────────────────────────────────

const LIVE_COUPON = `c.is_active AND c.starts_at <= NOW() AND (c.expires_at IS NULL OR c.expires_at > NOW())
                     AND (c.max_uses IS NULL OR c.used_count < c.max_uses)`;

async function astrologerCode(astrologerId) {
  const r = await db.query(
    `SELECT c.* FROM coupons c WHERE c.astrologer_id = $1 AND ${LIVE_COUPON} ORDER BY c.created_at DESC LIMIT 1`,
    [astrologerId]
  );
  return r.rows[0] ? C.publicCoupon(r.rows[0]) : null;
}

/** GET /api/astrologer-code/:astrologerId — the astrologer's live coupon code (or null). Public. */
exports.getAstrologerCode = async (req, res) => {
  try {
    res.json({ success: true, data: await astrologerCode(req.params.astrologerId) });
  } catch (e) {
    if (e.code === '22P02') return res.json({ success: true, data: null });
    err500(res, 'astrologer code', e);
  }
};

/** GET /api/astrologer-code/me — the signed-in astrologer's own code. */
exports.getMyAstrologerCode = async (req, res) => {
  try {
    const a = await astrologerOf(req.user.id);
    if (!a) return res.status(403).json({ success: false, message: 'Not an astrologer' });
    res.json({ success: true, data: await astrologerCode(a.id) });
  } catch (e) { err500(res, 'my astrologer code', e); }
};

// ── Astrologer's own coupon code (pooja bookings + store orders) ─────────────

/**
 * POST /api/store/astrologer-coupon/check {code, grahvarta_user_id, amount} — called by the shop's
 * server (X-SSO-Secret) to price an astrologer's code against a cart. 404 {found:false} = not a code.
 */
exports.storeCheckAstrologerCoupon = async (req, res) => {
  if (!AC.isShopCaller(req.get('x-sso-secret'))) return res.status(401).json({ success: false, message: 'Unauthorized' });
  try {
    const b = req.body || {};
    const amount = Number(b.amount);
    if (!Number.isFinite(amount) || amount <= 0) return res.status(400).json({ success: false, message: 'Add items to your cart to use a coupon' });
    let userId = null;
    if (b.grahvarta_user_id) {
      const u = await db.query('SELECT id FROM users WHERE id::text = $1', [String(b.grahvarta_user_id)]);
      userId = u.rows[0]?.id || null;
    }
    const p = await AC.price({ code: b.code, userId, amount });
    if (!p) return res.status(404).json({ success: false, found: false, message: 'Invalid coupon code' });
    res.json({ success: true, data: { code: p.astrologer.code, discount: p.discount, summary: p.summary, astrologer_name: p.astrologer.display_name } });
  } catch (e) {
    if (e instanceof C.CouponError) return res.status(400).json({ success: false, found: true, message: e.message });
    err500(res, 'store astrologer coupon check', e);
  }
};

/** GET /api/astrologer-coupon/:astrologerId — the astrologer's coupon code and what it gives. Public. */
exports.getAstrologerCoupon = async (req, res) => {
  try {
    const r = await db.query(
      `SELECT u.referral_code FROM astrologers a JOIN users u ON u.id = a.user_id
       WHERE a.id = $1 AND a.status = 'approved' AND COALESCE(a.is_banned, FALSE) = FALSE`,
      [req.params.astrologerId]
    );
    const s = await AC.getSettings();
    const code = r.rows[0]?.referral_code;
    if (!code || !s.enabled || !(Number(s.percent) > 0)) return res.json({ success: true, data: null });
    res.json({ success: true, data: { code, summary: AC.summary(s), percent: Number(s.percent), max_discount: Number(s.max_discount) || null, applies_to: ['pooja', 'store'] } });
  } catch (e) {
    if (e.code === '22P02') return res.json({ success: true, data: null });
    err500(res, 'astrologer coupon', e);
  }
};

/** GET /api/astrologer-coupon/me — the signed-in astrologer's code, rules, totals and recent uses. */
exports.myAstrologerCoupon = async (req, res) => {
  try {
    const a = await astrologerOf(req.user.id);
    if (!a) return res.status(403).json({ success: false, message: 'Not an astrologer' });
    const { ensureReferralCode } = require('../utils/referralCode');
    const code = await ensureReferralCode(req.user.id);
    const s = await AC.getSettings();
    const [totals, uses] = await Promise.all([
      db.query(
        `SELECT COUNT(*) FILTER (WHERE status <> 'cancelled')::int AS uses,
                COALESCE(SUM(commission) FILTER (WHERE status = 'paid'), 0)::float AS earned,
                COALESCE(SUM(commission) FILTER (WHERE status = 'pending'), 0)::float AS pending
         FROM astrologer_coupon_uses WHERE astrologer_id = $1`, [a.id]),
      db.query(
        `SELECT x.id, x.source, x.reference_no, x.order_amount::float, x.discount::float, x.amount_paid::float,
                x.commission::float, x.status, x.created_at, x.paid_at, u.name AS user_name
         FROM astrologer_coupon_uses x LEFT JOIN users u ON u.id = x.user_id
         WHERE x.astrologer_id = $1 ORDER BY x.created_at DESC LIMIT 50`, [a.id]),
    ]);
    res.json({
      success: true,
      data: {
        code,
        active: !!s.enabled && Number(s.percent) > 0,
        summary: AC.summary(s),
        percent: Number(s.percent),
        max_discount: Number(s.max_discount) || null,
        commission_percent: Number(s.commission_percent) || 0,
        share_text: `Use my coupon code ${code} on GrahVarta for ${AC.summary(s)} on pooja bookings and store orders.`,
        totals: totals.rows[0],
        uses: uses.rows.map(u => ({ ...u, user_name: u.user_name ? String(u.user_name).split(' ')[0] : 'User' })),
      },
    });
  } catch (e) { err500(res, 'my astrologer coupon', e); }
};

/** GET /api/admin/astrologer-coupons — settings, totals, per-astrologer summary, recent uses. */
exports.adminGetAstrologerCoupons = async (req, res) => {
  try {
    if (req.query.sync !== '0') await AC.syncStoreOrders();
    const s = await AC.getSettings();
    const [totals, top, recent] = await Promise.all([
      db.query(
        `SELECT COUNT(*) FILTER (WHERE status <> 'cancelled')::int AS uses,
                COALESCE(SUM(discount) FILTER (WHERE status <> 'cancelled'), 0)::float AS discount,
                COALESCE(SUM(commission) FILTER (WHERE status = 'paid'), 0)::float AS commission_paid,
                COALESCE(SUM(commission) FILTER (WHERE status = 'pending'), 0)::float AS commission_pending
         FROM astrologer_coupon_uses`),
      db.query(
        `SELECT a.id, a.display_name, u.referral_code AS code,
                COUNT(x.id) FILTER (WHERE x.status <> 'cancelled')::int AS uses,
                COALESCE(SUM(x.commission) FILTER (WHERE x.status = 'paid'), 0)::float AS earned,
                COALESCE(SUM(x.commission) FILTER (WHERE x.status = 'pending'), 0)::float AS pending
         FROM astrologer_coupon_uses x JOIN astrologers a ON a.id = x.astrologer_id JOIN users u ON u.id = a.user_id
         GROUP BY a.id, u.referral_code ORDER BY uses DESC LIMIT 50`),
      db.query(
        `SELECT x.*, x.order_amount::float AS order_amount, x.discount::float AS discount, x.amount_paid::float AS amount_paid,
                x.commission::float AS commission, a.display_name AS astrologer_name, u.name AS user_name, u.email AS user_email
         FROM astrologer_coupon_uses x LEFT JOIN astrologers a ON a.id = x.astrologer_id LEFT JOIN users u ON u.id = x.user_id
         ORDER BY x.created_at DESC LIMIT 200`),
    ]);
    res.json({ success: true, data: { settings: s, summary: AC.summary(s), totals: totals.rows[0], astrologers: top.rows, recent: recent.rows } });
  } catch (e) { err500(res, 'admin astrologer coupons', e); }
};

/** PUT /api/admin/astrologer-coupons {enabled?, percent?, max_discount?, commission_percent?} */
exports.adminUpdateAstrologerCoupons = async (req, res) => {
  try {
    const b = req.body || {};
    const next = { ...(await AC.getSettings()) };
    if (b.enabled !== undefined) next.enabled = !!b.enabled;
    const pct = (k, label) => {
      if (b[k] === undefined) return null;
      const v = Number(b[k]);
      if (!Number.isFinite(v) || v < 0 || v > 100) return `${label} must be between 0 and 100`;
      next[k] = v;
      return null;
    };
    const e1 = pct('percent', 'Discount %') || pct('commission_percent', 'Commission %');
    if (e1) return res.status(400).json({ success: false, message: e1 });
    if (b.max_discount !== undefined) {
      const v = b.max_discount === null || b.max_discount === '' ? 0 : Number(b.max_discount);
      if (!Number.isFinite(v) || v < 0) return res.status(400).json({ success: false, message: 'Maximum discount must be 0 (no cap) or more' });
      next.max_discount = v;
    }
    await AC.saveSettings(next, req.admin?.email || req.admin?.username);
    res.json({ success: true, data: { settings: next, summary: AC.summary(next) } });
  } catch (e) { err500(res, 'admin update astrologer coupons', e); }
};

// ── Pinned chat card ─────────────────────────────────────────────────────────

/** { code, summary, title } for the astrologer's own coupon code, or null when switched off. */
async function ownCouponCode(astrologerId) {
  const s = await AC.getSettings();
  if (!s.enabled || !(Number(s.percent) > 0)) return null;
  const r = await db.query('SELECT user_id FROM astrologers WHERE id = $1', [astrologerId]);
  if (!r.rows.length) return null;
  const { ensureReferralCode } = require('../utils/referralCode');
  const code = await ensureReferralCode(r.rows[0].user_id).catch(() => null);
  return code ? { code, summary: `${AC.summary(s)} on pooja & store`, title: 'Coupon code' } : null;
}

async function chatCard(userId, astrologerId) {
  const t = await db.query(
    `SELECT t.pinned_pooja_id, t.pinned_product, t.pinned_at,
            p.id AS pooja_id, p.name AS pooja_name, p.slug AS pooja_slug, p.price AS pooja_price, p.image_url AS pooja_image
     FROM chat_threads t LEFT JOIN poojas p ON p.id = t.pinned_pooja_id AND p.is_active
     WHERE t.user_id = $1 AND t.astrologer_id = $2`,
    [userId, astrologerId]
  );
  const row = t.rows[0] || {};
  // The astrologer's own coupon code (pooja + store); an admin-made chat/call code is the fallback
  const code = (await ownCouponCode(astrologerId)) || await astrologerCode(astrologerId);
  const pooja = row.pooja_id ? {
    id: row.pooja_id, name: row.pooja_name, slug: row.pooja_slug, price: parseFloat(row.pooja_price), image: row.pooja_image,
    link: `${SITE_BASE}/app/pooja/${row.pooja_id}`,
  } : null;
  const product = row.pinned_product || null;
  return {
    astrologer_id: astrologerId,
    user_id: userId,
    coupon: code ? { code: code.code, summary: code.summary, title: code.title } : null,
    pooja,
    product,
    updated_at: row.pinned_at || null,
    empty: !code && !pooja && !product,
  };
}

/** GET /api/chat-card?astrologer_id=… (user) or ?user_id=… (astrologer) */
exports.getChatCard = async (req, res) => {
  try {
    if (req.query.astrologer_id) {
      return res.json({ success: true, data: await chatCard(req.user.id, req.query.astrologer_id) });
    }
    const a = await astrologerOf(req.user.id);
    if (!a || !req.query.user_id) return res.status(400).json({ success: false, message: 'astrologer_id or user_id is required' });
    res.json({ success: true, data: await chatCard(req.query.user_id, a.id) });
  } catch (e) {
    if (e.code === '22P02') return res.status(400).json({ success: false, message: 'Invalid id' });
    err500(res, 'get chat card', e);
  }
};

/**
 * PUT /api/chat-card {user_id, pooja_id?, product?} — astrologer pins a pooja and/or shop product
 * on top of the chat with that user. Pass null to clear one. Pushed live to both sides.
 */
exports.setChatCard = async (req, res) => {
  try {
    const a = await astrologerOf(req.user.id);
    if (!a) return res.status(403).json({ success: false, message: 'Only astrologers can pin items' });
    const b = req.body || {};
    if (!b.user_id) return res.status(400).json({ success: false, message: 'user_id is required' });
    const talked = await db.query(
      'SELECT 1 FROM consultations WHERE user_id = $1 AND astrologer_id = $2 LIMIT 1',
      [b.user_id, a.id]
    );
    if (!talked.rows.length) return res.status(403).json({ success: false, message: 'You can only pin items in chats with your own clients' });

    const sets = [];
    const params = [b.user_id, a.id];
    if (Object.prototype.hasOwnProperty.call(b, 'pooja_id')) {
      let poojaId = null;
      if (b.pooja_id != null && b.pooja_id !== '') {
        const p = await db.query('SELECT id FROM poojas WHERE id = $1 AND is_active', [parseInt(b.pooja_id, 10) || 0]);
        if (!p.rows.length) return res.status(400).json({ success: false, message: 'That pooja is not available' });
        poojaId = p.rows[0].id;
      }
      params.push(poojaId);
      sets.push(`pinned_pooja_id = $${params.length}`);
    }
    if (Object.prototype.hasOwnProperty.call(b, 'product')) {
      let product = null;
      if (b.product) {
        const slug = String(b.product.slug || '').trim();
        if (!/^[a-z0-9-]{1,160}$/i.test(slug)) return res.status(400).json({ success: false, message: 'Choose a product from the shop' });
        product = {
          slug,
          name: String(b.product.name || '').slice(0, 150),
          image: b.product.image && /^https:\/\//.test(b.product.image) ? String(b.product.image) : null,
          price: Number(b.product.price) || null,
          url: `${SHOP_BASE}/p/${encodeURIComponent(slug)}`,
        };
      }
      params.push(product);
      sets.push(`pinned_product = $${params.length}`);
    }
    if (!sets.length) return res.status(400).json({ success: false, message: 'Nothing to pin' });

    await db.query(
      `INSERT INTO chat_threads (user_id, astrologer_id) VALUES ($1, $2) ON CONFLICT (user_id, astrologer_id) DO NOTHING`,
      [b.user_id, a.id]
    );
    await db.query(
      `UPDATE chat_threads SET ${sets.join(', ')}, pinned_at = NOW() WHERE user_id = $1 AND astrologer_id = $2`,
      params
    );
    const card = await chatCard(b.user_id, a.id);
    if (ioRef) {
      ioRef.to(`user:${b.user_id}`).emit('chat_card_updated', card);
      ioRef.to(`user:${req.user.id}`).emit('chat_card_updated', card);
    }
    res.json({ success: true, data: card });
  } catch (e) {
    if (e.code === '22P02') return res.status(400).json({ success: false, message: 'Invalid id' });
    err500(res, 'set chat card', e);
  }
};

// ── Astrologer approaches a past client ──────────────────────────────────────

const APPROACHES_PER_DAY = 2;

/**
 * POST /api/approach {user_id, message, remedy_id?} — astrologer sends a note (and optionally one
 * of their saved remedies) to a past client as a push + in-app notification.
 */
exports.approachUser = async (req, res) => {
  try {
    const a = await astrologerOf(req.user.id);
    if (!a) return res.status(403).json({ success: false, message: 'Only astrologers can do this' });
    const b = req.body || {};
    const message = String(b.message || '').trim();
    if (!b.user_id) return res.status(400).json({ success: false, message: 'user_id is required' });
    if (message.length < 2 || message.length > 500) return res.status(400).json({ success: false, message: 'Write a message (up to 500 characters)' });

    const [talked, blocked, recent] = await Promise.all([
      db.query('SELECT 1 FROM consultations WHERE user_id = $1 AND astrologer_id = $2 LIMIT 1', [b.user_id, a.id]),
      db.query('SELECT 1 FROM astrologer_blocked_users WHERE astrologer_id = $1 AND user_id = $2 LIMIT 1', [a.id, b.user_id]).catch(() => ({ rows: [] })),
      db.query(`SELECT COUNT(*)::int AS n FROM astrologer_approaches WHERE astrologer_id = $1 AND user_id = $2 AND created_at > NOW() - INTERVAL '24 hours'`, [a.id, b.user_id]),
    ]);
    if (!talked.rows.length) return res.status(403).json({ success: false, message: 'You can only message your own clients' });
    if (blocked.rows.length) return res.status(403).json({ success: false, message: 'You have blocked this user' });
    if (recent.rows[0].n >= APPROACHES_PER_DAY) {
      return res.status(429).json({ success: false, message: `You can message a client at most ${APPROACHES_PER_DAY} times a day` });
    }

    let remedy = null;
    if (b.remedy_id) {
      const r = await db.query('SELECT title, body FROM astrologer_remedies WHERE id = $1 AND astrologer_id = $2', [b.remedy_id, a.id]);
      if (!r.rows.length) return res.status(400).json({ success: false, message: 'Remedy not found' });
      remedy = r.rows[0];
    }

    const ins = await db.query(
      `INSERT INTO astrologer_approaches (astrologer_id, user_id, message, remedy_title, remedy_body)
       VALUES ($1, $2, $3, $4, $5) RETURNING id, created_at`,
      [a.id, b.user_id, message, remedy?.title || null, remedy?.body || null]
    );
    const body = remedy ? `${message}\n\nRemedy: ${remedy.title}\n${remedy.body}` : message;
    await sendPushNotification([b.user_id], `Message from ${a.display_name}`, body, {
      type: 'astrologer_message',
      astrologer_id: String(a.id),
      astrologer_name: a.display_name,
      approach_id: String(ins.rows[0].id),
    });
    res.status(201).json({ success: true, data: { id: ins.rows[0].id, created_at: ins.rows[0].created_at } });
  } catch (e) {
    if (e.code === '22P02') return res.status(400).json({ success: false, message: 'Invalid id' });
    err500(res, 'approach user', e);
  }
};

/** GET /api/approach?user_id=… — what this astrologer already sent to the client. */
exports.listApproaches = async (req, res) => {
  try {
    const a = await astrologerOf(req.user.id);
    if (!a) return res.status(403).json({ success: false, message: 'Not an astrologer' });
    const r = await db.query(
      `SELECT id, message, remedy_title, created_at FROM astrologer_approaches
       WHERE astrologer_id = $1 AND user_id = $2 ORDER BY created_at DESC LIMIT 20`,
      [a.id, req.query.user_id]
    );
    res.json({ success: true, data: r.rows, per_day_limit: APPROACHES_PER_DAY });
  } catch (e) {
    if (e.code === '22P02') return res.json({ success: true, data: [] });
    err500(res, 'list approaches', e);
  }
};

// ── Pooja feedback & support ─────────────────────────────────────────────────

async function ownBooking(bookingId, userId) {
  const r = await db.query('SELECT id, status, booking_no, pooja_name FROM pooja_bookings WHERE id = $1 AND user_id = $2', [bookingId, userId]);
  return r.rows[0] || null;
}

/** GET /api/poojas/bookings/:id/care — feedback (if any) and support thread of a booking. */
exports.getPoojaCare = async (req, res) => {
  try {
    const b = await ownBooking(req.params.id, req.user.id);
    if (!b) return res.status(404).json({ success: false, message: 'Booking not found' });
    const [fb, sup] = await Promise.all([
      db.query('SELECT rating, comment, created_at FROM pooja_feedback WHERE booking_id = $1', [b.id]),
      db.query('SELECT id, message, status, admin_reply, created_at, resolved_at FROM pooja_support_requests WHERE booking_id = $1 ORDER BY created_at ASC', [b.id]),
    ]);
    res.json({ success: true, data: { can_give_feedback: b.status === 'completed' && !fb.rows.length, feedback: fb.rows[0] || null, support: sup.rows } });
  } catch (e) {
    if (e.code === '22P02') return res.status(404).json({ success: false, message: 'Booking not found' });
    err500(res, 'pooja care', e);
  }
};

/** POST /api/poojas/bookings/:id/feedback {rating 1-5, comment?} — only after the pooja is completed, once. */
exports.submitPoojaFeedback = async (req, res) => {
  try {
    const b = await ownBooking(req.params.id, req.user.id);
    if (!b) return res.status(404).json({ success: false, message: 'Booking not found' });
    if (b.status !== 'completed') return res.status(400).json({ success: false, message: 'You can give feedback once the pooja is completed' });
    const rating = parseInt(req.body?.rating, 10);
    if (!(rating >= 1 && rating <= 5)) return res.status(400).json({ success: false, message: 'Choose a rating from 1 to 5' });
    const comment = req.body?.comment ? String(req.body.comment).trim().slice(0, 1000) : null;
    const r = await db.query(
      `INSERT INTO pooja_feedback (booking_id, user_id, rating, comment) VALUES ($1, $2, $3, $4)
       ON CONFLICT (booking_id) DO NOTHING RETURNING rating, comment, created_at`,
      [b.id, req.user.id, rating, comment]
    );
    if (!r.rows.length) return res.status(409).json({ success: false, message: 'You have already given feedback for this pooja' });
    res.status(201).json({ success: true, data: r.rows[0] });
  } catch (e) { err500(res, 'pooja feedback', e); }
};

/** POST /api/poojas/bookings/:id/support {message} — any time, any status. */
exports.createPoojaSupport = async (req, res) => {
  try {
    const b = await ownBooking(req.params.id, req.user.id);
    if (!b) return res.status(404).json({ success: false, message: 'Booking not found' });
    const message = String(req.body?.message || '').trim();
    if (message.length < 5 || message.length > 2000) return res.status(400).json({ success: false, message: 'Describe the problem (5 to 2000 characters)' });
    const open = await db.query(`SELECT COUNT(*)::int AS n FROM pooja_support_requests WHERE booking_id = $1 AND status = 'open'`, [b.id]);
    if (open.rows[0].n >= 3) return res.status(429).json({ success: false, message: 'You already have open requests for this booking. Our team will reply soon.' });
    const r = await db.query(
      'INSERT INTO pooja_support_requests (booking_id, user_id, message) VALUES ($1, $2, $3) RETURNING id, message, status, created_at',
      [b.id, req.user.id, message]
    );
    res.status(201).json({ success: true, data: r.rows[0] });
  } catch (e) { err500(res, 'pooja support', e); }
};

/** GET /admin/pooja-bookings/:id/care — feedback + support thread for the admin booking view. */
exports.adminPoojaCare = async (req, res) => {
  try {
    const [fb, sup] = await Promise.all([
      db.query('SELECT rating, comment, created_at FROM pooja_feedback WHERE booking_id = $1', [req.params.id]),
      db.query('SELECT * FROM pooja_support_requests WHERE booking_id = $1 ORDER BY created_at ASC', [req.params.id]),
    ]);
    res.json({ success: true, data: { feedback: fb.rows[0] || null, support: sup.rows } });
  } catch (e) {
    if (e.code === '22P02') return res.status(404).json({ success: false, message: 'Booking not found' });
    err500(res, 'admin pooja care', e);
  }
};

/** PATCH /admin/pooja-support/:id {reply?, status?} — admin answers / resolves a request. */
exports.adminReplyPoojaSupport = async (req, res) => {
  try {
    const reply = req.body?.reply != null ? String(req.body.reply).trim().slice(0, 2000) : null;
    const status = req.body?.status === 'open' ? 'open' : 'resolved';
    const r = await db.query(
      `UPDATE pooja_support_requests
         SET admin_reply = COALESCE($2, admin_reply), status = $3::varchar,
             resolved_at = CASE WHEN $3::varchar = 'resolved' THEN NOW() ELSE NULL END, resolved_by = $4
       WHERE id = $1 RETURNING *`,
      [req.params.id, reply || null, status, req.admin?.email || req.admin?.username || 'admin']
    );
    if (!r.rows.length) return res.status(404).json({ success: false, message: 'Request not found' });
    const s = r.rows[0];
    if (reply) {
      const bk = await db.query('SELECT booking_no, pooja_name FROM pooja_bookings WHERE id = $1', [s.booking_id]);
      sendPushNotification([s.user_id], `Reply about your ${bk.rows[0]?.pooja_name || 'pooja'} booking`, reply, {
        type: 'pooja_support', booking_id: String(s.booking_id),
      }).catch(() => {});
    }
    res.json({ success: true, data: s });
  } catch (e) { err500(res, 'admin reply pooja support', e); }
};
