// The website side of the app's deep links. The same link —
//   https://grahvarta.com/app/TARGET[/ID]
// opens the matching screen in the app when it is installed (Android App Links /
// iOS Universal Links), and lands here otherwise. Keep the targets in step with
// flutter_app/lib/utils/deep_links.dart and backend liveController.withDeepLink.

const SITE_HOSTS = new Set(['grahvarta.com', 'www.grahvarta.com'])

/** Website path for an app target (["pooja", "12"] → "/puja/12"). */
export function webPathFor(target = 'home', id) {
  const enc = id != null && id !== '' ? encodeURIComponent(id) : null
  switch (target) {
    case 'pooja': return enc ? `/puja/${enc}` : '/puja'
    case 'poojas': return '/puja'
    case 'pooja-bookings': return '/account?tab=poojas'
    case 'astrologer':
    case 'chat': return enc ? `/astrologer/profile/${enc}` : '/astrologers'
    case 'astrologers':
    case 'book-session': return '/astrologers'
    case 'coupons': return '/offers'
    case 'refer': return '/offers?tab=refer'
    case 'kundli': return '/kundli'
    case 'horoscope': return '/account?tab=horoscope'
    case 'reports': return '/account?tab=reports'
    case 'bookings': return '/account?tab=consultations'
    case 'wallet': return '/account?tab=wallet'
    case 'notifications': return '/account?tab=notifications'
    case 'live': return enc ? `/live/${enc}` : '/account?tab=live'
    default: return '/'
  }
}

/**
 * Where a link should go on this website: { internal: '/path' } for app / site links,
 * { external: url } for anything else (e.g. the shop), or null if it can't be parsed.
 */
export function resolveLink(url) {
  if (!url) return null
  let u
  try { u = new URL(String(url).trim(), window.location.origin) } catch { return null }
  if (u.protocol === 'grahvarta:') {
    const seg = [u.hostname, ...u.pathname.split('/')].filter(Boolean)
    return { internal: webPathFor(seg[0], seg[1]) }
  }
  const sameSite = u.origin === window.location.origin || SITE_HOSTS.has(u.hostname)
  if (!sameSite) return { external: u.toString() }
  const seg = u.pathname.split('/').filter(Boolean)
  if (seg[0] === 'app') return { internal: webPathFor(seg[1], seg[2]) }
  return { internal: `${u.pathname}${u.search}${u.hash}` }
}

/** Link a notification opens: its own `data.link`, else one derived from its type (as the backend does for pushes). */
export function notificationLink(n) {
  let data = n?.data
  if (typeof data === 'string') { try { data = JSON.parse(data) } catch { data = {} } }
  data = data || {}
  if (data.link) return data.link
  const type = data.type || n?.type
  const app = (p) => `/app/${p}`
  switch (type) {
    case 'scheduled_session': return app('bookings')
    case 'pooja_booking':
    case 'pooja_support': return app('pooja-bookings')
    case 'wallet_credit': return app('wallet')
    case 'referral_reward': return app('refer')
    case 'report_ready': return app('reports')
    case 'daily_horoscope': return app('horoscope')
    case 'live_started': return data.session_id ? app(`live/${data.session_id}`) : app('live')
    case 'astrologer_message': return data.astrologer_id ? app(`chat/${data.astrologer_id}`) : null
    default: return null
  }
}
