import React, { useEffect, useState } from 'react';
import { Plus, Pencil, Trash2, ToggleLeft, ToggleRight, Smartphone, ArrowUp, ArrowDown } from 'lucide-react';
import api from '../services/api';
import PageHeader from '../components/PageHeader';
import toast from 'react-hot-toast';

const APPS = [
  { key: 'user', label: 'User app' },
  { key: 'astrologer', label: 'Astrologer app' },
];
const EMPTY = { icon: '✨', title: '', subtitle: '', pills: '', is_active: true };
const input = 'w-full bg-card border border-border rounded-xl px-4 py-2.5 text-white focus:outline-none focus:border-orange';

/** Phone-style preview of one slide, laid out like the app's welcome screen. */
function SlidePreview({ s, index, total }) {
  const pills = Array.isArray(s.pills) ? s.pills : String(s.pills || '').split(',').map(p => p.trim()).filter(Boolean);
  return (
    <div className="w-56 shrink-0 rounded-[28px] border-4 border-surface-light bg-[#FFFDF7] text-[#2A1A0E] px-4 pt-6 pb-4 flex flex-col items-center text-center" style={{ minHeight: 400 }}>
      <p className="self-end text-[10px] text-[#8A7A6A]">Skip</p>
      <div className="w-20 h-20 rounded-full bg-[#F6D9C2] flex items-center justify-center text-4xl mt-4 mb-5">{s.icon || '✨'}</div>
      <p className="text-lg font-bold leading-tight whitespace-pre-line">{s.title || 'Title'}</p>
      <p className="text-[11px] text-[#5A4A3A] mt-2 leading-relaxed line-clamp-4">{s.subtitle || 'Description'}</p>
      <div className="flex flex-wrap justify-center gap-1 mt-3">
        {pills.map(p => <span key={p} className="text-[10px] px-2 py-0.5 rounded-full border border-[#E8B48A] bg-[#FBEADC] text-[#C4581A]">{p}</span>)}
      </div>
      <div className="flex gap-1 mt-auto pt-4">
        {Array.from({ length: total }, (_, i) => <span key={i} className={`h-1.5 rounded-full ${i === index ? 'w-5 bg-[#D9651F]' : 'w-1.5 bg-[#D0C8C0]'}`} />)}
      </div>
      <div className="w-full mt-3 rounded-xl bg-[#D9651F] text-white text-xs py-2">{index === total - 1 ? 'Get Started' : 'Continue →'}</div>
    </div>
  );
}

function SlideModal({ slide, app, onClose, onSaved }) {
  const isEdit = Boolean(slide?.id);
  const [form, setForm] = useState(slide?.id
    ? { ...slide, pills: (slide.pills || []).join(', ') }
    : { ...EMPTY });
  const [saving, setSaving] = useState(false);
  const set = (k, v) => setForm(f => ({ ...f, [k]: v }));

  const save = async () => {
    if (!form.title.trim()) return toast.error('Enter a title');
    setSaving(true);
    const body = {
      icon: form.icon.trim() || '✨',
      title: form.title.trim(),
      subtitle: form.subtitle.trim(),
      pills: form.pills.split(',').map(p => p.trim()).filter(Boolean),
      is_active: !!form.is_active,
    };
    try {
      if (isEdit) await api.put(`/onboarding/${slide.id}`, body);
      else await api.post('/onboarding', { ...body, app, sort_order: slide?.sort_order ?? 99 });
      toast.success(isEdit ? 'Slide updated' : 'Slide added');
      onSaved();
      onClose();
    } catch (err) {
      toast.error(err.response?.data?.message || 'Save failed');
    } finally {
      setSaving(false);
    }
  };

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-sm p-4">
      <div className="bg-surface border border-border rounded-2xl w-full max-w-3xl p-6 max-h-[92vh] overflow-y-auto">
        <h2 className="text-lg font-bold text-white mb-5">{isEdit ? 'Edit slide' : 'New slide'}</h2>
        <div className="flex flex-col md:flex-row gap-6">
          <div className="flex-1 space-y-4">
            <div className="flex gap-3">
              <div className="w-24">
                <label className="text-xs text-text-muted mb-1 block">Icon (emoji)</label>
                <input className={`${input} text-center text-2xl`} value={form.icon} maxLength={8} onChange={e => set('icon', e.target.value)} />
              </div>
              <div className="flex-1">
                <label className="text-xs text-text-muted mb-1 block">Title (max 2 lines; press Enter for a new line)</label>
                <textarea className={input} rows={2} maxLength={80} value={form.title} onChange={e => set('title', e.target.value)} placeholder={'Discover Your\nCosmic Path'} />
              </div>
            </div>
            <div>
              <label className="text-xs text-text-muted mb-1 block">Description</label>
              <textarea className={input} rows={4} maxLength={300} value={form.subtitle} onChange={e => set('subtitle', e.target.value)} />
              <p className="text-[11px] text-text-muted text-right">{form.subtitle.length}/300 · about 4 lines fit on a phone</p>
            </div>
            <div>
              <label className="text-xs text-text-muted mb-1 block">Tags (comma separated, up to 4)</label>
              <input className={input} value={form.pills} onChange={e => set('pills', e.target.value)} placeholder="Daily Horoscope, Birth Chart, Compatibility" />
            </div>
            <label className="flex items-center gap-2 text-sm text-text-secondary">
              <input type="checkbox" checked={!!form.is_active} onChange={e => set('is_active', e.target.checked)} /> Visible in the app
            </label>
          </div>
          <div className="flex flex-col items-center">
            <p className="text-xs text-text-muted mb-2">Preview</p>
            <SlidePreview s={form} index={0} total={1} />
          </div>
        </div>
        <div className="flex gap-3 mt-6">
          <button onClick={onClose} className="flex-1 py-2.5 rounded-xl border border-border text-text-secondary hover:text-white text-sm">Cancel</button>
          <button onClick={save} disabled={saving} className="flex-1 py-2.5 rounded-xl bg-orange text-white font-medium text-sm hover:bg-orange/90 disabled:opacity-50">
            {saving ? 'Saving…' : isEdit ? 'Save changes' : 'Add slide'}
          </button>
        </div>
      </div>
    </div>
  );
}

export default function OnboardingPage() {
  const [slides, setSlides] = useState([]);
  const [loading, setLoading] = useState(true);
  const [tab, setTab] = useState('user');
  const [modal, setModal] = useState(null);

  const load = async () => {
    try {
      const res = await api.get('/onboarding');
      setSlides(res.data.data || []);
    } catch { /* toast shown by api */ } finally { setLoading(false); }
  };
  useEffect(() => { load(); }, []);

  const list = slides.filter(s => s.app === tab);
  const visible = list.filter(s => s.is_active);

  const update = async (s, body, msg) => {
    try {
      await api.put(`/onboarding/${s.id}`, body);
      if (msg) toast.success(msg);
      load();
    } catch (err) { toast.error(err.response?.data?.message || 'Update failed'); }
  };
  const remove = async (s) => {
    if (!window.confirm(`Delete the slide "${s.title.replace(/\n/g, ' ')}"?`)) return;
    try {
      await api.delete(`/onboarding/${s.id}`);
      toast.success('Slide deleted');
      load();
    } catch (err) { toast.error(err.response?.data?.message || 'Delete failed'); }
  };
  // Swap positions with the neighbour, then renumber the whole list 1..n
  const move = async (i, dir) => {
    const order = [...list];
    const j = i + dir;
    if (j < 0 || j >= order.length) return;
    [order[i], order[j]] = [order[j], order[i]];
    try {
      await Promise.all(order.map((s, k) => (s.sort_order === k + 1 ? null : api.put(`/onboarding/${s.id}`, { sort_order: k + 1 }))));
      load();
    } catch (err) { toast.error(err.response?.data?.message || 'Reorder failed'); }
  };

  return (
    <div className="p-6 max-w-5xl mx-auto">
      <PageHeader
        title="App Onboarding"
        subtitle="Welcome slides people see the first time they open the app. Changes reach phones the next time the app opens."
        action={list.length < 6 && (
          <button onClick={() => setModal({ sort_order: list.length + 1 })} className="flex items-center gap-2 px-4 py-2 bg-orange text-white rounded-xl text-sm font-medium hover:bg-orange/90">
            <Plus size={16} /> New slide
          </button>
        )}
      />
      <div className="flex gap-2 mb-5">
        {APPS.map(a => (
          <button key={a.key} onClick={() => setTab(a.key)}
            className={`px-4 py-2 rounded-xl text-sm border ${tab === a.key ? 'bg-orange/15 text-orange border-orange/40' : 'border-border text-text-secondary hover:text-white'}`}>
            {a.label} ({slides.filter(s => s.app === a.key).length})
          </button>
        ))}
      </div>

      {loading ? (
        <div className="flex justify-center py-16"><div className="w-6 h-6 border-2 border-orange border-t-transparent rounded-full animate-spin" /></div>
      ) : (
        <>
          <div className="space-y-3 mb-8">
            {list.map((s, i) => (
              <div key={s.id} className={`flex items-center gap-4 bg-surface border border-border rounded-2xl p-3 ${s.is_active ? '' : 'opacity-50'}`}>
                <div className="flex flex-col">
                  <button onClick={() => move(i, -1)} disabled={i === 0} className="p-1 text-text-secondary hover:text-white disabled:opacity-20"><ArrowUp size={14} /></button>
                  <button onClick={() => move(i, 1)} disabled={i === list.length - 1} className="p-1 text-text-secondary hover:text-white disabled:opacity-20"><ArrowDown size={14} /></button>
                </div>
                <span className="w-12 h-12 rounded-2xl bg-card flex items-center justify-center text-2xl shrink-0">{s.icon}</span>
                <div className="flex-1 min-w-0">
                  <p className="text-white font-semibold truncate">{s.title.replace(/\n/g, ' ')}</p>
                  <p className="text-text-muted text-sm truncate">{s.subtitle}</p>
                  {s.pills?.length > 0 && <p className="text-xs text-orange mt-0.5 truncate">{s.pills.join(' · ')}</p>}
                </div>
                <button onClick={() => update(s, { is_active: !s.is_active })} title={s.is_active ? 'Hide' : 'Show'} className="p-2 text-text-secondary hover:text-white">
                  {s.is_active ? <ToggleRight className="text-green-400" /> : <ToggleLeft />}
                </button>
                <button onClick={() => setModal(s)} className="p-2 text-text-secondary hover:text-white"><Pencil size={16} /></button>
                <button onClick={() => remove(s)} className="p-2 text-text-secondary hover:text-red-400"><Trash2 size={16} /></button>
              </div>
            ))}
            {!list.length && <p className="text-sm text-text-muted text-center py-10">No slides. The app shows its built-in welcome slides.</p>}
          </div>

          {visible.length > 0 && (
            <>
              <h3 className="text-white font-semibold mb-3 flex items-center gap-2"><Smartphone size={16} /> What people see, in order</h3>
              <div className="flex gap-4 overflow-x-auto pb-2">
                {visible.map((s, i) => <SlidePreview key={s.id} s={s} index={i} total={visible.length} />)}
              </div>
            </>
          )}
        </>
      )}
      {modal && <SlideModal slide={modal} app={tab} onClose={() => setModal(null)} onSaved={load} key={modal.id || 'new'} />}
    </div>
  );
}
