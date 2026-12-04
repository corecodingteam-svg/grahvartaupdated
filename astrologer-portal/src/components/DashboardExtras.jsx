import { useEffect, useState } from 'react'
import { PlayCircle, ShieldCheck, Lock, X } from 'lucide-react'
import { featuresAPI } from '../services/api'

/** How-to videos for astrologers (managed in the admin panel; hidden until there is one). */
export function TutorialsCard() {
  const [videos, setVideos] = useState([])
  const [playing, setPlaying] = useState(null)
  useEffect(() => { featuresAPI.getTutorials().then((r) => setVideos(r.data.data || [])).catch(() => {}) }, [])
  if (!videos.length) return null
  const play = (v) => (v.youtube_id ? setPlaying(v) : window.open(v.video_url, '_blank', 'noopener'))
  return (
    <div className="card">
      <h2 className="font-semibold mb-3">Tutorials</h2>
      <div className="flex gap-3 overflow-x-auto pb-1">
        {videos.map((v) => (
          <button key={v.id} type="button" onClick={() => play(v)} className="shrink-0 w-60 text-left">
            <div className="relative aspect-video rounded-xl overflow-hidden bg-surface-light">
              {v.thumbnail_url && <img src={v.thumbnail_url} alt="" className="w-full h-full object-cover" loading="lazy" />}
              <span className="absolute inset-0 flex items-center justify-center bg-black/25"><PlayCircle size={40} className="text-white" /></span>
            </div>
            <p className="text-sm font-medium mt-1.5 line-clamp-2">{v.title}</p>
          </button>
        ))}
      </div>
      {playing && (
        <div className="fixed inset-0 z-50 bg-black/80 flex items-center justify-center p-4" onClick={() => setPlaying(null)}>
          <div className="w-full max-w-3xl" onClick={(e) => e.stopPropagation()}>
            <div className="flex justify-between items-center mb-2 text-white">
              <p className="font-semibold truncate">{playing.title}</p>
              <button type="button" onClick={() => setPlaying(null)}><X /></button>
            </div>
            <iframe src={`https://www.youtube-nocookie.com/embed/${playing.youtube_id}?autoplay=1&rel=0`} title={playing.title}
              className="w-full aspect-video rounded-xl" allow="autoplay; encrypted-media; picture-in-picture" allowFullScreen />
          </div>
        </div>
      )}
    </div>
  )
}

export function SecureNoteCard() {
  return (
    <div className="card flex items-center gap-4">
      <span className="w-11 h-11 rounded-2xl bg-success/15 text-success flex items-center justify-center shrink-0"><ShieldCheck size={22} /></span>
      <div>
        <p className="font-semibold text-sm flex items-center gap-1.5"><Lock size={13} className="text-success" /> Conversations are end-to-end encrypted</p>
        <p className="text-xs text-text-secondary">Messages are end-to-end encrypted, with secure data support.</p>
      </div>
    </div>
  )
}
