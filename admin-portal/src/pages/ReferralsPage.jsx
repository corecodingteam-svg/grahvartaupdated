import React, { useEffect, useState } from 'react';
import { Users2, Save } from 'lucide-react';
import api from '../services/api';
import PageHeader from '../components/PageHeader';
import toast from 'react-hot-toast';

const input = 'w-full bg-card border border-border rounded-xl px-4 py-2.5 text-white focus:outline-none focus:border-orange';
const rs = (n) => `₹${Number(n || 0).toLocaleString('en-IN', { maximumFractionDigits: 2 })}`;

/** Rules shown in the app, worded exactly like the API does (kept in step for the preview). */
function previewRules(s) {
  return [
    'Your friend must be a new GrahVarta user and sign up with your invite code.',
    `You get ${s.percent}% of your friend's first recharge of ₹${s.min_recharge} or more${Number(s.max_reward) ? `, up to ₹${s.max_reward}` : ''}.`,
    "The reward is added to your wallet as soon as your friend's recharge succeeds.",
    'You are rewarded once per friend. Wallet rewards can be used for consultations, not withdrawn.',
    'GrahVarta may withhold rewards for fake or duplicate accounts.',
  ];
}

export default function ReferralsPage() {
  const [data, setData] = useState(null);
  const [form, setForm] = useState(null);
  const [saving, setSaving] = useState(false);

  const load = async () => {
    try {
      const res = await api.get('/referrals');
      setData(res.data.data);
      setForm({ ...res.data.data.settings });
    } catch { /* toast shown by api */ }
  };
  useEffect(() => { load(); }, []);

  const set = (k, v) => setForm(f => ({ ...f, [k]: v }));

  const save = async () => {
    const p = Number(form.percent);
    if (!(p >= 0 && p <= 100)) return toast.error('Percent must be between 0 and 100');
    if (!(Number(form.min_recharge) >= 0)) return toast.error('Minimum recharge must be 0 or more');
    setSaving(true);
    try {
      await api.put('/referrals', {
        enabled: !!form.enabled,
        percent: p,
        min_recharge: Number(form.min_recharge),
        max_reward: form.max_reward === '' ? 0 : Number(form.max_reward),
      });
      toast.success('Referral settings saved');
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
  const example = 500;
  const exReward = Math.min(example * Number(form.percent || 0) / 100, Number(form.max_reward) > 0 ? Number(form.max_reward) : Infinity);

  return (
    <div className="p-6 max-w-4xl mx-auto">
      <PageHeader title="Refer & Earn" subtitle="Users invite friends with their code and earn a share of the friend's first recharge" />

      <div className="grid grid-cols-3 gap-4 mb-6">
        {[['Users who joined with a code', t.referred ?? 0], ['Rewards paid', t.rewards ?? 0], ['Total paid to wallets', rs(t.paid)]].map(([l, v]) => (
          <div key={l} className="bg-surface border border-border rounded-2xl p-4">
            <p className="text-text-muted text-xs">{l}</p>
            <p className="text-white text-2xl font-bold mt-1">{v}</p>
          </div>
        ))}
      </div>

      <div className="grid md:grid-cols-2 gap-6">
        <div className="bg-surface border border-border rounded-2xl p-5 space-y-4">
          <div className="flex items-center justify-between">
            <h2 className="text-white font-semibold">Reward</h2>
            <label className="flex items-center gap-2 text-sm text-text-secondary">
              <input type="checkbox" checked={!!form.enabled} onChange={e => set('enabled', e.target.checked)} /> Rewards on
            </label>
          </div>
          <div>
            <label className="text-xs text-text-muted mb-1 block">Inviter gets (% of friend's first recharge)</label>
            <input type="number" min="0" max="100" step="0.5" className={input} value={form.percent} onChange={e => set('percent', e.target.value)} />
          </div>
          <div>
            <label className="text-xs text-text-muted mb-1 block">Friend's recharge must be at least (₹)</label>
            <input type="number" min="0" className={input} value={form.min_recharge} onChange={e => set('min_recharge', e.target.value)} />
          </div>
          <div>
            <label className="text-xs text-text-muted mb-1 block">Maximum reward per friend (₹, 0 = no cap)</label>
            <input type="number" min="0" className={input} value={form.max_reward} onChange={e => set('max_reward', e.target.value)} />
          </div>
          <p className="text-xs text-green-400">
            Example: a friend recharges ₹{example} → the inviter gets {rs(Number(form.min_recharge) > example ? 0 : exReward)}.
          </p>
          <button onClick={save} disabled={saving} className="w-full flex items-center justify-center gap-2 py-2.5 rounded-xl bg-orange text-white font-medium text-sm hover:bg-orange/90 disabled:opacity-50">
            <Save size={16} /> {saving ? 'Saving…' : 'Save settings'}
          </button>
        </div>

        <div className="bg-surface border border-border rounded-2xl p-5">
          <h2 className="text-white font-semibold mb-3">Rules users see</h2>
          <ul className="space-y-2">
            {previewRules(form).map(r => <li key={r} className="text-sm text-text-secondary">• {r}</li>)}
          </ul>
          {!form.enabled && <p className="text-xs text-yellow-400 mt-3">Rewards are off: users can still share their code, but nobody is paid.</p>}
        </div>
      </div>

      <div className="bg-surface border border-border rounded-2xl p-5 mt-6">
        <h2 className="text-white font-semibold mb-3 flex items-center gap-2"><Users2 size={18} /> Top referrers</h2>
        {(data.top_referrers || []).length === 0 ? (
          <p className="text-sm text-text-muted">No rewards paid yet.</p>
        ) : (
          <table className="w-full text-sm">
            <thead><tr className="text-text-muted text-left"><th className="py-2">User</th><th>Code</th><th className="text-right">Friends rewarded</th><th className="text-right">Earned</th></tr></thead>
            <tbody>
              {data.top_referrers.map(u => (
                <tr key={u.id} className="border-t border-border">
                  <td className="py-2 text-white">{u.name}<div className="text-xs text-text-muted">{u.email}</div></td>
                  <td className="text-text-secondary font-mono">{u.referral_code}</td>
                  <td className="text-right text-text-secondary">{u.rewards}</td>
                  <td className="text-right text-green-400">{rs(u.earned)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </div>
  );
}
