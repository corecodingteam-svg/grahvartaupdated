import { useEffect, useState } from 'react'
import { Link, useNavigate, useParams, useSearchParams } from 'react-router-dom'
import toast from 'react-hot-toast'
import { ArrowLeft, CheckCircle2, Clock, Sparkles, Flower2, Landmark, Loader2, Ticket, X } from 'lucide-react'
import Card from '../components/ui/Card'
import Modal from '../components/ui/Modal'
import { useAuth } from '../context/AuthContext'
import { useRequireAuth } from '../context/RequireAuthContext'
import { fetchPooja, bookPooja, validateCoupon } from '../lib/features'
import { fetchWallet } from '../lib/wallet'
import { ApiError } from '../lib/api'
import { setPageMeta } from '../lib/demo'

const todayIst = () => new Date().toLocaleDateString('en-CA', { timeZone: 'Asia/Kolkata' })
const rs = (n) => `₹${Number(n || 0).toLocaleString('en-IN', { maximumFractionDigits: 2 })}`

function BookingForm({ pooja, onClose }) {
  const { user } = useAuth()
  const navigate = useNavigate()
  const [f, setF] = useState({
    devotee_name: user?.name || '', gotra: '', date_of_birth: user?.date_of_birth?.slice?.(0, 10) || '', birth_time: '',
    birth_place: user?.birth_place || '', family_members: '', sankalp: '', preferred_date: '', phone: user?.phone || '', address: '',
  })
  const [code, setCode] = useState('')
  const [coupon, setCoupon] = useState(null) // { code, discount, summary }
  const [checking, setChecking] = useState(false)
  const [saving, setSaving] = useState(false)
  const [balance, setBalance] = useState(null)
  const set = (k) => (e) => setF((x) => ({ ...x, [k]: e.target.value }))

  useEffect(() => { fetchWallet().then((w) => setBalance(Number(w?.balance ?? 0))).catch(() => {}) }, [])

  const price = Number(pooja.price)
  const payable = Math.max(0, price - (coupon?.discount || 0))

  async function applyCoupon() {
    const c = code.trim().toUpperCase()
    if (!c) return
    setChecking(true)
    try {
      const d = await validateCoupon({ code: c, context: 'pooja', amount: price })
      setCoupon({ code: c, discount: Number(d?.benefit?.discount || 0), summary: d?.coupon?.summary })
      toast.success('Coupon applied')
    } catch (err) {
      setCoupon(null)
      toast.error(err instanceof ApiError ? err.message : 'Could not apply the coupon')
    } finally {
      setChecking(false)
    }
  }

  async function submit(e) {
    e.preventDefault()
    if (!f.devotee_name.trim()) return toast.error('Please enter the devotee name')
    setSaving(true)
    try {
      const body = Object.fromEntries(Object.entries(f).map(([k, v]) => [k, typeof v === 'string' ? v.trim() || undefined : v]))
      if (coupon) body.coupon_code = coupon.code
      const b = await bookPooja(pooja.id, body)
      toast.success(`Booked! Your booking number is ${b?.booking_no || ''}`)
      onClose()
      navigate('/account?tab=poojas')
    } catch (err) {
      if (err instanceof ApiError && err.status === 402) {
        toast.error(err.message)
        navigate('/account?tab=wallet')
        return
      }
      toast.error(err instanceof ApiError ? err.message : 'Booking failed. Please try again.')
    } finally {
      setSaving(false)
    }
  }

  return (
    <form onSubmit={submit} className="flex flex-col gap-3">
      <div>
        <label className="block text-sm font-medium mb-1">Devotee name *</label>
        <input className="input-field" value={f.devotee_name} onChange={set('devotee_name')} required maxLength={120} />
      </div>
      <div className="grid grid-cols-2 gap-3">
        <div><label className="block text-sm font-medium mb-1">Gotra</label><input className="input-field" value={f.gotra} onChange={set('gotra')} maxLength={80} /></div>
        <div><label className="block text-sm font-medium mb-1">Phone</label><input className="input-field" type="tel" value={f.phone} onChange={set('phone')} placeholder="10-digit mobile" /></div>
        <div><label className="block text-sm font-medium mb-1">Date of birth</label><input className="input-field" type="date" value={f.date_of_birth} onChange={set('date_of_birth')} max={todayIst()} /></div>
        <div><label className="block text-sm font-medium mb-1">Birth time</label><input className="input-field" type="time" value={f.birth_time} onChange={set('birth_time')} /></div>
      </div>
      <div><label className="block text-sm font-medium mb-1">Birth place</label><input className="input-field" value={f.birth_place} onChange={set('birth_place')} maxLength={200} /></div>
      <div><label className="block text-sm font-medium mb-1">Preferred date</label><input className="input-field" type="date" value={f.preferred_date} onChange={set('preferred_date')} min={todayIst()} /></div>
      <div><label className="block text-sm font-medium mb-1">Family members to include</label><textarea className="input-field" rows={2} value={f.family_members} onChange={set('family_members')} maxLength={1000} placeholder="Names, one per line" /></div>
      <div><label className="block text-sm font-medium mb-1">Sankalp / your wish</label><textarea className="input-field" rows={2} value={f.sankalp} onChange={set('sankalp')} maxLength={1000} /></div>
      <div><label className="block text-sm font-medium mb-1">Address for prasad</label><textarea className="input-field" rows={2} value={f.address} onChange={set('address')} maxLength={500} /></div>

      <div className="border-t border-divider pt-3">
        {coupon ? (
          <div className="flex items-center justify-between gap-2 text-sm bg-success/10 border border-success/30 rounded-xl px-3 py-2">
            <span className="inline-flex items-center gap-1.5"><Ticket size={15} className="text-success" /> <b>{coupon.code}</b> · −{rs(coupon.discount)}</span>
            <button type="button" onClick={() => setCoupon(null)} aria-label="Remove coupon"><X size={15} /></button>
          </div>
        ) : (
          <div className="flex gap-2">
            <input className="input-field flex-1 !py-2 uppercase" value={code} onChange={(e) => setCode(e.target.value)} placeholder="Coupon code" />
            <button type="button" className="btn-outline !py-2 !px-4 text-sm" onClick={applyCoupon} disabled={checking || !code.trim()}>
              {checking ? <Loader2 size={14} className="animate-spin" /> : 'Apply'}
            </button>
          </div>
        )}
      </div>

      <div className="flex flex-col gap-1 text-sm">
        <div className="flex justify-between"><span className="text-text-secondary">Puja fee</span><span>{rs(price)}</span></div>
        {coupon && <div className="flex justify-between text-success"><span>Coupon</span><span>−{rs(coupon.discount)}</span></div>}
        <div className="flex justify-between font-bold text-base"><span>To pay from wallet</span><span className="text-orange">{rs(payable)}</span></div>
        {balance !== null && (
          <p className={`text-xs ${balance < payable ? 'text-error' : 'text-text-muted'}`}>
            Wallet balance: {rs(balance)}{balance < payable ? ' — please add money first.' : ''}
          </p>
        )}
      </div>

      <button type="submit" className="btn-primary w-full inline-flex items-center justify-center gap-2" disabled={saving}>
        {saving && <Loader2 size={16} className="animate-spin" />}
        {saving ? 'Booking…' : `Pay ${rs(payable)} & Book`}
      </button>
    </form>
  )
}

export default function PujaDetail() {
  const { slug } = useParams()
  const navigate = useNavigate()
  const requireAuth = useRequireAuth()
  const [puja, setPuja] = useState(null)
  const [missing, setMissing] = useState(false)
  const [booking, setBooking] = useState(false)
  const [params, setParams] = useSearchParams()
  const openBooking = () => requireAuth(() => setBooking(true), 'Log in to book this puja.')

  useEffect(() => {
    let live = true
    fetchPooja(slug).then((p) => live && setPuja(p)).catch(() => live && setMissing(true))
    return () => { live = false }
  }, [slug])

  useEffect(() => {
    if (puja) {
      setPageMeta({
        title: `${puja.name} | GrahVarta`,
        description: puja.short_description || '',
        image: puja.image_url || undefined,
      })
    }
  }, [puja])

  useEffect(() => { if (missing) navigate('/puja', { replace: true }) }, [missing, navigate])

  // Arrived from a puja banner (?book=1): open the booking form straight away
  useEffect(() => {
    if (!puja || params.get('book') !== '1') return
    setParams((p) => { p.delete('book'); return p }, { replace: true })
    openBooking()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [puja])

  if (!puja) {
    return (
      <div className="container-page py-24 flex justify-center">
        <span className="w-10 h-10 rounded-full border-4 border-surface-light border-t-orange animate-spin" />
      </div>
    )
  }

  const { name, image_url: image, description, short_description: shortDescription, benefits = [], price, duration, includes = [], temple } = puja

  return (
    <div className="container-page py-8 sm:py-12">
      <Link to="/puja" className="inline-flex items-center gap-1 text-sm text-text-secondary hover:text-orange mb-6">
        <ArrowLeft size={16} /> All pujas
      </Link>

      <div className="grid lg:grid-cols-3 gap-8">
        <div className="lg:col-span-2 flex flex-col gap-8">
          {image ? (
            <button type="button" onClick={openBooking} aria-label={`Book ${name}`} className="block w-full rounded-2xl overflow-hidden border border-border hover:border-orange/60 transition-colors">
              <img src={image} alt={name} className="block w-full h-auto" />
            </button>
          ) : (
            <div className="w-full h-64 sm:h-80 rounded-2xl border border-border bg-gradient-to-br from-orange/20 to-gold/10 flex items-center justify-center">
              <Flower2 size={64} className="text-orange" />
            </div>
          )}

          <section>
            <h1 className="text-xl sm:text-2xl font-bold mb-2">{name}</h1>
            <div className="flex flex-wrap items-center gap-3 text-sm text-text-muted mb-4">
              {duration && <span className="inline-flex items-center gap-1.5"><Clock size={15} /> {duration}</span>}
              {temple && <span className="inline-flex items-center gap-1.5"><Landmark size={15} /> {temple}</span>}
            </div>
            <p className="text-sm text-text-secondary leading-relaxed whitespace-pre-line">{description || shortDescription}</p>
          </section>

          {benefits.length > 0 && (
            <section>
              <h2 className="text-lg font-semibold mb-3">Benefits</h2>
              <ul className="flex flex-col gap-2.5">
                {benefits.map((point) => (
                  <li key={point} className="flex items-start gap-2.5 text-sm">
                    <Sparkles size={16} className="text-orange shrink-0 mt-0.5" />
                    <span className="text-text-secondary">{point}</span>
                  </li>
                ))}
              </ul>
            </section>
          )}
        </div>

        <div className="lg:col-span-1">
          <Card className="card-static sticky top-20 flex flex-col gap-4">
            <div className="flex items-center justify-between">
              <span className="text-sm text-text-secondary">Puja fee</span>
              <span className="text-lg font-bold text-orange">{rs(price)}</span>
            </div>

            {includes.length > 0 && (
              <div>
                <h3 className="text-sm font-semibold text-text-secondary uppercase tracking-wide mb-2.5">Includes</h3>
                <ul className="flex flex-col gap-2">
                  {includes.map((point) => (
                    <li key={point} className="flex items-start gap-2 text-sm">
                      <CheckCircle2 size={15} className="text-gold shrink-0 mt-0.5" />
                      <span className="text-text-secondary">{point}</span>
                    </li>
                  ))}
                </ul>
              </div>
            )}

            <button
              type="button"
              onClick={openBooking}
              className="btn-primary w-full"
            >
              Book Now
            </button>
            <p className="text-xs text-text-muted text-center">Paid from your GrahVarta wallet. Cancel free while the booking is new.</p>
          </Card>
        </div>
      </div>

      <Modal open={booking} onClose={() => setBooking(false)} title={`Book ${name}`} wide>
        {booking && <BookingForm pooja={puja} onClose={() => setBooking(false)} />}
      </Modal>
    </div>
  )
}
