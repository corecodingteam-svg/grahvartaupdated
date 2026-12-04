import React, { useEffect, useState } from 'react';
import { Plus, Pencil, Trash2, ToggleLeft, ToggleRight, PlayCircle, ExternalLink } from 'lucide-react';
import api from '../services/api';
import PageHeader from '../components/PageHeader';
import toast from 'react-hot-toast';

const EMPTY = { audience: 'user', title: '', description: '', video_url: '', thumbnail_url: '', sort_order: 0, is_active: true };
const AUDIENCES = [
  { key: 'user', label: 'User app & website' },
  { key: 'astrologer', label: 'Astrologer app & portal' },
];
const input = 'w-full bg-card border border-border rounded-xl px-4 py-2.5 text-white focus:outline-none focus:border-orange';

function youTubeId(url) {
  const m = String(url || '').match(/(?:youtu\.be\/|youtube\.com\/(?:watch\?(?:.*&)?v=|embed\/|shorts\/|live\/))([\w-]{11})/);
  return m ? m[1] : null;
}

function VideoModal({ video, onClose, onSaved }) {
  const isEdit = Boolean(video?.id);
  const [form, setForm] = useState(video ? { ...EMPTY, ...video, description: video.description || '', thumbnail_url: video.thumbnail_url && !String(video.thumbnail_url).includes('img.youtube.com') ? video.thumbnail_url : '' } : { ...EMPTY });
  const [saving, setSaving] = useState(false);
  const set = (k, v) => setForm(f => ({ ...f, [k]: v }));
  const yt = youTubeId(form.video_url);
  const preview = form.thumbnail_url || (yt ? `https://img.youtube.com/vi/${yt}/hqdefault.jpg` : null);

  const save = async () => {
    if (!form.title.trim()) return toast.error('Enter a title');
    if (!/^https?:\/\/\S+$/i.test(form.video_url.trim())) return toast.error('Enter a video link (YouTube or https://…)');
    setSaving(true);
    const body = {
      audience: form.audience,
      title: form.title.trim(),
      description: form.description.trim() || null,
      video_url: form.video_url.trim(),
      thumbnail_url: form.thumbnail_url.trim() || null,
      sort_order: Number(form.sort_order) || 0,
      is_active: !!form.is_active,
    };
    try {
      if (isEdit) await api.put(`/tutorials/${video.id}`, body);
      else await api.post('/tutorials', body);
      toast.success(isEdit ? 'Video updated' : 'Video added');
      onSaved();
      onClose();
    } catch (err) {
      toast.error(err.response?.data?.message || 'Save failed');
    } finally {
      setSaving(false);
    }
  };

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-sm">
      <div className="bg-surface border border-border rounded-2xl w-full max-w-lg mx-4 p-6 max-h-[90vh] overflow-y-auto">
        <h2 className="text-lg font-bold text-white mb-5">{isEdit ? 'Edit video' : 'New tutorial video'}</h2>
        <div className="space-y-4">
          <div>
            <label className="text-xs text-text-muted mb-1 block">Show to</label>
            <div className="flex gap-2">
              {AUDIENCES.map(a => (
                <button key={a.key} type="button" onClick={() => set('audience', a.key)}
                  className={`flex-1 py-2 rounded-xl text-sm border ${form.audience === a.key ? 'bg-orange text-white border-orange' : 'border-border text-text-secondary hover:text-white'}`}>
                  {a.label}
                </button>
              ))}
            </div>
          </div>
          <div>
            <label className="text-xs text-text-muted mb-1 block">Title</label>
            <input className={input} value={form.title} maxLength={150} onChange={e => set('title', e.target.value)} placeholder="e.g. How to book a pooja" />
          </div>
          <div>
            <label className="text-xs text-text-muted mb-1 block">Video link</label>
            <input className={input} value={form.video_url} onChange={e => set('video_url', e.target.value)} placeholder="https://youtu.be/…" />
            <p className="text-xs text-text-muted mt-1">YouTube links show their thumbnail automatically. The app opens the video when tapped.</p>
          </div>
          <div>
            <label className="text-xs text-text-muted mb-1 block">Thumbnail image link (optional)</label>
            <input className={input} value={form.thumbnail_url} onChange={e => set('thumbnail_url', e.target.value)} placeholder="https://… (leave empty for YouTube)" />
          </div>
          {preview && <img src={preview} alt="" className="w-full aspect-video object-cover rounded-xl border border-border" />}
          <div>
            <label className="text-xs text-text-muted mb-1 block">Description (optional)</label>
            <textarea className={input} rows={2} value={form.description} onChange={e => set('description', e.target.value)} />
          </div>
          <div className="flex gap-4">
            <div className="flex-1">
              <label className="text-xs text-text-muted mb-1 block">Order (lower shows first)</label>
              <input type="number" className={input} value={form.sort_order} onChange={e => set('sort_order', e.target.value)} />
            </div>
            <label className="flex items-center gap-2 text-sm text-text-secondary mt-5">
              <input type="checkbox" checked={!!form.is_active} onChange={e => set('is_active', e.target.checked)} /> Visible
            </label>
          </div>
        </div>
        <div className="flex gap-3 mt-6">
          <button onClick={onClose} className="flex-1 py-2.5 rounded-xl border border-border text-text-secondary hover:text-white text-sm">Cancel</button>
          <button onClick={save} disabled={saving} className="flex-1 py-2.5 rounded-xl bg-orange text-white font-medium text-sm hover:bg-orange/90 disabled:opacity-50">
            {saving ? 'Saving…' : isEdit ? 'Save changes' : 'Add video'}
          </button>
        </div>
      </div>
    </div>
  );
}

export default function TutorialsPage() {
  const [videos, setVideos] = useState([]);
  const [loading, setLoading] = useState(true);
  const [modal, setModal] = useState(null);
  const [tab, setTab] = useState('user');

  const load = async () => {
    try {
      const res = await api.get('/tutorials');
      setVideos(res.data.data || []);
    } catch {
      /* toast shown by api */
    } finally {
      setLoading(false);
    }
  };
  useEffect(() => { load(); }, []);

  const toggle = async (v) => {
    try {
      await api.put(`/tutorials/${v.id}`, { is_active: !v.is_active });
      load();
    } catch (err) {
      toast.error(err.response?.data?.message || 'Update failed');
    }
  };
  const remove = async (v) => {
    if (!window.confirm(`Delete "${v.title}"?`)) return;
    try {
      await api.delete(`/tutorials/${v.id}`);
      toast.success('Video deleted');
      load();
    } catch (err) {
      toast.error(err.response?.data?.message || 'Delete failed');
    }
  };

  const list = videos.filter(v => v.audience === tab);

  return (
    <div className="p-6 max-w-4xl mx-auto">
      <PageHeader
        title="Tutorial Videos"
        subtitle="How-to videos on the home screen of the user app / website and the astrologer app / portal"
        action={
          <button onClick={() => setModal({ ...EMPTY, audience: tab })} className="flex items-center gap-2 px-4 py-2 bg-orange text-white rounded-xl text-sm font-medium hover:bg-orange/90">
            <Plus size={16} /> New video
          </button>
        }
      />
      <div className="flex gap-2 mb-5">
        {AUDIENCES.map(a => (
          <button key={a.key} onClick={() => setTab(a.key)}
            className={`px-4 py-2 rounded-xl text-sm border ${tab === a.key ? 'bg-orange/15 text-orange border-orange/40' : 'border-border text-text-secondary hover:text-white'}`}>
            {a.label} ({videos.filter(v => v.audience === a.key).length})
          </button>
        ))}
      </div>

      {loading ? (
        <div className="flex justify-center py-16"><div className="w-6 h-6 border-2 border-orange border-t-transparent rounded-full animate-spin" /></div>
      ) : list.length === 0 ? (
        <div className="flex flex-col items-center justify-center py-16 text-text-muted gap-3">
          <PlayCircle size={40} className="opacity-40" />
          <p className="text-sm">No videos yet. The tutorials section stays hidden in the app until you add one.</p>
        </div>
      ) : (
        <div className="space-y-3">
          {list.map(v => (
            <div key={v.id} className={`flex items-center gap-4 bg-surface border border-border rounded-2xl p-3 ${v.is_active ? '' : 'opacity-50'}`}>
              {v.thumbnail_url
                ? <img src={v.thumbnail_url} alt="" className="w-36 aspect-video object-cover rounded-xl border border-border" />
                : <div className="w-36 aspect-video rounded-xl bg-card flex items-center justify-center"><PlayCircle className="text-text-muted" /></div>}
              <div className="flex-1 min-w-0">
                <p className="text-white font-semibold truncate">{v.title}</p>
                {v.description && <p className="text-text-muted text-sm truncate">{v.description}</p>}
                <a href={v.video_url} target="_blank" rel="noreferrer" className="text-xs text-orange inline-flex items-center gap-1 mt-1">
                  Open video <ExternalLink size={12} />
                </a>
              </div>
              <span className="text-xs text-text-muted bg-card border border-border px-2 py-1 rounded-lg">#{v.sort_order}</span>
              <button onClick={() => toggle(v)} title={v.is_active ? 'Hide' : 'Show'} className="p-2 text-text-secondary hover:text-white">
                {v.is_active ? <ToggleRight className="text-green-400" /> : <ToggleLeft />}
              </button>
              <button onClick={() => setModal(v)} className="p-2 text-text-secondary hover:text-white"><Pencil size={16} /></button>
              <button onClick={() => remove(v)} className="p-2 text-text-secondary hover:text-red-400"><Trash2 size={16} /></button>
            </div>
          ))}
        </div>
      )}
      {modal && <VideoModal video={modal} onClose={() => setModal(null)} onSaved={load} key={modal.id || 'new'} />}
    </div>
  );
}
