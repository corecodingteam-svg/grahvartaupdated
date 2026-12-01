// Coupons, advance (scheduled) sessions, pooja bookings, chat intake. LOCAL STACK ONLY.
//   node s9_coupons_bookings.mjs
import {
  get, post, put, patch, admin, registerUser, credit, makeAstrologer, goOnline, sock, sleep, uniq, sql, userBal, astroBal,
} from './lib.mjs';

let pass = 0, fail = 0;
const check = (name, ok, info = '') => {
  if (ok) { pass++; console.log(`✅ ${name}`); } else { fail++; console.log(`❌ ${name} ${info}`); }
};
const iso = (msFromNow) => new Date(Date.now() + msFromNow).toISOString();

const A = await admin();
const T = { token: A };
const tag = uniq().toUpperCase();

// ── Coupons: admin CRUD ─────────────────────────────────────────────────────
const mk = async (body) => {
  const r = await post('/admin/coupons', { title: body.code, starts_at: iso(-60000), ...body, code: body.code + tag }, T);
  if (r.status !== 201) console.log('create coupon failed', body.code, r.body);
  return r.body.data;
};
const RECH = await mk({ code: 'RECH20', applies_to: 'recharge', discount_type: 'percent', discount_value: 20, max_discount: 15, category: 'festival', festival_name: 'Diwali' });
const FREE = await mk({ code: 'FREE1', applies_to: 'consultation', discount_type: 'free_minutes', discount_value: 1 });
const SCHED = await mk({ code: 'SCHED50', applies_to: 'scheduled_session', discount_type: 'flat', discount_value: 50, category: 'scheduled_session' });
const POOJA = await mk({ code: 'POOJA10', applies_to: 'pooja', discount_type: 'percent', discount_value: 10 });
const ONE = await mk({ code: 'ONLYONE', applies_to: 'recharge', discount_type: 'flat', discount_value: 25, max_uses: 1 });
const SOON = await mk({ code: 'SOON', applies_to: 'recharge', discount_type: 'flat', discount_value: 10, starts_at: iso(86400000) });
const OLD = await mk({ code: 'OLD', applies_to: 'recharge', discount_type: 'flat', discount_value: 10, starts_at: iso(-2 * 86400000), expires_at: iso(-86400000) });
check('admin creates 7 coupons', [RECH, FREE, SCHED, POOJA, ONE, SOON, OLD].every(Boolean));

const bad = await post('/admin/coupons', { code: 'BAD' + tag, title: 'x', applies_to: 'recharge', discount_type: 'free_minutes', discount_value: 2 }, T);
check('free minutes refused for recharge coupons', bad.status === 400, JSON.stringify(bad.body));
const dup = await post('/admin/coupons', { code: 'rech20' + tag.toLowerCase(), title: 'x', applies_to: 'recharge', discount_type: 'flat', discount_value: 2 }, T);
check('duplicate code (any case) refused', dup.status === 409);
const list = await get('/admin/coupons?q=' + tag, T);
const states = Object.fromEntries(list.body.data.map(c => [c.code.replace(tag, ''), c.state]));
check('admin list shows live / upcoming / expired', states.RECH20 === 'live' && states.SOON === 'upcoming' && states.OLD === 'expired', JSON.stringify(states));

// ── Coupons: user side ──────────────────────────────────────────────────────
const u1 = await registerUser('Coupon User');
const mine = await get('/coupons', { token: u1.token });
const codes = (arr) => arr.map(c => c.code);
check('Get Coupons: available has live coupons', codes(mine.body.data.available).includes(RECH.code) && !codes(mine.body.data.available).includes(OLD.code));
check('Get Coupons: upcoming has future coupon', codes(mine.body.data.upcoming).includes(SOON.code));
const home = await get('/coupons/home');
check('home banner (guest) lists live coupons', home.status === 200 && codes(home.body.data).includes(RECH.code) && !codes(home.body.data).includes(SOON.code));
const wrong = await post('/coupons/validate', { code: SCHED.code, context: 'recharge', amount: 100 }, { token: u1.token });
check('coupon refused in the wrong place', wrong.status === 400 && wrong.body.code === 'coupon_wrong_place', JSON.stringify(wrong.body));
const notyet = await post('/coupons/validate', { code: SOON.code, context: 'recharge', amount: 100 }, { token: u1.token });
check('upcoming coupon refused until it starts', notyet.status === 400 && notyet.body.code === 'coupon_not_started');
const expired = await post('/coupons/validate', { code: OLD.code, context: 'recharge', amount: 100 }, { token: u1.token });
check('expired coupon refused', expired.status === 400 && expired.body.code === 'coupon_expired');

// ── Recharge with coupon (dev gateway) ─────────────────────────────────────
const before = userBal(u1.id) || 0;
const ord = await post('/wallet/add-money/order', { amount: 100, coupon_code: RECH.code.toLowerCase() }, { token: u1.token });
const offerBonus = parseFloat(sql(`SELECT COALESCE((SELECT bonus_percent FROM recharge_offers WHERE amount=100 AND is_active LIMIT 1),0)`));
check('recharge order adds coupon bonus (20% capped at ₹15)', ord.status === 200 && Math.abs(ord.body.data.wallet_credit - (100 + offerBonus + 15)) < 0.01, JSON.stringify(ord.body.data));
const ver = await post('/wallet/add-money/verify', { order_id: ord.body.data.order_id }, { token: u1.token });
check('recharge credited incl. coupon bonus', ver.status === 200 && Math.abs(userBal(u1.id) - before - (115 + offerBonus)) < 0.01, `bal=${userBal(u1.id)}`);
const again = await post('/wallet/add-money/order', { amount: 100, coupon_code: RECH.code }, { token: u1.token });
check('same coupon cannot be used twice by a user', again.status === 400 && again.body.code === 'coupon_already_used');

// Use limit 1, two users racing: both orders pass validation, only one credit gets the bonus
const ua = await registerUser('Race A'), ub = await registerUser('Race B');
const oa = await post('/wallet/add-money/order', { amount: 50, coupon_code: ONE.code }, { token: ua.token });
const ob = await post('/wallet/add-money/order', { amount: 50, coupon_code: ONE.code }, { token: ub.token });
await Promise.all([
  post('/wallet/add-money/verify', { order_id: oa.body.data.order_id }, { token: ua.token }),
  post('/wallet/add-money/verify', { order_id: ob.body.data.order_id }, { token: ub.token }),
]);
const used = parseInt(sql(`SELECT used_count FROM coupons WHERE id=${ONE.id}`), 10);
const bonusOrders = parseInt(sql(`SELECT COUNT(*) FROM wallet_orders WHERE order_id IN ('${oa.body.data.order_id}','${ob.body.data.order_id}') AND coupon_bonus > 0`), 10);
check('use-limited coupon (max 1) is used exactly once under a race', used === 1 && bonusOrders === 1, `used=${used} bonusOrders=${bonusOrders}`);

// ── Chat with free-minute coupon + birth details ────────────────────────────
const astro = await makeAstrologer({ chat: 10, call: 15, video: 20 });
await goOnline(astro);
const as = sock(astro.token, 'astrologer'); await as.ready;
const cu = await registerUser('Chat Coupon');
const cs = sock(cu.token, 'user'); await cs.ready;
const intake = { name: 'Ravi Kumar', gender: 'male', dob: '1990-05-15', tob: '10:30', place: 'Lucknow, Uttar Pradesh, India', lat: 26.8467, lon: 80.9462, tz: 'Asia/Kolkata' };
cs.emit('request_consultation', { astrologer_id: astro.astroId, type: 'chat', coupon_code: FREE.code, intake });
const rq = await as.waitFor('new_consultation_request', 8000);
check('astrologer receives birth details with the request', rq.intake?.name === 'Ravi Kumar' && rq.intake?.age >= 35, JSON.stringify(rq.intake));
as.emit('accept_consultation', { consultation_id: rq.consultation_id });
const started = await cs.waitFor('consultation_started', 8000);
check('session starts with ₹0 balance thanks to the free minute', !!started && started.coupon?.summary?.includes('free'), JSON.stringify(started));
const astroBefore = astroBal(astro.astroId);
await sleep(63000);
cs.emit('end_consultation', { consultation_id: rq.consultation_id });
await cs.waitFor('consultation_ended', 10000);
await sleep(800);
const c1 = sql(`SELECT total_amount, coupon_discount, astrologer_earning FROM consultations WHERE id='${rq.consultation_id}'`).split('|').map(Number);
check('free minute: user paid ₹0, discount ₹10, astrologer earned ₹8', c1[0] === 0 && c1[1] === 10 && c1[2] === 8, JSON.stringify(c1));
check('astrologer wallet credited ₹8', Math.abs(astroBal(astro.astroId) - astroBefore - 8) < 0.01);
check('free-minute coupon recorded once', sql(`SELECT COUNT(*) FROM coupon_redemptions WHERE coupon_id=${FREE.id} AND user_id='${cu.id}'`) === '1');
cs.close();

// ── Advance (scheduled) sessions ───────────────────────────────────────────
const prices = await get('/scheduled-sessions/prices');
const p30 = prices.body.data.find(p => p.type === 'chat' && p.duration_minutes === 30);
check('session prices listed', !!p30, JSON.stringify(prices.body));
const su = await registerUser('Booker');
await credit(su.id, 1000);
const q = await post('/scheduled-sessions/quote', { type: 'chat', duration_minutes: 30, coupon_code: SCHED.code }, { token: su.token });
check('quote applies ₹50 coupon', q.status === 200 && q.body.data.payable === p30.price - 50, JSON.stringify(q.body));
const tooSoon = await post('/scheduled-sessions', { type: 'chat', duration_minutes: 30, scheduled_at: iso(10 * 60000) }, { token: su.token });
check('booking less than 1 h ahead is refused', tooSoon.status === 400);
const balB = userBal(su.id);
const bk = await post('/scheduled-sessions', { type: 'chat', duration_minutes: 30, scheduled_at: iso(65 * 60000), topic: 'career', intake, coupon_code: SCHED.code }, { token: su.token });
check('booking created + paid', bk.status === 201 && bk.body.data.status === 'open' && Math.abs(balB - userBal(su.id) - (p30.price - 50)) < 0.01, JSON.stringify(bk.body).slice(0, 300));
const sid = bk.body.data.id;

// Two astrologers tap "Apply" at the same moment: exactly one wins
const astro2 = await makeAstrologer();
const open1 = await get('/scheduled-sessions/astrologer/open', { token: astro.token });
check('astrologer sees the open session (no birth details yet)', open1.body.data.some(s => s.id === sid && s.intake === null));
const [r1, r2] = await Promise.all([
  post(`/scheduled-sessions/${sid}/apply`, {}, { token: astro.token }),
  post(`/scheduled-sessions/${sid}/apply`, {}, { token: astro2.token }),
]);
const codesApply = [r1.status, r2.status].sort();
check('simultaneous apply: one 200, one 409 already_taken', codesApply[0] === 200 && codesApply[1] === 409 && [r1, r2].some(r => r.body.code === 'already_taken'), JSON.stringify([r1.body, r2.body]));
const winner = r1.status === 200 ? astro : astro2;
const loser = r1.status === 200 ? astro2 : astro;
const det = await get(`/scheduled-sessions/${sid}`, { token: su.token });
check('user sees status assigned + astrologer + timeline', det.body.data.status === 'assigned' && det.body.data.astrologer_name && det.body.data.events.length >= 2);
const mineAstro = await get('/scheduled-sessions/astrologer/mine', { token: winner.token });
check('winning astrologer sees it with birth details', mineAstro.body.data.some(s => s.id === sid && s.intake?.name === 'Ravi Kumar'));
const loserView = await get(`/scheduled-sessions/${sid}`, { token: loser.token });
check('other astrologer can no longer see it', loserView.status === 404);
const wd = await post(`/scheduled-sessions/${sid}/withdraw`, {}, { token: winner.token });
check('withdraw refused within 2 h of start', wd.status === 409);

// Overlap: the winner cannot take a second session at the same time
const bk2 = await post('/scheduled-sessions', { type: 'chat', duration_minutes: 30, scheduled_at: iso(75 * 60000) }, { token: su.token });
const clash = await post(`/scheduled-sessions/${bk2.body.data.id}/apply`, {}, { token: winner.token });
check('overlapping session refused for the same astrologer', clash.status === 409 && clash.body.code === 'time_clash', JSON.stringify(clash.body));
// User cancels an open booking: full refund
const balC = userBal(su.id);
const cx = await post(`/scheduled-sessions/${bk2.body.data.id}/cancel`, {}, { token: su.token });
check('user cancels open booking → refunded', cx.status === 200 && Math.abs(userBal(su.id) - balC - p30.price) < 0.01);

// Join: move the slot to now and leave 70 s of booked time
const winSock = winner === astro ? as : sock(winner.token, 'astrologer');
if (winSock !== as) { await goOnline(winner); await winSock.ready; }
sql(`UPDATE scheduled_sessions SET scheduled_at = NOW(), used_seconds = duration_minutes*60 - 70 WHERE id='${sid}'`);
const us2 = sock(su.token, 'user'); await us2.ready;
const balJoin = userBal(su.id);
us2.emit('request_consultation', { scheduled_session_id: sid });
const rq2 = await winSock.waitFor('new_consultation_request', 8000, d => d.scheduled_session_id === sid);
check('booked astrologer gets the request with birth details', rq2.rate === 0 && rq2.intake?.name === 'Ravi Kumar');
const winBefore = astroBal(winner.astroId);
winSock.emit('accept_consultation', { consultation_id: rq2.consultation_id });
const st2 = await us2.waitFor('consultation_started', 8000);
check('prepaid session started', st2.prepaid_seconds > 0 && st2.prepaid_seconds <= 70, JSON.stringify(st2));
const inprog = await get(`/scheduled-sessions/${sid}`, { token: su.token });
check('status in_progress on both sides', inprog.body.data.status === 'in_progress');
const ended = await us2.waitFor('consultation_ended', 90000);
check('session ends itself when the booked time is over', ended.reason === 'booked_time_over', JSON.stringify(ended));
await sleep(1500);
const fin = await get(`/scheduled-sessions/${sid}`, { token: su.token });
check('booking completed', fin.body.data.status === 'completed', fin.body.data.status);
check('no per-minute charge during a booked session', Math.abs(userBal(su.id) - balJoin) < 0.01);
check('astrologer paid 80% of the full price', Math.abs(astroBal(winner.astroId) - winBefore - p30.price * 0.8) < 0.01, `${astroBal(winner.astroId) - winBefore}`);

// Expiry: an open booking whose time passed is refunded by the cron
const bk3 = await post('/scheduled-sessions', { type: 'voice', duration_minutes: 15, scheduled_at: iso(2 * 3600000) }, { token: su.token });
sql(`UPDATE scheduled_sessions SET scheduled_at = NOW() - INTERVAL '1 minute' WHERE id='${bk3.body.data.id}'`);
const balE = userBal(su.id);
let exp = null;
for (let i = 0; i < 14 && exp !== 'expired'; i++) { await sleep(5000); exp = sql(`SELECT status FROM scheduled_sessions WHERE id='${bk3.body.data.id}'`); }
check('unclaimed booking expires and is refunded', exp === 'expired' && userBal(su.id) > balE, `${exp}`);

// Admin: assign / cancel
const bk4 = await post('/scheduled-sessions', { type: 'video', duration_minutes: 15, scheduled_at: iso(5 * 3600000) }, { token: su.token });
const asg = await post(`/admin/scheduled-sessions/${bk4.body.data.id}/assign`, { astrologer_id: astro2.astroId }, T);
check('admin assigns an astrologer', asg.status === 200 && asg.body.data.status === 'assigned', JSON.stringify(asg.body).slice(0, 200));
const acx = await post(`/admin/scheduled-sessions/${bk4.body.data.id}/cancel`, { reason: 'QA' }, T);
check('admin cancels with refund', acx.status === 200 && acx.body.data.status === 'cancelled' && parseFloat(acx.body.data.refunded_amount) > 0);
const al = await get('/admin/scheduled-sessions', T);
check('admin list with stats', al.status === 200 && al.body.stats && al.body.total >= 4);

// ── Pooja ──────────────────────────────────────────────────────────────────
const pj = await post('/admin/poojas', { name: 'Rudrabhishek ' + tag, price: 1100, category: 'Shiva', duration: '2 hours', benefits: 'Peace\nHealth', short_description: 'QA' }, T);
check('admin creates pooja', pj.status === 201, JSON.stringify(pj.body));
const pl = await get('/poojas');
check('users see the pooja', pl.body.data.some(p => p.id === pj.body.data.id && p.benefits.length === 2));
const pu = await registerUser('Devotee');
await credit(pu.id, 2000);
const pb = await post(`/poojas/${pj.body.data.id}/book`, { devotee_name: 'Sita Devi', gotra: 'Kashyap', sankalp: 'Family health', preferred_date: new Date(Date.now() + 5 * 86400000).toISOString().slice(0, 10), phone: '9876543210', coupon_code: POOJA.code }, { token: pu.token });
check('pooja booked with 10% coupon', pb.status === 201 && parseFloat(pb.body.data.amount_paid) === 990 && Math.abs(userBal(pu.id) - 1010) < 0.01, JSON.stringify(pb.body).slice(0, 200));
const conf = await patch(`/admin/pooja-bookings/${pb.body.data.id}`, { status: 'confirmed', scheduled_for: iso(5 * 86400000), admin_notes: 'Pandit ji will call' }, T);
check('admin confirms pooja booking', conf.status === 200 && conf.body.data.status === 'confirmed');
const myPj = await get('/poojas/bookings/mine', { token: pu.token });
check('user sees confirmed booking with notes', myPj.body.data[0]?.status === 'confirmed' && myPj.body.data[0]?.admin_notes);
const ucx = await post(`/poojas/bookings/${pb.body.data.id}/cancel`, {}, { token: pu.token });
check('user cannot cancel a confirmed pooja', ucx.status === 409);
const acx2 = await patch(`/admin/pooja-bookings/${pb.body.data.id}`, { status: 'cancelled' }, T);
check('admin cancel refunds and frees the coupon', acx2.status === 200 && Math.abs(userBal(pu.id) - 2000) < 0.01 && sql(`SELECT COUNT(*) FROM coupon_redemptions WHERE coupon_id=${POOJA.id} AND user_id='${pu.id}'`) === '0');

// ── Admin permissions: a sub-admin without the section is refused ───────────
const subEmail = `sub.${uniq()}@local.test`;
const sub = await post('/admin/sub-admins', { name: 'QA Sub', email: subEmail, password: 'SubPass#123', permissions: ['users'] }, T);
if (sub.status < 300) {
  const sl = await post('/admin/login', { email: subEmail, password: 'SubPass#123' });
  const st = sl.body?.data?.token;
  const denied = await get('/admin/coupons', { token: st });
  check('sub-admin without "coupons" permission is refused', denied.status === 403, String(denied.status));
}

console.log(`\n${pass} passed, ${fail} failed`);
as.close(); us2.close(); if (winSock !== as) winSock.close();
process.exit(fail ? 1 : 0);
