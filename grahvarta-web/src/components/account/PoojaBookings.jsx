import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import toast from 'react-hot-toast'
import { Flower2, Star, LifeBuoy, Loader2, CalendarDays, ChevronDown, ChevronUp } from 'lucide-react'
import Card from '../ui/Card'
import {
  fetchMyPoojaBookings, cancelPoojaBooking, fetchPoojaCare, submitPoojaFeedback, createPoojaSupport,
} from '../../lib/features'
import { ApiError } from '../../lib/api'

const STATUS = {
  pending: { label: 'Received', cls: 'bg-gold/15 text-gold' },
  confirmed: { label: 'Confirmed', cls: 'bg-blue-500/15 text-blue-400' },
  completed: { label: 'Completed', cls: 'bg-success/15 text-success' },
  cancelled: { label: 'Cancelled', cls: 'bg-error/15 text-error' },
}
const rs = (n) => `₹${Number(n || 0).toLocaleString('en-IN', { maximumFractionDigits: 2 })}`
const fmt = (d, time = false) => (d ? new Date(d).toLocaleString('en-IN', {
  day: 'numeric', month: 'short', year: 'numeric', ...(time ? { hour: 'numeric', minute: '2-digit' } : {}),
}) : '')

/** Feedback (only once the pooja is completed) and support (any time). Seen by the GrahVarta team only. */
function PoojaCare({ booking }) {
  const [care, setCare] = useState(null)
  const [rating, setRating] = useState(0)
  const [comment, setComment] = useState('')
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)
  const load = () => fetchPoojaCare(booking.id).then(setCare).catch(() => setCare({ feedback: null, support: [] }))
  useEffect(() => { load() }, [booking.id]) // eslint-disable-line react-hooks/exhaustive-deps

  async function sendFeedback() {
    if (!rating) return toast.error('Please choose a rating')
    setBusy(true)
    try {
      await submitPoojaFeedback(booking.id, rating, comment.trim() || undefined)
      toast.success('Thank you for your feedback 🙏')
      load()
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : 'Could not send feedback')
    } finally { setBusy(false) }
  }

  async function sendSupport() {
    if (message.trim().length < 5) return toast.error('Please describe the problem')
    setBusy(true)
    try {
      await createPoojaSupport(booking.id, message.trim())
      toast.success('Sent. Our team will get back to you soon.')
      setMessage('')
      load()
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : 'Could not send your request')
    } finally { setBusy(false) }
  }

  if (!care) return <div className="h-20 animate-pulse bg-surface-light rounded-xl mt-3" />

  return (
    <div className="mt-3 pt-3 border-t border-divider grid md:grid-cols-2 gap-4">
      <div>
        <p className="text-sm font-semibold mb-2 inline-flex items-center gap-1.5"><Star size={15} className="text-gold" /> Feedback</p>
        {care.feedback ? (
          <div className="text-sm">
            <p className="text-gold">{'★'.repeat(care.feedback.rating)}<span className="text-text-muted">{'★'.repeat(5 - care.feedback.rating)}</span></p>
            {care.feedback.comment && <p className="text-text-secondary mt-1">{care.feedback.comment}</p>}
          </div>
        ) : booking.status !== 'completed' ? (
          <p className="text-xs text-text-muted">You can rate the pooja once it is completed.</p>
        ) : (
          <div className="flex flex-col gap-2">
            <div className="flex gap-1">
              {[1, 2, 3, 4, 5].map((v) => (
                <button key={v} type="button" onClick={() => setRating(v)} aria-label={`Rate ${v}`}>
                  <Star size={22} className={v <= rating ? 'fill-gold text-gold' : 'text-text-muted'} />
                </button>
              ))}
            </div>
            <textarea className="input-field !py-2 text-sm" rows={2} value={comment} onChange={(e) => setComment(e.target.value)} placeholder="How was the pooja? (optional)" maxLength={1000} />
            <button type="button" className="btn-primary !py-2 text-sm w-fit" onClick={sendFeedback} disabled={busy}>Send feedback</button>
          </div>
        )}
      </div>

      <div>
        <p className="text-sm font-semibold mb-2 inline-flex items-center gap-1.5"><LifeBuoy size={15} className="text-orange" /> Support</p>
        {care.support.length > 0 && (
          <div className="flex flex-col gap-2 mb-2 max-h-48 overflow-y-auto">
            {care.support.map((s) => (
              <div key={s.id} className="text-xs bg-surface-light rounded-lg p-2">
                <div className="flex justify-between gap-2 text-text-muted">
                  <span>{fmt(s.created_at, true)}</span>
                  <span className={s.status === 'open' ? 'text-gold' : 'text-success'}>{s.status === 'open' ? 'Open' : 'Resolved'}</span>
                </div>
                <p className="mt-1 whitespace-pre-wrap">{s.message}</p>
                {s.admin_reply && <p className="mt-1 text-orange whitespace-pre-wrap">GrahVarta team: {s.admin_reply}</p>}
              </div>
            ))}
          </div>
        )}
        <textarea className="input-field !py-2 text-sm" rows={2} value={message} onChange={(e) => setMessage(e.target.value)} placeholder="Tell us what went wrong or what you need" maxLength={2000} />
        <button type="button" className="btn-outline !py-2 text-sm w-fit mt-2" onClick={sendSupport} disabled={busy}>
          {busy ? <Loader2 size={14} className="animate-spin" /> : 'Contact support'}
        </button>
      </div>
    </div>
  )
}

export default function PoojaBookings() {
  const [rows, setRows] = useState(null)
  const [error, setError] = useState(false)
  const [open, setOpen] = useState(null)
  const load = () => fetchMyPoojaBookings().then(setRows).catch(() => setError(true))
  useEffect(() => { load() }, [])

  async function cancel(b) {
    if (!window.confirm(`Cancel ${b.pooja_name}? ${rs(b.amount_paid)} will be refunded to your wallet.`)) return
    try {
      const r = await cancelPoojaBooking(b.id)
      toast.success(r?.message || 'Booking cancelled')
      load()
    } catch (err) {
      toast.error(err instanceof ApiError ? err.message : 'Could not cancel')
    }
  }

  if (error) return <Card className="card-static text-center py-10"><p className="text-sm text-text-secondary">Could not load your pooja bookings.</p></Card>
  if (rows === null) return <Card className="h-40 animate-pulse" />
  if (!rows.length) {
    return (
      <Card className="card-static text-center py-10 flex flex-col items-center gap-3">
        <Flower2 size={28} className="text-orange" />
        <p className="text-sm text-text-muted">No pooja bookings yet.</p>
        <Link to="/puja" className="btn-primary !py-2 text-sm">Book a pooja</Link>
      </Card>
    )
  }

  return (
    <div className="flex flex-col gap-3">
      {rows.map((b) => {
        const st = STATUS[b.status] || STATUS.pending
        const expanded = open === b.id
        return (
          <Card key={b.id} className="card-static">
            <div className="flex items-start gap-3">
              {b.image_url
                ? <img src={b.image_url} alt="" className="w-14 h-14 rounded-xl object-cover shrink-0" />
                : <span className="w-14 h-14 rounded-xl bg-orange/10 text-orange flex items-center justify-center shrink-0"><Flower2 size={22} /></span>}
              <div className="min-w-0 flex-1">
                <div className="flex items-start justify-between gap-2">
                  <p className="font-semibold truncate">{b.pooja_name}</p>
                  <span className={`text-[11px] px-2 py-0.5 rounded-md shrink-0 ${st.cls}`}>{st.label}</span>
                </div>
                <p className="text-xs text-text-muted font-mono">{b.booking_no} · {rs(b.amount_paid)}</p>
                <p className="text-xs text-text-secondary mt-1 inline-flex items-center gap-1">
                  <CalendarDays size={12} />
                  {b.scheduled_for ? `Scheduled ${fmt(b.scheduled_for, true)}` : b.preferred_date ? `Preferred ${fmt(b.preferred_date)}` : 'Date to be confirmed'}
                  {b.astrologer_name ? ` · ${b.astrologer_name}` : ''}
                </p>
                {b.admin_notes && <p className="text-xs text-orange mt-1 whitespace-pre-wrap">{b.admin_notes}</p>}
              </div>
            </div>
            <div className="flex items-center gap-4 mt-3">
              <button type="button" onClick={() => setOpen(expanded ? null : b.id)} className="text-xs text-orange font-medium inline-flex items-center gap-1">
                Feedback & support {expanded ? <ChevronUp size={14} /> : <ChevronDown size={14} />}
              </button>
              {b.status === 'pending' && (
                <button type="button" onClick={() => cancel(b)} className="text-xs text-error font-medium">Cancel & refund</button>
              )}
            </div>
            {expanded && <PoojaCare booking={b} />}
          </Card>
        )
      })}
    </div>
  )
}
