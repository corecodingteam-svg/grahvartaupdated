// P1/P2 API-level cases (local stack only).
import * as L from './lib.mjs';
import { execFileSync } from 'child_process';
const { record, safe, post, get, put, patch, del, sleep } = L;
const tok = await L.admin();

// Seed an unlocked report for a user directly (report generation needs a key we don't have locally)
async function seedUnlock(user, { familyMemberId = null } = {}) {
  const c = await post('/admin/reports', { name: 'QA Seed Report ' + L.uniq(), category: 'career', description: 'seed', inclusions: ['Career'] }, { token: tok });
  const reportId = c.body.data.id;
  const unlockId = L.sql(`INSERT INTO report_unlocks (user_id, report_id, family_member_id, unlock_method, ai_content)
    VALUES ('${user.id}', '${reportId}', ${familyMemberId ? `'${familyMemberId}'` : 'NULL'}, 'free', '## Career\nSeeded report body for QA') RETURNING id`).split('\n')[0];
  return { reportId, unlockId };
}

// ── AA-PRF-01: astrologer edits bio from own profile (app sends PUT /auth/profile {bio}) ──
await safe('AA-PRF-01', async () => {
  const a = await L.makeAstrologer();
  const before = L.sql(`SELECT name, date_of_birth, birth_place FROM users WHERE id='${a.id}'`);
  const r = await put('/auth/profile', { bio: 'Twenty years of Vedic practice' }, { token: a.token });
  const after = L.sql(`SELECT name, date_of_birth, birth_place FROM users WHERE id='${a.id}'`);
  const bio = L.sql(`SELECT bio FROM astrologers WHERE id='${a.astroId}'`);
  const pub = await get(`/astrologers/${a.astroId}`);
  const ok = r.status === 200 && before === after && bio === 'Twenty years of Vedic practice' && JSON.stringify(pub.body).includes('Twenty years');
  record('AA-PRF-01', ok ? 'Pass' : 'Fail', `PUT /auth/profile {bio} → ${r.status}; user name/DOB/place before "${before}" after "${after}"; astrologers.bio="${bio}"; shown on public profile=${JSON.stringify(pub.body).includes('Twenty years')}`,
    ok ? '' : 'The own-profile bio edit does not save the bio and wipes fields that were not sent');
});

// ── Reports with a seeded unlock ──
await safe('AD-REP-03', async () => {
  const u = await L.registerUser();
  const { reportId, unlockId } = await seedUnlock(u);
  const d = await del(`/admin/reports/${reportId}`, { token: tok });
  const open = await get(`/reports/unlocked/${unlockId}`, { token: u.token });
  const list = await get('/reports/unlocked', { token: u.token });
  const ok = (d.status >= 400 && open.status === 200) || (d.status === 200 && open.status === 200);
  record('AD-REP-03', ok ? 'Pass' : 'Fail', `delete report with an existing unlock → ${d.status} "${d.body.message || ''}"; user opens unlocked copy → ${open.status}; unlocked list → ${list.status}, ${(list.body.data || []).length} item(s)`,
    ok ? '' : 'Deleting a report removes reports users already paid for');
});
await safe('UA-REP-07', async () => {
  const u = await L.registerUser();
  const { reportId } = await seedUnlock(u);
  const r = await post('/reports/review', { report_id: reportId, rating: 4, review_text: 'Accurate and detailed' }, { token: u.token });
  const bad = await post('/reports/review', { report_id: reportId, rating: 9, review_text: 'x' }, { token: u.token });
  const stranger = await L.registerUser();
  const notMine = await post('/reports/review', { report_id: reportId, rating: 5, review_text: 'fake' }, { token: stranger.token });
  record('UA-REP-07', r.status < 300 && bad.status >= 400 && notMine.status >= 400 ? 'Pass' : 'Fail',
    `review own unlocked report → ${r.status}; rating 9 → ${bad.status}; review a report you never unlocked → ${notMine.status} "${notMine.body.message || ''}"`);
});
await safe('UA-REP-10', async () => {
  const u = await L.registerUser(); await L.credit(u.id, 1000);
  const c = await post('/admin/reports', { name: 'QA Toggle ' + L.uniq(), category: 'career' }, { token: tok });
  await post(`/admin/reports/${c.body.data.id}/toggle`, {}, { token: tok }); // deactivate
  const b0 = L.userBal(u.id);
  const r = await post('/reports/unlock', { report_id: c.body.data.id, language: 'English' }, { token: u.token });
  record('UA-REP-10', r.status >= 400 && r.status !== 503 && L.userBal(u.id) === b0 ? 'Pass' : 'Fail', `unlock a deactivated report → ${r.status} "${r.body.message || ''}"; balance unchanged=${L.userBal(u.id) === b0}`);
});
await safe('UA-FAM-04', async () => {
  const u = await L.registerUser();
  const fm = await post('/family-members', { name: 'Brother', relationship: 'Brother', date_of_birth: '1995-02-02' }, { token: u.token });
  const { unlockId } = await seedUnlock(u, { familyMemberId: fm.body.data.id });
  const d = await del(`/family-members/${fm.body.data.id}`, { token: u.token });
  const open = await get(`/reports/unlocked/${unlockId}`, { token: u.token });
  record('UA-FAM-04', open.status === 200 ? 'Pass' : 'Fail', `delete family member used in an unlocked report → ${d.status}; report still opens → ${open.status}`);
});

// ── Ban loop (both parties) ──
await safe('E2E-BAN-01', async () => {
  const p = await L.pair({ balance: 100 });
  await post(`/admin/users/${p.user.id}/ban`, {}, { token: tok });
  await post(`/admin/astrologers/${p.astro.astroId}/ban`, { reason: 'QA' }, { token: tok });
  p.us.emit('request_consultation', { astrologer_id: p.astro.astroId, type: 'chat' });
  await sleep(1500);
  const uEvents = p.us.events.map((e) => e.ev).filter((e) => e !== 'astrologer_availability');
  const uProfile = await get('/auth/profile', { token: p.user.token });
  const aOnline = await patch('/astrologers/availability', { is_available: true }, { token: p.astro.token });
  const uLogin = await L.login(p.user.email, p.user.password);
  const aLogin = await L.login(p.astro.email, p.astro.password, 'astrologer');
  await post(`/admin/users/${p.user.id}/unban`, {}, { token: tok });
  await post(`/admin/astrologers/${p.astro.astroId}/unban`, {}, { token: tok });
  const uLogin2 = await L.login(p.user.email, p.user.password);
  const aOnline2 = await patch('/astrologers/availability', { is_available: true }, { token: p.astro.token });
  const ok = uProfile.status === 403 && uLogin.status === 403 && aOnline.status === 403 && aLogin.status === 403 && uLogin2.status === 200 && aOnline2.status === 200;
  record('E2E-BAN-01', ok ? 'Pass' : 'Fail', `after banning both: user API → ${uProfile.status}, user login → ${uLogin.status}, user request events [${uEvents.join(', ') || 'none'}]; astrologer go-online → ${aOnline.status}, login → ${aLogin.status}. After unban: user login → ${uLogin2.status}, astrologer online → ${aOnline2.status}`);
  p.us.disconnect(); p.as.disconnect();
});

// ── Same astrologer on two devices ──
await safe('AA-REQ-15', async () => {
  const a = await L.makeAstrologer(); await L.goOnline(a);
  const d1 = L.sock(a.token, 'astrologer'), d2 = L.sock(a.token, 'astrologer'); await d1.ready; await d2.ready;
  const u = await L.registerUser(); await L.credit(u.id, 100);
  const us = L.sock(u.token, 'user'); await us.ready;
  us.emit('request_consultation', { astrologer_id: a.astroId, type: 'chat' });
  const r1 = await d1.waitFor('new_consultation_request'); await d2.waitFor('new_consultation_request');
  d1.emit('accept_consultation', { consultation_id: r1.consultation_id });
  d2.emit('accept_consultation', { consultation_id: r1.consultation_id });
  await sleep(2000);
  const engines = +L.sql(`SELECT count(*) FROM consultations WHERE id='${r1.consultation_id}' AND status='active'`);
  const d2Told = d2.events.some((e) => e.ev === 'consultation_started' || e.ev === 'consultation_ended');
  record('AA-REQ-15', engines === 1 && d2Told ? 'Pass' : 'Fail', `both devices got the request; both tapped Accept → ${engines} active session; second device was told the request was taken=${d2Told}`);
  us.emit('end_consultation', { consultation_id: r1.consultation_id });
  await sleep(500); us.disconnect(); d1.disconnect(); d2.disconnect();
});

// ── Live host app killed ──
await safe('AA-LIVE-05', async () => {
  const a = await L.makeAstrologer(); await L.goOnline(a);
  const host = L.sock(a.token, 'astrologer'); await host.ready;
  const c = await post('/live/sessions', { title: 'Host crash test' }, { token: a.token });
  const sid = c.body.data.id;
  await patch(`/live/sessions/${sid}/start`, {}, { token: a.token });
  host.emit('join_live', { session_id: sid });
  const u = await L.registerUser(); const v = L.sock(u.token, 'user'); await v.ready;
  v.emit('join_live', { session_id: sid });
  await sleep(800);
  host.disconnect(); // app killed
  const ended = await v.waitFor('live_ended', 40000).catch(() => null);
  const st = L.sql(`SELECT status FROM live_sessions WHERE id='${sid}'`);
  record('AA-LIVE-05', st === 'ended' && ended ? 'Pass' : 'Fail', `host app killed → after the reconnect window session status ${st}; viewers told=${!!ended}`,
    st === 'ended' ? '' : 'A live session stays "live" (listed to users, accepting tips) after the host disappears');
  v.disconnect();
});

// ── Uploads ──
const bigFile = (mb) => new Blob([new Uint8Array(mb * 1024 * 1024)], { type: 'image/jpeg' });
async function upload(path, field, blob, name, token) {
  const fd = new FormData(); fd.append(field, blob, name);
  const r = await fetch(L.API + path, { method: 'POST', headers: token ? { Authorization: `Bearer ${token}` } : {}, body: fd });
  let j = {}; try { j = await r.json(); } catch {}
  return { status: r.status, body: j };
}
await safe('UA-CHT-15', async () => {
  const u = await L.registerUser();
  const big = await upload('/consultations/upload-image', 'image', bigFile(20), 'big.jpg', u.token);
  const pdf = await upload('/consultations/upload-image', 'image', new Blob(['%PDF-1.4 fake'], { type: 'application/pdf' }), 'doc.pdf', u.token);
  const ok = big.status >= 400 && big.status < 500 && pdf.status >= 400 && pdf.status < 500;
  record('UA-CHT-15', ok ? 'Pass' : 'Fail', `20 MB image → ${big.status} "${big.body.message || ''}"; PDF → ${pdf.status} "${pdf.body.message || ''}"`, 'HEIC is accepted by design (server allows image/heic)');
});
await safe('UA-PRF-04', async () => {
  const u = await L.registerUser();
  const big = await upload('/auth/avatar', 'avatar', bigFile(25), 'huge.jpg', u.token);
  const av = L.sql(`SELECT coalesce(avatar_url,'') FROM users WHERE id='${u.id}'`);
  record('UA-PRF-04', big.status >= 400 && big.status < 500 ? 'Pass' : 'Fail', `25 MB avatar → ${big.status} "${big.body.message || ''}"; avatar unchanged ("${av}")`);
  const a = await L.makeAstrologer();
  const big2 = await upload('/auth/avatar', 'avatar', bigFile(25), 'huge.jpg', a.token);
  record('AA-REG-06', big2.status >= 400 && big2.status < 500 ? 'Pass' : 'Fail', `astrologer 25 MB avatar → ${big2.status} "${big2.body.message || ''}"`, 'Network-drop variant needs a device');
});
await safe('AG-REG-06', async () => {
  const big = await upload('/hirings/upload-photo', 'photo', bigFile(25), 'huge.jpg');
  const pdf = await upload('/hirings/upload-photo', 'photo', new Blob(['%PDF'], { type: 'application/pdf' }), 'doc.pdf');
  record('AG-REG-06', big.status >= 400 && big.status < 500 && pdf.status >= 400 && pdf.status < 500 ? 'Pass' : 'Fail', `25 MB photo → ${big.status} "${big.body.message || ''}"; PDF → ${pdf.status} "${pdf.body.message || ''}"`);
});

// ── Push token refresh on reinstall ──
await safe('UA-NTF-04', async () => {
  const u = await L.registerUser();
  const a = await post('/live/push-token', { token: 'fcm-old-' + L.uniq(), platform: 'ios', app_type: 'user_app' }, { token: u.token });
  const b = await post('/live/push-token', { token: 'fcm-new-' + L.uniq(), platform: 'ios', app_type: 'user_app' }, { token: u.token });
  const rows = L.sql(`SELECT token FROM push_tokens WHERE user_id='${u.id}'`).split('\n').filter(Boolean);
  const bad = await post('/live/push-token', { token: 'x', platform: 'ios', app_type: 'nonsense' }, { token: u.token });
  L.results._badAppType = bad.status;
  record('UA-NTF-04', bad.status === 400 && a.status < 300 && b.status < 300 && rows.length === 1 && rows[0].startsWith('fcm-new') ? 'Pass' : 'Fail', `register old token → ${a.status}, new token after reinstall → ${b.status}; stored tokens: ${rows.join(', ')}; invalid app_type → ${bad.status}`, 'Delivery itself needs FCM credentials');
});

// ── Offer removed before payment ──
await safe('UA-WAL-12', async () => {
  const amt = 1000 + Math.floor(Math.random() * 9000);
  const o = await post('/admin/recharge-offers', { amount: amt, bonus_percent: 20 }, { token: tok });
  const u = await L.registerUser();
  const withOffer = await post('/wallet/add-money/order', { amount: amt }, { token: u.token });
  await del(`/admin/recharge-offers/${o.body.data.id}`, { token: tok });
  const after = await post('/wallet/add-money/order', { amount: amt }, { token: u.token });
  record('UA-WAL-12', Math.abs(withOffer.body.data?.wallet_credit - amt * 1.2) < 0.01 && after.body.data?.wallet_credit === amt ? 'Pass' : 'Fail',
    `₹${amt} with 20% offer → credit ₹${withOffer.body.data?.wallet_credit}; offer deleted, new order → credit ₹${after.body.data?.wallet_credit} (no stale bonus)`, 'An order created before deletion keeps the bonus it was quoted');
});

// ── Credential email fails on activation ──
await safe('AD-HIR-07', async () => {
  const email = `agent.mail.${L.uniq()}@local.test`, phone = '+91' + (9100000000 + Math.floor(Math.random() * 89999999)), device = 'dev-' + L.uniq();
  await post('/hirings/send-otp', { email, phone, device_id: device });
  const code = await L.latestOtpAfter(email);
  const v = await post('/hirings/verify-otp', { email, otp: code });
  const app = await post('/hirings/apply', { phone, email, device_id: device, email_verification_token: v.body.data.verification_token, name: 'Mail Fail', dob: '1988-01-01', gender: 'Male', languages: ['Hindi'], about_me: 'x', hours_available: 4 });
  await patch(`/admin/hirings/${app.body.data.id}`, { status: 'activated' }, { token: tok });
  execFileSync('docker', ['stop', 'gv-test-mail-1']);
  const act = await post(`/admin/hirings/${app.body.data.id}/activate-as-astrologer`, {}, { token: tok });
  execFileSync('docker', ['start', 'gv-test-mail-1']); await sleep(2000);
  const resend = await post(`/admin/hirings/${app.body.data.id}/resend-email`, {}, { token: tok });
  await sleep(1500);
  const got = (await L.mailFor(email)).some((m) => /welcome/i.test(m.Subject || ''));
  record('AD-HIR-07', act.status === 200 && act.body.email_sent === false && resend.status === 200 && got ? 'Pass' : 'Fail',
    `mail down → activate ${act.status} "${act.body.message}"; mail back → resend ${resend.status}; welcome email arrived=${got}`);
  L.results._mailFailApp = { id: app.body.data.id, phone, device };
});

// ── Agent application deleted on server ──
await safe('AG-DSH-03', async () => {
  const x = L.results._mailFailApp;
  L.sql(`DELETE FROM agent_hirings WHERE id='${x.id}'`);
  const st = await get(`/hirings/status?phone=${encodeURIComponent(x.phone)}&device_id=${x.device}`);
  record('AG-DSH-03', st.status === 404 || st.body.data == null ? 'Pass' : 'Fail', `status API after deletion → ${st.status} ${JSON.stringify(st.body).slice(0, 80)}`, 'App shows "No Application Found" for this response (checked on simulator)');
});
L.save();
process.exit(0);
