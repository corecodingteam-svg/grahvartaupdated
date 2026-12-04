import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import toast from 'react-hot-toast'
import {
  Ticket, Copy, ChevronRight, MessageCircle, PhoneCall, Video, ShoppingBag, Star, PlayCircle,
  ShieldCheck, Lock, X, ExternalLink,
} from 'lucide-react'
import Reveal from '../ui/Reveal'
import SectionHeading from '../ui/SectionHeading'
import Avatar from '../ui/Avatar'
import { useAuth } from '../../context/AuthContext'
import { fetchHomeCoupons, fetchStoreProducts, fetchTutorials, SHOP_URL } from '../../lib/features'
import { fetchConsultationHistory } from '../../lib/history'

const rs = (n) => `₹${Number(n || 0).toLocaleString('en-IN', { maximumFractionDigits: 0 })}`

/** Offer strip at the top of the home page (admin marks coupons "show on home"). */
export function HomeCouponBanner() {
  const [coupons, setCoupons] = useState([])
  const [i, setI] = useState(0)
  const { user } = useAuth()

  useEffect(() => { fetchHomeCoupons().then(setCoupons).catch(() => setCoupons([])) }, [user?.id])
  useEffect(() => {
    if (coupons.length < 2) return undefined
    const t = setInterval(() => setI((x) => (x + 1) % coupons.length), 5000)
    return () => clearInterval(t)
  }, [coupons.length])

  const c = coupons[i % Math.max(coupons.length, 1)]
  if (!c) return null
  const copy = () => navigator.clipboard?.writeText(c.code).then(() => toast.success('Code copied')).catch(() => {})
  return (
    <div className="text-white" style={{ background: c.banner_color || 'linear-gradient(90deg, #E8762A, #D4A843)' }}>
      <div className="container-page flex items-center gap-3 py-2.5 text-sm">
        <Ticket size={18} className="shrink-0" />
        <p className="min-w-0 flex-1 truncate"><b>{c.title}</b> · {c.summary}</p>
        <button type="button" onClick={copy} className="hidden sm:inline-flex items-center gap-1.5 font-mono font-bold border border-dashed border-white/80 rounded-lg px-2.5 py-1">
          {c.code} <Copy size={13} />
        </button>
        <Link to="/offers" className="inline-flex items-center gap-0.5 font-semibold whitespace-nowrap">All offers <ChevronRight size={15} /></Link>
      </div>
    </div>
  )
}

/** Last few chats/calls with "talk again" links (signed-in users only). */
export function HomeRecentSessions() {
  const { user } = useAuth()
  const [rows, setRows] = useState(null)
  useEffect(() => {
    if (!user) return
    fetchConsultationHistory({ limit: 6 }).then(({ list }) => setRows(list)).catch(() => setRows([]))
  }, [user])
  if (!user || !rows?.length) return null
  const icon = { chat: MessageCircle, voice: PhoneCall, video: Video }
  return (
    <Reveal as="section" className="container-page py-10">
      <SectionHeading title="Your recent sessions" actionLabel="View all" actionTo="/account?tab=chats" />
      <div className="flex gap-3 overflow-x-auto pb-2 snap-x">
        {rows.map((c) => {
          const Icon = icon[c.type] || MessageCircle
          return (
            <Link key={c.id} to={`/astrologer/profile/${c.astrologer_id}`}
              className="card snap-start shrink-0 w-60 flex items-center gap-3 hover:border-orange/50 transition-colors">
              <Avatar src={c.astrologer_avatar} name={c.astrologer_name} size={44} />
              <div className="min-w-0 flex-1">
                <p className="text-sm font-semibold truncate">{c.astrologer_name || 'Astrologer'}</p>
                <p className="text-xs text-text-muted inline-flex items-center gap-1">
                  <Icon size={12} /> {new Date(c.created_at).toLocaleDateString('en-IN', { day: 'numeric', month: 'short' })}
                </p>
                <p className="text-xs text-orange font-medium mt-0.5">Talk again</p>
              </div>
            </Link>
          )
        })}
      </div>
    </Reveal>
  )
}

/** Products from shops.grahvarta.com. */
export function HomeStore() {
  const [items, setItems] = useState(null)
  useEffect(() => { fetchStoreProducts(8).then(setItems).catch(() => setItems([])) }, [])
  if (items !== null && !items.length) return null
  return (
    <Reveal as="section" className="container-page py-10">
      <div className="flex items-end justify-between gap-4 mb-5">
        <div>
          <p className="text-xs font-semibold uppercase tracking-wider text-orange mb-1 inline-flex items-center gap-1.5"><ShoppingBag size={14} /> GrahVarta Store</p>
          <h2 className="text-2xl font-bold">Gemstones, rudraksha & more</h2>
        </div>
        <a href={SHOP_URL} target="_blank" rel="noreferrer" className="text-sm text-orange font-medium inline-flex items-center gap-1 whitespace-nowrap">
          Visit store <ExternalLink size={14} />
        </a>
      </div>
      <div className="flex gap-4 overflow-x-auto pb-2 snap-x">
        {(items || Array.from({ length: 4 }, (_, k) => ({ id: `s${k}` }))).map((p) => (
          p.name ? (
            <a key={p.id} href={p.url} target="_blank" rel="noreferrer"
              className="card snap-start shrink-0 w-48 !p-3 flex flex-col gap-2 hover:border-orange/50 transition-colors">
              {p.image
                ? <img src={p.image} alt={p.name} className="w-full aspect-square object-cover rounded-xl" loading="lazy" />
                : <div className="w-full aspect-square rounded-xl bg-surface-light flex items-center justify-center"><ShoppingBag className="text-text-muted" /></div>}
              <p className="text-sm font-medium line-clamp-2 min-h-[2.5rem]">{p.name}</p>
              <div className="flex items-center gap-2">
                <span className="font-bold text-orange">{rs(p.price)}</span>
                {p.compare_at_price > p.price && <span className="text-xs text-text-muted line-through">{rs(p.compare_at_price)}</span>}
                {p.rating > 0 && <span className="ml-auto text-xs inline-flex items-center gap-0.5"><Star size={11} className="fill-gold text-gold" />{Number(p.rating).toFixed(1)}</span>}
              </div>
            </a>
          ) : <div key={p.id} className="card shrink-0 w-48 h-64 animate-pulse" />
        ))}
      </div>
    </Reveal>
  )
}

function youTubeEmbed(v) {
  return v.youtube_id ? `https://www.youtube-nocookie.com/embed/${v.youtube_id}?autoplay=1&rel=0` : null
}

/** How-to videos managed in the admin panel (hidden until there is at least one). */
export function HomeTutorials() {
  const [videos, setVideos] = useState([])
  const [playing, setPlaying] = useState(null)
  useEffect(() => { fetchTutorials().then(setVideos).catch(() => setVideos([])) }, [])
  if (!videos.length) return null

  function play(v) {
    if (youTubeEmbed(v)) setPlaying(v)
    else window.open(v.video_url, '_blank', 'noopener')
  }

  return (
    <Reveal as="section" className="container-page py-10">
      <SectionHeading eyebrow="Learn" title="How to use GrahVarta" />
      <div className="flex gap-4 overflow-x-auto pb-2 snap-x">
        {videos.map((v) => (
          <button key={v.id} type="button" onClick={() => play(v)} className="card snap-start shrink-0 w-72 !p-3 text-left flex flex-col gap-2 hover:border-orange/50 transition-colors">
            <div className="relative w-full aspect-video rounded-xl overflow-hidden bg-surface-light">
              {v.thumbnail_url && <img src={v.thumbnail_url} alt="" className="w-full h-full object-cover" loading="lazy" />}
              <span className="absolute inset-0 flex items-center justify-center bg-black/25"><PlayCircle size={44} className="text-white drop-shadow" /></span>
            </div>
            <p className="text-sm font-semibold line-clamp-2">{v.title}</p>
            {v.description && <p className="text-xs text-text-muted line-clamp-2">{v.description}</p>}
          </button>
        ))}
      </div>
      {playing && (
        <div className="fixed inset-0 z-50 bg-black/80 flex items-center justify-center p-4" onClick={() => setPlaying(null)} role="dialog" aria-modal="true" aria-label={playing.title}>
          <div className="w-full max-w-3xl" onClick={(e) => e.stopPropagation()}>
            <div className="flex justify-between items-center mb-2 text-white">
              <p className="font-semibold truncate">{playing.title}</p>
              <button type="button" onClick={() => setPlaying(null)} aria-label="Close"><X /></button>
            </div>
            <iframe src={youTubeEmbed(playing)} title={playing.title} className="w-full aspect-video rounded-xl" allow="autoplay; encrypted-media; picture-in-picture" allowFullScreen />
          </div>
        </div>
      )}
    </Reveal>
  )
}

/** Reassurance card at the bottom of the home page. */
export function HomeSecureNote() {
  return (
    <section className="container-page py-8">
      <div className="card card-static flex items-center gap-4 bg-gradient-to-r from-success/10 to-transparent">
        <span className="w-12 h-12 rounded-2xl bg-success/15 text-success flex items-center justify-center shrink-0"><ShieldCheck size={24} /></span>
        <div>
          <p className="font-semibold inline-flex items-center gap-1.5"><Lock size={14} className="text-success" /> Your conversations are end-to-end encrypted</p>
          <p className="text-sm text-text-secondary">Messages are end-to-end encrypted, with secure data support. Only you and your astrologer can read them.</p>
        </div>
      </div>
    </section>
  )
}

/** Chat / Call buttons that float above the page and tuck away while scrolling down. */
export function HomeFloatingActions() {
  const [hidden, setHidden] = useState(false)
  useEffect(() => {
    let last = window.scrollY
    const onScroll = () => {
      const y = window.scrollY
      if (Math.abs(y - last) < 8) return
      setHidden(y > last && y > 200)
      last = y
    }
    window.addEventListener('scroll', onScroll, { passive: true })
    return () => window.removeEventListener('scroll', onScroll)
  }, [])
  return (
    <div className={`fixed bottom-5 left-1/2 -translate-x-1/2 z-40 flex gap-3 transition-all duration-300 ${hidden ? 'translate-y-28 opacity-0 pointer-events-none' : ''}`}>
      <Link to="/astrologers" className="btn-primary shadow-xl !rounded-full !px-6"><MessageCircle size={18} /> Chat</Link>
      <Link to="/astrologers" className="btn-primary shadow-xl !rounded-full !px-6 !bg-success"><PhoneCall size={18} /> Call</Link>
    </div>
  )
}
