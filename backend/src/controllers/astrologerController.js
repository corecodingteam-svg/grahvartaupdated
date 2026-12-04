const db = require('../config/database');
const { recordEnd } = require('../utils/consultationEnd');
const { ensureReferralCode } = require('../utils/referralCode');

exports.listAstrologers = async (req, res) => {
  try {
    const { specialization, language, type, sort = 'rating', online_only, page = 1, limit = 20 } = req.query;
    const offset = (page - 1) * limit;

    // Only approved, not-banned astrologers are listed, and the filters are ANDed
    // onto that. (The old `is_banned = FALSE OR is_banned IS NULL AND ...` let the
    // OR swallow every filter.) The total uses the same WHERE so it matches the list.
    const where = [`a.status = 'approved'`, `COALESCE(a.is_banned, FALSE) = FALSE`];
    const params = [];
    if (online_only === 'true') where.push('a.is_online = TRUE');
    if (specialization) { params.push(specialization); where.push(`$${params.length} = ANY(a.specializations)`); }
    if (language) { params.push(language); where.push(`$${params.length} = ANY(a.languages)`); }
    const whereSql = `WHERE ${where.join(' AND ')}`;

    const sortMap = { rating: 'a.rating DESC', experience: 'a.experience_years DESC', price_low: 'a.per_minute_rate_chat ASC', price_high: 'a.per_minute_rate_chat DESC', popular: 'a.total_consultations DESC' };
    const query = `
      SELECT a.*,
             u.name, u.email,
             (SELECT COUNT(*) FROM astrologer_reviews ar WHERE ar.astrologer_id = a.id) AS review_count_live
      FROM astrologers a
      JOIN users u ON a.user_id = u.id
      ${whereSql}
      ORDER BY ${sortMap[sort] || 'a.rating DESC'}, a.id
      LIMIT $${params.length + 1} OFFSET $${params.length + 2}`;

    const [result, countResult] = await Promise.all([
      db.query(query, [...params, limit, offset]),
      db.query(`SELECT COUNT(*) FROM astrologers a JOIN users u ON a.user_id = u.id ${whereSql}`, params),
    ]);
    res.json({ success: true, data: result.rows, total: parseInt(countResult.rows[0].count), page: parseInt(page), limit: parseInt(limit) });
  } catch (err) {
    console.error(err);
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.getAstrologer = async (req, res) => {
  try {
    const result = await db.query(`
      SELECT a.*, u.name, u.email, u.sun_sign, u.avatar_url, u.referral_code,
             COALESCE(json_agg(DISTINCT ar.*) FILTER (WHERE ar.id IS NOT NULL), '[]') AS reviews
      FROM astrologers a
      JOIN users u ON a.user_id = u.id
      LEFT JOIN astrologer_reviews ar ON ar.astrologer_id = a.id
      WHERE a.id = $1
      GROUP BY a.id, u.name, u.email, u.sun_sign, u.avatar_url, u.referral_code
    `, [req.params.id]);

    if (!result.rows.length) return res.status(404).json({ success: false, message: 'Astrologer not found' });
    res.json({ success: true, data: result.rows[0] });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.getAstrologerReviews = async (req, res) => {
  try {
    const result = await db.query(`
      SELECT ar.*, u.name as user_name, u.sun_sign
      FROM astrologer_reviews ar
      JOIN users u ON ar.user_id = u.id
      WHERE ar.astrologer_id = $1
      ORDER BY ar.created_at DESC LIMIT 50
    `, [req.params.id]);
    res.json({ success: true, data: result.rows });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.submitReview = async (req, res) => {
  try {
    const { review_text, consultation_id, is_anonymous } = req.body;
    const rating = Number(req.body.rating);
    if (!Number.isInteger(rating) || rating < 1 || rating > 5) {
      return res.status(400).json({ success: false, message: 'Rating must be a whole number from 1 to 5' });
    }
    if (review_text != null && String(review_text).length > 2000) {
      return res.status(400).json({ success: false, message: 'Review is too long (max 2000 characters)' });
    }
    // Only someone who actually consulted this astrologer can review that session
    if (!consultation_id) return res.status(400).json({ success: false, message: 'consultation_id is required' });
    const own = await db.query(
      `SELECT 1 FROM consultations WHERE id = $1 AND user_id = $2 AND astrologer_id = $3 AND status = 'completed'`,
      [consultation_id, req.user.id, req.params.id]
    ).catch(() => ({ rows: [] }));
    if (!own.rows.length) {
      return res.status(403).json({ success: false, message: 'You can only review a completed consultation with this astrologer' });
    }

    await db.query(`
      INSERT INTO astrologer_reviews (astrologer_id, user_id, consultation_id, rating, review_text, is_anonymous)
      VALUES ($1, $2, $3, $4, $5, $6)
      ON CONFLICT (astrologer_id, user_id, consultation_id) DO UPDATE
      SET rating = $4, review_text = $5
    `, [req.params.id, req.user.id, consultation_id, rating, review_text, is_anonymous || false]);

    // Update astrologer aggregate rating
    await db.query(`
      UPDATE astrologers SET
        rating = (SELECT AVG(rating) FROM astrologer_reviews WHERE astrologer_id = $1),
        review_count = (SELECT COUNT(*) FROM astrologer_reviews WHERE astrologer_id = $1)
      WHERE id = $1
    `, [req.params.id]);

    res.json({ success: true, message: 'Review submitted' });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.getConsultationHistory = async (req, res) => {
  try {
    const astroResult = await db.query('SELECT id FROM astrologers WHERE user_id = $1', [req.user.id]);
    if (!astroResult.rows.length) return res.status(403).json({ success: false, message: 'Not an astrologer' });
    const result = await db.query(
      `SELECT c.*, u.name as user_name FROM consultations c
       JOIN users u ON c.user_id = u.id
       WHERE c.astrologer_id = $1
       ORDER BY c.created_at DESC LIMIT 50`,
      [astroResult.rows[0].id]
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.getConsultationMessages = async (req, res) => {
  try {
    // Ownership check — without this, any authenticated user could read any
    // consultation's messages by ID (this endpoint has no other access
    // control). A caller must be either the consultation's user or the
    // astrologer it belongs to.
    const consultation = await db.query(
      `SELECT c.user_id, a.user_id AS astrologer_user_id
       FROM consultations c
       JOIN astrologers a ON a.id = c.astrologer_id
       WHERE c.id = $1`,
      [req.params.id]
    );

    if (!consultation.rows.length) {
      return res.status(404).json({ success: false, message: 'Consultation not found' });
    }

    const { user_id, astrologer_user_id } = consultation.rows[0];
    if (req.user.id !== user_id && req.user.id !== astrologer_user_id) {
      return res.status(403).json({ success: false, message: 'Not authorized to view this consultation' });
    }

    const result = await db.query(
      `SELECT * FROM consultation_messages WHERE consultation_id = $1 ORDER BY created_at ASC`,
      [req.params.id]
    );
    res.json({ success: true, data: result.rows });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

// Per-minute rates: positive rupees, capped to catch typos (e.g. 100000)
const MAX_RATE = 10000;
const badRate = (v) => v !== undefined && v !== null && v !== '' && !(Number.isFinite(Number(v)) && Number(v) > 0 && Number(v) <= MAX_RATE);

exports.registerAsAstrologer = async (req, res) => {
  try {
    const { display_name, bio, experience_years, languages, specializations, expertise_areas,
            per_minute_rate_chat, per_minute_rate_call, per_minute_rate_video } = req.body;

    const existing = await db.query('SELECT id FROM astrologers WHERE user_id = $1', [req.user.id]);
    if (existing.rows.length) return res.status(409).json({ success: false, message: 'Already registered as astrologer' });

    // Same rules as the app's setup form
    const bad = (message) => res.status(400).json({ success: false, message });
    if (!display_name || String(display_name).trim().length < 2) return bad('Display name is required');
    if (!bio || !String(bio).trim()) return bad('Bio is required');
    if (!Array.isArray(languages) || !languages.length) return bad('Please select at least one language');
    if (experience_years != null && experience_years !== '') {
      const y = Number(experience_years);
      if (!Number.isInteger(y) || y < 0 || y > 80) return bad('Experience must be between 0 and 80 years');
    }
    if ([per_minute_rate_chat, per_minute_rate_call, per_minute_rate_video].some(badRate)) {
      return bad(`Rates must be numbers between ₹1 and ₹${MAX_RATE} per minute`);
    }

    const result = await db.query(`
      INSERT INTO astrologers (user_id, display_name, bio, experience_years, languages, specializations,
        expertise_areas, per_minute_rate_chat, per_minute_rate_call, per_minute_rate_video)
      VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10) RETURNING *
    `, [req.user.id, display_name, bio, experience_years, languages, specializations, expertise_areas,
        per_minute_rate_chat || 10, per_minute_rate_call || 15, per_minute_rate_video || 20]);

    // Mark user role as astrologer so login enforcement works
    await db.query(`UPDATE users SET role = 'astrologer' WHERE id = $1`, [req.user.id]);
    // Refer & Earn code from day one (non-fatal: it is also created on first use)
    await ensureReferralCode(req.user.id).catch(e => console.error('Referral code (non-fatal):', e.message));

    res.status(201).json({ success: true, data: result.rows[0] });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

// PATCH /astrologers/availability
// Body (all optional): { is_available, is_chat_available, is_call_available, is_video_available }
//  - is_available is the master Online/Offline switch
//  - the per-channel flags decide which of chat / voice call / video call users can start
exports.updateAvailability = async (req, res) => {
  try {
    const astro = await db.query(
      `SELECT a.id, a.status, a.is_banned, u.hold_until FROM astrologers a JOIN users u ON u.id = a.user_id WHERE a.user_id = $1`,
      [req.user.id]
    );
    if (!astro.rows.length) return res.status(403).json({ success: false, message: 'Not an astrologer' });
    const a = astro.rows[0];
    if (a.status !== 'approved') {
      return res.status(403).json({ success: false, message: 'Your account is pending approval' });
    }
    const onHold = a.hold_until && new Date(a.hold_until).getTime() > Date.now();
    if (req.body.is_available === true && (a.is_banned || onHold)) {
      return res.status(403).json({
        success: false,
        code: onHold ? 'ACCOUNT_ON_HOLD' : 'ACCOUNT_BANNED',
        message: onHold ? 'Your account is on hold. You cannot go online until the hold ends.' : 'Your account has been banned.',
      });
    }

    const sets = [];
    const params = [];
    for (const k of ['is_available', 'is_chat_available', 'is_call_available', 'is_video_available']) {
      if (typeof req.body[k] === 'boolean') { params.push(req.body[k]); sets.push(`${k} = $${params.length}`); }
    }
    if (!sets.length) return res.status(400).json({ success: false, message: 'Nothing to update' });

    // Online = the master switch is on AND the astrologer app is actually connected
    const connected = req.io?.isAstrologerConnected ? req.io.isAstrologerConnected(a.id) : true;
    params.push(connected);
    sets.push(`is_online = (COALESCE(${typeof req.body.is_available === 'boolean' ? '$1' : 'is_available'}, FALSE) AND $${params.length})`);
    params.push(a.id);
    const updated = await db.query(
      `UPDATE astrologers SET ${sets.join(', ')} WHERE id = $${params.length}
       RETURNING id, is_online, is_available, is_chat_available, is_call_available, is_video_available`,
      params
    );
    if (req.io?.broadcastAstrologerStatus) await req.io.broadcastAstrologerStatus(a.id);
    res.json({ success: true, message: 'Availability updated', data: updated.rows[0] });
  } catch (err) {
    console.error('updateAvailability error:', err);
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

// ─── Blocking users ───────────────────────────────────────────────────────────

async function myAstrologerId(userId) {
  const r = await db.query('SELECT id FROM astrologers WHERE user_id = $1', [userId]);
  return r.rows[0]?.id || null;
}

// GET /astrologers/me/blocked-users
exports.listBlockedUsers = async (req, res) => {
  try {
    const astroId = await myAstrologerId(req.user.id);
    if (!astroId) return res.status(403).json({ success: false, message: 'Not an astrologer' });
    const r = await db.query(
      `SELECT b.user_id, b.reason, b.created_at, u.name AS user_name, u.avatar_url AS user_avatar
       FROM astrologer_blocked_users b JOIN users u ON u.id = b.user_id
       WHERE b.astrologer_id = $1 ORDER BY b.created_at DESC`,
      [astroId]
    );
    res.json({ success: true, data: r.rows });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

// POST /astrologers/me/blocked-users/:userId  { reason? }
exports.blockUser = async (req, res) => {
  try {
    const astroId = await myAstrologerId(req.user.id);
    if (!astroId) return res.status(403).json({ success: false, message: 'Not an astrologer' });
    const { userId } = req.params;
    if (userId === req.user.id) return res.status(400).json({ success: false, message: 'You cannot block yourself' });
    const u = await db.query('SELECT id FROM users WHERE id = $1', [userId]);
    if (!u.rows.length) return res.status(404).json({ success: false, message: 'User not found' });

    await db.query(
      `INSERT INTO astrologer_blocked_users (astrologer_id, user_id, reason) VALUES ($1, $2, $3)
       ON CONFLICT (astrologer_id, user_id) DO UPDATE SET reason = EXCLUDED.reason`,
      [astroId, userId, (req.body?.reason || '').trim() || null]
    );

    // Drop any waiting request from this user and end a session in progress
    const open = await db.query(
      `SELECT id, status FROM consultations WHERE astrologer_id = $1 AND user_id = $2 AND status IN ('queued', 'active')`,
      [astroId, userId]
    );
    for (const c of open.rows) {
      if (c.status === 'queued') {
        await db.query(`UPDATE consultations SET status = 'cancelled', ended_at = NOW() WHERE id = $1`, [c.id]);
        await recordEnd(c.id, 'blocked', 'astrologer');
        await db.query(`UPDATE consultation_queue SET status = 'cancelled' WHERE consultation_id = $1`, [c.id]);
        await db.query('UPDATE astrologers SET queue_count = GREATEST(queue_count - 1, 0) WHERE id = $1', [astroId]);
        req.io?.to(`consultation:${c.id}`).emit('consultation_rejected', { consultation_id: c.id, reason: 'blocked' });
      }
    }
    res.json({ success: true, message: 'User blocked', active_consultation_ids: open.rows.filter(c => c.status === 'active').map(c => c.id) });
  } catch (err) {
    console.error('blockUser error:', err);
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

// DELETE /astrologers/me/blocked-users/:userId
exports.unblockUser = async (req, res) => {
  try {
    const astroId = await myAstrologerId(req.user.id);
    if (!astroId) return res.status(403).json({ success: false, message: 'Not an astrologer' });
    await db.query('DELETE FROM astrologer_blocked_users WHERE astrologer_id = $1 AND user_id = $2', [astroId, req.params.userId]);
    res.json({ success: true, message: 'User unblocked' });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

// ─── Call transcripts ─────────────────────────────────────────────────────────

// GET /astrologers/consultations/:id/transcript — the astrologer of that consultation only
exports.getConsultationTranscript = async (req, res) => {
  try {
    const astroId = await myAstrologerId(req.user.id);
    if (!astroId) return res.status(403).json({ success: false, message: 'Not an astrologer' });
    const c = await db.query(
      `SELECT c.id, c.type, c.started_at, c.ended_at, c.duration_seconds, u.name AS user_name
       FROM consultations c JOIN users u ON u.id = c.user_id
       WHERE c.id = $1 AND c.astrologer_id = $2`,
      [req.params.id, astroId]
    );
    if (!c.rows.length) return res.status(404).json({ success: false, message: 'Consultation not found' });
    const t = await db.query(
      `SELECT id, speaker_role, text, language, start_ms, spoken_at FROM consultation_transcripts
       WHERE consultation_id = $1 ORDER BY spoken_at ASC, start_ms ASC NULLS LAST, id ASC`,
      [req.params.id]
    );
    res.json({ success: true, data: { consultation: c.rows[0], segments: t.rows } });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.getAstrologerDashboard = async (req, res) => {
  try {
    const astroResult = await db.query('SELECT * FROM astrologers WHERE user_id = $1', [req.user.id]);
    if (!astroResult.rows.length) return res.status(404).json({ success: false, message: 'Not an astrologer' });
    const astro = astroResult.rows[0];

    const [stats, recent, earnings] = await Promise.all([
      db.query(`SELECT
                  COUNT(*) as total,
                  AVG(duration_seconds) as avg_duration,
                  SUM(astrologer_earning) as total_revenue
                FROM consultations
                WHERE astrologer_id = $1 AND status = 'completed'`, [astro.id]),
      db.query(`SELECT c.*, u.name as user_name FROM consultations c JOIN users u ON c.user_id = u.id
                WHERE c.astrologer_id = $1 ORDER BY c.created_at DESC LIMIT 10`, [astro.id]),
      db.query(`SELECT DATE(c.created_at AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Kolkata') as date, SUM(c.astrologer_earning) as daily_earning
                FROM consultations c
                WHERE c.astrologer_id = $1
                  AND c.status = 'completed'
                  AND c.created_at > NOW() - INTERVAL '30 days'
                GROUP BY DATE(c.created_at AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Kolkata')
                ORDER BY date`, [astro.id]),
    ]);

    res.json({
      success: true,
      data: {
        astrologer: astro,
        stats: stats.rows[0],
        recent_consultations: recent.rows,
        earnings_chart: earnings.rows,
      }
    });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.getAstrologerWallet = async (req, res) => {
  try {
    const astroResult = await db.query('SELECT * FROM astrologers WHERE user_id = $1', [req.user.id]);
    if (!astroResult.rows.length) return res.status(404).json({ success: false, message: 'Not an astrologer' });
    const astro = astroResult.rows[0];
    const [totalEarned, thisMonth, thisWeek, today] = await Promise.all([
      db.query(`SELECT COALESCE(SUM(astrologer_earning), 0) as total FROM consultations WHERE astrologer_id = $1 AND astrologer_earning > 0`, [astro.id]),
      db.query(`SELECT COALESCE(SUM(astrologer_earning), 0) as amount FROM consultations WHERE astrologer_id = $1 AND astrologer_earning > 0 AND created_at >= DATE_TRUNC('month', NOW())`, [astro.id]),
      db.query(`SELECT COALESCE(SUM(astrologer_earning), 0) as amount FROM consultations WHERE astrologer_id = $1 AND astrologer_earning > 0 AND created_at >= DATE_TRUNC('week', NOW())`, [astro.id]),
      db.query(`SELECT COALESCE(SUM(astrologer_earning), 0) as amount FROM consultations WHERE astrologer_id = $1 AND astrologer_earning > 0 AND created_at >= DATE_TRUNC('day', NOW())`, [astro.id]),
    ]);
    res.json({ success: true, data: {
      wallet: { balance: parseFloat(astro.wallet_balance || 0), total_earned: parseFloat(totalEarned.rows[0].total) },
      stats: { this_month: parseFloat(thisMonth.rows[0].amount), this_week: parseFloat(thisWeek.rows[0].amount), today: parseFloat(today.rows[0].amount) },
    }});
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.getAstrologerTransactions = async (req, res) => {
  try {
    const astroResult = await db.query('SELECT id FROM astrologers WHERE user_id = $1', [req.user.id]);
    if (!astroResult.rows.length) return res.status(404).json({ success: false, message: 'Not an astrologer' });
    const astroId = astroResult.rows[0].id;
    const { page = 1, limit = 20 } = req.query;
    const offset = (page - 1) * limit;
    const result = await db.query(`
      SELECT c.id, c.created_at, c.duration_seconds, c.astrologer_earning as amount,
             c.type, u.name as user_name, 'credit' as type_label
      FROM consultations c JOIN users u ON c.user_id = u.id
      WHERE c.astrologer_id = $1 AND c.astrologer_earning > 0
      ORDER BY c.created_at DESC LIMIT $2 OFFSET $3
    `, [astroId, limit, offset]);
    res.json({ success: true, data: result.rows });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.getChatThreads = async (req, res) => {
  try {
    const astroResult = await db.query('SELECT id FROM astrologers WHERE user_id = $1', [req.user.id]);
    if (!astroResult.rows.length) return res.status(403).json({ success: false, message: 'Not an astrologer' });
    const astroId = astroResult.rows[0].id;

    const result = await db.query(`
      SELECT
        ct.id AS thread_id,
        ct.user_id,
        ct.last_message,
        ct.last_message_at,
        u.name AS user_name,
        u.avatar_url AS user_avatar,
        EXISTS (SELECT 1 FROM astrologer_blocked_users b WHERE b.astrologer_id = ct.astrologer_id AND b.user_id = ct.user_id) AS is_blocked,
        -- consultation types with this client (chat / voice / video), for the Chat History tabs
        COALESCE((SELECT ARRAY_AGG(DISTINCT c.type) FROM consultations c
                  WHERE c.astrologer_id = ct.astrologer_id AND c.user_id = ct.user_id), '{}') AS types
      FROM chat_threads ct
      JOIN users u ON u.id = ct.user_id
      WHERE ct.astrologer_id = $1
      ORDER BY ct.last_message_at DESC NULLS LAST
    `, [astroId]);

    res.json({ success: true, threads: result.rows });
  } catch (err) {
    console.error('[getChatThreads]', err.message);
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.getUserThreadMessages = async (req, res) => {
  try {
    const astroResult = await db.query('SELECT id FROM astrologers WHERE user_id = $1', [req.user.id]);
    if (!astroResult.rows.length) return res.status(403).json({ success: false, message: 'Not an astrologer' });
    const astroId = astroResult.rows[0].id;

    const userId = req.params.userId;
    const limit = Math.min(parseInt(req.query.limit) || 50, 100);
    const before = req.query.before;

    const threadResult = await db.query(
      'SELECT id FROM chat_threads WHERE astrologer_id = $1 AND user_id = $2',
      [astroId, userId]
    );
    if (!threadResult.rows.length) {
      return res.json({ success: true, messages: [], has_more: false });
    }
    const threadId = threadResult.rows[0].id;

    const params = [threadId, limit];
    const beforeClause = before ? `AND tm.created_at < $${params.push(before)}` : '';

    const result = await db.query(`
      SELECT * FROM (
        SELECT tm.id, tm.thread_id, tm.consultation_id, tm.sender_id, tm.sender_role,
               tm.message, tm.message_type, tm.created_at,
               c.type AS consultation_type, COALESCE(c.has_transcript, FALSE) AS has_transcript
        FROM thread_messages tm
        LEFT JOIN consultations c ON c.id = tm.consultation_id
        WHERE tm.thread_id = $1
          ${beforeClause}
        ORDER BY tm.created_at DESC
        LIMIT $2
      ) sub ORDER BY created_at ASC
    `, params);

    const countParams = [threadId];
    const countBefore = before ? `AND tm.created_at < $${countParams.push(before)}` : '';
    const countResult = await db.query(
      `SELECT COUNT(*) FROM thread_messages tm WHERE tm.thread_id = $1 ${countBefore}`,
      countParams
    );

    res.json({
      success: true,
      messages: result.rows,
      has_more: parseInt(countResult.rows[0].count) > limit,
    });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};
