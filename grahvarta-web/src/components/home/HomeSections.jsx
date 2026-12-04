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
    <Reveal as="section" className="py-12 sm:py-16 bg-gradient-to-b from-orange/5 via-gold/5 to-transparent">
      <div className="container-page">
        <SectionHeading
          eyebrow="GrahVarta Store"
          title="Shop gemstones, rudraksha & more"
          subtitle="Lab-certified gemstones and sacred items recommended by our astrologers, delivered to your door."
        />
        <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-4 gap-4">
          {(items || Array.from({ length: 4 }, (_, k) => ({ id: `s${k}` }))).map((p) => (
            p.name ? (
              <a key={p.id} href={p.url} target="_blank" rel="noreferrer"
                className="card group !p-0 overflow-hidden flex flex-col hover:border-orange/50 transition-colors">
                <div className="relative aspect-square bg-surface-light overflow-hidden">
                  {p.image
                    ? <img src={p.image} alt={p.name} className="w-full h-full object-cover group-hover:scale-105 transition-transform duration-300" loading="lazy" />
                    : <div className="w-full h-full flex items-center justify-center"><ShoppingBag className="text-text-muted" /></div>}
                  {p.compare_at_price > p.price && (
                    <span className="absolute top-2 left-2 badge-orange !text-[11px]">{Math.round((1 - p.price / p.compare_at_price) * 100)}% off</span>
                  )}
                </div>
                <div className="p-3 flex flex-col gap-1.5 flex-1">
                  <p className="text-sm font-semibold line-clamp-2 min-h-[2.5rem]">{p.name}</p>
                  <div className="flex items-center gap-2 mt-auto">
                    <span className="font-bold text-orange">{rs(p.price)}</span>
                    {p.compare_at_price > p.price && <span className="text-xs text-text-muted line-through">{rs(p.compare_at_price)}</span>}
                    {p.rating > 0 && <span className="ml-auto text-xs inline-flex items-center gap-0.5"><Star size={11} className="fill-gold text-gold" />{Number(p.rating).toFixed(1)}</span>}
                  </div>
                  <span className="text-xs font-semibold text-orange inline-flex items-center gap-1 group-hover:gap-1.5 transition-all">Shop now <ChevronRight size={14} /></span>
                </div>
              </a>
            ) : <div key={p.id} className="card !p-0 aspect-[3/4] animate-pulse" />
          ))}
        </div>
        <div className="text-center mt-6">
          <a href={SHOP_URL} target="_blank" rel="noreferrer" className="btn-outline inline-flex">
            <ShoppingBag size={16} /> Visit the full store <ExternalLink size={14} />
          </a>
        </div>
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
      <SectionHeading eyebrow="Watch & learn" title="Videos from the GrahVarta app" subtitle="Short guides to get the most from your consultations, kundli and horoscope." />
      <div className="grid sm:grid-cols-2 lg:grid-cols-3 gap-5">
        {videos.slice(0, 6).map((v) => (
          <button key={v.id} type="button" onClick={() => play(v)} className="card group !p-0 overflow-hidden text-left flex flex-col hover:border-orange/50 transition-colors">
            <div className="relative w-full aspect-video overflow-hidden bg-surface-light">
              {v.thumbnail_url && <img src={v.thumbnail_url} alt="" className="w-full h-full object-cover group-hover:scale-105 transition-transform duration-300" loading="lazy" />}
              <span className="absolute inset-0 flex items-center justify-center bg-black/20 group-hover:bg-black/30 transition-colors">
                <span className="w-14 h-14 rounded-full bg-white/90 flex items-center justify-center shadow-lg group-hover:scale-110 transition-transform"><PlayCircle size={32} className="text-orange" /></span>
              </span>
            </div>
            <div className="p-4 flex flex-col gap-1">
              <p className="text-sm font-semibold line-clamp-2">{v.title}</p>
              {v.description && <p className="text-xs text-text-muted line-clamp-2">{v.description}</p>}
            </div>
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
