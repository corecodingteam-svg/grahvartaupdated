const jwt = require('jsonwebtoken');
const db = require('../config/database');
const { BillingEngine } = require('./billingEngine');
const { sendPushNotification } = require('../controllers/liveController');
const { saveMessage, insertSessionDivider } = require('../controllers/threadController');
const { detectContactInfo, blockedMessageText } = require('../utils/contactFilter');
const { parseEnvelope, partyKeys } = require('../utils/chatE2e');
const { recordEnd } = require('../utils/consultationEnd');
const { recordPresence, closeAllOpen } = require('../utils/presenceLog');
const transcription = require('../utils/transcription');
const coupons = require('../utils/coupons');
const Sched = require('../utils/scheduledSessions');
const { cleanIntake } = require('../utils/intake');
const { tx } = require('../utils/walletOps');

const billingEngines = new Map(); // consultationId -> BillingEngine
const activeRooms = new Map();    // consultationId -> { userId, astrologerId, type }
const onlineUsers = new Map();       // userId -> socketId
const offlineTimers = new Map();     // astrologerId -> pending "go offline" timer

// Cross-process mutex (the API runs in PM2 cluster mode, so an in-memory lock
// is not enough). Serialises e.g. two devices of one user requesting at once,
// or an astrologer accepting two requests at the same moment.
async function withLock(key, fn) {
  const client = await db.pool.connect();
  try {
    await client.query('SELECT pg_advisory_lock(hashtext($1))', [key]);
    try {
      return await fn();
    } finally {
      await client.query('SELECT pg_advisory_unlock(hashtext($1))', [key]).catch(() => {});
    }
  } finally {
    client.release();
  }
}

// An astrologer can have several sockets at once (app reconnects, a second
// device, the web portal). Every astrologer socket joins this room; the
// astrologer is "connected" while the room is non-empty.
const astroRoom = (astrologerId) => `astrologer:${astrologerId}`;
const OFFLINE_GRACE_MS = 15000; // ride out quick reconnects (mobile networks, app switching) without flickering offline

const isOnHold = (holdUntil) => !!(holdUntil && new Date(holdUntil).getTime() > Date.now());

function initSocket(io) {
  const isAstrologerConnected = (astrologerId) =>
    (io.sockets.adapter.rooms.get(astroRoom(astrologerId))?.size || 0) > 0;

  /** Broadcast an astrologer's current presence + per-channel availability. */
  async function broadcastAstrologerStatus(astrologerId) {
    const r = await db.query(
      `SELECT id, is_online, is_available, is_chat_available, is_call_available, is_video_available
       FROM astrologers WHERE id = $1`,
      [astrologerId]
    );
    if (!r.rows.length) return;
    const a = r.rows[0];
    await recordPresence(a.id, a.is_online);
    const payload = {
      astrologer_id: a.id,
      is_online: a.is_online,
      is_available: a.is_available,
      is_chat_available: a.is_chat_available,
      is_call_available: a.is_call_available,
      is_video_available: a.is_video_available,
    };
    io.emit(a.is_online ? 'astrologer_online' : 'astrologer_offline', payload);
    io.emit('astrologer_availability', payload);
  }

  /**
   * Deliver a call event (started / rejected / ended) to everyone in the call:
   * the consultation room AND both people's personal rooms. Phones reconnect
   * often (new socket each time) and drop out of the consultation room, but
   * every socket joins user:<id> on connect — so nobody misses a hang-up and
   * is left ringing. Socket.IO sends once per socket even if it is in several
   * of these rooms.
   */
  async function emitToParties(consultationId, event, payload) {
    const r = await db.query(
      `SELECT c.user_id, a.user_id AS astro_user_id FROM consultations c
       JOIN astrologers a ON a.id = c.astrologer_id WHERE c.id = $1`,
      [consultationId]
    ).catch(() => ({ rows: [] }));
    let target = io.to(`consultation:${consultationId}`);
    if (r.rows[0]) target = target.to(`user:${r.rows[0].user_id}`).to(`user:${r.rows[0].astro_user_id}`);
    target.emit(event, payload);
  }
  io.emitToParties = (id, ev, data) => emitToParties(id, ev, data).catch(err => console.error('[emitToParties]', err.message));

  // ─── Ending consultations (shared by "End", disconnects and admin bans) ───
  const disconnectTimers = new Map(); // consultationId -> pending end after a disconnect
  const RECONNECT_GRACE_MS = parseInt(process.env.RECONNECT_GRACE_MS, 10) || 20000;

  /**
   * Ends a queued or active consultation: stops billing (settling the charge),
   * frees the queue and tells both parties. `by` is 'user' | 'astrologer' |
   * 'system' | 'admin'; `reason` defaults to what the party's action means.
   */
  async function finishConsultation(consultation_id, { by = 'system', reason, waiveMinimum = false } = {}) {
    const pending = disconnectTimers.get(consultation_id);
    if (pending) { clearTimeout(pending); disconnectTimers.delete(consultation_id); }
    const cur = await db.query('SELECT status FROM consultations WHERE id = $1', [consultation_id]).catch(() => ({ rows: [] }));
    const st = cur.rows[0]?.status;
    if (!st || ['completed', 'cancelled', 'missed'].includes(st)) return false;
    // Ending a request that was never accepted = declined (astrologer) / cancelled (user)
    const endReason = reason || (st === 'queued' ? (by === 'astrologer' ? 'declined' : 'cancelled') : 'ended');
    await recordEnd(consultation_id, endReason, by);
    transcription.stop(consultation_id).catch(() => {});
    const engine = billingEngines.get(consultation_id);
    if (engine) {
      await engine.stop({ waiveMinimum });
      billingEngines.delete(consultation_id);
    } else {
      // No billing engine — update DB directly so session doesn't stay active.
      // A request that was never accepted is a cancellation (and frees the queue).
      const prev = await db.query(
        `UPDATE consultations SET status = CASE WHEN status = 'queued' THEN 'cancelled' ELSE 'completed' END, ended_at=NOW()
         WHERE id=$1 AND status NOT IN ('completed','cancelled','missed')
         RETURNING status, astrologer_id`,
        [consultation_id]
      );
      if (prev.rows[0]?.status === 'cancelled') {
        await db.query(`UPDATE consultation_queue SET status='cancelled' WHERE consultation_id=$1`, [consultation_id]).catch(() => {});
        await db.query('UPDATE astrologers SET queue_count = GREATEST(queue_count - 1, 0) WHERE id = $1', [prev.rows[0].astrologer_id]).catch(() => {});
      }
    }
    activeRooms.delete(consultation_id);

    const result = await db.query('SELECT * FROM consultations WHERE id = $1', [consultation_id]);
    if (result.rows.length) {
      const consult = result.rows[0];
      const durationMin = Math.ceil((consult.duration_seconds || 0) / 60);
      const amount = parseFloat(consult.total_amount || 0).toFixed(2);

      io.emitToParties(consultation_id, 'consultation_ended', {
        consultation_id,
        reason: endReason,
        duration: consult.duration_seconds,
        total_amount: consult.total_amount,
      });

      const booked = !!consult.scheduled_session_id;
      if (consult.user_id) {
        await sendPushNotification(
          [consult.user_id],
          'Consultation Ended',
          booked
            ? `Your booked session has ended. Duration: ${durationMin} min.`
            : `Your consultation has ended. Duration: ${durationMin} min | ₹${amount} charged.`,
          { type: 'call_ended', consultation_id }
        );
      }

      // Notify astrologer
      if (consult.astrologer_id) {
        const astroUser = await db.query('SELECT user_id FROM astrologers WHERE id = $1', [consult.astrologer_id]);
        if (astroUser.rows.length) {
          const earned = parseFloat(consult.astrologer_earning || 0).toFixed(2);
          await sendPushNotification(
            [astroUser.rows[0].user_id],
            'Session Completed',
            booked
              ? `Booked session ended. Duration: ${durationMin} min.`
              : `Session ended. Duration: ${durationMin} min | ₹${earned} earned.`,
            { type: 'session_ended', consultation_id }
          );
        }
      }
    }
    return true;
  }
  io.finishConsultation = finishConsultation;

  /** Ends every queued/active consultation of a user (as client or as astrologer) or of an astrologer. */
  io.endConsultationsFor = async ({ userId, astrologerId }, reason) => {
    const r = userId
      ? await db.query(
          `SELECT id FROM consultations WHERE status IN ('queued','active')
             AND (user_id = $1 OR astrologer_id IN (SELECT id FROM astrologers WHERE user_id = $1))`, [userId])
      : await db.query(`SELECT id FROM consultations WHERE status IN ('queued','active') AND astrologer_id = $1`, [astrologerId]);
    for (const row of r.rows) await finishConsultation(row.id, { by: 'admin', reason }).catch(err => console.error('[endConsultationsFor]', err.message));
    return r.rows.length;
  };

  /** After a party's socket drops, wait for a reconnect before ending the session. */
  function scheduleDisconnectEnd(consultationId, stillGone, reason, waiveMinimum) {
    if (disconnectTimers.has(consultationId)) return;
    io.emitToParties(consultationId, 'peer_disconnected', { consultation_id: consultationId, reason, grace_seconds: Math.round(RECONNECT_GRACE_MS / 1000) });
    disconnectTimers.set(consultationId, setTimeout(async () => {
      disconnectTimers.delete(consultationId);
      try {
        if (await stillGone()) await finishConsultation(consultationId, { by: 'system', reason, waiveMinimum });
      } catch (err) {
        console.error('[reconnect-grace] end failed:', err.message);
      }
    }, RECONNECT_GRACE_MS));
  }
  const userInRoom = async (consultationId, uid) =>
    (await io.in(`consultation:${consultationId}`).fetchSockets()).some((s) => s.user?.id === uid);

  // Server start: nobody is connected yet, so nobody is online. Sockets that
  // reconnect re-announce themselves via set_role.
  db.query('UPDATE astrologers SET is_online = FALSE WHERE is_online = TRUE')
    .catch(err => console.error('[presence] reset failed:', err.message));
  closeAllOpen();

  // Lets REST controllers (availability toggle) know whether a socket is live
  io.isAstrologerConnected = isAstrologerConnected;
  io.broadcastAstrologerStatus = broadcastAstrologerStatus;

  // Auth middleware
  io.use(async (socket, next) => {
    try {
      const token = socket.handshake.auth.token;
      if (!token) return next(new Error('No token'));
      const decoded = jwt.verify(token, process.env.JWT_SECRET);
      const result = await db.query('SELECT id, name, sun_sign, is_banned, hold_until FROM users WHERE id = $1', [decoded.userId]);
      if (!result.rows.length) return next(new Error('User not found'));
      if (result.rows[0].is_banned) return next(new Error('Account locked'));
      const { is_banned, hold_until, ...user } = result.rows[0];
      socket.user = user;
      next();
    } catch {
      next(new Error('Authentication failed'));
    }
  });

  io.on('connection', (socket) => {
    const userId = socket.user.id;
    console.log(`User connected: ${socket.user.name} (${socket.id})`);
    // Per-user room so admin actions (warn / hold / lock) can reach every device
    socket.join(`user:${userId}`);

    // ─── PRESENCE ───────────────────────────────────────────────
    socket.on('set_role', async ({ role }) => {
      socket.role = role;
      console.log(`[set_role] user=${socket.user.name} (${userId}) role=${role} socket=${socket.id}`);
      if (role === 'astrologer') {
        const result = await db.query(
          `SELECT a.id, a.is_available, a.is_banned, a.status, u.hold_until
           FROM astrologers a JOIN users u ON u.id = a.user_id WHERE a.user_id = $1`,
          [userId]
        );
        console.log(`[set_role] astrologer DB lookup: found=${result.rows.length} rows`);
        if (result.rows.length) {
          const astro = result.rows[0];
          socket.astrologerId = astro.id;
          socket.join(astroRoom(astro.id));
          socket.join('astrologers'); // broadcast room: new / taken scheduled sessions
          const pending = offlineTimers.get(astro.id);
          if (pending) { clearTimeout(pending); offlineTimers.delete(astro.id); }
          console.log(`Astrologer registered: ${socket.user.name} (astrologer_id=${socket.astrologerId}, socket=${socket.id})`);

          // Connected is not the same as online: the astrologer's own Online/Offline
          // toggle (is_available), approval, ban and hold all have to allow it.
          const canBeOnline = astro.is_available && !astro.is_banned && astro.status === 'approved' && !isOnHold(astro.hold_until);
          await db.query('UPDATE astrologers SET is_online = $1 WHERE id = $2', [canBeOnline, socket.astrologerId]);
          await broadcastAstrologerStatus(socket.astrologerId);

          // Notify astrologer of any pending queued consultations
          const queued = await db.query(
            `SELECT c.*, u.name as user_name, pb.pooja_name FROM consultations c
             JOIN users u ON c.user_id = u.id
             LEFT JOIN pooja_bookings pb ON pb.id = c.pooja_booking_id
             WHERE c.astrologer_id = $1 AND c.status = 'queued'`,
            [socket.astrologerId]
          );
          for (const c of queued.rows) {
            // Always notify astrologer — user may still be reconnecting
            socket.emit('new_consultation_request', {
              consultation_id: c.id,
              user: { id: c.user_id, name: c.user_name },
              type: c.type,
              rate: c.per_minute_rate,
              intake: c.intake || null,
              scheduled_session_id: c.scheduled_session_id || null,
              pooja_booking_id: c.pooja_booking_id || null,
              pooja_name: c.pooja_name || null,
            });
          }
        }
      } else {
        onlineUsers.set(userId, socket.id);
      }
    });

    // ─── CONSULTATION REQUEST ────────────────────────────────────
    socket.on('request_consultation', async (args = {}) => {
      socket.cancelledRequest = null;
      return withLock(`consult_user:${userId}`, async () => {
      let { astrologer_id, type } = args;
      try {
        // Advance booking: the astrologer and type come from the booking, and it is already paid
        let booked = null;
        if (args.scheduled_session_id) {
          const sr = await db.query('SELECT * FROM scheduled_sessions WHERE id = $1 AND user_id = $2', [args.scheduled_session_id, userId]);
          const s = sr.rows[0] ? Sched.decorate(sr.rows[0]) : null;
          if (!s) return socket.emit('error', { message: 'Booking not found', code: 'booking_not_found' });
          if (!s.can_join) {
            const msg = s.status !== 'assigned'
              ? 'This booking cannot be joined right now'
              : new Date() < new Date(s.join_opens_at)
                ? `You can join from ${Sched.fmtWhen(s.join_opens_at)}`
                : 'The time for this booking is over';
            socket.emit('consultation_unavailable', { reason: 'booking_not_joinable', message: msg, scheduled_session_id: s.id });
            return socket.emit('error', { message: msg, code: 'booking_not_joinable' });
          }
          booked = s;
          astrologer_id = s.astrologer_id;
          type = s.type;
        }
        // Pooja video call: the user joins at the pooja time; the assigned astrologer accepts. Free (prepaid pooja).
        let pooja = null;
        if (!booked && args.pooja_booking_id) {
          const pr = await db.query('SELECT * FROM pooja_bookings WHERE id = $1 AND user_id = $2', [args.pooja_booking_id, userId]);
          const pb = pr.rows[0];
          if (!pb) return socket.emit('error', { message: 'Pooja booking not found', code: 'booking_not_found' });
          const w = require('../controllers/poojaController').poojaJoinWindow(pb);
          if (!w.can_join) {
            const msg = !pb.astrologer_id ? 'An astrologer has not been assigned to this pooja yet'
              : !['pending', 'confirmed'].includes(pb.status) ? 'This pooja cannot be joined'
              : w.join_opens_at && new Date() < w.join_opens_at ? `You can join from ${Sched.fmtWhen(w.join_opens_at)}`
              : 'The time for this pooja is over';
            socket.emit('consultation_unavailable', { reason: 'booking_not_joinable', message: msg, pooja_booking_id: pb.id });
            return socket.emit('error', { message: msg, code: 'booking_not_joinable' });
          }
          const tob = pb.birth_time ? String(pb.birth_time).slice(0, 5) : null;
          const dob = pb.date_of_birth ? new Date(pb.date_of_birth) : null;
          pooja = {
            ...pb,
            intake: dob && pb.birth_place ? {
              name: pb.devotee_name,
              dob: `${dob.getFullYear()}-${String(dob.getMonth() + 1).padStart(2, '0')}-${String(dob.getDate()).padStart(2, '0')}`,
              tob, place: pb.birth_place,
            } : null,
          };
          astrologer_id = pb.astrologer_id;
          type = 'video';
        }
        const prepaid = booked || pooja; // already paid: no per-minute charge, no balance check
        console.log(`[request_consultation] user=${userId} astrologer_id=${astrologer_id} type=${type}${booked ? ` booking=${booked.id}` : ''}${pooja ? ` pooja=${pooja.id}` : ''}`);

        // Birth details for the astrologer ("Open Kundli")
        const [intake, intakeErr] = cleanIntake(args.intake, { required: false });
        if (intakeErr) return socket.emit('error', { message: intakeErr, code: 'invalid_intake' });

        // One coupon per call/chat (not for already-paid bookings)
        let couponRow = null;
        let couponBenefit = null;
        if (args.coupon_code && !prepaid) {
          try {
            const v = await coupons.validateCoupon({ code: args.coupon_code, userId, context: 'consultation', consultationType: type, astrologerId: astrologer_id });
            couponRow = v.coupon;
            couponBenefit = v.benefit;
          } catch (e) {
            if (!(e instanceof coupons.CouponError)) throw e;
            socket.emit('coupon_invalid', { code: e.code, message: e.message });
            return socket.emit('error', { message: e.message, code: e.code });
          }
        }

        // Reuse existing active/queued consultation if one exists
        const existing = await db.query(
          `SELECT * FROM consultations
           WHERE user_id = $1 AND status IN ('queued', 'active')
           ORDER BY created_at DESC LIMIT 1`,
          [userId]
        );
        if (existing.rows.length) {
          const c = existing.rows[0];

          console.log(`[existing consultation] id=${c.id} status=${c.status} astrologer_id=${c.astrologer_id} requested=${astrologer_id}`);

          // If stale queued consultation is for a DIFFERENT astrologer, cancel it and proceed fresh
          if (c.status === 'queued' && c.astrologer_id !== astrologer_id) {
            await db.query(`UPDATE consultations SET status='cancelled', ended_at=NOW() WHERE id=$1`, [c.id]);
            await recordEnd(c.id, 'superseded', 'user');
            await db.query(`UPDATE consultation_queue SET status='cancelled' WHERE consultation_id=$1`, [c.id]);
            await db.query(`UPDATE astrologers SET queue_count=GREATEST(queue_count-1,0) WHERE id=$1`, [c.astrologer_id]);
            console.log(`[existing consultation] cancelled stale queued consultation ${c.id} for different astrologer`);
            // fall through to create new consultation below
          } else {
          socket.consultationId = c.id;
          socket.join(`consultation:${c.id}`);

          if (c.status === 'active') {
            // Emit started first so Flutter sets isConnected = true
            socket.emit('consultation_started', { consultation_id: c.id, type: c.type });

            // Sync current billing state so timer and amount are correct
            const engine = billingEngines.get(c.id);
            if (engine) {
              socket.emit('billing_tick', {
                seconds: engine.secondsElapsed,
                amount_charged: engine.totalCharged,
              });
            }
          } else {
            socket.emit('consultation_queued', { consultation_id: c.id, position: 1, estimated_wait: 5 });

            // Re-notify astrologer in case they missed the original request
            const astroConnected = isAstrologerConnected(c.astrologer_id);
            console.log(`[re-notify] astrologer_id=${c.astrologer_id} connected=${astroConnected}`);
            if (astroConnected) {
              io.to(astroRoom(c.astrologer_id)).emit('new_consultation_request', {
                consultation_id: c.id,
                user: socket.user,
                type: c.type,
                rate: c.per_minute_rate,
                intake: c.intake || null,
                scheduled_session_id: c.scheduled_session_id || null,
              });
              console.log(`Re-notified astrologer ${c.astrologer_id} of existing queued consultation ${c.id}`);
            }
          }
          return;
          } // end else (same astrologer)
        }

        // Check wallet balance — create wallet row if it doesn't exist yet
        await db.query(
          `INSERT INTO wallets (user_id) VALUES ($1) ON CONFLICT (user_id) DO NOTHING`,
          [userId]
        );
        const walletResult = await db.query('SELECT balance FROM wallets WHERE user_id = $1', [userId]);
        const balance = parseFloat(walletResult.rows[0]?.balance ?? 0);

        const rateCol = type === 'chat' ? 'per_minute_rate_chat' : type === 'voice' ? 'per_minute_rate_call' : 'per_minute_rate_video';
        const channelCol = type === 'chat' ? 'is_chat_available' : type === 'voice' ? 'is_call_available' : 'is_video_available';
        const astroResult = await db.query(
          `SELECT a.id, a.user_id, a.display_name, a.${rateCol} as rate, a.is_online, a.is_available, a.queue_count,
                  a.is_banned, a.${channelCol} AS channel_available, u.hold_until AS astro_hold_until,
                  (SELECT 1 FROM astrologer_blocked_users b WHERE b.astrologer_id = a.id AND b.user_id = $2) AS blocked,
                  (SELECT hold_until FROM users WHERE id = $2) AS user_hold_until
           FROM astrologers a JOIN users u ON u.id = a.user_id WHERE a.id = $1`,
          [astrologer_id, userId]
        );

        if (!astroResult.rows.length) return socket.emit('error', { message: 'Astrologer not found' });
        const astro = astroResult.rows[0];
        const rate = parseFloat(astro.rate);

        const typeLabel = type === 'chat' ? 'chat' : type === 'voice' ? 'voice calls' : 'video calls';
        let unavailable = null;
        if (isOnHold(astro.user_hold_until)) unavailable = { reason: 'account_on_hold', message: 'Your account is on hold. You cannot start consultations right now.' };
        else if (astro.blocked) unavailable = { reason: 'blocked', message: `${astro.display_name} is not available for consultations with you.` };
        else if (astro.is_banned || isOnHold(astro.astro_hold_until)) unavailable = { reason: 'astrologer_unavailable', message: `${astro.display_name} is not available right now.` };
        else if (!astro.is_online || !astro.is_available) unavailable = { reason: 'astrologer_offline', message: `${astro.display_name} is offline right now. Please try again later.` };
        else if (!astro.channel_available && !prepaid) unavailable = { reason: 'channel_unavailable', message: `${astro.display_name} is not taking ${typeLabel} right now.` };
        if (unavailable && prepaid && unavailable.reason === 'astrologer_offline') {
          // Nudge the booked astrologer
          const au = await db.query('SELECT user_id FROM astrologers WHERE id = $1', [astrologer_id]);
          if (au.rows.length) sendPushNotification([au.rows[0].user_id], 'Your client is waiting ⏰', `${socket.user.name} is ready for the ${pooja ? `${pooja.pooja_name} video call` : `booked ${typeLabel.replace(/s$/, '')} session`}. Please go online now.`, { type: 'scheduled_session', session_id: booked.id }).catch(() => {});
          unavailable.message = `${astro.display_name} is not online yet. We have notified them — please try again in a minute.`;
        }
        if (unavailable) {
          socket.emit('consultation_unavailable', { astrologer_id, type, ...unavailable });
          return socket.emit('error', { message: unavailable.message, code: unavailable.reason });
        }

        // Balance for the first minute after the coupon (booked sessions are already paid)
        let firstMinute = rate;
        if (couponBenefit?.kind === 'free_minutes') firstMinute = 0;
        else if (couponBenefit?.kind === 'percent') firstMinute = rate - Math.min((rate * couponBenefit.percent) / 100, couponBenefit.cap ?? Infinity);
        else if (couponBenefit?.kind === 'flat') firstMinute = rate - Math.min(rate, couponBenefit.flat);
        if (!prepaid && balance < firstMinute) {
          return socket.emit('insufficient_balance', { required: firstMinute, balance });
        }

        // Create consultation record (a booked session is prepaid: rate 0)
        const consultation = await db.query(
          `INSERT INTO consultations (user_id, astrologer_id, type, status, per_minute_rate, session_token, coupon_id, intake, scheduled_session_id, pooja_booking_id)
           VALUES ($1, $2, $3, 'queued', $4, $5, $6, $7, $8, $9) RETURNING *`,
          [userId, astrologer_id, type, prepaid ? 0 : astro.rate, require('uuid').v4(), couponRow?.id || null,
           JSON.stringify(intake || prepaid?.intake || null), booked?.id || null, pooja?.id || null]
        );
        const consultationId = consultation.rows[0].id;

        // Add to queue
        const queuePos = await db.query(
          `INSERT INTO consultation_queue (astrologer_id, user_id, consultation_id, consultation_type, position, status)
           VALUES ($1, $2, $3, $4, (SELECT COALESCE(MAX(position),0)+1 FROM consultation_queue WHERE astrologer_id=$1 AND status='waiting'), $5)
           RETURNING position`,
          [astrologer_id, userId, consultationId, type, 'waiting']
        );

        socket.consultationId = consultationId;
        socket.join(`consultation:${consultationId}`);

        // User already backed out while this request was being created
        const cr = socket.cancelledRequest;
        if (cr && (!cr.astrologerId || cr.astrologerId === astrologer_id) && Date.now() - cr.at < 60000) {
          await cancelQueued(consultationId, 'cancelled', 'user');
          return;
        }

        socket.emit('consultation_queued', {
          consultation_id: consultationId,
          position: queuePos.rows[0].position,
          estimated_wait: queuePos.rows[0].position * 5,
          astrologer: astro,
          coupon: couponRow ? { code: couponRow.code, summary: couponBenefit.summary } : null,
          scheduled_session_id: booked?.id || null,
          pooja_booking_id: pooja?.id || null,
        });

        // Notify astrologer via socket (if online) — retry once after 2s in case set_role is still resolving
        const notifyAstrologer = async (attempt = 1) => {
          // Don't ring for a request that was cancelled in the meantime
          const st = await db.query('SELECT status FROM consultations WHERE id = $1', [consultationId]).catch(() => ({ rows: [] }));
          if (st.rows[0]?.status !== 'queued') return true;
          const astroConnected = isAstrologerConnected(astrologer_id);
          console.log(`[notify attempt ${attempt}] astrologer_id=${astrologer_id} connected=${astroConnected}`);
          if (astroConnected) {
            io.to(astroRoom(astrologer_id)).emit('new_consultation_request', {
              consultation_id: consultationId,
              user: socket.user,
              type,
              rate: prepaid ? 0 : astro.rate,
              intake: intake || prepaid?.intake || null,
              scheduled_session_id: booked?.id || null,
              booked_minutes: booked ? Math.ceil(booked.seconds_remaining / 60) : null,
              pooja_booking_id: pooja?.id || null,
              pooja_name: pooja?.pooja_name || null,
            });
            return true;
          }
          return false;
        };

        const notified = await notifyAstrologer(1);
        if (!notified) {
          // Retry after 2s (astrologer may still be completing set_role)
          setTimeout(() => notifyAstrologer(2), 2000);
        }

        // Always send push notification so astrologer is notified even if app is closed
        const astroUserResult = await db.query('SELECT user_id, notification_prefs FROM astrologers WHERE id = $1', [astrologer_id]);
        if (astroUserResult.rows.length) {
          const { requestChannelFor } = require('../controllers/astrologerToolsController');
          const ch = requestChannelFor(astroUserResult.rows[0].notification_prefs, type);
          const typeLabel = type === 'chat' ? 'Chat' : type === 'voice' ? 'Voice Call' : 'Video Call';
          await sendPushNotification(
            [astroUserResult.rows[0].user_id],
            `New ${typeLabel} Request 🔔`,
            `${socket.user.name} is requesting a ${typeLabel.toLowerCase()} consultation. Open the app to accept.`,
            { type: 'consultation_request', consultation_id: consultationId, request_type: type },
            { astrologerChannelId: ch.channelId, silent: ch.silent }
          );
        }

        await db.query('UPDATE astrologers SET queue_count = queue_count + 1 WHERE id = $1', [astrologer_id]);
      } catch (err) {
        console.error('Consultation request error:', err);
        socket.emit('error', { message: 'Failed to create consultation' });
      }
      });
    });

    // ─── AUTHORIZATION: is this socket's user a party to the consultation? ──
    // Returns 'user' | 'astrologer' | null. Every consultation event below is
    // checked with it, so nobody can join, read, accept, end or post into a
    // session that isn't theirs.
    const partyCache = new Map();
    /** Cancels a request that is still waiting for the astrologer and closes their popup. */
    const cancelQueued = async (consultationId, reason, by) => {
      const r = await db.query(
        `UPDATE consultations SET status = 'cancelled', ended_at = NOW() WHERE id = $1 AND status = 'queued' RETURNING astrologer_id`,
        [consultationId]
      ).catch(() => ({ rows: [] }));
      if (!r.rows.length) return false;
      await recordEnd(consultationId, reason, by);
      await db.query(`UPDATE consultation_queue SET status='cancelled' WHERE consultation_id=$1`, [consultationId]).catch(() => {});
      await db.query('UPDATE astrologers SET queue_count = GREATEST(queue_count - 1, 0) WHERE id = $1', [r.rows[0].astrologer_id]).catch(() => {});
      io.emitToParties(consultationId, 'consultation_ended', { consultation_id: consultationId, reason });
      return true;
    };

    // The user left the call/chat screen before (or while) the request was
    // created — cancel whatever is still waiting so the astrologer stops ringing.
    socket.on('cancel_request', async ({ astrologer_id } = {}) => {
      try {
        socket.cancelledRequest = { astrologerId: astrologer_id || null, at: Date.now() };
        const q = await db.query(
          `SELECT id FROM consultations WHERE user_id = $1 AND status = 'queued' ${astrologer_id ? 'AND astrologer_id = $2' : ''}`,
          astrologer_id ? [userId, astrologer_id] : [userId]
        );
        for (const row of q.rows) await cancelQueued(row.id, 'cancelled', 'user');
      } catch (err) {
        console.error('[cancel_request]', err.message);
      }
    });

    const partyOf = async (consultationId) => {
      if (!consultationId || typeof consultationId !== 'string') return null;
      if (partyCache.has(consultationId)) return partyCache.get(consultationId);
      const r = await db.query(
        `SELECT c.user_id, a.user_id AS astro_user_id FROM consultations c
         JOIN astrologers a ON a.id = c.astrologer_id WHERE c.id = $1`,
        [consultationId]
      ).catch(() => ({ rows: [] }));
      const row = r.rows[0];
      const party = !row ? null : row.astro_user_id === userId ? 'astrologer' : row.user_id === userId ? 'user' : null;
      if (party) partyCache.set(consultationId, party);
      return party;
    };
    const inRoom = (consultationId) => socket.rooms.has(`consultation:${consultationId}`);

    // ─── ASTROLOGER ACCEPTS ──────────────────────────────────────
    socket.on('accept_consultation', async ({ consultation_id } = {}) => {
      if ((await partyOf(consultation_id)) !== 'astrologer') return;
      return withLock(`consult_astro:${socket.astrologerId || userId}`, async () => {
      try {
        // One live session per astrologer: a second accept while busy is refused
        const busy = await db.query(
          `SELECT 1 FROM consultations o JOIN consultations c ON c.astrologer_id = o.astrologer_id
           WHERE c.id = $1 AND o.status = 'active' AND o.id <> $1 LIMIT 1`,
          [consultation_id]
        );
        if (busy.rows.length) {
          return socket.emit('consultation_unavailable', { consultation_id, code: 'already_in_session', message: 'Finish your current consultation before accepting another.' });
        }
        const now = new Date();
        // Only a still-queued request can be accepted (also prevents a double
        // accept from starting two billing engines)
        const consult = await db.query(
          `UPDATE consultations SET status='active', started_at=$1 WHERE id=$2 AND status='queued' RETURNING *`,
          [now, consultation_id]
        );
        if (!consult.rows.length) {
          // Already cancelled / accepted / timed out: say so instead of ignoring the tap
          return socket.emit('consultation_unavailable', { consultation_id, message: 'This request is no longer available. The user may have left.' });
        }

        await db.query(`UPDATE consultation_queue SET status='called' WHERE consultation_id=$1`, [consultation_id]);

        activeRooms.set(consultation_id, {
          userId: consult.rows[0].user_id,
          astrologerId: consult.rows[0].astrologer_id,
          type: consult.rows[0].type,
          rate: consult.rows[0].per_minute_rate,
        });

        // Coupon: used now that the session really starts (each user once, within its use limit)
        const c0 = consult.rows[0];
        let engineCoupon = null;
        if (c0.coupon_id) {
          const cr = await db.query('SELECT * FROM coupons WHERE id = $1', [c0.coupon_id]);
          const cpn = cr.rows[0];
          try {
            if (!cpn) throw new coupons.CouponError('This coupon is no longer available');
            await tx(db, (client) => coupons.redeem(client, { couponId: cpn.id, userId: c0.user_id, context: 'consultation', referenceId: consultation_id }));
            engineCoupon = { id: cpn.id, ...coupons.computeBenefit(cpn, 'consultation') };
          } catch (e) {
            if (!(e instanceof coupons.CouponError)) console.error('[coupon] redeem failed:', e.message);
            await db.query('UPDATE consultations SET coupon_id = NULL WHERE id = $1', [consultation_id]);
            io.to(`user:${c0.user_id}`).emit('coupon_dropped', { consultation_id, message: `${e.message}. Normal rates apply.` });
          }
        }

        // Advance booking: prepaid, ends after the booked minutes still left
        let prepaid = null;
        if (c0.scheduled_session_id) {
          const sr = await db.query(
            `UPDATE scheduled_sessions SET status = 'in_progress', consultation_id = $2, updated_at = NOW()
             WHERE id = $1 AND status = 'assigned' RETURNING *`,
            [c0.scheduled_session_id, consultation_id]
          );
          if (sr.rows.length) {
            const bs = sr.rows[0];
            await Sched.addEvent(db, bs.id, 'in_progress', 'astrologer', c0.astrologer_id, 'Session started.');
            Sched.broadcast(bs.id).catch(() => {});
            prepaid = { scheduledSessionId: bs.id, maxSeconds: Math.max(60, bs.duration_minutes * 60 - bs.used_seconds) };
          }
        } else if (c0.pooja_booking_id) {
          // Pooja video call: charged upfront with the pooja, so no per-minute billing at all —
          // only the call timer runs, and the call ends when the pooja's time is over
          // (its duration set by the admin + 15 min grace; 4 h when no duration is set)
          const pr = await db.query('SELECT * FROM pooja_bookings WHERE id = $1', [c0.pooja_booking_id]).catch(() => ({ rows: [] }));
          const w = pr.rows[0] ? require('../controllers/poojaController').poojaJoinWindow(pr.rows[0]) : null;
          const left = w?.join_closes_at ? Math.floor((new Date(w.join_closes_at).getTime() - Date.now()) / 1000) : 4 * 3600;
          prepaid = { poojaBookingId: c0.pooja_booking_id, maxSeconds: Math.min(Math.max(left, 60), 10 * 3600) };
        }

        // Start billing engine
        const billing = new BillingEngine(consultation_id, consult.rows[0].per_minute_rate, db, io, sendPushNotification, { coupon: engineCoupon, prepaid });
        billing.start(consult.rows[0].user_id, consult.rows[0].astrologer_id);
        billingEngines.set(consultation_id, billing);

        socket.join(`consultation:${consultation_id}`);
        // Insert a session-start divider into the persistent thread
        const sessionLabel = `── Session started ${now.toLocaleDateString('en-IN', { day:'numeric', month:'short', year:'numeric', hour:'2-digit', minute:'2-digit' })} ──`;
        await insertSessionDivider({
          userId: consult.rows[0].user_id,
          astrologerId: consult.rows[0].astrologer_id,
          consultationId: consultation_id,
          label: sessionLabel,
        });

        io.emitToParties(consultation_id, 'consultation_started', {
          consultation_id,
          started_at: now,
          type: consult.rows[0].type,
          webrtc_room: consultation_id,
          intake: c0.intake || null,
          coupon: engineCoupon ? { summary: engineCoupon.summary } : null,
          prepaid_seconds: prepaid ? prepaid.maxSeconds : null,
          scheduled_session_id: prepaid?.scheduledSessionId || null,
        });

        // Voice/video: start Agora speech-to-text so the call gets a transcript
        if (consult.rows[0].type === 'voice' || consult.rows[0].type === 'video') {
          transcription.start(consultation_id).catch(err => console.error('[stt] start failed:', err.message));
        }
      } catch (err) {
        console.error('Accept error:', err);
        // Don't leave the astrologer on a chat/call screen for a session that never started
        const st = await db.query('SELECT status FROM consultations WHERE id = $1', [consultation_id]).catch(() => ({ rows: [] }));
        if (st.rows[0]?.status !== 'active') {
          socket.emit('consultation_unavailable', { consultation_id, message: 'This request could not be started. Please try again.' });
        }
      }
      });
    });

    // ─── JOIN EXISTING CONSULTATION ROOM (astrologer portal chat) ──
    socket.on('join_consultation', async ({ consultation_id } = {}) => {
      const party = await partyOf(consultation_id);
      if (!party) return;
      socket.join(`consultation:${consultation_id}`);
      // A reconnected user socket must also end/grace the session if it drops again
      if (party === 'user') socket.consultationId = consultation_id;
      // Reconnected after the other side already hung up / declined? Tell it now.
      const st = await db.query('SELECT status, duration_seconds, total_amount FROM consultations WHERE id = $1', [consultation_id]).catch(() => ({ rows: [] }));
      const status = st.rows[0]?.status;
      if (status === 'cancelled') socket.emit('consultation_rejected', { consultation_id });
      if (['completed', 'cancelled', 'missed'].includes(status)) {
        socket.emit('consultation_ended', { consultation_id, reason: status, duration: st.rows[0].duration_seconds, total_amount: st.rows[0].total_amount });
      }
    });

    // ─── REJECT / DECLINE ────────────────────────────────────────
    socket.on('reject_consultation', async ({ consultation_id }) => {
      const party = await partyOf(consultation_id);
      if (!party) return;
      const r = await db.query(
        `UPDATE consultations SET status='cancelled', ended_at=NOW() WHERE id=$1 AND status='queued' RETURNING astrologer_id`,
        [consultation_id]
      );
      if (!r.rows.length) return;
      // Astrologer pressing Decline vs. the user withdrawing their request
      await recordEnd(consultation_id, party === 'astrologer' ? 'declined' : 'cancelled', party);
      await db.query(`UPDATE consultation_queue SET status='cancelled' WHERE consultation_id=$1`, [consultation_id]).catch(() => {});
      await db.query('UPDATE astrologers SET queue_count = GREATEST(queue_count - 1, 0) WHERE id = $1', [r.rows[0].astrologer_id]).catch(() => {});
      io.emitToParties(consultation_id, 'consultation_rejected', { consultation_id });
    });

    // ─── CHAT MESSAGES ───────────────────────────────────────────
    socket.on('send_message', async ({ consultation_id, content, message_type = 'text', media_url }) => {
      try {
        // Sender role comes from the consultation itself, never from the client
        const party = await partyOf(consultation_id);
        if (!party) return;
        if (!['text', 'image', 'e2e'].includes(message_type)) return;
        const cst = await db.query('SELECT status FROM consultations WHERE id = $1', [consultation_id]);
        if (!['queued', 'active'].includes(cst.rows[0]?.status)) {
          return socket.emit('error', { code: 'session_not_active', message: 'This consultation has ended.', consultation_id });
        }
        if (typeof content !== 'string' || !content.trim()) return;
        if (message_type !== 'e2e' && content.length > 5000) return;

        // End-to-end encryption: once both people have chat keys, only encrypted
        // envelopes addressed to their current keys are accepted. The server
        // cannot read them; the contact filter runs on the sender's device.
        const keys = await partyKeys(consultation_id);
        const bothHaveKeys = !!(keys && keys.user.publicKey && keys.astrologer.publicKey);
        if (message_type === 'e2e') {
          const env = parseEnvelope(content);
          if (!env) return;
          const mine = keys?.[party]?.publicKey;
          const theirs = keys?.[party === 'user' ? 'astrologer' : 'user']?.publicKey;
          if (!mine || !theirs || env.s !== mine || env.r !== theirs) {
            // Sender used an outdated key (someone reset their chat PIN) — tell it to refresh and resend
            return socket.emit('e2e_key_stale', { consultation_id, my_key: mine || null, peer_key: theirs || null });
          }
        } else if (bothHaveKeys) {
          return socket.emit('e2e_key_stale', { consultation_id, my_key: keys[party].publicKey, peer_key: keys[party === 'user' ? 'astrologer' : 'user'].publicKey });
        }

        // Reset inactivity timer
        const engine = billingEngines.get(consultation_id);
        if (engine) engine.resetActivity();

        const senderRole = party;
        const room = activeRooms.get(consultation_id);

        // Sharing phone numbers / email addresses is not allowed — block and record it
        if (message_type === 'text') {
          const check = detectContactInfo(content);
          if (check.blocked) {
            await db.query(
              `INSERT INTO rule_violations (user_id, role, astrologer_id, consultation_id, violation_type, detected, content, channel)
               VALUES ($1, $2, $3, $4, 'contact_sharing', $5, $6, 'consultation_chat')`,
              [userId, senderRole, senderRole === 'astrologer' ? socket.astrologerId || null : (room?.astrologerId || null),
               consultation_id || null, check.detected, String(content).slice(0, 2000)]
            ).catch(err => console.error('[violation] insert failed:', err.message));
            return socket.emit('message_blocked', {
              consultation_id,
              reason: 'contact_sharing',
              detected: check.detected,
              message: blockedMessageText(check.detected),
            });
          }
        }

        // Save to old per-session table (backward compat)
        const msg = await db.query(
          `INSERT INTO consultation_messages (consultation_id, sender_id, sender_type, message_type, content, media_url)
           VALUES ($1, $2, $3, $4, $5, $6) RETURNING *`,
          [consultation_id, userId, senderRole, message_type, content, media_url]
        );

        // Save to persistent astrologer-wise thread
        if (room) {
          await saveMessage({
            userId: room.userId,
            astrologerId: room.astrologerId,
            consultationId: consultation_id,
            senderId: userId,
            senderRole,
            message: content,
            messageType: message_type,
          });
        }

        io.to(`consultation:${consultation_id}`).emit('new_message', msg.rows[0]);
      } catch (err) {
        console.error('Message error:', err);
      }
    });

    // ─── BLOCKED ON THE DEVICE ───────────────────────────────────
    // With end-to-end encryption the contact filter runs in the app. A message
    // it stops is never sent to the other person; the app reports the attempt
    // here so the Violators page keeps working.
    socket.on('report_blocked_message', async ({ consultation_id, detected, content }) => {
      try {
        const party = await partyOf(consultation_id);
        if (!party) return;
        const kinds = Array.isArray(detected) ? detected.filter(d => d === 'phone' || d === 'email') : [];
        if (!kinds.length) return;
        // Re-check on the server so a client cannot file false violations
        const text = typeof content === 'string' ? content.slice(0, 2000) : '';
        if (!detectContactInfo(text).blocked) return;
        const room = activeRooms.get(consultation_id);
        await db.query(
          `INSERT INTO rule_violations (user_id, role, astrologer_id, consultation_id, violation_type, detected, content, channel)
           VALUES ($1, $2, $3, $4, 'contact_sharing', $5, $6, 'consultation_chat')`,
          [userId, party, party === 'astrologer' ? socket.astrologerId || null : (room?.astrologerId || null),
           consultation_id, [...new Set(kinds)], text]
        );
      } catch (err) {
        console.error('[violation] device report failed:', err.message);
      }
    });

    // ─── TYPING INDICATORS ──────────────────────────────────────
    socket.on('typing_start', ({ consultation_id }) => {
      if (!inRoom(consultation_id)) return;
      socket.to(`consultation:${consultation_id}`).emit('peer_typing', { is_typing: true });
    });
    socket.on('typing_stop', ({ consultation_id }) => {
      if (!inRoom(consultation_id)) return;
      socket.to(`consultation:${consultation_id}`).emit('peer_typing', { is_typing: false });
    });

    // ─── CALL TRANSCRIPT (Agora speech-to-text segments relayed by the app) ──
    // Payload: { consultation_id, segments: [{ uid, text, start_ms, language }] }
    // The astrologer always joins Agora with uid 1 (see astrologer_call_screen.dart),
    // so uid 1 is the astrologer and any other uid is the user.
    socket.on('transcript_segments', async ({ consultation_id, segments }) => {
      try {
        if (!consultation_id || !Array.isArray(segments) || !segments.length) return;
        const c = await db.query(
          `SELECT c.id, c.user_id, a.user_id AS astro_user_id FROM consultations c
           JOIN astrologers a ON a.id = c.astrologer_id WHERE c.id = $1`,
          [consultation_id]
        );
        if (!c.rows.length || (c.rows[0].user_id !== userId && c.rows[0].astro_user_id !== userId)) return;

        let saved = 0;
        for (const seg of segments.slice(0, 50)) {
          const text = String(seg?.text || '').trim();
          if (!text) continue;
          // NB: Number(null) === 0 — keep missing values as NULL, otherwise every
          // sentence gets start_ms 0 and the de-dup index drops all but the first.
          const num = (v) => (v === null || v === undefined || v === '' || !Number.isFinite(Number(v))) ? null : Math.trunc(Number(v));
          const uid = num(seg.uid);
          const startMs = num(seg.start_ms);
          const r = await db.query(
            `INSERT INTO consultation_transcripts (consultation_id, speaker_role, speaker_uid, text, language, start_ms)
             VALUES ($1, $2, $3, $4, $5, $6) ON CONFLICT DO NOTHING`,
            [consultation_id, uid === 1 ? 'astrologer' : 'user', uid, text.slice(0, 4000), seg.language || null, startMs]
          );
          saved += r.rowCount;
        }
        if (saved) await db.query('UPDATE consultations SET has_transcript = TRUE WHERE id = $1 AND has_transcript = FALSE', [consultation_id]);
      } catch (err) {
        console.error('[transcript] save failed:', err.message);
      }
    });

    // ─── WEBRTC SIGNALING ────────────────────────────────────────
    socket.on('webrtc_offer', ({ consultation_id, sdp }) => {
      if (!inRoom(consultation_id)) return;
      billingEngines.get(consultation_id)?.resetActivity();
      socket.to(`consultation:${consultation_id}`).emit('webrtc_offer', { sdp, from: userId });
    });
    socket.on('webrtc_answer', ({ consultation_id, sdp }) => {
      if (!inRoom(consultation_id)) return;
      billingEngines.get(consultation_id)?.resetActivity();
      socket.to(`consultation:${consultation_id}`).emit('webrtc_answer', { sdp, from: userId });
    });
    socket.on('webrtc_ice_candidate', ({ consultation_id, candidate }) => {
      if (!inRoom(consultation_id)) return;
      billingEngines.get(consultation_id)?.resetActivity();
      socket.to(`consultation:${consultation_id}`).emit('webrtc_ice_candidate', { candidate, from: userId });
    });

    // ─── END CONSULTATION ────────────────────────────────────────
    socket.on('end_consultation', async ({ consultation_id } = {}) => {
      const party = await partyOf(consultation_id);
      if (!party) return;
      await finishConsultation(consultation_id, { by: party });
    });

    // ─── LIVE SESSION ────────────────────────────────────────────
    // Users blocked by the hosting astrologer can't join, chat or tip in their live sessions
    const blockedFromLive = async (sessionId) => {
      const r = await db.query(
        `SELECT 1 FROM live_sessions ls JOIN astrologer_blocked_users b ON b.astrologer_id = ls.astrologer_id
         WHERE ls.id = $1 AND b.user_id = $2`,
        [sessionId, userId]
      ).catch(() => ({ rows: [] }));
      return r.rows.length > 0;
    };

    socket.on('join_live', async ({ session_id }) => {
      if (await blockedFromLive(session_id)) {
        return socket.emit('error', { message: 'This live session is not available to you.', code: 'blocked' });
      }
      socket.join(`live:${session_id}`);
      socket.liveSessionId = session_id;
      const count = io.sockets.adapter.rooms.get(`live:${session_id}`)?.size || 0;
      io.to(`live:${session_id}`).emit('viewer_count', { count });
      await db.query('UPDATE live_sessions SET viewer_count = $1 WHERE id = $2', [count, session_id]).catch(() => {});
    });

    socket.on('leave_live', async ({ session_id }) => {
      socket.leave(`live:${session_id}`);
      socket.liveSessionId = null;
      const count = io.sockets.adapter.rooms.get(`live:${session_id}`)?.size || 0;
      io.to(`live:${session_id}`).emit('viewer_count', { count });
      await db.query('UPDATE live_sessions SET viewer_count = $1 WHERE id = $2', [count, session_id]).catch(() => {});
    });

    socket.on('send_tip', async ({ session_id, amount, message }) => {
      try {
        if (await blockedFromLive(session_id)) return socket.emit('error', { message: 'This live session is not available to you.', code: 'blocked' });
        // Amount must be a positive whole-rupee value (a negative "tip" would credit the sender)
        const tipAmount = Number(amount);
        if (!Number.isFinite(tipAmount) || tipAmount < 1 || tipAmount > 100000 || Math.round(tipAmount) !== tipAmount) {
          return socket.emit('error', { message: 'Enter a valid tip amount', code: 'invalid_amount' });
        }
        const live = await db.query(`SELECT id FROM live_sessions WHERE id = $1 AND status = 'live'`, [session_id]).catch(() => ({ rows: [] }));
        if (!live.rows.length) return socket.emit('error', { message: 'This live session has ended.', code: 'live_not_active' });

        // Debit atomically (no check-then-update race) and keep a wallet history entry
        const client = await db.pool.connect();
        let debited = null;
        try {
          await client.query('BEGIN');
          const w = await client.query(
            'UPDATE wallets SET balance = balance - $1, total_spent = total_spent + $1 WHERE user_id = $2 AND balance >= $1 RETURNING id, balance',
            [tipAmount, userId]
          );
          if (w.rows.length) {
            debited = w.rows[0];
            await client.query(
              `INSERT INTO wallet_transactions (wallet_id, user_id, type, amount, balance_before, balance_after, description, reference_id, reference_type)
               VALUES ($1, $2, 'debit', $3, $4, $5, 'Live session tip', $6, 'live_tip')`,
              [debited.id, userId, tipAmount, parseFloat(debited.balance) + tipAmount, debited.balance, session_id]
            );
            await client.query('INSERT INTO live_tips (session_id, user_id, amount, message) VALUES ($1, $2, $3, $4)', [session_id, userId, tipAmount, message]);
            await client.query('UPDATE live_sessions SET total_tips = total_tips + $1 WHERE id = $2', [tipAmount, session_id]);
          }
          await client.query('COMMIT');
        } catch (e) {
          await client.query('ROLLBACK').catch(() => {});
          throw e;
        } finally {
          client.release();
        }
        if (!debited) return socket.emit('error', { message: 'Insufficient balance' });
        amount = tipAmount;

        io.to(`live:${session_id}`).emit('new_tip', {
          user: socket.user.name,
          amount,
          message,
        });
      } catch (err) {
        console.error('Tip error:', err);
      }
    });

    socket.on('live_chat', async ({ session_id, message }) => {
      if (await blockedFromLive(session_id)) return;
      const check = detectContactInfo(message);
      if (check.blocked) {
        await db.query(
          `INSERT INTO rule_violations (user_id, role, astrologer_id, violation_type, detected, content, channel)
           VALUES ($1, $2, $3, 'contact_sharing', $4, $5, 'live_chat')`,
          [userId, socket.astrologerId ? 'astrologer' : 'user', socket.astrologerId || null, check.detected, String(message).slice(0, 2000)]
        ).catch(err => console.error('[violation] insert failed:', err.message));
        return socket.emit('message_blocked', { session_id, reason: 'contact_sharing', detected: check.detected, message: blockedMessageText(check.detected) });
      }
      io.to(`live:${session_id}`).emit('live_chat_message', {
        user: socket.user.name,
        message,
        timestamp: new Date(),
      });
    });

    // ─── DISCONNECT ──────────────────────────────────────────────
    socket.on('disconnect', async () => {
      // Update live viewer count if socket was in a live room
      if (socket.liveSessionId) {
        // Socket is removed from rooms before disconnect fires, so size is already decremented
        const count = io.sockets.adapter.rooms.get(`live:${socket.liveSessionId}`)?.size || 0;
        io.to(`live:${socket.liveSessionId}`).emit('viewer_count', { count });
        await db.query('UPDATE live_sessions SET viewer_count = $1 WHERE id = $2', [count, socket.liveSessionId]).catch(() => {});
      }

      if (socket.astrologerId) {
        const astrologerId = socket.astrologerId;
        // Only go offline once the LAST socket for this astrologer is gone, and
        // only after a short grace period so a reconnect doesn't flicker offline.
        if (!isAstrologerConnected(astrologerId) && !offlineTimers.has(astrologerId)) {
          offlineTimers.set(astrologerId, setTimeout(async () => {
            offlineTimers.delete(astrologerId);
            if (isAstrologerConnected(astrologerId)) return;
            await db.query('UPDATE astrologers SET is_online = false WHERE id = $1', [astrologerId]).catch(() => {});
            await broadcastAstrologerStatus(astrologerId).catch(() => {});
            // Host app gone for good: close their live session(s) so it isn't left
            // listed as live (and taking tips) with nobody broadcasting.
            const lives = await db.query(
              `UPDATE live_sessions SET status = 'ended', ended_at = NOW(),
                 duration_seconds = EXTRACT(EPOCH FROM (NOW() - COALESCE(started_at, NOW())))::INTEGER
               WHERE astrologer_id = $1 AND status = 'live' RETURNING id`,
              [astrologerId]
            ).catch(() => ({ rows: [] }));
            for (const { id } of lives.rows) io.to(`live:${id}`).emit('live_ended', { session_id: id, reason: 'host_disconnected' });
          }, OFFLINE_GRACE_MS));
        }

        // Astrologer dropped mid-session: give them RECONNECT_GRACE_MS to come back,
        // then end it. Billing is per completed minute, so nothing needs refunding;
        // the ₹1 minimum is waived because the astrologer left.
        if (!isAstrologerConnected(astrologerId)) {
          const act = await db.query(`SELECT id FROM consultations WHERE astrologer_id = $1 AND status = 'active'`, [astrologerId]).catch(() => ({ rows: [] }));
          for (const { id } of act.rows) {
            scheduleDisconnectEnd(id, async () => !isAstrologerConnected(astrologerId), 'astrologer_disconnected', true);
          }
        }
      }
      // If user disconnects mid-session, end the active consultation
      if (!socket.astrologerId && socket.consultationId) {
        const cid = socket.consultationId;
        if (billingEngines.get(cid)) {
          // Active session: brief network drops / app backgrounding shouldn't kill a
          // paid consultation — end it only if the user hasn't rejoined in time.
          scheduleDisconnectEnd(cid, async () => !(await userInRoom(cid, userId)), 'user_disconnected', false);
        } else {
          transcription.stop(cid).catch(() => {});
          await recordEnd(cid, 'user_disconnected', 'system');
          // Still waiting for the astrologer: cancel it (frees the queue and closes their popup)
          if (!(await cancelQueued(socket.consultationId, 'user_disconnected', 'system'))) {
            // Active but not billing yet (e.g. a chat that had not started)
            await db.query(
              `UPDATE consultations SET status = 'completed', ended_at = NOW() WHERE id = $1 AND status = 'active'`,
              [socket.consultationId]
            ).catch(() => {});
          }
          io.emitToParties(socket.consultationId, 'consultation_ended', {
            consultation_id: socket.consultationId,
            reason: 'user_disconnected',
          });
          activeRooms.delete(socket.consultationId);
        }
      }

      onlineUsers.delete(userId);
    });
  });
}

module.exports = { initSocket };
