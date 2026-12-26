import { useEffect, useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import { Search, Clock, Flower2, ClipboardList } from 'lucide-react'
import Card from '../components/ui/Card'
import SectionHeading from '../components/ui/SectionHeading'
import { fetchPoojas } from '../lib/features'
import { useAuth } from '../context/AuthContext'
import { setPageMeta } from '../lib/demo'

export default function Puja() {
  const [query, setQuery] = useState('')
  const [category, setCategory] = useState('')
  const [poojas, setPoojas] = useState(null)
  const [categories, setCategories] = useState([])
  const [error, setError] = useState(false)
  const { user } = useAuth()

  useEffect(() => {
    fetchPoojas()
      .then(({ poojas: list, categories: cats }) => { setPoojas(list); setCategories(cats) })
      .catch(() => setError(true))
  }, [])

  useEffect(() => {
    setPageMeta(
      'Book a Puja | GrahVarta',
      'Book traditional Vedic pujas and rituals online — Graha Shanti, Navgraha, Ganesh Puja and more.'
    )
  }, [])

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase()
    return (poojas || []).filter((p) => (!category || p.category === category) && (!q || p.name.toLowerCase().includes(q)))
  }, [poojas, query, category])

  return (
    <div className="container-page py-8 sm:py-12">
      <SectionHeading
        level="h1"
        eyebrow="Rituals"
        title="Book a Puja"
        subtitle="Traditional Vedic pujas performed by experienced pandits — booked online, from wherever you are."
      />

      {user && (
        <Link to="/account?tab=poojas" className="inline-flex items-center gap-2 text-sm text-orange font-medium mb-4">
          <ClipboardList size={16} /> My pooja bookings
        </Link>
      )}

      <div className="relative max-w-md mb-4">
        <Search size={16} className="absolute left-3 top-1/2 -translate-y-1/2 text-text-muted" />
        <input
          type="text"
          value={query}
          onChange={(e) => setQuery(e.target.value)}
          placeholder="Search pujas, e.g. Ganesh Puja"
          className="input-field pl-9"
          aria-label="Search pujas"
        />
      </div>

      {categories.length > 1 && (
        <div className="flex gap-2 mb-8 overflow-x-auto pb-1">
          {['', ...categories].map((c) => (
            <button key={c || 'all'} type="button" onClick={() => setCategory(c)}
              className={`px-3.5 py-1.5 rounded-full text-sm whitespace-nowrap border transition-colors ${category === c ? 'bg-orange text-white border-orange' : 'border-border text-text-secondary hover:text-text-primary'}`}>
              {c || 'All'}
            </button>
          ))}
        </div>
      )}

      {error ? (
        <div className="card text-center py-16">
          <p className="text-text-secondary">Could not load pujas right now. Please try again.</p>
        </div>
      ) : poojas === null ? (
        <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-3 gap-5">
          {[0, 1, 2].map((i) => <Card key={i} className="h-80 animate-pulse" />)}
        </div>
      ) : filtered.length === 0 ? (
        <div className="card text-center py-16">
          <p className="text-text-secondary">No pujas match your search.</p>
        </div>
      ) : (
        <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-3 gap-5">
          {filtered.map((puja) => (
            <Card key={puja.id} className="flex flex-col gap-3 overflow-hidden hover:border-orange/50 transition-colors">
              {/* The banner books the puja: it opens the puja's page with the booking form open */}
              <Link to={`/puja/${puja.slug || puja.id}?book=1`} aria-label={`Book ${puja.name}`} className="group block -mt-5 -mx-5 mb-1">
                {puja.image_url ? (
                  <div className="overflow-hidden bg-surface-light">
                    {/* Pooja banners are wide (about 3.8 : 1): show the whole banner, never crop its text */}
                    <img src={puja.image_url} alt={puja.name} className="block w-full aspect-[795/209] object-cover transition-transform duration-300 group-hover:scale-[1.02]" loading="lazy" />
                  </div>
                ) : (
                  <div className="aspect-[795/209] bg-gradient-to-br from-orange/20 to-gold/10 flex items-center justify-center">
                    <Flower2 size={40} className="text-orange" />
                  </div>
                )}
              </Link>
              <h3 className="font-semibold text-lg line-clamp-2">
                <Link to={`/puja/${puja.slug || puja.id}`} className="hover:text-orange transition-colors">{puja.name}</Link>
              </h3>
              <p className="text-sm text-text-secondary leading-relaxed line-clamp-2">{puja.short_description}</p>
              {(puja.duration || puja.temple) && (
                <div className="flex items-center gap-1.5 text-xs text-text-muted">
                  {puja.duration && <><Clock size={13} /> {puja.duration}</>}
                  {puja.temple && <span className="truncate">{puja.duration ? ' · ' : ''}{puja.temple}</span>}
                </div>
              )}
              <div className="flex items-center justify-between pt-2 mt-auto border-t border-divider">
                <span className="text-lg font-bold text-orange">₹{Number(puja.price).toLocaleString('en-IN')}</span>
                <Link to={`/puja/${puja.slug || puja.id}`} className="btn-outline !py-2 !px-4 text-sm">
                  View Details
                </Link>
              </div>
            </Card>
          ))}
        </div>
      )}
    </div>
  )
}
