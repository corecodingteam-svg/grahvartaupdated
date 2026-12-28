// Tarot readings in chat (website side). The astrologer draws cards (TarotDraw.jsx in
// the astrologer portal, or the astrologer app) and the spread arrives as an encrypted
// chat message {t:'tarot', r:{q?, c:[card]}}; each card carries its own name and
// meaning: {id, n, a 'major'|'minor', s suit?, u numeral, k keywords, h theme?,
// m meaning, p position, v reversed}.
//
// SAME FILE in astrologer-portal/src/components/tarot/ and
// grahvarta-web/src/components/tarot/. The apps draw the same cards in
// lib/widgets/tarot/tarot_widgets.dart.
import { useEffect, useState } from 'react'
import { createPortal } from 'react-dom'
import { Sparkles, Flame, Wine, Wind, Star, ChevronRight, X } from 'lucide-react'

const GOLD = '#E8C46A'
const BG = '#120B2B'

const STYLE = {
  wands: { from: '#F08A3C', to: '#B3261E', Icon: Flame },
  cups: { from: '#3FA7C9', to: '#1E4E8C', Icon: Wine },
  swords: { from: '#8A94B8', to: '#353C66', Icon: Wind },
  pentacles: { from: '#6DAF5F', to: '#2F5D33', Icon: Star },
  major: { from: '#5B3A9E', to: '#241447', Icon: Sparkles },
}

/** Positions for a spread of `count` cards (same as the apps). */
export function tarotPositions(count) {
  switch (count) {
    case 1: return ['Your card']
    case 2: return ['Situation', 'Advice']
    case 3: return ['Past', 'Present', 'Future']
    case 4: return ['Situation', 'Challenge', 'Advice', 'Outcome']
    case 5: return ['Present situation', 'Challenge', 'Hidden influence', 'Advice', 'Likely outcome']
    case 7: return ['Past', 'Present', 'Hidden influences', 'Obstacles', 'Surroundings', 'Best course of action', 'Outcome']
    default: return Array.from({ length: count }, (_, i) => `Card ${i + 1}`)
  }
}

/** The 'r' part of a tarot message → {topic, cards}, or null. */
export function parseTarot(r) {
  try {
    const cards = (r?.c || []).map((m) => ({
      id: String(m.id || ''), name: String(m.n || ''), arcana: m.a || 'major', suit: m.s || null,
      numeral: String(m.u || ''), keywords: String(m.k || ''), theme: m.h || null,
      meaning: String(m.m || ''), position: String(m.p || ''), reversed: m.v === true,
    }))
    if (!cards.length) return null
    const topic = typeof r.q === 'string' && r.q.trim() ? r.q.trim() : null
    return { topic, cards }
  } catch {
    return null
  }
}

/** {topic, cards} → the 'r' part of a tarot message. */
export function tarotPayload({ topic, cards }) {
  return {
    ...(topic ? { q: topic } : {}),
    c: cards.map((c) => ({
      id: c.id, n: c.name, a: c.arcana, ...(c.suit ? { s: c.suit } : {}), u: c.numeral, k: c.keywords,
      ...(c.theme ? { h: c.theme } : {}), m: c.meaning, p: c.position, v: c.reversed,
    })),
  }
}

/** Plain-text version, for chats that are not end-to-end encrypted. */
export function tarotAsText({ topic, cards }) {
  return [`🔮 Tarot reading${topic ? ` · ${topic}` : ''}`, ...cards.map((c) => `\n${c.position}: ${c.name}${c.reversed ? ' (reversed)' : ''}\n${c.meaning}`)].join('\n').trim()
}

export function TarotFace({ card, width = 120 }) {
  const s = STYLE[card.suit] || STYLE.major
  const h = width * 1.6
  const small = width < 90
  return (
    <div className="relative shrink-0 overflow-hidden select-none" style={{
      width, height: h, borderRadius: width * 0.09,
      background: `linear-gradient(135deg, ${s.from}, ${s.to})`, boxShadow: '0 3px 8px rgba(0,0,0,.25)',
    }}>
      <div className="absolute" style={{ inset: width * 0.045, borderRadius: width * 0.06, border: `${small ? 1 : 1.5}px solid ${GOLD}cc` }} />
      <div className="absolute inset-x-0 text-center font-bold" style={{ top: h * 0.06, color: GOLD, fontSize: width * 0.11, letterSpacing: 2 }}>{card.numeral}</div>
      <div className="absolute inset-0 flex items-center justify-center">
        <div className="rounded-full flex items-center justify-center" style={{
          width: width * 0.5, height: width * 0.5, background: 'rgba(255,255,255,.12)', border: `1px solid ${GOLD}b3`,
          transform: card.reversed ? 'rotate(180deg)' : undefined,
        }}>
          <s.Icon color="#fff" size={width * 0.28} />
        </div>
      </div>
      {card.reversed && !small && (
        <span className="absolute rounded font-bold" style={{ top: h * 0.15, right: width * 0.08, fontSize: width * 0.06, color: '#ffffffb3', background: 'rgba(0,0,0,.25)', padding: `1px ${width * 0.04}px` }}>REVERSED</span>
      )}
      <div className="absolute text-center text-white font-extrabold uppercase leading-tight" style={{
        left: width * 0.045, right: width * 0.045, bottom: width * 0.045, padding: `${h * 0.035}px 4px`,
        background: 'rgba(0,0,0,.35)', borderRadius: `0 0 ${width * 0.06}px ${width * 0.06}px`,
        fontSize: width * (small ? 0.075 : 0.068), letterSpacing: 0.6,
      }}>{card.name}</div>
    </div>
  )
}

export function TarotBack({ width = 120, highlighted = false }) {
  const h = width * 1.6
  return (
    <div className="relative shrink-0" style={{
      width, height: h, borderRadius: width * 0.09,
      background: 'linear-gradient(135deg, #2A1B54, #120B2B)',
      border: `${highlighted ? 2.5 : 1.2}px solid ${highlighted ? GOLD : GOLD + '8c'}`,
      boxShadow: highlighted ? `0 3px 14px ${GOLD}80` : '0 3px 6px rgba(0,0,0,.25)',
    }}>
      <svg viewBox="0 0 100 160" className="absolute inset-0 w-full h-full" fill="none" stroke={GOLD} strokeOpacity=".55" strokeWidth="1">
        <rect x="7" y="7" width="86" height="146" rx="5" />
        <circle cx="50" cy="80" r="28" />
        <circle cx="50" cy="80" r="17" />
        {Array.from({ length: 12 }, (_, i) => {
          const a = (i * Math.PI) / 6
          return <line key={i} x1={50 + Math.cos(a) * 17} y1={80 + Math.sin(a) * 17} x2={50 + Math.cos(a) * 38} y2={80 + Math.sin(a) * 38} />
        })}
        <circle cx="50" cy="80" r="4.5" fill={GOLD} fillOpacity=".85" stroke="none" />
      </svg>
    </div>
  )
}

/** Turns from back to face when `revealed` becomes true. */
export function TarotFlip({ card, revealed, width = 120 }) {
  const face = { position: 'absolute', inset: 0, backfaceVisibility: 'hidden', WebkitBackfaceVisibility: 'hidden' }
  return (
    <div style={{ width, height: width * 1.6, perspective: 900 }}>
      <div style={{
        position: 'relative', width: '100%', height: '100%', transformStyle: 'preserve-3d',
        transition: 'transform 650ms cubic-bezier(.65,0,.35,1)', transform: revealed ? 'rotateY(180deg)' : 'none',
      }}>
        <div style={face}><TarotBack width={width} /></div>
        <div style={{ ...face, transform: 'rotateY(180deg)' }}><TarotFace card={card} width={width} /></div>
      </div>
    </div>
  )
}

/** Chat bubble for a shared reading; click opens the full reading. */
export function TarotChatCard({ reading, fromMe = false }) {
  const [open, setOpen] = useState(false)
  const n = reading.cards.length
  const shown = reading.cards.slice(0, n > 5 ? 4 : 5) // room for "+N" on big spreads
  return (
    <>
      <button type="button" onClick={() => setOpen(true)} className="block text-left w-[260px] max-w-full rounded-2xl p-3"
        style={{ background: 'linear-gradient(135deg, #2A1B54, #16102F)', border: `1px solid ${GOLD}99` }}>
        <span className="flex items-center gap-1.5 text-white font-bold text-sm"><Sparkles size={15} color={GOLD} />{fromMe ? 'Tarot reading shared' : 'Your tarot reading'}</span>
        <span className="block text-xs text-white/70 mt-0.5">{n} card{n === 1 ? '' : 's'}{reading.topic ? ` · ${reading.topic}` : ''}</span>
        <span className="flex items-center gap-1.5 mt-2.5">
          {shown.map((c, i) => <TarotFace key={i} card={c} width={40} />)}
          {n > shown.length && <span className="font-bold text-sm" style={{ color: GOLD }}>+{n - shown.length}</span>}
        </span>
        <span className="block text-xs text-white/85 mt-2.5 line-clamp-2">{reading.cards.map((c) => c.name).join(' · ')}</span>
        <span className="flex items-center text-xs font-bold mt-2" style={{ color: GOLD }}>Open reading <ChevronRight size={16} /></span>
      </button>
      {open && <TarotReadingModal reading={reading} onClose={() => setOpen(false)} />}
    </>
  )
}

/** The whole reading: cards turn over one by one, then each card's meaning. */
export function TarotReadingModal({ reading, onClose }) {
  const [revealed, setRevealed] = useState(0)
  useEffect(() => {
    let i = 0
    let t
    const next = () => { i += 1; setRevealed(i); if (i < reading.cards.length) t = setTimeout(next, 380) }
    t = setTimeout(next, 450)
    const esc = (e) => e.key === 'Escape' && onClose()
    window.addEventListener('keydown', esc)
    return () => { clearTimeout(t); window.removeEventListener('keydown', esc) }
  }, [reading, onClose])
  const w = reading.cards.length <= 3 ? 112 : 84
  return createPortal(
    <div className="fixed inset-0 z-[100] flex items-center justify-center p-3 sm:p-6 bg-black/70" onClick={onClose} role="dialog" aria-modal="true" aria-label="Tarot reading">
      <div className="w-full max-w-2xl max-h-full overflow-y-auto rounded-2xl p-4 sm:p-6 text-white" style={{ background: BG }} onClick={(e) => e.stopPropagation()}>
        <div className="flex items-center justify-between mb-4">
          <h2 className="text-lg font-bold">{reading.topic ? `Tarot · ${reading.topic}` : 'Tarot reading'}</h2>
          <button type="button" onClick={onClose} aria-label="Close" className="p-1 text-white/70 hover:text-white"><X size={20} /></button>
        </div>
        <div className="flex flex-wrap justify-center gap-x-3 gap-y-4">
          {reading.cards.map((c, i) => (
            <div key={i} className="flex flex-col items-center gap-1.5">
              <TarotFlip card={c} revealed={i < revealed} width={w} />
              <span className="text-[11.5px] font-semibold text-center leading-tight" style={{ color: GOLD, width: w + 8 }}>{c.position}</span>
            </div>
          ))}
        </div>
        <div className="mt-5 flex flex-col gap-3">
          {reading.cards.map((c, i) => (
            <div key={i} className="flex gap-3 rounded-xl p-3.5 transition-opacity duration-500" style={{ opacity: i < revealed ? 1 : 0, background: 'rgba(255,255,255,.06)', border: `1px solid ${GOLD}40` }}>
              <TarotFace card={c} width={46} />
              <div className="min-w-0">
                <p className="text-[10.5px] font-bold tracking-wider uppercase" style={{ color: GOLD }}>{c.position}</p>
                <p className="font-bold">{c.name}{c.reversed ? ' · Reversed' : ''}</p>
                <p className="text-xs italic text-white/65 mt-0.5">{c.keywords}</p>
                <p className="text-sm text-white/90 leading-relaxed mt-1.5">{c.meaning}</p>
                {c.theme && <p className="text-[11.5px] text-white/50 mt-1.5">{c.theme}</p>}
              </div>
            </div>
          ))}
        </div>
      </div>
    </div>,
    document.body,
  )
}
