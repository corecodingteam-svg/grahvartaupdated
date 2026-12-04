import { useCallback, useEffect, useLayoutEffect, useState } from 'react'
import { createPortal } from 'react-dom'

const seenKey = (id) => `tour_seen_${id}`

/** True once the tour `id` has been completed or skipped on this browser. */
export function tourSeen(id) {
  try { return localStorage.getItem(seenKey(id)) === '1' } catch { return true }
}

/**
 * First-visit onboarding: a see-through dark overlay that spotlights one element at a time
 * with a short tip (Next / Back / Skip). Same idea as the app's GuidedTour.
 * steps: [{ target: ref, title, body }]. Render it with `open`; it calls onClose when done.
 */
export default function GuidedTour({ id, steps, open, onClose }) {
  const visible = steps.filter((s) => s.target?.current)
  const [i, setI] = useState(0)
  const [rect, setRect] = useState(null)
  const step = visible[i]

  const measure = useCallback(() => {
    const el = step?.target?.current
    if (!el) return setRect(null)
    const r = el.getBoundingClientRect()
    setRect({ top: r.top - 8, left: r.left - 8, width: r.width + 16, height: r.height + 16 })
  }, [step])

  useEffect(() => { if (open) setI(0) }, [open])

  useLayoutEffect(() => {
    if (!open || !step) return undefined
    step.target.current.scrollIntoView({ block: 'center', behavior: 'smooth' })
    const t = setTimeout(measure, 350)
    window.addEventListener('resize', measure)
    window.addEventListener('scroll', measure, { passive: true })
    return () => {
      clearTimeout(t)
      window.removeEventListener('resize', measure)
      window.removeEventListener('scroll', measure)
    }
  }, [open, step, measure])

  if (!open || !step) return null

  const finish = () => {
    try { localStorage.setItem(seenKey(id), '1') } catch { /* storage unavailable */ }
    onClose?.()
  }
  const last = i === visible.length - 1
  const vh = window.innerHeight
  const below = rect ? rect.top + rect.height / 2 < vh * 0.55 : true
  const tipStyle = rect
    ? (below ? { top: Math.min(rect.top + rect.height + 12, vh - 200) } : { bottom: Math.min(vh - rect.top + 12, vh - 200) })
    : { top: '40%' }

  return createPortal(
    <div className="fixed inset-0 z-[60]" role="dialog" aria-modal="true" aria-label={step.title}>
      {/* Dimmed backdrop with a see-through hole around the target */}
      {rect && (
        <div
          className="absolute rounded-2xl ring-2 ring-orange transition-all duration-200 pointer-events-none"
          style={{ ...rect, boxShadow: '0 0 0 9999px rgba(0,0,0,0.72)' }}
        />
      )}
      <div className="absolute inset-0" onClick={() => (last ? finish() : setI(i + 1))} />
      <div className="absolute left-1/2 -translate-x-1/2 w-[min(92vw,380px)] card card-static !p-4 shadow-2xl" style={tipStyle}>
        <div className="flex items-start justify-between gap-2">
          <p className="font-bold">{step.title}</p>
          <span className="text-xs text-text-muted shrink-0">{i + 1}/{visible.length}</span>
        </div>
        <p className="text-sm text-text-secondary mt-1.5 leading-relaxed">{step.body}</p>
        <div className="flex items-center gap-2 mt-3">
          <button type="button" onClick={finish} className="text-sm text-text-muted">Skip</button>
          <span className="flex-1" />
          {i > 0 && <button type="button" onClick={() => setI(i - 1)} className="btn-outline !py-1.5 !px-3 text-sm">Back</button>}
          <button type="button" onClick={() => (last ? finish() : setI(i + 1))} className="btn-primary !py-1.5 !px-4 text-sm">{last ? 'Got it' : 'Next'}</button>
        </div>
      </div>
    </div>,
    document.body
  )
}
