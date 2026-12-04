const db = require('../config/database');
const coupons = require('../utils/coupons');
const astroCoupons = require('../utils/astrologerCoupons');
const { debit, refund, tx, bookingNo, InsufficientBalanceError } = require('../utils/walletOps');

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const TIME_RE = /^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d)?$/;
const STATUS_LABEL = { pending: 'received', confirmed: 'confirmed', completed: 'completed', cancelled: 'cancelled' };

function push(...args) {
  const { sendPushNotification } = require('./liveController');
  return sendPushNotification(...args).catch(() => {});
}

/**
 * When the user can join a pooja's video call: from 15 minutes before the set pooja time until the
 * booking's duration (set by the admin) plus 15 minutes of grace — 4 hours when no duration is set;
 * without a set time, all of the preferred day (India time). Needs an assigned astrologer and a
 * booking that is not cancelled / completed.
 */
const IST_MS = 5.5 * 3600e3;
function poojaJoinWindow(b) {
  let opens = null;
  let closes = null;
  if (b.scheduled_for) {
    const t = new Date(b.scheduled_for).getTime();
    opens = new Date(t - 15 * 60e3);
    const mins = parseInt(b.duration_minutes, 10);
    closes = new Date(t + (mins > 0 ? (mins + 15) * 60e3 : 4 * 3600e3));
  } else if (b.preferred_date) {
    const d = new Date(b.preferred_date);
    const ymd = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
    const startIst = new Date(`${ymd}T00:00:00Z`).getTime() - IST_MS; // midnight in India
    opens = new Date(startIst);
    closes = new Date(startIst + 24 * 3600e3);
  }
  const now = Date.now();
  const can_join = !!(b.astrologer_id && ['pending', 'confirmed'].includes(b.status) && opens && now >= opens.getTime() && now < closes.getTime());
  return { join_opens_at: opens, join_closes_at: closes, can_join };
}
exports.poojaJoinWindow = poojaJoinWindow;

/** "Approx 2.5 hours" / "90 min" → minutes (to pre-fill the admin's duration), else null. */
function minutesFromText(t) {
  const s = String(t || '').toLowerCase();
  const h = /([\d.]+)\s*(hours?|hrs?)/.exec(s);
  if (h) return Math.round(parseFloat(h[1]) * 60);
  const m = /(\d+)\s*(minutes?|mins?)/.exec(s);
  return m ? parseInt(m[1], 10) : null;
}

const lines = (t) => (t ? String(t).split('\n').map(s => s.trim()).filter(Boolean) : []);
const publicPooja = (p) => ({ ...p, price: parseFloat(p.price), benefits: lines(p.benefits), includes: lines(p.includes) });

// ── User ─────────────────────────────────────────────────────────────────────

exports.list = async (req, res) => {
  try {
    const { category } = req.query;
    const params = [];
    let where = 'WHERE is_active';
    if (category) { params.push(category); where += ` AND category = $1`; }
    const r = await db.query(`SELECT * FROM poojas ${where} ORDER BY sort_order, name`, params);
    const cats = await db.query(`SELECT DISTINCT category FROM poojas WHERE is_active AND category IS NOT NULL ORDER BY category`);
    res.json({ success: true, data: r.rows.map(publicPooja), categories: cats.rows.map(c => c.category) });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.get = async (req, res) => {
  try {
    const key = req.params.idOrSlug;
    const r = await db.query(`SELECT * FROM poojas WHERE is_active AND (slug = $1 OR id::text = $1)`, [key]);
    if (!r.rows.length) return res.status(404).json({ success: false, message: 'Pooja not found' });
    res.json({ success: true, data: publicPooja(r.rows[0]) });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

/**
 * An astrologer's coupon code for a pooja, or null when the code is not one.
 * A normal coupon with the same code always wins (admin coupon codes are kept distinct anyway).
 */
async function astroCouponFor(code, userId, price) {
  const normal = await db.query('SELECT 1 FROM coupons WHERE UPPER(code) = $1', [coupons.normalizeCode(code)]);
  if (normal.rows.length) return null;
  return astroCoupons.price({ code, userId, amount: price });
}
exports.astroCouponFor = astroCouponFor;

/** POST /api/poojas/:id/book — devotee details + optional coupon, paid from the wallet. */
exports.book = async (req, res) => {
  try {
    const b = req.body || {};
    const pr = await db.query('SELECT * FROM poojas WHERE id = $1 AND is_active', [req.params.id]);
    const pooja = pr.rows[0];
    if (!pooja) return res.status(404).json({ success: false, message: 'Pooja not found' });

    const devotee = String(b.devotee_name || '').trim().slice(0, 120);
    if (!devotee) return res.status(400).json({ success: false, message: 'Please enter the devotee name' });
    if (b.date_of_birth && !DATE_RE.test(b.date_of_birth)) return res.status(400).json({ success: false, message: 'Invalid date of birth' });
    if (b.birth_time && !TIME_RE.test(b.birth_time)) return res.status(400).json({ success: false, message: 'Invalid birth time' });
    if (b.preferred_date) {
      if (!DATE_RE.test(b.preferred_date)) return res.status(400).json({ success: false, message: 'Invalid preferred date' });
      const today = new Date(new Date().toLocaleDateString('en-CA', { timeZone: 'Asia/Kolkata' }));
      if (new Date(b.preferred_date) < today) return res.status(400).json({ success: false, message: 'Preferred date cannot be in the past' });
    }
    const phone = b.phone ? String(b.phone).replace(/[^\d+]/g, '').slice(0, 15) : null;
    if (phone && phone.replace(/\D/g, '').length < 10) return res.status(400).json({ success: false, message: 'Enter a valid phone number' });

    const price = parseFloat(pooja.price);
    let coupon = null;
    let astroCode = null; // an astrologer's coupon code (not a coupons row)
    let discount = 0;
    if (b.coupon_code) {
      try {
        astroCode = await astroCouponFor(b.coupon_code, req.user.id, price);
        if (astroCode) {
          discount = astroCode.discount;
        } else {
          const v = await coupons.validateCoupon({ code: b.coupon_code, userId: req.user.id, context: 'pooja', amount: price });
          coupon = v.coupon;
          discount = v.benefit.discount;
        }
      } catch (e) {
        if (e instanceof coupons.CouponError) return res.status(400).json({ success: false, code: e.code, message: e.message });
        throw e;
      }
    }
    const payable = coupons.round2(price - discount);

    const booking = await tx(db, async (client) => {
      const no = bookingNo('PJ');
      const ins = await client.query(
        `INSERT INTO pooja_bookings (booking_no, user_id, pooja_id, pooja_name, price, coupon_id, discount, amount_paid,
                                     devotee_name, gotra, date_of_birth, birth_time, birth_place, family_members, sankalp,
                                     preferred_date, phone, address)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18) RETURNING *`,
        [no, req.user.id, pooja.id, pooja.name, price, coupon?.id || null, discount, payable,
         devotee, b.gotra ? String(b.gotra).slice(0, 80) : null, b.date_of_birth || null, b.birth_time || null,
         b.birth_place ? String(b.birth_place).slice(0, 200) : null, b.family_members ? String(b.family_members).slice(0, 1000) : null,
         b.sankalp ? String(b.sankalp).slice(0, 1000) : null, b.preferred_date || null, phone,
         b.address ? String(b.address).slice(0, 500) : null]
      );
      const bk = ins.rows[0];
      await debit(client, { userId: req.user.id, amount: payable, referenceType: 'pooja_booking', referenceId: bk.id, description: `Pooja booking ${no}: ${pooja.name}` });
      if (coupon) await coupons.redeem(client, { couponId: coupon.id, userId: req.user.id, context: 'pooja', referenceId: bk.id, discountAmount: discount });
      if (astroCode) {
        await client.query('UPDATE pooja_bookings SET coupon_code = $2 WHERE id = $1', [bk.id, astroCode.astrologer.code]);
        await astroCoupons.recordUse(client, {
          astrologerId: astroCode.astrologer.astrologer_id, userId: req.user.id, code: astroCode.astrologer.code, source: 'pooja',
          referenceId: bk.id, referenceNo: no, orderAmount: price, discount, extStatus: 'pending', settings: astroCode.settings,
        });
      } else if (coupon) {
        await client.query('UPDATE pooja_bookings SET coupon_code = $2 WHERE id = $1', [bk.id, coupon.code]);
      }
      return bk;
    });
    push([req.user.id], 'Pooja booked 🙏', `Your ${pooja.name} booking ${booking.booking_no} is received. We will confirm the date soon.`, { type: 'pooja_booking', booking_id: booking.id });
    res.status(201).json({ success: true, data: booking });
  } catch (err) {
    if (err instanceof InsufficientBalanceError) {
      return res.status(402).json({ success: false, code: 'insufficient_balance', message: `Insufficient wallet balance. You need ₹${err.required}.`, required: err.required, balance: err.balance });
    }
    if (err instanceof coupons.CouponError) return res.status(400).json({ success: false, code: err.code, message: err.message });
    console.error('book pooja:', err);
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.myBookings = async (req, res) => {
  try {
    const r = await db.query(
      `SELECT b.*, p.image_url, p.slug, a.display_name AS astrologer_name, a.avatar_url AS astrologer_avatar
       FROM pooja_bookings b LEFT JOIN poojas p ON p.id = b.pooja_id LEFT JOIN astrologers a ON a.id = b.astrologer_id
       WHERE b.user_id = $1 ORDER BY b.created_at DESC LIMIT 100`,
      [req.user.id]
    );
    res.json({ success: true, data: r.rows.map(b => ({ ...b, ...poojaJoinWindow(b) })) });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

/** Users can cancel while the booking is still pending (full refund). */
exports.cancelMine = async (req, res) => {
  try {
    const done = await tx(db, async (client) => {
      const r = await client.query(
        `UPDATE pooja_bookings SET status = 'cancelled', cancelled_by = 'user', updated_at = NOW()
         WHERE id = $1 AND user_id = $2 AND status = 'pending' RETURNING *`,
        [req.params.id, req.user.id]
      );
      if (!r.rows.length) return null;
      const b = r.rows[0];
      await refund(client, { userId: b.user_id, amount: b.amount_paid, referenceType: 'pooja_booking', referenceId: b.id, description: `Refund: pooja booking ${b.booking_no}` });
      await client.query('UPDATE pooja_bookings SET refunded_amount = amount_paid WHERE id = $1', [b.id]);
      await coupons.release(client, { couponId: b.coupon_id, userId: b.user_id });
      await astroCoupons.cancelUse(client, { source: 'pooja', referenceId: b.id, extStatus: 'cancelled' });
      return b;
    });
    if (!done) return res.status(409).json({ success: false, message: 'Only bookings that are not yet confirmed can be cancelled. Please contact support.' });
    res.json({ success: true, message: `Booking cancelled. ₹${parseFloat(done.amount_paid)} refunded to your wallet.` });
  } catch (err) {
    console.error('cancel pooja:', err);
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

// ── Admin ────────────────────────────────────────────────────────────────────

const slugify = (s) => String(s).toLowerCase().normalize('NFKD').replace(/[^\w\s-]/g, '').trim().replace(/[\s_]+/g, '-').replace(/-+/g, '-').slice(0, 150);

function poojaBody(b, partial) {
  const v = {};
  const has = (k) => b[k] !== undefined;
  if (!partial || has('name')) { v.name = String(b.name || '').trim(); if (!v.name || v.name.length > 150) return [null, 'Name is required']; }
  if (has('slug') || !partial) { v.slug = slugify(b.slug || v.name || ''); if (!v.slug) return [null, 'Slug is required']; }
  if (!partial || has('price')) { v.price = Number(b.price); if (!Number.isFinite(v.price) || v.price < 0 || v.price > 1000000) return [null, 'Enter a valid price']; }
  for (const k of ['category', 'short_description', 'description', 'benefits', 'includes', 'image_url', 'duration', 'temple']) {
    if (has(k)) v[k] = b[k] === '' || b[k] == null ? null : String(b[k]);
  }
  if (v.image_url && !/^https?:\/\//i.test(v.image_url)) return [null, 'Image must be an http(s) URL'];
  if (has('is_active')) v.is_active = !!b.is_active;
  if (has('sort_order')) v.sort_order = parseInt(b.sort_order, 10) || 0;
  return [v, null];
}

exports.adminList = async (_req, res) => {
  try {
    const r = await db.query(
      `SELECT p.*, (SELECT COUNT(*)::int FROM pooja_bookings b WHERE b.pooja_id = p.id) AS bookings
       FROM poojas p ORDER BY p.sort_order, p.name`
    );
    res.json({ success: true, data: r.rows });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.adminCreate = async (req, res) => {
  const [v, e] = poojaBody(req.body || {}, false);
  if (e) return res.status(400).json({ success: false, message: e });
  try {
    const cols = Object.keys(v);
    const r = await db.query(`INSERT INTO poojas (${cols.join(',')}) VALUES (${cols.map((_, i) => `$${i + 1}`).join(',')}) RETURNING *`, cols.map(k => v[k]));
    res.status(201).json({ success: true, data: r.rows[0] });
  } catch (err) {
    if (err.code === '23505') return res.status(409).json({ success: false, message: 'A pooja with this slug already exists' });
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.adminUpdate = async (req, res) => {
  const [v, e] = poojaBody(req.body || {}, true);
  if (e) return res.status(400).json({ success: false, message: e });
  const cols = Object.keys(v);
  if (!cols.length) return res.status(400).json({ success: false, message: 'Nothing to update' });
  try {
    const r = await db.query(`UPDATE poojas SET ${cols.map((k, i) => `${k} = $${i + 1}`).join(', ')}, updated_at = NOW() WHERE id = $${cols.length + 1} RETURNING *`, [...cols.map(k => v[k]), req.params.id]);
    if (!r.rows.length) return res.status(404).json({ success: false, message: 'Pooja not found' });
    res.json({ success: true, data: r.rows[0] });
  } catch (err) {
    if (err.code === '23505') return res.status(409).json({ success: false, message: 'A pooja with this slug already exists' });
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.adminDelete = async (req, res) => {
  try {
    const used = await db.query('SELECT 1 FROM pooja_bookings WHERE pooja_id = $1 LIMIT 1', [req.params.id]);
    if (used.rows.length) {
      await db.query('UPDATE poojas SET is_active = FALSE, updated_at = NOW() WHERE id = $1', [req.params.id]);
      return res.json({ success: true, deactivated: true, message: 'This pooja has bookings, so it was hidden instead of deleted' });
    }
    const r = await db.query('DELETE FROM poojas WHERE id = $1 RETURNING id', [req.params.id]);
    if (!r.rows.length) return res.status(404).json({ success: false, message: 'Pooja not found' });
    res.json({ success: true });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.adminListBookings = async (req, res) => {
  try {
    const { status, q, pooja_id, page = 1, limit = 50 } = req.query;
    const where = [];
    const params = [];
    if (status) { params.push(status); where.push(`b.status = $${params.length}`); }
    if (pooja_id) { params.push(pooja_id); where.push(`b.pooja_id = $${params.length}`); }
    if (q) { params.push(`%${q}%`); where.push(`(b.booking_no ILIKE $${params.length} OR b.devotee_name ILIKE $${params.length} OR u.name ILIKE $${params.length} OR u.email ILIKE $${params.length} OR b.phone ILIKE $${params.length})`); }
    const w = where.length ? `WHERE ${where.join(' AND ')}` : '';
    const lim = Math.min(parseInt(limit, 10) || 50, 200);
    const off = (Math.max(parseInt(page, 10) || 1, 1) - 1) * lim;
    const [rows, count, stats] = await Promise.all([
      db.query(`SELECT b.*, u.name AS user_name, u.email AS user_email, u.phone AS user_phone, a.display_name AS astrologer_name, p.duration AS catalog_duration,
                       (SELECT COUNT(*)::int FROM pooja_support_requests sr WHERE sr.booking_id = b.id AND sr.status = 'open') AS open_support,
                       (SELECT rating FROM pooja_feedback f WHERE f.booking_id = b.id) AS feedback_rating
                FROM pooja_bookings b JOIN users u ON u.id = b.user_id LEFT JOIN astrologers a ON a.id = b.astrologer_id LEFT JOIN poojas p ON p.id = b.pooja_id ${w}
                ORDER BY b.created_at DESC LIMIT ${lim} OFFSET ${off}`, params),
      db.query(`SELECT COUNT(*) FROM pooja_bookings b JOIN users u ON u.id = b.user_id ${w}`, params),
      db.query(`SELECT status, COUNT(*)::int AS n FROM pooja_bookings GROUP BY status`),
    ]);
    const data = rows.rows.map(r => ({ ...r, catalog_duration_minutes: minutesFromText(r.catalog_duration) }));
    res.json({ success: true, data, total: parseInt(count.rows[0].count, 10), stats: Object.fromEntries(stats.rows.map(r => [r.status, r.n])) });
  } catch (err) {
    console.error('admin pooja bookings:', err);
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

/** PATCH /api/admin/pooja-bookings/:id {status?, scheduled_for?, admin_notes?, astrologer_id? (null unassigns)} — cancel refunds. */
exports.adminUpdateBooking = async (req, res) => {
  try {
    const b = req.body || {};
    if (b.status && !['pending', 'confirmed', 'completed', 'cancelled'].includes(b.status)) return res.status(400).json({ success: false, message: 'Unknown status' });
    if (b.video_url && !/^https?:\/\//i.test(b.video_url)) return res.status(400).json({ success: false, message: 'Video link must be an http(s) URL' });
    if (b.duration_minutes != null && b.duration_minutes !== '') {
      const d = parseInt(b.duration_minutes, 10);
      if (!(d >= 5 && d <= 600)) return res.status(400).json({ success: false, message: 'Duration must be 5 minutes to 10 hours' });
    }
    let astro = null;
    if (b.astrologer_id) {
      const a = await db.query(`SELECT id, user_id, display_name FROM astrologers WHERE id = $1 AND status = 'approved' AND COALESCE(is_banned, FALSE) = FALSE`, [b.astrologer_id]);
      astro = a.rows[0];
      if (!astro) return res.status(400).json({ success: false, message: 'Choose an approved astrologer' });
    }
    const result = await tx(db, async (client) => {
      const cur = await client.query('SELECT * FROM pooja_bookings WHERE id = $1 FOR UPDATE', [req.params.id]);
      const bk = cur.rows[0];
      if (!bk) return { status: 404, message: 'Booking not found' };
      if (bk.status === 'cancelled' && b.status && b.status !== 'cancelled') return { status: 409, message: 'A cancelled booking cannot be reopened' };
      const sets = [];
      const params = [];
      const set = (col, val) => { params.push(val); sets.push(`${col} = $${params.length}`); };
      if (b.status) set('status', b.status);
      if (b.scheduled_for !== undefined) set('scheduled_for', b.scheduled_for ? new Date(b.scheduled_for) : null);
      if (b.admin_notes !== undefined) set('admin_notes', b.admin_notes ? String(b.admin_notes).slice(0, 2000) : null);
      if (b.video_url !== undefined) set('video_url', b.video_url || null);
      if (b.duration_minutes !== undefined) set('duration_minutes', b.duration_minutes === null || b.duration_minutes === '' ? null : parseInt(b.duration_minutes, 10));
      if (b.astrologer_id !== undefined && (b.astrologer_id || null) !== (bk.astrologer_id || null)) {
        set('astrologer_id', b.astrologer_id || null);
        set('assigned_at', b.astrologer_id ? new Date() : null);
      }
      if (!sets.length) return { status: 400, message: 'Nothing to update' };
      if (b.status === 'cancelled' && bk.status !== 'cancelled') {
        set('cancelled_by', 'admin');
        const amt = parseFloat(bk.amount_paid);
        if (amt > 0 && b.refund !== false) {
          await refund(client, { userId: bk.user_id, amount: amt, referenceType: 'pooja_booking', referenceId: bk.id, description: `Refund: pooja booking ${bk.booking_no}` });
          set('refunded_amount', amt);
        }
        await coupons.release(client, { couponId: bk.coupon_id, userId: bk.user_id });
        await astroCoupons.cancelUse(client, { source: 'pooja', referenceId: bk.id, extStatus: 'cancelled' });
      }
      // Astrologer coupon code: the commission is earned when the pooja is completed
      let paidUse = null;
      if (b.status === 'completed' && bk.status !== 'completed') {
        paidUse = await astroCoupons.payUse(client, { source: 'pooja', referenceId: bk.id, extStatus: 'completed' });
      }
      params.push(bk.id);
      const r = await client.query(`UPDATE pooja_bookings SET ${sets.join(', ')}, updated_at = NOW() WHERE id = $${params.length} RETURNING *`, params);
      return { status: 200, before: bk, after: r.rows[0], paidUse };
    });
    if (result.status !== 200) return res.status(result.status).json({ success: false, message: result.message });
    if (result.paidUse) astroCoupons.notifyPaid(result.paidUse);
    const { before, after } = result;
    // Newly assigned astrologer: tell them (and the user, if nothing else changed)
    if (astro && astro.id !== before.astrologer_id) {
      const when = after.scheduled_for ? new Date(after.scheduled_for).toLocaleString('en-IN', { day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit', timeZone: 'Asia/Kolkata' }) : null;
      push([astro.user_id], 'Pooja assigned to you 🪔', `${after.pooja_name} for ${after.devotee_name}${when ? ` on ${when}` : ''}. See it in your bookings.`, { type: 'pooja_booking', booking_id: after.id });
      if (after.status === before.status) push([after.user_id], 'Pooja booking update 🙏', `${astro.display_name} will perform your ${after.pooja_name} (${after.booking_no}).`, { type: 'pooja_booking', booking_id: after.id });
    }
    if (after.status !== before.status) {
      let msg = `Your ${after.pooja_name} booking ${after.booking_no} is ${STATUS_LABEL[after.status]}.`;
      if (after.status === 'confirmed' && after.scheduled_for) msg += ` Date: ${new Date(after.scheduled_for).toLocaleString('en-IN', { day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit', timeZone: 'Asia/Kolkata' })}.`;
      if (after.status === 'cancelled' && parseFloat(after.refunded_amount) > 0) msg += ` ₹${parseFloat(after.refunded_amount)} refunded to your wallet.`;
      push([after.user_id], 'Pooja booking update 🙏', msg, { type: 'pooja_booking', booking_id: after.id });
    } else if (b.video_url && b.video_url !== before.video_url) {
      push([after.user_id], 'Pooja video available 🙏', `The video of your ${after.pooja_name} is ready. Open My Pooja Bookings to watch it.`, { type: 'pooja_booking', booking_id: after.id });
    }
    res.json({ success: true, data: after });
  } catch (err) {
    console.error('admin update pooja booking:', err);
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

/** GET /api/poojas/bookings/assigned?scope=upcoming|past — pooja bookings assigned to the signed-in astrologer. */
exports.assignedToMe = async (req, res) => {
  try {
    const a = await db.query('SELECT id FROM astrologers WHERE user_id = $1', [req.user.id]);
    if (!a.rows.length) return res.status(403).json({ success: false, message: 'Astrologers only' });
    const past = req.query.scope === 'past';
    const r = await db.query(
      `SELECT b.id, b.booking_no, b.pooja_name, b.status, b.devotee_name, b.gotra, b.date_of_birth, b.birth_time, b.birth_place,
              b.family_members, b.sankalp, b.preferred_date, b.scheduled_for, b.duration_minutes, b.admin_notes, b.phone, b.created_at, b.assigned_at,
              p.image_url, u.name AS user_name
       FROM pooja_bookings b LEFT JOIN poojas p ON p.id = b.pooja_id JOIN users u ON u.id = b.user_id
       WHERE b.astrologer_id = $1 AND b.status ${past ? "IN ('completed', 'cancelled')" : "IN ('pending', 'confirmed')"}
       ORDER BY COALESCE(b.scheduled_for, b.preferred_date::timestamptz, b.created_at) ${past ? 'DESC' : 'ASC'} LIMIT 100`,
      [a.rows[0].id]
    );
    res.json({ success: true, data: r.rows });
  } catch (err) {
    console.error('assigned poojas:', err);
    res.status(500).json({ success: false, message: 'Server error' });
  }
};
