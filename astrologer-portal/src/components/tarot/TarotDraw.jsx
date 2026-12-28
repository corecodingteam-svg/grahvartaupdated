// Astrologer portal: draw a tarot spread for the user in chat. Choose how many cards
// and a topic, shuffle, pick cards from a face-down spread, turn them over, then
// share. Same steps as astrologer_app/lib/widgets/tarot/tarot_draw_screen.dart.
// The deck is src/data/tarotDeck.json, built by shared/tarot/build-deck.py.
import { useEffect, useMemo, useState } from 'react'
import { createPortal } from 'react-dom'
import { Shuffle, Send, X } from 'lucide-react'
import deck from '../../data/tarotDeck.json'
import { TarotBack, TarotFlip, tarotPositions } from './TarotReading'

const GOLD = '#E8C46A'
const BG = '#120B2B'
const COUNTS = [1, 2, 3, 4, 5, 7]
const TOPICS = ['General', 'Love', 'Career', 'Money', 'Health', 'Family']
const SPREAD = 21

function shuffled(list) {
  const a = [...list]
  const r = new Uint32Array(a.length)
  crypto.getRandomValues(r)
  for (let i = a.length - 1; i > 0; i--) {
    const j = r[i] % (i + 1)
    ;[a[i], a[j]] = [a[j], a[i]]
  }
  return a
}

function Chip({ on, children, onClick }) {
  return (
    <button type="button" onClick={onClick} className="px-3.5 py-2 rounded-full text-sm font-bold transition-colors"
      style={on ? { background: GOLD, color: BG, border: `1px solid ${GOLD}` } : { background: 'rgba(255,255,255,.06)', color: '#fff', border: '1px solid rgba(255,255,255,.2)' }}>
      {children}
    </button>
  )
}

/** onShare({topic, cards}) is called with the reading; onClose to cancel. */
export default function TarotDraw({ userName, onShare, onClose }) {
  const [stage, setStage] = useState('setup') // setup | shuffling | pick | reveal
  const [count, setCount] = useState(3)
  const [topic, setTopic] = useState('General')
  const [question, setQuestion] = useState('')
  const [spread, setSpread] = useState([])
  const [picked, setPicked] = useState([])
  const [turned, setTurned] = useState([])

  useEffect(() => {
    const esc = (e) => e.key === 'Escape' && onClose()
    window.addEventListener('keydown', esc)
    return () => window.removeEventListener('keydown', esc)
  }, [onClose])

  function start() {
    const r = new Uint8Array(SPREAD)
    crypto.getRandomValues(r)
    setSpread(shuffled(deck).slice(0, SPREAD).map((c, i) => ({ ...c, rev: r[i] % 3 === 0 }))) // about one in three reversed
    setPicked([])
    setTurned([])
    setStage('shuffling')
    setTimeout(() => setStage('pick'), 1500)
  }

  function pick(i) {
    if (picked.includes(i) || picked.length >= count) return
    const next = [...picked, i]
    setPicked(next)
    if (next.length === count) setTimeout(() => setStage('reveal'), 450)
  }

  const reading = useMemo(() => {
    const positions = tarotPositions(count)
    const t = question.trim() || (topic === 'General' ? null : topic)
    return {
      topic: t,
      cards: picked.map((i, p) => {
        const d = spread[i]
        return {
          id: d.id, name: d.name, arcana: d.arcana, suit: d.suit, numeral: d.num, keywords: d.keywords,
          theme: d.theme, meaning: d.rev ? d.reversed : d.upright, position: positions[p], reversed: d.rev,
        }
      }),
    }
  }, [picked, spread, count, topic, question])

  async function turnAll() {
    for (let p = 0; p < count; p++) {
      setTurned((t) => (t.includes(p) ? t : [...t, p]))
      await new Promise((r) => setTimeout(r, 320))
    }
  }

  const allTurned = turned.length === count
  const w = count <= 3 ? 112 : 84

  return createPortal(
    <div className="fixed inset-0 z-[100] flex items-center justify-center p-3 sm:p-6 bg-black/70" role="dialog" aria-modal="true" aria-label="Tarot reading">
      <style>{`@keyframes tarot-shuffle-a{0%,100%{transform:translateX(0) rotate(0)}50%{transform:translateX(70px) rotate(14deg)}}
@keyframes tarot-shuffle-b{0%,100%{transform:translateX(0) rotate(0)}50%{transform:translateX(-70px) rotate(-14deg)}}
@keyframes tarot-in{from{opacity:0;transform:translateY(24px)}to{opacity:1;transform:none}}`}</style>
      <div className="w-full max-w-3xl max-h-full overflow-y-auto rounded-2xl p-4 sm:p-6 text-white" style={{ background: BG }}>
        <div className="flex items-center justify-between mb-4">
          <h2 className="text-lg font-bold">Tarot reading for {userName}</h2>
          <div className="flex items-center gap-3">
            {(stage === 'pick' || stage === 'reveal') && (
              <button type="button" onClick={() => setStage('setup')} className="text-sm font-semibold" style={{ color: GOLD }}>Start over</button>
            )}
            <button type="button" onClick={onClose} aria-label="Close" className="p-1 text-white/70 hover:text-white"><X size={20} /></button>
          </div>
        </div>

        {stage === 'setup' && (
          <div className="flex flex-col gap-5">
            <div className="flex justify-center py-2">
              {[0, 1, 2].map((i) => <div key={i} style={{ transform: `rotate(${(i - 1) * 9}deg)`, margin: '0 -18px' }}><TarotBack width={84} /></div>)}
            </div>
            <p className="text-center text-sm text-white/60 -mt-2">The cards and their meanings are shared in the chat.</p>
            <div>
              <p className="text-[11.5px] font-bold tracking-wider mb-2" style={{ color: GOLD }}>NUMBER OF CARDS</p>
              <div className="flex flex-wrap gap-2">{COUNTS.map((n) => <Chip key={n} on={count === n} onClick={() => setCount(n)}>{n}</Chip>)}</div>
              <p className="text-xs text-white/55 mt-2">{tarotPositions(count).join('  ·  ')}</p>
            </div>
            <div>
              <p className="text-[11.5px] font-bold tracking-wider mb-2" style={{ color: GOLD }}>TOPIC</p>
              <div className="flex flex-wrap gap-2">{TOPICS.map((t) => <Chip key={t} on={topic === t && !question.trim()} onClick={() => { setTopic(t); setQuestion('') }}>{t}</Chip>)}</div>
              <input value={question} onChange={(e) => setQuestion(e.target.value)} maxLength={60}
                placeholder='Or type the question, e.g. "Will the new job work out?"'
                className="mt-3 w-full rounded-xl px-4 py-3 text-sm text-white placeholder:text-white/40 outline-none" style={{ background: 'rgba(255,255,255,.06)' }} />
            </div>
            <button type="button" onClick={start} className="w-full h-12 rounded-xl font-extrabold flex items-center justify-center gap-2" style={{ background: GOLD, color: BG }}>
              <Shuffle size={18} /> Shuffle the deck
            </button>
          </div>
        )}

        {stage === 'shuffling' && (
          <div className="relative h-64 flex items-center justify-center">
            {Array.from({ length: 8 }, (_, i) => (
              <div key={i} className="absolute" style={{ animation: `${i % 2 ? 'tarot-shuffle-b' : 'tarot-shuffle-a'} 500ms ease-in-out ${i * 60}ms 3`, top: `calc(50% - 77px - ${i * 1.5}px)` }}>
                <TarotBack width={96} />
              </div>
            ))}
            <p className="absolute bottom-0 text-sm animate-pulse" style={{ color: GOLD }}>Shuffling…</p>
          </div>
        )}

        {stage === 'pick' && (
          <div>
            <p className="font-bold mb-3">{count - picked.length > 0 ? `Pick ${count - picked.length} more card${count - picked.length === 1 ? '' : 's'}` : 'Laying out the spread…'}</p>
            <div className="grid grid-cols-7 gap-2 sm:gap-3 justify-items-center">
              {spread.map((_, i) => {
                const chosen = picked.includes(i)
                return (
                  <button type="button" key={i} onClick={() => pick(i)} aria-label={`Card ${i + 1}`}
                    style={{ animation: `tarot-in 300ms ease-out ${i * 25}ms both`, transform: chosen ? 'translateY(-8px)' : 'none', opacity: chosen ? 0.45 : 1, transition: 'transform .2s, opacity .2s' }}>
                    <TarotBack width={56} highlighted={chosen} />
                  </button>
                )
              })}
            </div>
            <div className="flex justify-center gap-2 mt-5 pt-4 border-t border-white/10">
              {Array.from({ length: count }, (_, p) => p < picked.length
                ? <TarotBack key={p} width={34} highlighted />
                : <div key={p} style={{ width: 34, height: 54, borderRadius: 4, border: '1px solid rgba(255,255,255,.25)' }} />)}
            </div>
          </div>
        )}

        {stage === 'reveal' && (
          <div>
            <p className="font-bold text-center mb-4">{allTurned ? 'Your spread' : 'Click each card to turn it over'}</p>
            <div className="flex flex-wrap justify-center gap-x-3 gap-y-4">
              {reading.cards.map((c, p) => (
                <button type="button" key={p} onClick={() => setTurned((t) => (t.includes(p) ? t : [...t, p]))} className="flex flex-col items-center gap-1.5">
                  <TarotFlip card={c} revealed={turned.includes(p)} width={w} />
                  <span className="text-[11.5px] font-semibold text-center leading-tight" style={{ color: GOLD, width: w + 8 }}>{c.position}</span>
                </button>
              ))}
            </div>
            <div className="mt-5 flex flex-col gap-2.5">
              {reading.cards.map((c, p) => turned.includes(p) && (
                <div key={p} className="rounded-xl p-3" style={{ background: 'rgba(255,255,255,.06)' }}>
                  <p className="text-xs font-bold" style={{ color: GOLD }}>{c.position.toUpperCase()} · {c.name}{c.reversed ? ' (reversed)' : ''}</p>
                  <p className="text-sm leading-relaxed mt-1">{c.meaning}</p>
                </div>
              ))}
            </div>
            <div className="mt-5">
              {allTurned ? (
                <button type="button" onClick={() => onShare(reading)} className="w-full h-12 rounded-xl font-extrabold flex items-center justify-center gap-2" style={{ background: GOLD, color: BG }}>
                  <Send size={18} /> Share with {userName}
                </button>
              ) : (
                <button type="button" onClick={turnAll} className="w-full h-12 rounded-xl font-bold" style={{ color: GOLD, border: `1px solid ${GOLD}` }}>Turn all cards</button>
              )}
            </div>
          </div>
        )}
      </div>
    </div>,
    document.body,
  )
}
