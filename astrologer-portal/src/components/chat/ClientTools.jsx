import { useEffect, useState } from 'react'
import toast from 'react-hot-toast'
import { X, Pin, Flower2, ShoppingBag, Search, Ticket } from 'lucide-react'
import api, { featuresAPI } from '../../services/api'

const rs = (n) => `₹${Number(n || 0).toLocaleString('en-IN', { maximumFractionDigits: 0 })}`
const errMsg = (e, d) => e?.response?.data?.message || d

function Sheet({ title, onClose, children }) {
  return (
    <div className="fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-4" onClick={onClose}>
      <div className="card w-full max-w-lg max-h-[90vh] overflow-y-auto" onClick={(e) => e.stopPropagation()}>
        <div className="flex items-center justify-between mb-4">
          <h3 className="font-semibold">{title}</h3>
          <button type="button" onClick={onClose} className="text-text-muted hover:text-text-primary"><X size={18} /></button>
        </div>
        {children}
      </div>
    </div>
  )
}

/** Send a past client a notification with a short message and an optional saved remedy. */
export function ApproachUserDialog({ userId, userName, onClose }) {
  const [message, setMessage] = useState('')
  const [remedies, setRemedies] = useState([])
  const [remedyId, setRemedyId] = useState('')
  const [sending, setSending] = useState(false)

  useEffect(() => {
    api.get('/astrologers/me/chat-settings').then((r) => setRemedies(r.data?.data?.remedies || [])).catch(() => {})
  }, [])

  async function send() {
    if (message.trim().length < 2) return toast.error('Write a message')
    setSending(true)
    try {
      await featuresAPI.approachUser({ user_id: userId, message: message.trim(), remedy_id: remedyId || undefined })
      toast.success(`Sent to ${userName || 'the user'}`)
      onClose()
    } catch (e) {
      toast.error(errMsg(e, 'Could not send'))
    } finally { setSending(false) }
  }

  return (
    <Sheet title={`Approach ${userName || 'user'}`} onClose={onClose}>
      <p className="text-xs text-text-muted mb-3">They get a notification that opens a chat with you. You can message a client at most twice a day.</p>
      <textarea className="input-field resize-none" rows={4} maxLength={500} value={message} onChange={(e) => setMessage(e.target.value)}
        placeholder={`e.g. Namaste ${userName || ''}, how are things since our last session?`} autoFocus />
      <p className="text-[11px] text-text-muted text-right">{message.length}/500</p>
      <label className="text-xs text-text-muted block mt-2 mb-1">Attach a remedy (optional)</label>
      <select className="input-field" value={remedyId} onChange={(e) => setRemedyId(e.target.value)}>
        <option value="">No remedy</option>
        {remedies.map((r) => <option key={r.id} value={r.id}>{r.title}</option>)}
      </select>
      {remedyId && <p className="text-xs text-text-secondary mt-2 whitespace-pre-wrap bg-surface-light rounded-xl p-2">{remedies.find((r) => String(r.id) === String(remedyId))?.body}</p>}
      {!remedies.length && <p className="text-[11px] text-text-muted mt-1">Save remedies in the astrologer app (Chat settings) to attach them here.</p>}
      <div className="flex gap-3 mt-4">
        <button type="button" onClick={onClose} className="btn-ghost flex-1">Cancel</button>
        <button type="button" onClick={send} disabled={sending} className="btn-primary flex-1">{sending ? 'Sending…' : 'Send notification'}</button>
      </div>
    </Sheet>
  )
}

/** Pin a pooja and/or a store product to the top of the chat with this user (they see it live). */
export function PinCardDialog({ userId, userName, onClose }) {
  const [card, setCard] = useState(null)
  const [poojas, setPoojas] = useState([])
  const [q, setQ] = useState('')
  const [products, setProducts] = useState([])
  const [code, setCode] = useState(null)
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    featuresAPI.getChatCard(userId).then((r) => setCard(r.data.data)).catch(() => setCard({}))
    featuresAPI.getPoojas().then((r) => setPoojas(r.data.data || [])).catch(() => {})
    featuresAPI.getMyCode().then((r) => setCode(r.data.data)).catch(() => {})
  }, [userId])

  useEffect(() => {
    const t = setTimeout(() => featuresAPI.getStoreProducts(q.trim()).then((r) => setProducts(r.data.data || [])).catch(() => {}), 300)
    return () => clearTimeout(t)
  }, [q])

  async function save(patch, msg) {
    setBusy(true)
    try {
      const r = await featuresAPI.setChatCard({ user_id: userId, ...patch })
      setCard(r.data.data)
      toast.success(msg)
    } catch (e) {
      toast.error(errMsg(e, 'Could not update'))
    } finally { setBusy(false) }
  }

  return (
    <Sheet title={`Pin for ${userName || 'user'}`} onClose={onClose}>
      <p className="text-xs text-text-muted mb-3">Shows as a small card at the top of your chat with them, along with your coupon code.</p>

      <div className="rounded-xl border border-dashed border-orange/50 p-3 mb-4 flex items-center gap-2 text-sm">
        <Ticket size={16} className="text-orange" />
        {code ? <span>Your code <b className="font-mono">{code.code}</b> · {code.summary}</span> : <span className="text-text-muted">No coupon code yet. Ask the GrahVarta team to create one for you.</span>}
      </div>

      <p className="text-sm font-semibold mb-2 flex items-center gap-1.5"><Flower2 size={15} className="text-orange" /> Pooja</p>
      {card?.pooja ? (
        <div className="flex items-center justify-between gap-2 rounded-xl bg-surface-light p-2 mb-2 text-sm">
          <span className="truncate">{card.pooja.name} · {rs(card.pooja.price)}</span>
          <button type="button" disabled={busy} onClick={() => save({ pooja_id: null }, 'Pooja removed')} className="text-error text-xs shrink-0">Remove</button>
        </div>
      ) : null}
      <div className="max-h-40 overflow-y-auto flex flex-col gap-1 mb-4">
        {poojas.map((p) => (
          <button key={p.id} type="button" disabled={busy} onClick={() => save({ pooja_id: p.id }, `${p.name} pinned`)}
            className={`text-left text-sm px-3 py-2 rounded-lg border ${card?.pooja?.id === p.id ? 'border-orange bg-orange/10' : 'border-border hover:border-orange/50'}`}>
            {p.name} <span className="text-text-muted">· {rs(p.price)}</span>
          </button>
        ))}
        {!poojas.length && <p className="text-xs text-text-muted">No poojas available.</p>}
      </div>

      <p className="text-sm font-semibold mb-2 flex items-center gap-1.5"><ShoppingBag size={15} className="text-orange" /> Store product</p>
      {card?.product ? (
        <div className="flex items-center justify-between gap-2 rounded-xl bg-surface-light p-2 mb-2 text-sm">
          <span className="truncate">{card.product.name}</span>
          <button type="button" disabled={busy} onClick={() => save({ product: null }, 'Product removed')} className="text-error text-xs shrink-0">Remove</button>
        </div>
      ) : null}
      <div className="relative mb-2">
        <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-text-muted" />
        <input className="input-field !pl-8" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search gemstones, rudraksha…" />
      </div>
      <div className="max-h-56 overflow-y-auto flex flex-col gap-1">
        {products.map((p) => (
          <button key={p.id} type="button" disabled={busy}
            onClick={() => save({ product: { slug: p.slug, name: p.name, image: p.image, price: p.price } }, `${p.name} pinned`)}
            className={`flex items-center gap-2 text-left text-sm px-2 py-1.5 rounded-lg border ${card?.product?.slug === p.slug ? 'border-orange bg-orange/10' : 'border-border hover:border-orange/50'}`}>
            {p.image ? <img src={p.image} alt="" className="w-9 h-9 rounded object-cover" /> : <ShoppingBag size={18} className="text-text-muted" />}
            <span className="flex-1 truncate">{p.name}</span>
            <span className="text-text-muted">{rs(p.price)}</span>
          </button>
        ))}
        {!products.length && <p className="text-xs text-text-muted">No products found.</p>}
      </div>
      <button type="button" onClick={onClose} className="btn-ghost w-full mt-4"><Pin size={14} className="inline mr-1" /> Done</button>
    </Sheet>
  )
}

