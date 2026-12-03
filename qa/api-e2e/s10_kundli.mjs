// Chat birth details → "Open Kundli" via KundliPro (multi-tenant). LOCAL STACK ONLY.
// Needs the backend started with KUNDLI_PRO_URL / KUNDLI_PRO_CLIENT_ID + KUNDLI_PRO_CLIENT_SECRET pointing at a KundliPro
// instance that has a "grahvarta" tenant.
import { get, post, put, BASE, registerUser, credit, makeAstrologer, goOnline, sock } from './lib.mjs';

let pass = 0, fail = 0;
const check = (n, ok, info = '') => { if (ok) { pass++; console.log(`✅ ${n}`); } else { fail++; console.log(`❌ ${n} ${info}`); } };

const user = await registerUser('Kundli User');
await credit(user.id, 200);
const places = await get('/kundli/places?q=Lucknow', { token: user.token });
const lko = places.body.data?.[0];
check('place search returns lat/lon/timezone', places.status === 200 && lko?.lat && lko?.tz === 'Asia/Kolkata', JSON.stringify(places.body).slice(0, 200));

const astro = await makeAstrologer();
await goOnline(astro);
const as = sock(astro.token, 'astrologer'); await as.ready;
const us = sock(user.token, 'user'); await us.ready;
const intake = { name: 'Ravi Kumar', gender: 'male', dob: '1990-05-15', tob: '10:30', place: lko.label, lat: lko.lat, lon: lko.lon, tz: lko.tz };
us.emit('request_consultation', { astrologer_id: astro.astroId, type: 'chat', intake });
const rq = await as.waitFor('new_consultation_request', 8000);
as.emit('accept_consultation', { consultation_id: rq.consultation_id });
await us.waitFor('consultation_started', 8000);

const t0 = Date.now();
const k = await get(`/kundli/consultation/${rq.consultation_id}`, { token: astro.token });
const s = k.body.data?.summary;
check('astrologer opens the full kundli', k.status === 200 && s?.basics?.lagna && s.planets.length >= 10 && s.dasha.current.length === 3, JSON.stringify(k.body).slice(0, 300));
console.log(`   first fetch ${Date.now() - t0} ms · lagna ${s?.basics?.lagna} · moon ${s?.basics?.moon_sign} · ${s?.basics?.nakshatra} · dasha ${s?.dasha?.current?.map(d => d.lord).join('/')}`);
check('kundli has panchang, doshas, yogas, vargas, ashtakavarga', !!(s?.panchang?.tithi && s.doshas.length && s.yogas.length && s.vargas.length >= 16 && s.ashtakavarga.length === 12));
const t1 = Date.now();
const k2 = await get(`/kundli/consultation/${rq.consultation_id}`, { token: user.token });
check('user can open the same kundli (served from cache)', k2.status === 200 && k2.body.data.summary.basics.lagna === s.basics.lagna, `${Date.now() - t1} ms`);
console.log(`   cached fetch ${Date.now() - t1} ms`);

const img = await fetch(`${BASE}/api/kundli/consultation/${rq.consultation_id}/image?division=9&style=south`, { headers: { Authorization: `Bearer ${astro.token}` } });
const svg = await img.text();
check('chart image (D9, South Indian) is SVG', img.status === 200 && img.headers.get('content-type').includes('svg') && svg.includes('<svg'), `${img.status}`);

const stranger = await registerUser('Stranger');
const denied = await get(`/kundli/consultation/${rq.consultation_id}`, { token: stranger.token });
check('someone else cannot open it', denied.status === 404);

const upd = await put(`/kundli/consultation/${rq.consultation_id}/intake`, { ...intake, tob: '11:15' }, { token: user.token });
const pushed = await as.waitFor('consultation_intake', 5000).catch(() => null);
check('user edits birth details → astrologer gets the update', upd.status === 200 && pushed?.intake?.tob === '11:15');

const noPlace = await post('/kundli', { name: 'X', dob: '1990-01-01', place: 'Somewhere' }, { token: user.token });
check('kundli without a picked place asks to pick it', noPlace.status === 400 && noPlace.body.code === 'kundli_missing_place', JSON.stringify(noPlace.body));
const own = await post('/kundli', intake, { token: user.token });
check('own kundli from details', own.status === 200 && own.body.data.summary.basics.lagna);

console.log(`\n${pass} passed, ${fail} failed`);
as.close(); us.close();
process.exit(fail ? 1 : 0);
