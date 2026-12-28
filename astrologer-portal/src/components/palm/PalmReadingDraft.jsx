import { useCallback, useEffect, useState } from 'react'
import { createPortal } from 'react-dom'
import { X, Copy, RefreshCw, PenLine, Info } from 'lucide-react'
import toast from 'react-hot-toast'
import { astrologerAPI } from '../../services/api'
import { loadImage } from '../../lib/chatCrypto'
import { PalmIcon } from './Palm'

const ACCENT = '#B4562D'
const MAX_SIDE = 1280

// Decrypted chat photo (blob URL) -> JPEG, longest side at most 1280 px, base64.
async function photoForDraft(payload) {
  const url = await loadImage(payload)
  const img = await new Promise((resolve, reject) => {
    const el = new Image()
    el.onload = () => resolve(el)
    el.onerror = () => reject(new Error('Photo could not be read'))
    el.src = url
  })
  const scale = Math.min(1, MAX_SIDE / Math.max(img.naturalWidth, img.naturalHeight))
  const canvas = document.createElement('canvas')
  canvas.width = Math.round(img.naturalWidth * scale)
  canvas.height = Math.round(img.naturalHeight * scale)
  canvas.getContext('2d').drawImage(img, 0, 0, canvas.width, canvas.height)
  return canvas.toDataURL('image/jpeg', 0.85).split(',')[1]
}

/**
 * Draft palm reading for the photos a user sent. The photos are decrypted in
 * this browser and sent to our server only now, because the astrologer asked.
 * The astrologer edits the draft, then copies it or puts it in the message box
 * (`onUse`); nothing reaches the user until the astrologer sends it.
 */
export default function PalmReadingDraft({ hands, userName, onUse, onClose }) {
  const [text, setText] = useState('')
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState(null)

  const generate = useCallback(async () => {
    setLoading(true)
    setError(null)
    try {
      const images = []
      for (const h of hands.slice(0, 2)) images.push({ side: h.side, mime: 'image/jpeg', data: await photoForDraft(h.i) })
      const first = (userName || '').trim().split(' ')[0]
      const r = await astrologerAPI.palmReadingDraft({ images, ...(first ? { name: first } : {}) })
      setText(r.data?.data?.text || '')
    } catch (e) {
      setError(e.response?.data?.message || 'Could not prepare the palm reading. Please try again.')
    } finally {
      setLoading(false)
    }
  }, [hands, userName])

  useEffect(() => { generate() }, [generate])

  const copy = async () => {
    try {
      await navigator.clipboard.writeText(text.trim())
      toast.success('Palm reading copied')
    } catch {
      toast.error('Could not copy. Select the text and copy it instead.')
    }
  }

  return createPortal(
    <div className="fixed inset-0 z-[100] flex items-center justify-center p-3 sm:p-6 bg-black/60" role="dialog" aria-modal="true" aria-label="Palm reading draft">
      <div className="w-full max-w-2xl max-h-full flex flex-col rounded-2xl bg-surface p-5 text-text-primary shadow-xl">
        <div className="flex items-center justify-between mb-3">
          <h2 className="font-bold text-lg flex items-center gap-2"><PalmIcon left={false} size={20} />Palm reading draft</h2>
          <div className="flex items-center gap-1">
            {!loading && !error && (
              <button type="button" onClick={generate} title="Write again" aria-label="Write again" className="p-1.5 text-text-muted hover:text-text-primary"><RefreshCw size={18} /></button>
            )}
            <button type="button" onClick={onClose} aria-label="Close" className="p-1 text-text-muted hover:text-text-primary"><X size={20} /></button>
          </div>
        </div>

        {loading ? (
          <div className="py-16 flex flex-col items-center gap-3 text-center">
            <span className="w-9 h-9 rounded-full border-[3px] border-t-transparent animate-spin" style={{ borderColor: ACCENT, borderTopColor: 'transparent' }} />
            <p className="text-sm">Reading the palm{hands.length > 1 ? 's' : ''}…</p>
            <p className="text-xs text-text-muted">This takes about 15 seconds</p>
          </div>
        ) : error ? (
          <div className="py-12 flex flex-col items-center gap-3 text-center">
            <PalmIcon left={false} size={40} />
            <p className="text-sm max-w-sm">{error}</p>
            <button type="button" onClick={generate} className="mt-1 inline-flex items-center gap-1.5 px-4 py-2 rounded-xl border border-border text-sm font-semibold hover:bg-card">
              <RefreshCw size={15} />Try again
            </button>
          </div>
        ) : (
          <>
            <p className="flex items-start gap-2 text-xs rounded-xl p-3 mb-3" style={{ background: `${ACCENT}14` }}>
              <Info size={15} className="shrink-0 mt-px" style={{ color: ACCENT }} />
              A starting point for your reading. Check it against the photos, edit it in your own words, then send it.
            </p>
            <textarea
              value={text}
              onChange={(e) => setText(e.target.value)}
              aria-label="Palm reading"
              className="flex-1 min-h-[300px] w-full rounded-xl border border-border bg-card p-3 text-[14.5px] leading-relaxed outline-none focus:border-primary resize-none"
            />
            <div className="flex gap-3 mt-3">
              <button type="button" onClick={copy} className="flex-1 inline-flex items-center justify-center gap-1.5 py-2.5 rounded-xl border border-border font-semibold text-sm hover:bg-card">
                <Copy size={16} />Copy
              </button>
              {onUse && (
                <button type="button" onClick={() => { onUse(text.trim()); onClose() }} className="flex-1 inline-flex items-center justify-center gap-1.5 py-2.5 rounded-xl font-semibold text-sm text-white" style={{ background: ACCENT }}>
                  <PenLine size={16} />Use in message
                </button>
              )}
            </div>
          </>
        )}
      </div>
    </div>,
    document.body
  )
}
