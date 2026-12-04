import { forwardRef, useEffect, useState } from 'react'
import { Loader2 } from 'lucide-react'
import { api, API_URL, getToken } from '../../lib/api'

const ISO = /^\d{4}-\d{2}-\d{2}$/

/**
 * Divisional charts (D1 Rashi, D9 Navamsa, D10 …) from the same kundli engine as the app.
 * Charts sit side by side at the top as chips; tap one to show it. Signed-in users only.
 */
const DivisionalCharts = forwardRef(function DivisionalCharts({ intake, chipsRef }, chartRef) {
  const [vargas, setVargas] = useState(null)
  const [division, setDivision] = useState(1)
  const [style, setStyle] = useState('north')
  const [img, setImg] = useState(null)
  const [imgLoading, setImgLoading] = useState(false)
  const [error, setError] = useState('')
  const ok = intake?.name && ISO.test(intake?.dob || '') && intake?.place

  useEffect(() => {
    if (!ok) return
    api.post('/api/kundli', { intake: { name: intake.name, dob: intake.dob, tob: intake.tob || undefined, place: intake.place } }, { auth: true })
      .then((r) => setVargas(r?.data?.summary?.vargas?.length ? r.data.summary.vargas : [{ division: 1, name: 'Rashi (D1)' }]))
      .catch((e) => { setVargas([{ division: 1, name: 'Rashi (D1)' }]); setError(e?.message || '') })
  }, [ok, intake?.name, intake?.dob, intake?.tob, intake?.place])

  useEffect(() => {
    if (!ok) return undefined
    let url = null
    let live = true
    setImgLoading(true)
    const dark = document.documentElement.dataset.theme !== 'light'
    const q = new URLSearchParams({ name: intake.name, dob: intake.dob, place: intake.place, division: String(division), style, theme: dark ? 'dark' : 'light' })
    if (intake.tob) q.set('tob', intake.tob)
    fetch(`${API_URL}/api/kundli/image?${q}`, { headers: { Authorization: `Bearer ${getToken()}` } })
      .then((r) => (r.ok ? r.blob() : Promise.reject(new Error('Chart unavailable'))))
      .then((b) => { if (live) { url = URL.createObjectURL(b); setImg(url); setError('') } })
      .catch((e) => live && setError(e.message))
      .finally(() => live && setImgLoading(false))
    return () => { live = false; if (url) URL.revokeObjectURL(url) }
  }, [ok, division, style, intake?.name, intake?.dob, intake?.tob, intake?.place])

  if (!ok) return null
  const current = vargas?.find((v) => v.division === division)

  return (
    <div className="flex flex-col gap-3">
      <div ref={chipsRef} className="flex gap-2 overflow-x-auto pb-1 -mx-1 px-1">
        {(vargas || [{ division: 1, name: 'Rashi (D1)' }]).map((v) => (
          <button key={v.division} type="button" onClick={() => setDivision(v.division)}
            className={`px-3 py-1.5 rounded-full text-xs whitespace-nowrap border transition-colors ${division === v.division ? 'bg-orange text-white border-orange font-semibold' : 'border-border text-text-secondary hover:text-text-primary'}`}>
            {v.name}
          </button>
        ))}
      </div>
      <div className="flex items-center justify-between gap-2">
        <p className="text-sm font-semibold truncate">{current?.name || ''}</p>
        <div className="inline-flex rounded-lg border border-border overflow-hidden text-xs shrink-0">
          {['north', 'south'].map((s) => (
            <button key={s} type="button" onClick={() => setStyle(s)} className={`px-3 py-1 capitalize ${style === s ? 'bg-orange text-white' : 'text-text-secondary'}`}>{s}</button>
          ))}
        </div>
      </div>
      <div ref={chartRef} className="relative aspect-square rounded-xl bg-surface-light overflow-hidden flex items-center justify-center">
        {img && <img src={img} alt={current?.name || 'Chart'} className={`w-full h-full object-contain ${imgLoading ? 'opacity-40' : ''}`} />}
        {imgLoading && <Loader2 className="absolute animate-spin text-orange" />}
        {!img && !imgLoading && error && <p className="text-xs text-text-muted px-4 text-center">{error}</p>}
      </div>
      {current?.meaning && <p className="text-xs text-text-muted">{current.meaning}</p>}
    </div>
  )
})

export default DivisionalCharts
