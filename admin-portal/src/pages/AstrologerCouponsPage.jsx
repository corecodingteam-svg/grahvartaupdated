import React, { useEffect, useState } from 'react';
import { Save, Ticket, RefreshCw } from 'lucide-react';
import api from '../services/api';
import PageHeader from '../components/PageHeader';
import toast from 'react-hot-toast';

const input = 'w-full bg-card border border-border rounded-xl px-4 py-2.5 text-white focus:outline-none focus:border-orange';
const rs = (n) => `₹${Number(n || 0).toLocaleString('en-IN', { maximumFractionDigits: 2 })}`;
const STATUS = { pending: 'text-yellow-400', paid: 'text-green-400', cancelled: 'text-text-muted' };

/**
 * Astrologer coupon codes: every astrologer has a code (set in Astrologers → Edit profile).
 * Users apply it to pooja bookings and store orders; one discount setting for all codes,
 * and the astrologer earns a commission when the pooja is completed / the order is delivered.
 */
export default function AstrologerCouponsPage() {
  const [data, setData] = useState(null);
  const [form, setForm] = useState(null);
  const [saving, setSaving] = useState(false);
  const [loading, setLoading] = useState(false);

  const load = async () => {
    setLoading(true);
    try {
      const res = await api.get('/astrologer-coupons');
      setData(res.data.data);
      setForm({ ...res.data.data.settings });
    } catch { /* toast shown by api */ } finally {
      setLoading(false);
    }
  };
  useEffect(() => { load(); }, []);

  const set = (k, v) => setForm(f => ({ ...f, [k]: v }));

  const save = async () => {
    const p = Number(form.percent);
    const c = Number(form.commission_percent);
    if (!(p >= 0 && p <= 100)) return toast.error('Discount must be between 0 and 100%');
    if (!(c >= 0 && c <= 100)) return toast.error('Commission must be between 0 and 100%');
    setSaving(true);
    try {
      await api.put('/astrologer-coupons', {
        enabled: !!form.enabled,
        percent: p,
        max_discount: form.max_discount === '' ? 0 : Number(form.max_discount),
        commission_percent: c,
      });
      toast.success('Coupon code settings saved');
      load();
    } catch (err) {
      toast.error(err.response?.data?.message || 'Save failed');
    } finally {
      setSaving(false);
    }
  };

  if (!data || !form) {
    return <div className="flex justify-center py-16"><div className="w-6 h-6 border-2 border-orange border-t-transparent rounded-full animate-spin" /></div>;
  }

  const t = data.totals || {};
  const example = 1000;
  let exOff = example * Number(form.percent || 0) / 100;
  if (Number(form.max_discount) > 0) exOff = Math.min(exOff, Number(form.max_discount));
  const exPaid = example - exOff;
  const exCommission = exPaid * Number(form.commission_percent || 0) / 100;

  return (
    <div className="p-6 max-w-5xl mx-auto">
      <PageHeader
        title="Astrologer Coupon Codes"
        subtitle="Each astrologer's code gives users a discount on pooja bookings and store orders; the astrologer earns a commission"
      />

      <div className="grid grid-cols-2 md:grid-cols-4 gap-4 mb-6">
        {[['Times used', t.uses ?? 0], ['Discount given', rs(t.discount)], ['Commission paid', rs(t.commission_paid)], ['Commission pending', rs(t.commission_pending)]].map(([l, v]) => (
          <div key={l} className="bg-surface border border-border rounded-2xl p-4">
            <p className="text-text-muted text-xs">{l}</p>
            <p className="text-white text-2xl font-bold mt-1">{v}</p>
          </div>
        ))}
      </div>

      <div className="grid md:grid-cols-2 gap-6">
        <div className="bg-surface border border-border rounded-2xl p-5 space-y-4">
          <div className="flex items-center justify-between">
            <h2 className="text-white font-semibold">Discount and commission</h2>
            <label className="flex items-center gap-2 text-sm text-text-secondary">
              <input type="checkbox" checked={!!form.enabled} onChange={e => set('enabled', e.target.checked)} /> Codes on
            </label>
          </div>
          <div>
            <label className="text-xs text-text-muted mb-1 block">User discount (% off the pooja / order)</label>
            <input type="number" min="0" max="100" step="0.5" className={input} value={form.percent} onChange={e => set('percent', e.target.value)} />
          </div>
          <div>
            <label className="text-xs text-text-muted mb-1 block">Maximum discount per booking / order (₹, 0 = no cap)</label>
            <input type="number" min="0" className={input} value={form.max_discount} onChange={e => set('max_discount', e.target.value)} />
          </div>
          <div>
            <label className="text-xs text-text-muted mb-1 block">Astrologer commission (% of what the user pays)</label>
            <input type="number" min="0" max="100" step="0.5" className={input} value={form.commission_percent} onChange={e => set('commission_percent', e.target.value)} />
          </div>
          <p className="text-xs text-green-400">
            Example: a ₹{example} pooja → the user pays {rs(exPaid)} ({rs(exOff)} off) and the astrologer earns {rs(exCommission)}.
          </p>
          <button onClick={save} disabled={saving} className="w-full flex items-center justify-center gap-2 py-2.5 rounded-xl bg-orange text-white font-medium text-sm hover:bg-orange/90 disabled:opacity-50">
            <Save size={16} /> {saving ? 'Saving…' : 'Save settings'}
          </button>
        </div>

        <div className="bg-surface border border-border rounded-2xl p-5">
          <h2 className="text-white font-semibold mb-3">How it works</h2>
          <ul className="space-y-2 text-sm text-text-secondary">
            <li>• Every astrologer has a coupon code. Change it in Astrologers → Edit profile.</li>
            <li>• Users enter it when booking a pooja or at the store checkout (shops.grahvarta.com). It covers every seller's products.</li>
            <li>• A user can use a code any number of times. GrahVarta pays for the discount; sellers get their full price.</li>
            <li>• The commission is added to the astrologer's earnings when the pooja is marked completed or the store order is delivered. Cancelled bookings and orders earn nothing.</li>
            <li>• Store orders are checked every 15 minutes (and when this page opens).</li>
          </ul>
          {!form.enabled && <p className="text-xs text-yellow-400 mt-3">Codes are off: users cannot apply them and astrologers see that they are switched off.</p>}
        </div>
      </div>

      <div className="bg-surface border border-border rounded-2xl p-5 mt-6">
        <h2 className="text-white font-semibold mb-3 flex items-center gap-2"><Ticket size={18} /> Astrologers</h2>
        {(data.astrologers || []).length === 0 ? (
          <p className="text-sm text-text-muted">No code has been used yet.</p>
        ) : (
          <table className="w-full text-sm">
            <thead><tr className="text-text-muted text-left"><th className="py-2">Astrologer</th><th>Code</th><th className="text-right">Uses</th><th className="text-right">Earned</th><th className="text-right">Pending</th></tr></thead>
            <tbody>
              {data.astrologers.map(a => (
                <tr key={a.id} className="border-t border-border">
                  <td className="py-2 text-white">{a.display_name}</td>
                  <td className="text-text-secondary font-mono">{a.code}</td>
                  <td className="text-right text-text-secondary">{a.uses}</td>
                  <td className="text-right text-green-400">{rs(a.earned)}</td>
                  <td className="text-right text-yellow-400">{rs(a.pending)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>

      <div className="bg-surface border border-border rounded-2xl p-5 mt-6">
        <div className="flex items-center justify-between mb-3">
          <h2 className="text-white font-semibold">Recent uses</h2>
          <button onClick={load} disabled={loading} className="text-xs text-text-secondary hover:text-white inline-flex items-center gap-1">
            <RefreshCw size={14} className={loading ? 'animate-spin' : ''} /> Refresh
          </button>
        </div>
        {(data.recent || []).length === 0 ? (
          <p className="text-sm text-text-muted">Nothing yet.</p>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-sm">
              <thead><tr className="text-text-muted text-left"><th className="py-2">Date</th><th>For</th><th>User</th><th>Astrologer</th><th className="text-right">Price</th><th className="text-right">Discount</th><th className="text-right">Commission</th><th className="text-right">Status</th></tr></thead>
              <tbody>
                {data.recent.map(u => (
                  <tr key={u.id} className="border-t border-border">
                    <td className="py-2 text-text-secondary whitespace-nowrap">{new Date(u.created_at).toLocaleDateString('en-IN', { day: 'numeric', month: 'short', year: 'numeric' })}</td>
                    <td className="text-white">{u.source === 'pooja' ? 'Pooja' : 'Store'}<div className="text-xs text-text-muted font-mono">{u.reference_no}</div></td>
                    <td className="text-text-secondary">{u.user_name || '—'}<div className="text-xs text-text-muted">{u.user_email}</div></td>
                    <td className="text-text-secondary">{u.astrologer_name || '—'}<div className="text-xs text-text-muted font-mono">{u.code}</div></td>
                    <td className="text-right text-text-secondary">{rs(u.order_amount)}</td>
                    <td className="text-right text-text-secondary">{rs(u.discount)}</td>
                    <td className="text-right text-white">{rs(u.commission)}</td>
                    <td className={`text-right capitalize ${STATUS[u.status] || ''}`}>{u.status}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
}
