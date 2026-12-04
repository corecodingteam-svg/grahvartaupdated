import { useEffect, useState } from 'react'
import { useSearchParams } from 'react-router-dom'
import toast from 'react-hot-toast'
import { Copy, Gift, Share2, MessageCircle, Mail, MessageSquare, Ticket, Clock, CheckCircle2, Users, Wallet } from 'lucide-react'
import { T } from '@i18n'
import SectionHeading from '../components/ui/SectionHeading'
import Card from '../components/ui/Card'
import { useAuth } from '../context/AuthContext'
import { useOpenLogin } from '../context/RequireAuthContext'
import { fetchMyCoupons, fetchMyReferral } from '../lib/features'
import { setPageMeta } from '../lib/demo'

const TABS = [
  { id: 'coupons', label: 'Coupons' },
  { id: 'refer', label: 'Refer & Earn' },
  { id: 'upcoming', label: 'Upcoming' },
  { id: 'used', label: 'Used' },
]

const rs = (n) => `₹${Number(n || 0).toLocaleString('en-IN', { maximumFractionDigits: 2 })}`
const fmtDate = (d) => (d ? new Date(d).toLocaleDateString('en-IN', { day: 'numeric', month: 'short', year: 'numeric' }) : '')

async function copy(text, label = 'Copied') {
  try {
    await navigator.clipboard.writeText(text)
    toast.success(label)
  } catch {
    toast.error('Could not copy')
  }
}

function CouponCard({ c }) {
  return (
    <Card className="card-static flex flex-col gap-3" style={c.banner_color ? { borderColor: `${c.banner_color}66` } : undefined}>
      <div className="flex items-start gap-3">
        <span className="w-10 h-10 rounded-xl bg-orange/10 text-orange flex items-center justify-center shrink-0"><Ticket size={18} /></span>
        <div className="min-w-0 flex-1">
          <p className="font-semibold">{c.title}</p>
          <p className="text-sm text-orange font-medium">{c.summary}</p>
          {c.description && <p className="text-xs text-text-secondary mt-1">{c.description}</p>}
        </div>
      </div>
      <div className="flex items-center justify-between gap-3 border-t border-divider pt-3">
        <span className="font-mono font-bold tracking-wider text-sm border border-dashed border-orange/60 rounded-lg px-3 py-1.5">{c.code}</span>
        {c.status === 'available' && (
          <button type="button" onClick={() => copy(c.code, 'Code copied')} className="text-sm text-orange font-medium inline-flex items-center gap-1.5">
            <Copy size={14} /> Copy
          </button>
        )}
        {c.status === 'upcoming' && <span className="text-xs text-text-muted inline-flex items-center gap-1"><Clock size={12} /> Starts {fmtDate(c.starts_at)}</span>}
        {c.status === 'used' && <span className="text-xs text-text-muted inline-flex items-center gap-1"><CheckCircle2 size={12} /> Used {fmtDate(c.used_at)}</span>}
      </div>
      {c.status === 'available' && c.expires_at && <p className="text-[11px] text-text-muted -mt-1">Valid till {fmtDate(c.expires_at)}</p>}
    </Card>
  )
}

function CouponList({ items, empty }) {
  if (items === null) return <Card className="h-40 animate-pulse" />
  if (!items.length) return <Card className="card-static text-center py-10"><p className="text-sm text-text-muted"><T>{empty}</T></p></Card>
  return <div className="grid sm:grid-cols-2 gap-3">{items.map((c) => <CouponCard key={`${c.id}-${c.used_at || ''}`} c={c} />)}</div>
}

/** Share buttons: the device share sheet when available, plus direct links for every common medium. */
export function ShareInvite({ text, link, title = 'Join me on GrahVarta' }) {
  const msg = encodeURIComponent(text)
  const canShare = typeof navigator !== 'undefined' && typeof navigator.share === 'function'
  const options = [
    { label: 'WhatsApp', icon: MessageCircle, href: `https://wa.me/?text=${msg}`, cls: 'bg-[#25D366] text-white' },
    { label: 'Telegram', icon: Share2, href: `https://t.me/share/url?url=${encodeURIComponent(link)}&text=${encodeURIComponent(text.replace(link, '').trim())}`, cls: 'bg-[#229ED9] text-white' },
    { label: 'SMS', icon: MessageSquare, href: `sms:?&body=${msg}`, cls: 'bg-surface-light' },
    { label: 'Email', icon: Mail, href: `mailto:?subject=${encodeURIComponent(title)}&body=${msg}`, cls: 'bg-surface-light' },
    { label: 'Facebook', icon: Share2, href: `https://www.facebook.com/sharer/sharer.php?u=${encodeURIComponent(link)}`, cls: 'bg-[#1877F2] text-white' },
    { label: 'X', icon: Share2, href: `https://twitter.com/intent/tweet?text=${msg}`, cls: 'bg-black text-white' },
  ]
  return (
    <div className="flex flex-col gap-3">
      {canShare && (
        <button type="button" className="btn-primary w-full inline-flex items-center justify-center gap-2"
          onClick={() => navigator.share({ title, text, url: link }).catch(() => {})}>
          <Share2 size={16} /> Share invite
        </button>
      )}
      <div className="grid grid-cols-3 sm:grid-cols-6 gap-2">
        {options.map(({ label, icon: Icon, href, cls }) => (
          <a key={label} href={href} target="_blank" rel="noreferrer"
            className={`flex flex-col items-center gap-1 rounded-xl py-2.5 text-xs font-medium ${cls}`}>
            <Icon size={18} /> {label}
          </a>
        ))}
      </div>
      <button type="button" onClick={() => copy(text, 'Invite message copied')} className="btn-outline w-full inline-flex items-center justify-center gap-2">
        <Copy size={15} /> Copy invite message
      </button>
    </div>
  )
}

function ReferTab() {
  const [r, setR] = useState(null)
  const [error, setError] = useState(false)
  useEffect(() => { fetchMyReferral().then(setR).catch(() => setError(true)) }, [])

  if (error) return <Card className="card-static text-center py-10"><p className="text-sm text-text-secondary">Could not load your invite code.</p></Card>
  if (!r) return <Card className="h-60 animate-pulse" />
  const s = r.settings || {}

  return (
    <div className="grid lg:grid-cols-2 gap-5">
      <Card className="card-static flex flex-col gap-5 bg-gradient-to-br from-orange/15 to-gold/5">
        <div className="flex items-start gap-3">
          <span className="w-12 h-12 rounded-2xl bg-orange text-white flex items-center justify-center shrink-0"><Gift size={22} /></span>
          <div>
            <h3 className="text-lg font-bold">
              {s.enabled ? `Earn ${s.percent}% of your friend's first recharge` : 'Invite your friends to GrahVarta'}
            </h3>
            {s.enabled && (
              <p className="text-sm text-text-secondary mt-1">
                Added to your wallet when they recharge {rs(s.min_recharge)} or more{Number(s.max_reward) > 0 ? ` (up to ${rs(s.max_reward)} per friend)` : ''}.
              </p>
            )}
          </div>
        </div>

        <div>
          <p className="text-xs text-text-muted mb-1.5">Your invite code</p>
          <div className="flex items-center gap-2">
            <span className="flex-1 font-mono text-2xl font-bold tracking-[0.2em] text-center border-2 border-dashed border-orange/70 rounded-xl py-3">{r.code}</span>
            <button type="button" onClick={() => copy(r.code, 'Code copied')} className="btn-outline !px-4 h-[58px]" aria-label="Copy code"><Copy size={18} /></button>
          </div>
        </div>

        <div>
          <p className="text-xs text-text-muted mb-1.5">Your invite link</p>
          <button type="button" onClick={() => copy(r.link, 'Link copied')} className="w-full text-left text-sm truncate bg-surface-light border border-border rounded-xl px-3 py-2.5 hover:border-orange/50">
            {r.link}
          </button>
        </div>

        <ShareInvite text={r.share_text} link={r.link} />
      </Card>

      <div className="flex flex-col gap-5">
        <div className="grid grid-cols-3 gap-3">
          {[[Users, 'Friends joined', r.stats?.invited ?? 0], [CheckCircle2, 'Rewarded', r.stats?.rewarded ?? 0], [Wallet, 'Earned', rs(r.stats?.earned)]].map(([Icon, l, v]) => (
            <Card key={l} className="card-static text-center !p-3">
              <Icon size={18} className="text-orange mx-auto mb-1" />
              <p className="text-lg font-bold">{v}</p>
              <p className="text-[11px] text-text-muted"><T>{l}</T></p>
            </Card>
          ))}
        </div>

        <Card className="card-static">
          <h3 className="font-semibold mb-3">How it works</h3>
          <ol className="flex flex-col gap-2.5 text-sm text-text-secondary">
            <li className="flex gap-2.5"><span className="w-6 h-6 rounded-full bg-orange/15 text-orange text-xs font-bold flex items-center justify-center shrink-0">1</span> Share your code or link with friends.</li>
            <li className="flex gap-2.5"><span className="w-6 h-6 rounded-full bg-orange/15 text-orange text-xs font-bold flex items-center justify-center shrink-0">2</span> They sign up with your invite code.</li>
            <li className="flex gap-2.5"><span className="w-6 h-6 rounded-full bg-orange/15 text-orange text-xs font-bold flex items-center justify-center shrink-0">3</span> You get a share of their first recharge in your wallet.</li>
          </ol>
        </Card>

        <Card className="card-static">
          <h3 className="font-semibold mb-3">Rules</h3>
          <ul className="flex flex-col gap-2 text-sm text-text-secondary list-disc pl-5">
            {(r.rules || []).map((rule) => <li key={rule}>{rule}</li>)}
          </ul>
        </Card>

        {r.rewards?.length > 0 && (
          <Card className="card-static">
            <h3 className="font-semibold mb-3">Your rewards</h3>
            <div className="flex flex-col divide-y divide-divider">
              {r.rewards.map((w, i) => (
                <div key={i} className="flex items-center justify-between py-2 text-sm">
                  <span>{w.friend} <span className="text-xs text-text-muted">· {fmtDate(w.created_at)}</span></span>
                  <span className="text-success font-semibold">+{rs(w.amount)}</span>
                </div>
              ))}
            </div>
          </Card>
        )}
      </div>
    </div>
  )
}

export default function Offers() {
  const { user, loading } = useAuth()
  const openLogin = useOpenLogin()
  const [params, setParams] = useSearchParams()
  const tab = TABS.some((t) => t.id === params.get('tab')) ? params.get('tab') : 'coupons'
  const [coupons, setCoupons] = useState(null)

  useEffect(() => {
    setPageMeta('Coupons & Offers | GrahVarta', 'Coupons, festival offers and Refer & Earn rewards on GrahVarta.')
  }, [])

  useEffect(() => {
    if (!user) return
    fetchMyCoupons()
      .then((d) => setCoupons({ available: d.available || [], upcoming: d.upcoming || [], used: d.used || [] }))
      .catch(() => setCoupons({ available: [], upcoming: [], used: [] }))
  }, [user])

  return (
    <div className="container-page py-8 sm:py-12">
      <SectionHeading level="h1" eyebrow="Save more" title="Coupons & Offers" />

      {!loading && !user ? (
        <Card className="card-static text-center py-12 flex flex-col items-center gap-3 max-w-md mx-auto">
          <Gift size={32} className="text-orange" />
          <p className="text-sm text-text-secondary">Log in to see your coupons and your invite code.</p>
          <button type="button" className="btn-primary" onClick={() => openLogin('Log in to see your coupons and invite code.')}>Log In</button>
        </Card>
      ) : (
        <>
          <div className="flex gap-2 mb-6 overflow-x-auto">
            {TABS.map((t) => (
              <button key={t.id} type="button" onClick={() => setParams(t.id === 'coupons' ? {} : { tab: t.id }, { replace: true })}
                className={`px-4 py-2 rounded-xl text-sm font-medium whitespace-nowrap transition-colors ${tab === t.id ? 'bg-orange text-white' : 'bg-surface-light text-text-secondary hover:text-text-primary'}`}>
                <T>{t.label}</T>
              </button>
            ))}
          </div>
          {tab === 'coupons' && <CouponList items={coupons?.available ?? null} empty="No coupons right now. Check back soon." />}
          {tab === 'upcoming' && <CouponList items={coupons?.upcoming ?? null} empty="No upcoming offers." />}
          {tab === 'used' && <CouponList items={coupons?.used ?? null} empty="You haven't used any coupons yet." />}
          {tab === 'refer' && user && <ReferTab />}
        </>
      )}
    </div>
  )
}
