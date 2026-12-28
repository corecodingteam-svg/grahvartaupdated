// Palmistry in chat (website side). The astrologer asks for palm photos and the user
// sends them from a guided upload window. Both travel as encrypted chat messages:
//   request: {t:'palm_req', s:'both'|'left'|'right'}
//   photos:  {t:'palm', h:[{side:'left'|'right', i:<encrypted image payload>}]}
//
// SAME FILE in grahvarta-web/src/components/palm/ and astrologer-portal/src/components/palm/.
// The apps: lib/widgets/palm/palm_widgets.dart (+ palm_capture_screen.dart in the user app).
import { useEffect, useMemo, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { Hand, Camera, Sun, Maximize, Ruler, X } from 'lucide-react'
import EncryptedImage from '../../lib/EncryptedImage'

const ACCENT = '#B4562D'

export const palmSides = (s) => (s === 'left' ? ['left'] : s === 'right' ? ['right'] : ['left', 'right'])
export const palmSideLabel = (side) => (side === 'left' ? 'Left palm' : 'Right palm')
/** 'photos of both your palms' / 'a photo of your left palm' (whose = 'your' | 'their'). */
export const palmRequestPhrase = (s, whose) => (s === 'left' || s === 'right' ? `a photo of ${whose} ${s} palm` : `photos of both ${whose} palms`)

/** A palm icon; `left` mirrors it. */
export function PalmIcon({ left, size = 24, color = ACCENT, className = '' }) {
  return <Hand size={size} color={color} className={className} style={left ? undefined : { transform: 'scaleX(-1)' }} />
}

/** Palm photos a user sent, each labelled with its hand. */
/** With `onDraft` (astrologer side) photos the user sent get a "Draft reading" button. */
export function PalmPhotosCard({ payload, fromMe = false, onDraft }) {
  const hands = (payload?.h || []).filter((h) => h?.i)
  if (!hands.length) return <span>🖐 Palm photos</span>
  return (
    <div className="rounded-2xl p-2.5 bg-card text-text-primary" style={{ border: `1px solid ${ACCENT}59` }}>
      <p className="flex items-center gap-1.5 text-[13px] font-bold mb-2"><PalmIcon left={false} size={15} />{fromMe ? 'Palm photos sent' : 'Palm photos'}</p>
      <div className="flex gap-2">
        {hands.map((h, i) => (
          <div key={i} className="flex flex-col items-center gap-1">
            <EncryptedImage payload={h.i} className={hands.length === 1 ? '!max-w-[220px]' : '!max-w-[130px]'} />
            <span className="text-[11.5px] font-semibold" style={{ color: ACCENT }}>{palmSideLabel(h.side)}</span>
          </div>
        ))}
      </div>
      {onDraft && !fromMe && (
        <button type="button" onClick={() => onDraft(hands)} className="mt-2 inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-[12.5px] font-semibold"
          style={{ color: ACCENT, border: `1px solid ${ACCENT}80` }}>
          ✨ Draft reading
        </button>
      )}
    </div>
  )
}

/** The astrologer's request; with `onRespond` the user gets a "Take palm photos" button. */
export function PalmRequestCard({ sides, onRespond }) {
  return (
    <div className="w-[250px] max-w-full rounded-2xl p-3 text-text-primary" style={{ background: `${ACCENT}14`, border: `1px solid ${ACCENT}66` }}>
      <p className="flex items-center gap-1 font-extrabold text-sm">
        {palmSides(sides).map((s) => <PalmIcon key={s} left={s === 'left'} size={20} />)}
        <span className="ml-1">Palm reading</span>
      </p>
      <p className="text-[12.5px] leading-snug mt-1.5">
        {onRespond
          ? `Your astrologer asked for ${palmRequestPhrase(sides, 'your')}. We'll guide you through it.`
          : `You asked for ${palmRequestPhrase(sides, 'their')}.`}
      </p>
      {onRespond && (
        <button type="button" onClick={onRespond} className="mt-2.5 w-full h-9 rounded-xl text-white text-sm font-semibold flex items-center justify-center gap-1.5" style={{ background: ACCENT }}>
          <Camera size={16} /> Take palm photos
        </button>
      )}
    </div>
  )
}

const TIPS = [
  [Sun, 'Good, even light', 'Near a window or under a bright light. No flash.'],
  [Hand, 'Palm open and flat', 'Fingers relaxed and slightly apart.'],
  [Maximize, 'Whole hand in the frame', 'From the fingertips to the wrist.'],
  [Ruler, 'Camera straight above', 'About 25–30 cm away, parallel to the palm.'],
]

/** Guided palm photos, one hand at a time. onSend([{side, file}]) with the chosen photos. */
export function PalmCapture({ requested, onSend, onClose }) {
  const sides = useMemo(() => palmSides(requested), [requested])
  const [step, setStep] = useState(0)
  const [files, setFiles] = useState({})
  const [sending, setSending] = useState(false)
  const inputRef = useRef(null)
  const side = sides[step]
  const file = files[side]
  const preview = useMemo(() => (file ? URL.createObjectURL(file) : null), [file])
  useEffect(() => () => { if (preview) URL.revokeObjectURL(preview) }, [preview])
  useEffect(() => {
    const esc = (e) => e.key === 'Escape' && onClose()
    window.addEventListener('keydown', esc)
    return () => window.removeEventListener('keydown', esc)
  }, [onClose])
  const last = step === sides.length - 1

  async function next() {
    if (!last) return setStep(step + 1)
    setSending(true)
    try {
      await onSend(sides.filter((s) => files[s]).map((s) => ({ side: s, file: files[s] })))
    } finally {
      setSending(false)
    }
  }

  return createPortal(
    <div className="fixed inset-0 z-[100] flex items-center justify-center p-3 sm:p-6 bg-black/60" role="dialog" aria-modal="true" aria-label="Palm photos">
      <div className="w-full max-w-md max-h-full overflow-y-auto rounded-2xl bg-surface p-5 text-text-primary shadow-xl">
        <div className="flex items-center justify-between mb-3">
          <h2 className="font-bold text-lg">{palmSideLabel(side)}{sides.length > 1 ? ` · ${step + 1} of ${sides.length}` : ''}</h2>
          <button type="button" onClick={onClose} aria-label="Close" className="p-1 text-text-muted hover:text-text-primary"><X size={20} /></button>
        </div>
        <div className="aspect-[4/5] rounded-2xl overflow-hidden flex flex-col items-center justify-center text-center" style={{ background: `${ACCENT}0f`, border: `1.5px solid ${ACCENT}59` }}>
          {preview
            ? <img src={preview} alt={palmSideLabel(side)} className="w-full h-full object-cover" />
            : <>
                <PalmIcon left={side === 'left'} size={150} color={`${ACCENT}8c`} />
                <p className="mt-3 px-4 text-sm font-bold" style={{ color: ACCENT }}>Your {side === 'left' ? 'LEFT' : 'RIGHT'} hand, palm facing the camera</p>
              </>}
        </div>
        {!file ? (
          <ul className="mt-4 flex flex-col gap-2.5">
            {TIPS.map(([Icon, title, text]) => (
              <li key={title} className="flex gap-2.5">
                <Icon size={19} color={ACCENT} className="shrink-0 mt-0.5" />
                <span><span className="block text-sm font-semibold">{title}</span><span className="block text-xs text-text-muted">{text}</span></span>
              </li>
            ))}
          </ul>
        ) : (
          <p className="mt-4 text-sm text-text-secondary text-center">Check that all the lines on the palm are sharp and clearly visible. If not, retake it.</p>
        )}
        <input ref={inputRef} type="file" accept="image/*" capture="environment" className="hidden"
          onChange={(e) => { const f = e.target.files?.[0]; e.target.value = ''; if (f && f.type.startsWith('image/')) setFiles((m) => ({ ...m, [side]: f })) }} />
        <div className="mt-5 flex gap-3">
          {!file ? (
            <button type="button" onClick={() => inputRef.current?.click()} className="flex-1 h-11 rounded-xl text-white font-semibold flex items-center justify-center gap-2" style={{ background: ACCENT }}>
              <Camera size={18} /> Take or choose a photo
            </button>
          ) : (
            <>
              <button type="button" disabled={sending} onClick={() => setFiles((m) => { const n = { ...m }; delete n[side]; return n })} className="flex-1 h-11 rounded-xl font-semibold border border-border disabled:opacity-50">Retake</button>
              <button type="button" disabled={sending} onClick={next} className="flex-1 h-11 rounded-xl text-white font-semibold disabled:opacity-60" style={{ background: ACCENT }}>
                {sending ? 'Sending…' : last ? `Send ${Object.keys(files).length === 1 ? 'photo' : 'photos'}` : 'Next hand'}
              </button>
            </>
          )}
        </div>
        {step > 0 && !sending && <button type="button" onClick={() => setStep(step - 1)} className="mt-3 w-full text-sm text-text-muted">Back to {palmSideLabel(sides[step - 1]).toLowerCase()}</button>}
      </div>
    </div>,
    document.body,
  )
}
