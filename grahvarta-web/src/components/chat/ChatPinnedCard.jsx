import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import toast from 'react-hot-toast'
import { Ticket, Flower2, ShoppingBag, Copy, ChevronDown, ChevronUp } from 'lucide-react'
import { fetchChatCard } from '../../lib/features'

const rs = (n) => `₹${Number(n || 0).toLocaleString('en-IN', { maximumFractionDigits: 0 })}`

/**
 * Small sticky card on top of a chat: the astrologer's coupon code, and a pooja / shop product
 * the astrologer shared. Updates live when the astrologer pins something (socket `chat_card_updated`).
 */
export default function ChatPinnedCard({ astrologerId, socketRef }) {
  const [card, setCard] = useState(null)
  const [collapsed, setCollapsed] = useState(false)

  useEffect(() => {
    let live = true
    fetchChatCard(astrologerId).then((c) => live && setCard(c)).catch(() => {})
    return () => { live = false }
  }, [astrologerId])

  // The consultation socket is created inside useConsultation; attach once it exists.
  useEffect(() => {
    let socket = null
    const onUpdate = (c) => {
      if (c && String(c.astrologer_id) === String(astrologerId)) {
        setCard(c)
        setCollapsed(false)
      }
    }
    const attach = () => {
      if (socket || !socketRef?.current) return
      socket = socketRef.current
      socket.on('chat_card_updated', onUpdate)
    }
    attach()
    const t = setInterval(attach, 1000)
    return () => {
      clearInterval(t)
      socket?.off('chat_card_updated', onUpdate)
    }
  }, [astrologerId, socketRef])

  if (!card || card.empty) return null
  const { coupon, pooja, product } = card

  const copy = () => navigator.clipboard?.writeText(coupon.code).then(() => toast.success('Code copied')).catch(() => {})

  return (
    <div className="border-b border-border bg-gradient-to-r from-orange/10 to-gold/5 px-3 py-2 shrink-0">
      <button type="button" onClick={() => setCollapsed((c) => !c)} className="w-full flex items-center justify-between text-[11px] font-semibold uppercase tracking-wide text-orange">
        Shared by your astrologer {collapsed ? <ChevronDown size={14} /> : <ChevronUp size={14} />}
      </button>
      {!collapsed && (
        <div className="flex gap-2 overflow-x-auto mt-1.5 pb-0.5">
          {coupon && (
            <button type="button" onClick={copy} className="shrink-0 flex items-center gap-2 bg-card border border-dashed border-orange/60 rounded-xl px-3 py-1.5 text-left">
              <Ticket size={16} className="text-orange" />
              <span>
                <span className="block text-xs text-text-muted leading-tight">Use coupon code</span>
                <span className="font-mono font-bold text-sm inline-flex items-center gap-1">{coupon.code} <Copy size={11} /></span>
              </span>
            </button>
          )}
          {pooja && (
            <Link to={`/puja/${pooja.slug || pooja.id}`} className="shrink-0 flex items-center gap-2 bg-card border border-border rounded-xl px-2 py-1.5 hover:border-orange/50 max-w-[240px]">
              {pooja.image
                ? <img src={pooja.image} alt="" className="w-9 h-9 rounded-lg object-cover" />
                : <span className="w-9 h-9 rounded-lg bg-orange/10 text-orange flex items-center justify-center"><Flower2 size={16} /></span>}
              <span className="min-w-0">
                <span className="block text-sm font-medium truncate">{pooja.name}</span>
                <span className="text-xs text-orange">{rs(pooja.price)} · Book pooja</span>
              </span>
            </Link>
          )}
          {product && (
            <a href={product.url} target="_blank" rel="noreferrer" className="shrink-0 flex items-center gap-2 bg-card border border-border rounded-xl px-2 py-1.5 hover:border-orange/50 max-w-[240px]">
              {product.image
                ? <img src={product.image} alt="" className="w-9 h-9 rounded-lg object-cover" />
                : <span className="w-9 h-9 rounded-lg bg-orange/10 text-orange flex items-center justify-center"><ShoppingBag size={16} /></span>}
              <span className="min-w-0">
                <span className="block text-sm font-medium truncate">{product.name}</span>
                <span className="text-xs text-orange">{product.price ? `${rs(product.price)} · ` : ''}View in store</span>
              </span>
            </a>
          )}
        </div>
      )}
    </div>
  )
}
