import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { IndianRupee, MessageSquare, Phone, Video, CalendarCheck, Wallet, ArrowUpFromLine, TrendingUp, Loader2 } from 'lucide-react'
import { featuresAPI } from '../../services/api'

const rs = (n) => `₹${Number(n || 0).toLocaleString('en-IN', { maximumFractionDigits: 2 })}`
const ymd = (d) => d.toLocaleDateString('en-CA', { timeZone: 'Asia/Kolkata' })

function rangeFor(key) {
  const today = new Date(`${ymd(new Date())}T00:00:00`)
  if (key === 'today') return [ymd(today), ymd(today)]
  if (key === 'week') {
    const start = new Date(today)
    start.setDate(today.getDate() - ((today.getDay() + 6) % 7)) // Monday
    return [ymd(start), ymd(today)]
  }
  return [ymd(new Date(today.getFullYear(), today.getMonth(), 1)), ymd(today)]
}

const GROUPS = [
  { key: 'chat', label: 'Chat', icon: MessageSquare },
  { key: 'voice', label: 'Audio calls', icon: Phone },
  { key: 'video', label: 'Video calls', icon: Video },
  { key: 'booked', label: 'Booked sessions', icon: CalendarCheck },
]
const TYPE_LABEL = { chat: 'Chat', voice: 'Audio call', video: 'Video call' }

export default function EarningsPage() {
  const [period, setPeriod] = useState('today')
  const [[from, to], setRange] = useState(rangeFor('today'))
  const [data, setData] = useState(null)
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    setLoading(true)
    featuresAPI.getEarnings(from, to)
      .then((r) => setData(r.data.data))
      .catch(() => {})
      .finally(() => setLoading(false))
  }, [from, to])

  const pick = (key) => {
    setPeriod(key)
    if (key !== 'custom') setRange(rangeFor(key))
  }

  const p = data?.periods || {}
  const r = data?.range
  const maxDay = Math.max(1, ...(r?.daily || []).map((d) => d.earned))

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-bold">Estimated Earnings</h1>
          <p className="text-text-muted text-sm">Your share from consultations, after the platform fee.</p>
        </div>
        {loading && <Loader2 className="animate-spin text-orange" />}
      </div>

      <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
        {[['Today', p.today], ['This week', p.week], ['This month', p.month], ['Lifetime', p.lifetime]].map(([l, v]) => (
          <div key={l} className="card !p-4">
            <p className="text-text-muted text-xs">{l}</p>
            <p className="text-xl font-bold mt-1">{rs(v?.earned)}</p>
            {v?.sessions != null && <p className="text-xs text-text-muted">{v.sessions} sessions</p>}
          </div>
        ))}
      </div>

      <div className="card space-y-4">
        <div className="flex flex-wrap items-center gap-2">
          {[['today', 'Today'], ['week', 'Week'], ['month', 'Month'], ['custom', 'Date range']].map(([k, l]) => (
            <button key={k} type="button" onClick={() => pick(k)}
              className={`px-4 py-1.5 rounded-full text-sm border ${period === k ? 'bg-orange text-white border-orange' : 'border-border text-text-secondary hover:text-text-primary'}`}>
              {l}
            </button>
          ))}
          {period === 'custom' && (
            <div className="flex items-center gap-2 text-sm">
              <input type="date" className="input-field !py-1.5 !w-auto" value={from} max={to} onChange={(e) => e.target.value && setRange([e.target.value, to])} />
              <span className="text-text-muted">to</span>
              <input type="date" className="input-field !py-1.5 !w-auto" value={to} min={from} max={ymd(new Date())} onChange={(e) => e.target.value && setRange([from, e.target.value])} />
            </div>
          )}
        </div>

        <div className="flex flex-wrap items-end gap-6">
          <div>
            <p className="text-text-muted text-xs">Total for {from === to ? from : `${from} → ${to}`}</p>
            <p className="text-3xl font-bold text-orange inline-flex items-center"><IndianRupee size={26} />{Number(r?.earned || 0).toLocaleString('en-IN', { maximumFractionDigits: 2 })}</p>
          </div>
          <div className="text-sm text-text-secondary">{r?.sessions || 0} sessions · avg {rs(r?.average_per_session)} per session</div>
        </div>

        <div className="grid sm:grid-cols-2 lg:grid-cols-4 gap-3">
          {GROUPS.map(({ key, label, icon: Icon }) => {
            const b = r?.breakdown?.[key] || {}
            return (
              <div key={key} className="rounded-xl border border-border p-3 flex items-center gap-3">
                <span className="w-10 h-10 rounded-xl bg-orange/15 text-orange flex items-center justify-center"><Icon size={18} /></span>
                <div>
                  <p className="text-sm font-semibold">{rs(b.earned)}</p>
                  <p className="text-xs text-text-muted">{label} · {b.n || 0} · {b.minutes || 0} min</p>
                </div>
              </div>
            )
          })}
        </div>

        {r?.daily?.length > 1 && (
          <div>
            <p className="text-xs text-text-muted mb-2">Day by day</p>
            <div className="flex items-end gap-1 h-32">
              {r.daily.map((d) => (
                <div key={d.day} className="flex-1 min-w-[6px] group relative flex flex-col justify-end h-full">
                  <div className="bg-orange/70 hover:bg-orange rounded-t" style={{ height: `${Math.max(2, (d.earned / maxDay) * 100)}%` }} />
                  <span className="absolute bottom-full mb-1 left-1/2 -translate-x-1/2 hidden group-hover:block text-[10px] bg-surface border border-border rounded px-1.5 py-0.5 whitespace-nowrap">
                    {d.day.slice(5)} · {rs(d.earned)}
                  </span>
                </div>
              ))}
            </div>
          </div>
        )}
      </div>

      <div className="grid sm:grid-cols-3 gap-3">
        <Link to="/wallet" className="card !p-4 flex items-center gap-3 hover:border-orange/50"><Wallet className="text-orange" /> <span className="font-medium">Varta earnings & wallet</span></Link>
        <Link to="/withdrawal" className="card !p-4 flex items-center gap-3 hover:border-orange/50"><ArrowUpFromLine className="text-orange" /> <span className="font-medium">Payment report</span></Link>
        <Link to="/dashboard" className="card !p-4 flex items-center gap-3 hover:border-orange/50"><TrendingUp className="text-orange" /> <span className="font-medium">Performance</span></Link>
      </div>

      <div className="card">
        <h2 className="font-semibold mb-3">Sessions</h2>
        {!r?.items?.length ? (
          <p className="text-sm text-text-muted">No paid sessions in this period.</p>
        ) : (
          <div className="divide-y divide-border">
            {r.items.map((it) => (
              <div key={it.id} className="flex items-center justify-between py-2.5 text-sm">
                <div>
                  <p className="font-medium">{it.user_name} <span className="text-text-muted font-normal">· {it.booked ? 'Booked ' : ''}{TYPE_LABEL[it.type] || it.type}</span></p>
                  <p className="text-xs text-text-muted">{new Date(it.created_at).toLocaleString('en-IN', { day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit' })} · {Math.round((it.seconds || 0) / 60)} min</p>
                </div>
                <p className="font-semibold text-green-400">{rs(it.earned)}</p>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  )
}
