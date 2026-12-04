// Endpoints behind the Dec 2026 feature batch, shared with the mobile apps
// (backend/src/routes/features.js, coupons.js, poojas.js).
import { api } from './api'

const list = (res) => (Array.isArray(res?.data) ? res.data : [])

// ── Store (shops.grahvarta.com) & tutorials ────────────────────────────────
export const SHOP_URL = 'https://shops.grahvarta.com'

export async function fetchStoreProducts(limit = 8) {
  const res = await api.get(`/api/store/products?limit=${limit}`)
  return list(res)
}

export async function fetchTutorials() {
  const res = await api.get('/api/tutorials?audience=user')
  return list(res)
}

// ── Coupons & referrals ─────────────────────────────────────────────────────
export async function fetchHomeCoupons() {
  const res = await api.get('/api/coupons/home', { auth: true })
  return list(res)
}

export async function fetchMyCoupons() {
  const res = await api.get('/api/coupons', { auth: true })
  return res?.data || {}
}

export async function validateCoupon(body) {
  const res = await api.post('/api/coupons/validate', body, { auth: true })
  return res?.data
}

export async function fetchMyReferral() {
  const res = await api.get('/api/referrals/me', { auth: true })
  return res?.data
}

export async function checkReferralCode(code) {
  const res = await api.post('/api/referrals/check', { code })
  return res?.data
}

export async function fetchAstrologerCode(astrologerId) {
  const res = await api.get(`/api/astrologer-code/${encodeURIComponent(astrologerId)}`)
  return res?.data || null
}

export async function fetchChatCard(astrologerId) {
  const res = await api.get(`/api/chat-card?astrologer_id=${encodeURIComponent(astrologerId)}`, { auth: true })
  return res?.data || null
}

// ── Poojas ──────────────────────────────────────────────────────────────────
export async function fetchPoojas() {
  const res = await api.get('/api/poojas')
  return { poojas: list(res), categories: Array.isArray(res?.categories) ? res.categories : [] }
}

export async function fetchPooja(idOrSlug) {
  const res = await api.get(`/api/poojas/${encodeURIComponent(idOrSlug)}`)
  return res?.data
}

export async function bookPooja(id, body) {
  const res = await api.post(`/api/poojas/${id}/book`, body, { auth: true })
  return res?.data
}

export async function fetchMyPoojaBookings() {
  const res = await api.get('/api/poojas/bookings/mine', { auth: true })
  return list(res)
}

export async function cancelPoojaBooking(id) {
  return api.post(`/api/poojas/bookings/${id}/cancel`, undefined, { auth: true })
}

export async function fetchPoojaCare(id) {
  const res = await api.get(`/api/poojas/bookings/${id}/care`, { auth: true })
  return res?.data || { feedback: null, support: [] }
}

export async function submitPoojaFeedback(id, rating, comment) {
  return api.post(`/api/poojas/bookings/${id}/feedback`, { rating, comment }, { auth: true })
}

export async function createPoojaSupport(id, message) {
  return api.post(`/api/poojas/bookings/${id}/support`, { message }, { auth: true })
}

// ── Pending invite code (from /register?ref=CODE or an invite link) ─────────
const REF_KEY = 'grahvarta_ref_code'

export function rememberRefCode(code) {
  const c = String(code || '').trim().toUpperCase()
  if (!/^[A-Z0-9]{4,16}$/.test(c)) return
  try { localStorage.setItem(REF_KEY, c) } catch { /* storage unavailable */ }
}

export function pendingRefCode() {
  try { return localStorage.getItem(REF_KEY) || '' } catch { return '' }
}

export function clearRefCode() {
  try { localStorage.removeItem(REF_KEY) } catch { /* storage unavailable */ }
}
