import React, { useEffect, useState } from 'react';
import { Plus, Pencil, Trash2, ToggleLeft, ToggleRight, Flower2, X, Upload } from 'lucide-react';
import api from '../services/api';
import PageHeader from '../components/PageHeader';
import toast from 'react-hot-toast';

const STATUS = {
  pending: { label: 'New', cls: 'bg-yellow-500/15 text-yellow-300' },
  confirmed: { label: 'Confirmed', cls: 'bg-blue-500/15 text-blue-300' },
  completed: { label: 'Completed', cls: 'bg-green-500/15 text-green-400' },
  cancelled: { label: 'Cancelled', cls: 'bg-red-500/15 text-red-400' },
};
const fmt = (d) => (d ? new Date(d).toLocaleString('en-IN', { day: 'numeric', month: 'short', year: 'numeric', hour: 'numeric', minute: '2-digit' }) : '—');
const fmtDate = (d) => (d ? new Date(d).toLocaleDateString('en-IN', { day: 'numeric', month: 'short', year: 'numeric' }) : '—');
const toLocalInput = (d) => { if (!d) return ''; const x = new Date(d); return new Date(x.getTime() - x.getTimezoneOffset() * 60000).toISOString().slice(0, 16); };
const input = 'w-full bg-card border border-border rounded-xl px-3 py-2 text-white text-sm focus:outline-none focus:border-orange';
const Badge = ({ s }) => <span className={`text-xs px-2 py-0.5 rounded-full ${STATUS[s]?.cls}`}>{STATUS[s]?.label || s}</span>;

const EMPTY = { name: '', category: '', short_description: '', description: '', benefits: '', includes: '', image_url: '', price: '', duration: '', temple: '', sort_order: 0, is_active: true };

function PoojaModal({ pooja, onClose, onSaved }) {
  const [f, setF] = useState(pooja ? { ...EMPTY, ...Object.fromEntries(Object.entries(pooja).map(([k, v]) => [k, v ?? ''])) } : { ...EMPTY });
  const [saving, setSaving] = useState(false);
  const [uploading, setUploading] = useState(false);
  const set = (k, v) => setF(x => ({ ...x, [k]: v }));

  const upload = async (file) => {
    if (!file) return;
    const fd = new FormData();
    fd.append('image', file);
    setUploading(true);
    try {
      const r = await api.post('/poojas/upload-image', fd);
      set('image_url', r.data.data.url);
    } catch (err) { toast.error(err.response?.data?.message || 'Upload failed'); } finally { setUploading(false); }
  };

  const save = async () => {
    if (!f.name.trim()) return toast.error('Name is required');
    if (f.price === '' || Number(f.price) < 0) return toast.error('Enter the price');
    const body = { ...f, price: Number(f.price), sort_order: Number(f.sort_order) || 0 };
    delete body.id; delete body.bookings; delete body.created_at; delete body.updated_at;
    if (!pooja?.id) delete body.slug;
    setSaving(true);
    try {
      if (pooja?.id) await api.put(`/poojas/${pooja.id}`, body); else await api.post('/poojas', body);
      toast.success('Saved');
      onSaved(); onClose();
    } catch (err) { toast.error(err.response?.data?.message || 'Save failed'); } finally { setSaving(false); }
  };

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-sm p-4">
      <div className="bg-surface border border-border rounded-2xl w-full max-w-2xl max-h-[92vh] overflow-y-auto p-6">
        <div className="flex items-center justify-between mb-5">
          <h2 className="text-lg font-bold text-white">{pooja?.id ? 'Edit pooja' : 'New pooja'}</h2>
          <button onClick={onClose} className="text-text-muted hover:text-white"><X size={18} /></button>
        </div>
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          <div><label className="text-xs text-text-muted">Name</label><input className={input} value={f.name} onChange={e => set('name', e.target.value)} placeholder="Rudrabhishek" /></div>
          <div><label className="text-xs text-text-muted">Category</label><input className={input} value={f.category} onChange={e => set('category', e.target.value)} placeholder="Shiva, Graha Shanti, Lakshmi…" /></div>
          <div><label className="text-xs text-text-muted">Price (₹)</label><input type="number" min="0" className={input} value={f.price} onChange={e => set('price', e.target.value)} /></div>
          <div><label className="text-xs text-text-muted">Duration</label><input className={input} value={f.duration} onChange={e => set('duration', e.target.value)} placeholder="2 hours" /></div>
          <div><label className="text-xs text-text-muted">Temple / venue (optional)</label><input className={input} value={f.temple} onChange={e => set('temple', e.target.value)} /></div>
          <div><label className="text-xs text-text-muted">Sort order</label><input type="number" className={input} value={f.sort_order} onChange={e => set('sort_order', e.target.value)} /></div>
          <div className="md:col-span-2"><label className="text-xs text-text-muted">Short description (list card)</label><input className={input} value={f.short_description} onChange={e => set('short_description', e.target.value)} maxLength={300} /></div>
          <div className="md:col-span-2"><label className="text-xs text-text-muted">Full description</label><textarea rows={4} className={input} value={f.description} onChange={e => set('description', e.target.value)} /></div>
          <div><label className="text-xs text-text-muted">Benefits (one per line)</label><textarea rows={4} className={input} value={f.benefits} onChange={e => set('benefits', e.target.value)} /></div>
          <div><label className="text-xs text-text-muted">What's included (one per line)</label><textarea rows={4} className={input} value={f.includes} onChange={e => set('includes', e.target.value)} placeholder={'Sankalp in your name\nVideo of the pooja\nPrasad by post'} /></div>
          <div className="md:col-span-2">
            <label className="text-xs text-text-muted">Image</label>
            <div className="flex gap-3 items-center">
              {f.image_url && <img src={f.image_url} alt="" className="w-16 h-16 rounded-xl object-cover" />}
              <input className={input} value={f.image_url} onChange={e => set('image_url', e.target.value)} placeholder="https://…" />
              <label className="flex items-center gap-1 px-3 py-2 rounded-xl border border-border text-sm text-text-secondary cursor-pointer whitespace-nowrap">
                <Upload size={14} /> {uploading ? 'Uploading…' : 'Upload'}
                <input type="file" accept="image/jpeg,image/png,image/webp" className="hidden" onChange={e => upload(e.target.files?.[0])} />
              </label>
            </div>
          </div>
          <label className="flex items-center gap-2 text-sm text-text-secondary"><input type="checkbox" checked={!!f.is_active} onChange={e => set('is_active', e.target.checked)} /> Visible to users</label>
        </div>
        <div className="flex gap-3 mt-6">
          <button onClick={onClose} className="flex-1 py-2.5 rounded-xl border border-border text-text-secondary text-sm">Cancel</button>
          <button onClick={save} disabled={saving} className="flex-1 py-2.5 rounded-xl bg-orange text-white text-sm disabled:opacity-50">{saving ? 'Saving…' : 'Save'}</button>
        </div>
      </div>
    </div>
  );
}

function CatalogTab() {
  const [rows, setRows] = useState([]);
  const [modal, setModal] = useState(null);
  const load = () => api.get('/poojas').then(r => setRows(r.data.data)).catch(() => {});
  useEffect(() => { load(); }, []);
  const toggle = async (p) => { try { await api.put(`/poojas/${p.id}`, { is_active: !p.is_active }); load(); } catch { toast.error('Update failed'); } };
  const remove = async (p) => {
    if (!window.confirm(`Delete ${p.name}?`)) return;
    try { const r = await api.delete(`/poojas/${p.id}`); toast.success(r.data.message || 'Deleted'); load(); } catch { toast.error('Delete failed'); }
  };
  return (
    <div>
      <div className="flex justify-end mb-3"><button onClick={() => setModal('new')} className="flex items-center gap-2 px-4 py-2 bg-orange text-white rounded-xl text-sm"><Plus size={16} /> New pooja</button></div>
      {rows.length === 0 ? <div className="flex flex-col items-center py-16 text-text-muted gap-3"><Flower2 size={40} className="opacity-40" /><p className="text-sm">No poojas yet. Add the first one.</p></div> : (
        <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
          {rows.map(p => (
            <div key={p.id} className={`bg-surface border border-border rounded-2xl p-4 flex gap-4 ${p.is_active ? '' : 'opacity-50'}`}>
              {p.image_url ? <img src={p.image_url} alt="" className="w-20 h-20 rounded-xl object-cover" /> : <div className="w-20 h-20 rounded-xl bg-card flex items-center justify-center"><Flower2 className="text-text-muted" /></div>}
              <div className="flex-1 min-w-0">
                <p className="text-white font-semibold truncate">{p.name}</p>
                <p className="text-xs text-text-muted">{p.category || 'Uncategorised'} · {p.duration || '—'}</p>
                <p className="text-orange font-bold mt-1">₹{Number(p.price)}</p>
                <p className="text-xs text-text-muted">{p.bookings} booking(s)</p>
              </div>
              <div className="flex flex-col gap-1">
                <button onClick={() => toggle(p)} className={p.is_active ? 'text-green-400' : 'text-text-muted'}>{p.is_active ? <ToggleRight size={20} /> : <ToggleLeft size={20} />}</button>
                <button onClick={() => setModal(p)} className="text-text-muted hover:text-orange"><Pencil size={16} /></button>
                <button onClick={() => remove(p)} className="text-text-muted hover:text-red-400"><Trash2 size={16} /></button>
              </div>
            </div>
          ))}
        </div>
      )}
      {modal && <PoojaModal pooja={modal === 'new' ? null : modal} onClose={() => setModal(null)} onSaved={load} />}
    </div>
  );
}

/** Feedback (after completion) and support requests the user sent about this booking. Admin only. */
function PoojaCare({ bookingId }) {
  const [care, setCare] = useState(null);
  const [replies, setReplies] = useState({});
  const [busy, setBusy] = useState(null);
  const load = () => api.get(`/pooja-bookings/${bookingId}/care`).then(r => setCare(r.data.data)).catch(() => setCare({ feedback: null, support: [] }));
  useEffect(() => { load(); }, [bookingId]); // eslint-disable-line react-hooks/exhaustive-deps
  const send = async (s, status) => {
    const reply = (replies[s.id] || '').trim();
    if (status === 'resolved' && !reply && !s.admin_reply && !window.confirm('Resolve without replying?')) return;
    setBusy(s.id);
    try {
      await api.patch(`/pooja-support/${s.id}`, { reply: reply || undefined, status });
      toast.success(reply ? 'Reply sent — the user is notified' : 'Updated');
      setReplies(r => ({ ...r, [s.id]: '' }));
      load();
    } catch (err) { toast.error(err.response?.data?.message || 'Update failed'); } finally { setBusy(null); }
  };
  if (!care) return null;
  const { feedback, support } = care;
  return (
    <div className="mb-5 space-y-3">
      <div className="bg-card border border-border rounded-xl p-3">
        <p className="text-xs text-text-muted mb-1">User feedback</p>
        {feedback ? (
          <>
            <p className="text-yellow-400 text-lg leading-none">{'★'.repeat(feedback.rating)}<span className="text-text-muted">{'★'.repeat(5 - feedback.rating)}</span></p>
            {feedback.comment && <p className="text-sm text-white mt-2 whitespace-pre-wrap">{feedback.comment}</p>}
            <p className="text-xs text-text-muted mt-1">{fmt(feedback.created_at)}</p>
          </>
        ) : <p className="text-sm text-text-muted">No feedback yet (the user can rate once the pooja is completed).</p>}
      </div>
      <div className="bg-card border border-border rounded-xl p-3">
        <p className="text-xs text-text-muted mb-2">Support requests ({support.length})</p>
        {support.length === 0 ? <p className="text-sm text-text-muted">None.</p> : support.map(s => (
          <div key={s.id} className="border-t border-border first:border-t-0 py-2">
            <div className="flex items-center justify-between gap-2">
              <span className="text-xs text-text-muted">{fmt(s.created_at)}</span>
              <span className={`text-xs px-2 py-0.5 rounded-md ${s.status === 'open' ? 'bg-yellow-500/15 text-yellow-300' : 'bg-green-500/15 text-green-400'}`}>{s.status === 'open' ? 'Open' : 'Resolved'}</span>
            </div>
            <p className="text-sm text-white mt-1 whitespace-pre-wrap">{s.message}</p>
            {s.admin_reply && <p className="text-sm text-orange mt-1 whitespace-pre-wrap">↳ {s.admin_reply}{s.resolved_by ? <span className="text-xs text-text-muted"> — {s.resolved_by}</span> : null}</p>}
            <textarea rows={2} className="w-full bg-surface border border-border rounded-lg px-3 py-2 text-sm text-white mt-2 focus:outline-none focus:border-orange" placeholder="Reply to the user (sent as a notification)" value={replies[s.id] || ''} onChange={e => setReplies(r => ({ ...r, [s.id]: e.target.value }))} />
            <div className="flex gap-2 mt-1.5 justify-end">
              {s.status === 'resolved'
                ? <button disabled={busy === s.id} onClick={() => send(s, 'open')} className="px-3 py-1.5 rounded-lg border border-border text-xs text-text-secondary">Reopen{(replies[s.id] || '').trim() ? ' & reply' : ''}</button>
                : (replies[s.id] || '').trim() && <button disabled={busy === s.id} onClick={() => send(s, 'open')} className="px-3 py-1.5 rounded-lg border border-border text-xs text-text-secondary">Reply, keep open</button>}
              <button disabled={busy === s.id} onClick={() => send(s, 'resolved')} className="px-3 py-1.5 rounded-lg bg-orange text-white text-xs disabled:opacity-50">{(replies[s.id] || '').trim() ? 'Reply & resolve' : 'Mark resolved'}</button>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}

function BookingModal({ b, onClose, onSaved }) {
  // Duration: the booking's own, else the pooja's catalog duration ("Approx 2 hours" → 120)
  const [f, setF] = useState({ status: b.status, scheduled_for: toLocalInput(b.scheduled_for), admin_notes: b.admin_notes || '', astrologer_id: b.astrologer_id || '', duration_minutes: b.duration_minutes || b.catalog_duration_minutes || '' });
  const [saving, setSaving] = useState(false);
  // Approved astrologers to assign this pooja to (they then see it in their app's bookings)
  const [astrologers, setAstrologers] = useState([]);
  useEffect(() => {
    api.get('/astrologers', { params: { status: 'approved', limit: 200 } })
      .then(r => setAstrologers((r.data.data || []).filter(a => !a.is_banned)))
      .catch(() => {});
  }, []);
  const save = async () => {
    if (f.status === 'cancelled' && b.status !== 'cancelled' && !window.confirm(`Cancel and refund ₹${Number(b.amount_paid)} to the user's wallet?`)) return;
    setSaving(true);
    try {
      await api.patch(`/pooja-bookings/${b.id}`, { status: f.status, scheduled_for: f.scheduled_for ? new Date(f.scheduled_for).toISOString() : null, admin_notes: f.admin_notes, astrologer_id: f.astrologer_id || null, duration_minutes: f.duration_minutes ? Number(f.duration_minutes) : null });
      toast.success('Booking updated — the user is notified');
      onSaved(); onClose();
    } catch (err) { toast.error(err.response?.data?.message || 'Update failed'); } finally { setSaving(false); }
  };
  const row = (k, v) => (v ? <div className="flex justify-between gap-4 py-1.5 border-b border-border text-sm"><span className="text-text-muted">{k}</span><span className="text-white text-right whitespace-pre-wrap">{v}</span></div> : null);
  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-sm p-4">
      <div className="bg-surface border border-border rounded-2xl w-full max-w-xl max-h-[92vh] overflow-y-auto p-6">
        <div className="flex items-center justify-between mb-4">
          <div><h2 className="text-lg font-bold text-white">{b.pooja_name}</h2><p className="text-xs text-text-muted font-mono">{b.booking_no} · booked {fmt(b.created_at)}</p></div>
          <button onClick={onClose} className="text-text-muted hover:text-white"><X size={18} /></button>
        </div>
        <div className="mb-5">
          {row('Booked by', `${b.user_name} (${b.user_email || b.user_phone || '—'})`)}
          {row('Devotee', b.devotee_name)}
          {row('Gotra', b.gotra)}
          {row('Date of birth', b.date_of_birth ? `${fmtDate(b.date_of_birth)} ${b.birth_time || ''}` : null)}
          {row('Birth place', b.birth_place)}
          {row('Family members', b.family_members)}
          {row('Sankalp / wish', b.sankalp)}
          {row('Preferred date', b.preferred_date ? fmtDate(b.preferred_date) : null)}
          {row('Phone', b.phone)}
          {row('Address (prasad)', b.address)}
          {row('Paid', `₹${Number(b.amount_paid)}${Number(b.discount) > 0 ? ` (price ₹${Number(b.price)}, coupon −₹${Number(b.discount)})` : ''}`)}
          {Number(b.refunded_amount) > 0 && row('Refunded', `₹${Number(b.refunded_amount)}`)}
        </div>
        <PoojaCare bookingId={b.id} />
        <div className="space-y-3">
          <div><label className="text-xs text-text-muted">Status</label>
            <select className={input} value={f.status} disabled={b.status === 'cancelled'} onChange={e => setF({ ...f, status: e.target.value })}>
              {Object.entries(STATUS).map(([k, v]) => <option key={k} value={k}>{v.label}</option>)}
            </select>
          </div>
          <div><label className="text-xs text-text-muted">Pooja date & time (shown to the user)</label><input type="datetime-local" className={input} value={f.scheduled_for} onChange={e => setF({ ...f, scheduled_for: e.target.value })} /></div>
          <div><label className="text-xs text-text-muted">Pooja duration (the video call can be joined from 15 min before the start until it ends, + 15 min grace)</label>
            <select className={input} value={f.duration_minutes} onChange={e => setF({ ...f, duration_minutes: e.target.value })}>
              <option value="">Not set (4 hours)</option>
              {[5, 10, 15, 20, 30, 45, 60, 90, 120, 150, 180, 240, 300, 360].map(m => (
                <option key={m} value={m}>{m < 60 ? `${m} min` : `${m / 60} hour${m === 60 ? '' : 's'}`}{b.catalog_duration_minutes === m ? ' (catalog)' : ''}</option>
              ))}
              {f.duration_minutes && ![5, 10, 15, 20, 30, 45, 60, 90, 120, 150, 180, 240, 300, 360].includes(Number(f.duration_minutes)) && <option value={f.duration_minutes}>{f.duration_minutes} min</option>}
            </select>
          </div>
          <div><label className="text-xs text-text-muted">Message to the user</label><textarea rows={3} className={input} value={f.admin_notes} onChange={e => setF({ ...f, admin_notes: e.target.value })} placeholder="e.g. Pandit ji will call you before the pooja" /></div>
          <div><label className="text-xs text-text-muted">Assign astrologer (sees it in their app's bookings and gets notified)</label>
            <select className={input} value={f.astrologer_id} disabled={b.status === 'cancelled'} onChange={e => setF({ ...f, astrologer_id: e.target.value })}>
              <option value="">Not assigned</option>
              {b.astrologer_id && !astrologers.some(a => a.id === b.astrologer_id) && <option value={b.astrologer_id}>{b.astrologer_name || 'Current astrologer'}</option>}
              {astrologers.map(a => <option key={a.id} value={a.id}>{a.display_name || a.name}{a.phone ? ` · ${a.phone}` : ''}</option>)}
            </select>
          </div>
        </div>
        <div className="flex gap-3 mt-6">
          <button onClick={onClose} className="flex-1 py-2.5 rounded-xl border border-border text-text-secondary text-sm">Close</button>
          <button onClick={save} disabled={saving || b.status === 'cancelled'} className="flex-1 py-2.5 rounded-xl bg-orange text-white text-sm disabled:opacity-50">{saving ? 'Saving…' : 'Save & notify'}</button>
        </div>
      </div>
    </div>
  );
}

function BookingsTab() {
  const [rows, setRows] = useState([]);
  const [stats, setStats] = useState({});
  const [status, setStatus] = useState('');
  const [q, setQ] = useState('');
  const [open, setOpen] = useState(null);
  const load = () => api.get('/pooja-bookings', { params: { status: status || undefined, q: q || undefined } }).then(r => { setRows(r.data.data); setStats(r.data.stats || {}); }).catch(() => {});
  useEffect(() => { load(); }, [status]); // eslint-disable-line react-hooks/exhaustive-deps
  return (
    <div>
      <div className="flex flex-wrap gap-2 mb-4">
        {['', 'pending', 'confirmed', 'completed', 'cancelled'].map(s => (
          <button key={s || 'all'} onClick={() => setStatus(s)} className={`px-3 py-1.5 rounded-lg text-xs border ${status === s ? 'border-orange text-orange bg-orange/10' : 'border-border text-text-secondary'}`}>
            {s ? STATUS[s].label : 'All'}{s && stats[s] ? ` (${stats[s]})` : ''}
          </button>
        ))}
        <input className="bg-card border border-border rounded-lg px-3 py-1.5 text-xs text-white flex-1 min-w-[180px]" placeholder="Booking no, devotee, user or phone (Enter)" value={q} onChange={e => setQ(e.target.value)} onKeyDown={e => e.key === 'Enter' && load()} />
      </div>
      {rows.length === 0 ? <p className="text-center text-text-muted text-sm py-16">No pooja bookings.</p> : (
        <div className="bg-surface border border-border rounded-2xl overflow-x-auto">
          <table className="w-full text-sm">
            <thead><tr className="text-text-muted text-left text-xs uppercase"><th className="px-4 py-3">Booking</th><th>Devotee</th><th>Preferred / set date</th><th>Astrologer</th><th>Paid</th><th>Status</th></tr></thead>
            <tbody>
              {rows.map(b => (
                <tr key={b.id} onClick={() => setOpen(b)} className="border-t border-border hover:bg-surface-light cursor-pointer">
                  <td className="px-4 py-3"><div className="text-white">{b.pooja_name}</div><div className="text-xs text-text-muted font-mono">{b.booking_no}</div></td>
                  <td><div className="text-white">{b.devotee_name}</div><div className="text-xs text-text-muted">{b.user_name}</div></td>
                  <td className="text-xs text-text-secondary">{b.scheduled_for ? fmt(b.scheduled_for) : fmtDate(b.preferred_date)}</td>
                  <td className="text-xs">{b.astrologer_name ? <span className="text-white">{b.astrologer_name}</span> : <span className="text-text-muted">Not assigned</span>}</td>
                  <td className="text-white">₹{Number(b.amount_paid)}</td>
                  <td><Badge s={b.status} />{b.open_support > 0 && <span className="ml-1.5 text-xs px-2 py-0.5 rounded-md bg-red-500/15 text-red-400">{b.open_support} support</span>}{b.feedback_rating && <span className="ml-1.5 text-xs text-yellow-400">★{b.feedback_rating}</span>}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {open && <BookingModal b={open} onClose={() => setOpen(null)} onSaved={load} />}
    </div>
  );
}

export default function PoojasPage() {
  const [tab, setTab] = useState('bookings');
  return (
    <div className="p-6 max-w-6xl mx-auto">
      <PageHeader title="Pooja" subtitle="Pooja catalog and every booking with the devotee's details" />
      <div className="flex gap-2 mb-5">
        {[['bookings', 'Bookings'], ['catalog', 'Pooja catalog']].map(([k, l]) => (
          <button key={k} onClick={() => setTab(k)} className={`px-4 py-2 rounded-xl text-sm ${tab === k ? 'bg-orange text-white' : 'bg-card text-text-secondary border border-border'}`}>{l}</button>
        ))}
      </div>
      {tab === 'bookings' ? <BookingsTab /> : <CatalogTab />}
    </div>
  );
}
