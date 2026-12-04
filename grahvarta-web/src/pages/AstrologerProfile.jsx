import { useEffect, useState } from 'react'
import { Link, useNavigate, useParams, Navigate } from 'react-router-dom'
import { ArrowLeft, MessageCircle, Phone, Video, CheckCircle2, Ticket, Copy, Gift } from 'lucide-react'
import toast from 'react-hot-toast'
import Badge from '../components/ui/Badge'
import StarRating from '../components/ui/StarRating'
import Card from '../components/ui/Card'
import Avatar from '../components/ui/Avatar'
import { fetchAstrologerById, fetchAstrologerReviews } from '../lib/astrologers'
import { normalizeAstrologer, normalizeReview } from '../lib/astrologerDisplay'
import { useRequireAuth } from '../context/RequireAuthContext'
import { setPageMeta } from '../lib/demo'
import { fetchAstrologerCode, validateCoupon } from '../lib/features'
import { ApiError } from '../lib/api'

export default function AstrologerProfile() {
  const { id } = useParams()
  const navigate = useNavigate()
  const requireAuth = useRequireAuth()

  const [astrologer, setAstrologer] = useState(null)
  const [reviews, setReviews] = useState([])
  const [loading, setLoading] = useState(true)
  const [notFound, setNotFound] = useState(false)
  const [code, setCode] = useState(null)
  const [useCode, setUseCode] = useState(true)
  const [referralCode, setReferralCode] = useState(null)

  useEffect(() => { fetchAstrologerCode(id).then(setCode).catch(() => setCode(null)) }, [id])

  useEffect(() => {
    let cancelled = false
    setLoading(true)
    setNotFound(false)

    Promise.all([fetchAstrologerById(id), fetchAstrologerReviews(id).catch(() => [])])
      .then(([raw, rawReviews]) => {
        if (cancelled) return
        if (!raw) {
          setNotFound(true)
          return
        }
        setAstrologer(normalizeAstrologer(raw))
        setReferralCode(raw.referral_code || null)
        setReviews(rawReviews.map(normalizeReview))
      })
      .catch(() => {
        if (!cancelled) setNotFound(true)
      })
      .finally(() => {
        if (!cancelled) setLoading(false)
      })

    return () => {
      cancelled = true
    }
  }, [id])

  useEffect(() => {
    if (astrologer) {
      setPageMeta({
        title: `${astrologer.name} — Astrologer Profile | GrahVarta`,
        description: astrologer.bio || `Consult ${astrologer.name} on GrahVarta.`,
        image: astrologer.photo,
      })
    }
  }, [astrologer])

  if (notFound) {
    return <Navigate to="/astrologers" replace />
  }

  if (loading || !astrologer) {
    return (
      <div className="container-page py-24 flex flex-col items-center justify-center text-center gap-4 min-h-[40vh]">
        <span className="w-12 h-12 rounded-full border-4 border-surface-light border-t-orange animate-spin" />
      </div>
    )
  }

  const { name, photo, badge, expertise, languages, experienceYears, rating, reviewCount, pricePerMin, online, bio } =
    astrologer

  // Applies the astrologer's own coupon code when it's on and valid for this user; otherwise starts without it.
  async function go(path, type) {
    if (!code || !useCode) return navigate(path)
    try {
      await validateCoupon({ code: code.code, context: 'consultation', consultation_type: type, astrologer_id: id })
      navigate(`${path}${path.includes('?') ? '&' : '?'}coupon=${encodeURIComponent(code.code)}`)
    } catch (err) {
      toast(err instanceof ApiError ? `${err.message} Starting without the code.` : 'Starting without the code.')
      navigate(path)
    }
  }

  function startChat() {
    requireAuth(() => go(`/chat/${id}`, 'chat'), `Log in to chat with ${name}.`)
  }

  function startCall() {
    requireAuth(() => go(`/call/${id}`, 'voice'), `Log in to call ${name}.`)
  }

  function startVideoCall() {
    requireAuth(() => go(`/call/${id}?type=video`, 'video'), `Log in to video call ${name}.`)
  }

  return (
    <div className="container-page py-8 sm:py-12">
      <Link to="/astrologers" className="inline-flex items-center gap-1 text-sm text-text-secondary hover:text-orange mb-6">
        <ArrowLeft size={16} /> All astrologers
      </Link>

      <div className="grid lg:grid-cols-3 gap-8">
        {/* Left: main info */}
        <div className="lg:col-span-2 flex flex-col gap-8">
          <Card className="flex flex-col sm:flex-row gap-5">
            <div className="mx-auto sm:mx-0">
              <Avatar src={photo} name={name} size={128} rounded="rounded-2xl" online={online} />
            </div>
            <div className="flex-1 text-center sm:text-left">
              <div className="flex flex-col sm:flex-row sm:items-center gap-2 justify-center sm:justify-start">
                <h1 className="text-xl sm:text-2xl font-bold">{name}</h1>
                {badge && (
                  <Badge tone="gold" className="w-fit mx-auto sm:mx-0">
                    <CheckCircle2 size={12} /> {badge}
                  </Badge>
                )}
              </div>
              <StarRating rating={rating} reviewCount={reviewCount} className="justify-center sm:justify-start mt-2" />
              {expertise.length > 0 && (
                <div className="flex flex-wrap justify-center sm:justify-start gap-1.5 mt-3">
                  {expertise.map((tag) => (
                    <span key={tag} className="text-[11px] px-2 py-1 rounded-full bg-surface-light text-text-secondary">
                      {tag}
                    </span>
                  ))}
                </div>
              )}
              <div className="flex flex-wrap justify-center sm:justify-start gap-4 text-xs text-text-secondary mt-3">
                <span>{languages.join(', ') || '—'}</span>
                <span>{experienceYears} yrs experience</span>
                {pricePerMin > 0 && <span className="text-orange font-semibold">₹{pricePerMin}/min</span>}
              </div>
            </div>
          </Card>

          {bio && (
            <section>
              <h2 className="text-lg font-semibold mb-2">About</h2>
              <p className="text-sm text-text-secondary leading-relaxed">{bio}</p>
            </section>
          )}

          {expertise.length > 0 && (
            <section>
              <h2 className="text-lg font-semibold mb-3">Areas of Expertise</h2>
              <ul className="grid grid-cols-2 sm:grid-cols-3 gap-2">
                {expertise.map((tag) => (
                  <li key={tag} className="card !p-3 text-sm text-center">{tag}</li>
                ))}
              </ul>
            </section>
          )}

          <section>
            <h2 className="text-lg font-semibold mb-3">Reviews</h2>
            {reviews.length === 0 ? (
              <p className="text-sm text-text-muted">No reviews yet.</p>
            ) : (
              <>
                <div className="flex items-center gap-3 mb-4">
                  <span className="text-3xl font-bold text-gold">{rating.toFixed(1)}</span>
                  <div>
                    <StarRating rating={rating} showValue={false} />
                    <p className="text-xs text-text-muted mt-0.5">{reviewCount.toLocaleString()} reviews</p>
                  </div>
                </div>
                <div className="flex flex-col gap-3">
                  {reviews.map((r) => (
                    <Card key={r.id} className="!p-4">
                      <div className="flex items-center justify-between mb-1">
                        <p className="text-sm font-semibold">{r.user}</p>
                        <span className="text-xs text-text-muted">{r.date}</span>
                      </div>
                      <StarRating rating={r.rating} showValue={false} className="mb-1.5" />
                      {r.text && <p className="text-sm text-text-secondary leading-relaxed">{r.text}</p>}
                    </Card>
                  ))}
                </div>
              </>
            )}
          </section>
        </div>

        {/* Right: sticky consult card */}
        <div className="lg:col-span-1">
          <Card className="sticky top-20 flex flex-col gap-4">
            <div className="flex items-center justify-between">
              <span className="text-sm text-text-secondary">Consultation fee</span>
              <span className="text-lg font-bold text-orange">{pricePerMin > 0 ? `₹${pricePerMin}/min` : '—'}</span>
            </div>
            {code && (
              <div className="rounded-xl border border-dashed border-orange/60 bg-orange/5 p-3">
                <div className="flex items-center gap-2">
                  <Ticket size={16} className="text-orange shrink-0" />
                  <p className="text-xs text-text-secondary flex-1">Use coupon code</p>
                  <button type="button" onClick={() => navigator.clipboard?.writeText(code.code).then(() => toast.success('Code copied')).catch(() => {})}
                    className="font-mono font-bold text-sm inline-flex items-center gap-1">{code.code} <Copy size={12} /></button>
                </div>
                <p className="text-xs text-orange font-medium mt-1">{code.summary}</p>
                <label className="flex items-center gap-2 text-xs text-text-secondary mt-2 cursor-pointer">
                  <input type="checkbox" checked={useCode} onChange={(e) => setUseCode(e.target.checked)} className="accent-orange" />
                  Apply to my next chat or call
                </label>
              </div>
            )}
            {referralCode && (
              <div className="rounded-xl border border-dashed border-orange/60 bg-orange/5 p-3">
                <div className="flex items-center gap-2">
                  <Gift size={16} className="text-orange shrink-0" />
                  <p className="text-xs text-text-secondary flex-1">Referral code</p>
                  <button type="button" onClick={() => navigator.clipboard?.writeText(referralCode).then(() => toast.success('Code copied')).catch(() => {})}
                    className="font-mono font-bold text-sm inline-flex items-center gap-1">{referralCode} <Copy size={12} /></button>
                </div>
                <p className="text-xs text-text-secondary mt-1">
                  New to GrahVarta? <Link to={`/register?ref=${encodeURIComponent(referralCode)}`} className="text-orange font-medium">Sign up with this code</Link>
                </p>
              </div>
            )}
            <button type="button" onClick={startChat} className="btn-primary w-full">
              <MessageCircle size={18} /> Chat Now
            </button>
            <button type="button" onClick={startCall} className="btn-outline w-full">
              <Phone size={18} /> Call Now
            </button>
            <button type="button" onClick={startVideoCall} className="btn-outline w-full">
              <Video size={18} /> Video Call
            </button>
          </Card>
        </div>
      </div>
    </div>
  )
}
