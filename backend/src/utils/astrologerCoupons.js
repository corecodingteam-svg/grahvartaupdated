/**
 * Astrologer coupon codes.
 *
 * Every astrologer has a coupon code (users.referral_code, e.g. GVQR7GXV, created at registration
 * and editable by the admin). They share it with users in chats or anywhere else; users apply it to
 *  - pooja bookings (GrahVarta wallet), and
 *  - store orders at shops.grahvarta.com (the shop asks us to price the code; see storeCheck).
 *
 * One admin setting for all codes (app_settings 'astrologer_coupon'):
 *   percent % off, capped at max_discount ₹ (0 = no cap); commission_percent of what the user paid
 *   goes to the astrologer once the pooja is completed / the order is delivered.
 * A user can use a code any number of times; the platform pays for the discount.
 */
const crypto = require('crypto');
const db = require('../config/database');
const { CouponError, normalizeCode, round2 } = require('./coupons');

const DEFAULTS = { enabled: true, percent: 10, max_discount: 200, commission_percent: 5 };
const SHOP_BASE = (process.env.SHOP_BASE_URL || 'https://shops.grahvarta.com').replace(/\/+$/, '');

async function getSettings(q = db) {
  const r = await q.query("SELECT value FROM app_settings WHERE key = 'astrologer_coupon'");
  return { ...DEFAULTS, ...(r.rows[0]?.value || {}) };
}

async function saveSettings(next, by) {
  await db.query(
    `INSERT INTO app_settings (key, value, updated_by, updated_at) VALUES ('astrologer_coupon', $1, $2, NOW())
     ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_by = EXCLUDED.updated_by, updated_at = NOW()`,
    [next, by || 'admin']
  );
}

/** "10% off (up to ₹200)" */
function summary(s) {
  const cap = Number(s.max_discount) > 0 ? ` (up to ₹${Number(s.max_discount)})` : '';
  return `${Number(s.percent)}% off${cap}`;
}

/** The approved astrologer whose code this is, or null. */
async function findByCode(code, q = db) {
  const c = normalizeCode(code);
  if (!/^[A-Z0-9]{4,16}$/.test(c)) return null;
  const r = await q.query(
    `SELECT a.id AS astrologer_id, a.user_id, a.display_name, u.referral_code AS code
     FROM users u JOIN astrologers a ON a.user_id = u.id
     WHERE UPPER(u.referral_code) = $1 AND a.status = 'approved' AND COALESCE(a.is_banned, FALSE) = FALSE
     LIMIT 1`,
    [c]
  );
  return r.rows[0] || null;
}

/** True when `code` belongs to any astrologer (approved or not) — used to keep admin coupon codes distinct. */
async function isAstrologerCode(code, q = db) {
  const r = await q.query(
    'SELECT 1 FROM users u JOIN astrologers a ON a.user_id = u.id WHERE UPPER(u.referral_code) = $1 LIMIT 1',
    [normalizeCode(code)]
  );
  return r.rows.length > 0;
}

function discountFor(s, amount) {
  let off = (Number(amount) * Number(s.percent)) / 100;
  if (Number(s.max_discount) > 0) off = Math.min(off, Number(s.max_discount));
  return round2(Math.max(0, Math.min(off, Number(amount))));
}

/**
 * Prices an astrologer code for `amount`. Returns null when the code is not an astrologer's code
 * (the caller then treats it as unknown); throws CouponError when it is one but cannot be used.
 */
async function price({ code, userId, amount }, q = db) {
  const astro = await findByCode(code, q);
  if (!astro) return null;
  const s = await getSettings(q);
  if (!s.enabled || !(Number(s.percent) > 0)) throw new CouponError('This coupon code is not active right now', 'coupon_inactive');
  if (userId && String(userId) === String(astro.user_id)) throw new CouponError('You cannot use your own coupon code', 'coupon_own_code');
  const discount = discountFor(s, amount);
  return {
    astrologer: astro,
    settings: s,
    discount,
    summary: summary(s),
  };
}

/** Same shape as utils/coupons publicCoupon, so apps show it like any coupon. */
function publicCoupon(p, context) {
  return {
    id: null,
    code: p.astrologer.code,
    title: `${p.astrologer.display_name}'s coupon code`,
    description: 'Works on pooja bookings and store orders.',
    category: 'special',
    applies_to: context,
    discount_type: 'percent',
    discount_value: Number(p.settings.percent),
    max_discount: Number(p.settings.max_discount) > 0 ? Number(p.settings.max_discount) : null,
    min_amount: 0,
    astrologer_id: p.astrologer.astrologer_id,
    astrologer_name: p.astrologer.display_name,
    astrologer_code: true,
    summary: p.summary,
  };
}

/** Records a use inside the caller's transaction. `status` pending until the booking/order is done. */
async function recordUse(client, { astrologerId, userId, code, source, referenceId, referenceNo, orderAmount, discount, extStatus = null, settings }) {
  const s = settings || await getSettings(client);
  const paid = round2(Number(orderAmount) - Number(discount));
  const pct = Number(s.commission_percent) || 0;
  const commission = round2((paid * pct) / 100);
  const r = await client.query(
    `INSERT INTO astrologer_coupon_uses (astrologer_id, user_id, code, source, reference_id, reference_no, order_amount, discount,
                                         amount_paid, commission_percent, commission, ext_status)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12)
     ON CONFLICT (source, reference_id) DO NOTHING RETURNING *`,
    [astrologerId, userId || null, normalizeCode(code), source, String(referenceId), referenceNo || null,
     round2(orderAmount), round2(discount), paid, pct, commission, extStatus]
  );
  return r.rows[0] || null;
}

/** Pays the commission of a pending use (once). Returns the paid row or null. */
async function payUse(client, { source, referenceId, extStatus = null }) {
  const r = await client.query(
    `UPDATE astrologer_coupon_uses SET status = 'paid', paid_at = NOW(), updated_at = NOW(), ext_status = COALESCE($3, ext_status)
     WHERE source = $1 AND reference_id = $2 AND status = 'pending' RETURNING *`,
    [source, String(referenceId), extStatus]
  );
  const use = r.rows[0];
  if (!use) return null;
  if (use.astrologer_id && Number(use.commission) > 0) {
    await client.query('UPDATE astrologers SET wallet_balance = wallet_balance + $1 WHERE id = $2', [use.commission, use.astrologer_id]);
  }
  return use;
}

/** Cancels a pending use (booking cancelled / order cancelled or refused). */
async function cancelUse(client, { source, referenceId, extStatus = null }) {
  await client.query(
    `UPDATE astrologer_coupon_uses SET status = 'cancelled', updated_at = NOW(), ext_status = COALESCE($3, ext_status)
     WHERE source = $1 AND reference_id = $2 AND status = 'pending'`,
    [source, String(referenceId), extStatus]
  );
}

/** Tells the astrologer their commission was added (after commit). */
async function notifyPaid(use) {
  if (!use || !use.astrologer_id || !(Number(use.commission) > 0)) return;
  try {
    const a = await db.query('SELECT user_id FROM astrologers WHERE id = $1', [use.astrologer_id]);
    if (!a.rows.length) return;
    const what = use.source === 'pooja' ? 'pooja booking' : 'store order';
    const { sendPushNotification } = require('../controllers/liveController');
    await sendPushNotification([a.rows[0].user_id], 'Coupon code commission 🎉',
      `₹${Number(use.commission)} added to your earnings: a ${what} used your coupon code.`,
      { type: 'astrologer_coupon_commission', source: use.source });
  } catch (e) {
    console.warn('[astro-coupon] notify failed:', e.message);
  }
}

// ── Store orders (shops.grahvarta.com) ───────────────────────────────────────

const PAID_STATUSES = new Set(['DELIVERED', 'COMPLETED']);
const CANCELLED_STATUSES = new Set(['CANCELLED', 'REFUNDED', 'FAILED_DELIVERY', 'COD_REFUSED']);

/** Same check the shop uses for our single sign-on: the shared secret, compared in constant time. */
function isShopCaller(provided) {
  const expected = process.env.SHOP_SSO_SECRET || '';
  if (expected.length < 32 || !provided) return false;
  const d = (v) => crypto.createHash('sha256').update(String(v)).digest();
  return crypto.timingSafeEqual(d(provided), d(expected));
}

let syncing = false;
/**
 * Reads the shop's orders that used an astrologer code, records new ones and pays / cancels
 * commissions as orders are delivered or cancelled. Runs every 15 minutes and when the admin
 * opens the report. Safe to run repeatedly.
 */
async function syncStoreOrders() {
  const secret = process.env.SHOP_SSO_SECRET || '';
  if (secret.length < 32 || syncing) return { skipped: true };
  syncing = true;
  const stats = { seen: 0, recorded: 0, paid: 0, cancelled: 0 };
  try {
    const since = new Date(Date.now() - 120 * 24 * 3600 * 1000).toISOString();
    const r = await fetch(`${SHOP_BASE}/api/v1/internal/grahvarta/coupon-orders?since=${encodeURIComponent(since)}&limit=1000`, {
      headers: { 'X-SSO-Secret': secret },
      signal: AbortSignal.timeout(15000),
    });
    if (!r.ok) throw new Error(`shop answered ${r.status}`);
    const body = await r.json();
    const orders = Array.isArray(body) ? body : (body.data || []);
    const settings = await getSettings();
    for (const o of orders) {
      stats.seen++;
      const astro = await findAnyByCode(o.couponCode);
      if (!astro) continue;
      const paidUses = [];
      await withClient(async (client) => {
        let userId = null;
        if (o.grahvartaUserId) {
          const u = await client.query('SELECT id FROM users WHERE id::text = $1', [String(o.grahvartaUserId)]);
          userId = u.rows[0]?.id || null;
        }
        const ins = await recordUse(client, {
          astrologerId: astro.astrologer_id, userId, code: o.couponCode, source: 'store', referenceId: o.id,
          referenceNo: o.orderNumber, orderAmount: o.subtotal, discount: o.discount, extStatus: o.status, settings,
        });
        if (ins) stats.recorded++;
        if (PAID_STATUSES.has(o.status)) {
          const p = await payUse(client, { source: 'store', referenceId: o.id, extStatus: o.status });
          if (p) { stats.paid++; paidUses.push(p); }
        } else if (CANCELLED_STATUSES.has(o.status)) {
          await cancelUse(client, { source: 'store', referenceId: o.id, extStatus: o.status });
          stats.cancelled++;
        } else {
          await client.query(
            `UPDATE astrologer_coupon_uses SET ext_status = $3, updated_at = NOW() WHERE source = $1 AND reference_id = $2 AND ext_status IS DISTINCT FROM $3`,
            ['store', String(o.id), o.status]
          );
        }
      });
      paidUses.forEach(notifyPaid);
    }
    return stats;
  } catch (e) {
    console.warn('[astro-coupon] store sync failed:', e.message);
    return { ...stats, error: e.message };
  } finally {
    syncing = false;
  }
}

/** Any astrologer (even if no longer approved) — an order placed earlier still earns its commission. */
async function findAnyByCode(code) {
  const r = await db.query(
    `SELECT a.id AS astrologer_id, a.user_id, a.display_name FROM users u JOIN astrologers a ON a.user_id = u.id
     WHERE UPPER(u.referral_code) = $1 LIMIT 1`,
    [normalizeCode(code)]
  );
  return r.rows[0] || null;
}

const withClient = (fn) => require('./walletOps').tx(db, fn);

module.exports = {
  DEFAULTS, getSettings, saveSettings, summary, findByCode, isAstrologerCode, price, publicCoupon,
  recordUse, payUse, cancelUse, notifyPaid, isShopCaller, syncStoreOrders,
};
