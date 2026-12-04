import { useEffect, useState } from 'react'
import { Loader2, User, Sparkles } from 'lucide-react'
import Modal from '../ui/Modal'
import { useAuth } from '../../context/AuthContext'
import { api, ApiError } from '../../lib/api'
import { checkReferralCode, pendingRefCode, clearRefCode } from '../../lib/features'

const emptyForm = { name: '', email: '', password: '', referralCode: '' }

// The astrologer portal lives on this same site, so it shares this browser storage.
const ASTRO_PORTAL = '/astrologer-portal'

/** Signs an astrologer in and opens their portal dashboard (the portal reads 'token' / 'user'). */
async function astrologerLogin(email, password) {
  const res = await api.post('/api/auth/login', { email, password, login_as: 'astrologer' })
  localStorage.setItem('token', res.data.token)
  localStorage.setItem('user', JSON.stringify(res.data.user))
  window.location.assign(`${ASTRO_PORTAL}/dashboard`)
}

export default function LoginModal({ open, onClose, onSuccess, message, initialMode = 'login' }) {
  const { login, register } = useAuth()
  const [mode, setMode] = useState('login')
  const [role, setRole] = useState('user') // 'user' | 'astrologer'
  const [form, setForm] = useState(emptyForm)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState('')
  const [invitedBy, setInvitedBy] = useState('')

  // Opened from an invite link (/register?ref=CODE): start on sign-up with the code filled in.
  useEffect(() => {
    if (!open) return
    setMode(initialMode)
    const ref = pendingRefCode()
    if (ref) setForm((f) => (f.referralCode ? f : { ...f, referralCode: ref }))
  }, [open, initialMode])

  useEffect(() => {
    const code = form.referralCode.trim()
    setInvitedBy('')
    if (mode !== 'register' || code.length < 4) return undefined
    const t = setTimeout(() => {
      checkReferralCode(code).then((d) => setInvitedBy(d?.invited_by || '')).catch(() => setInvitedBy(''))
    }, 400)
    return () => clearTimeout(t)
  }, [form.referralCode, mode])

  function handleClose() {
    setForm(emptyForm)
    setError('')
    setMode('login')
    setRole('user')
    onClose()
  }

  async function handleSubmit(e) {
    e.preventDefault()
    setError('')
    setLoading(true)
    try {
      if (role === 'astrologer') {
        await astrologerLogin(form.email.trim(), form.password)
        return
      }
      if (mode === 'login') {
        await login(form.email.trim(), form.password)
      } else {
        await register({ email: form.email.trim(), password: form.password, name: form.name.trim(), referralCode: form.referralCode.trim().toUpperCase() || undefined })
        clearRefCode()
      }
      setForm(emptyForm)
      onSuccess?.()
    } catch (err) {
      setError(err instanceof ApiError ? err.message : 'Something went wrong. Please try again.')
    } finally {
      setLoading(false)
    }
  }

  return (
    <Modal open={open} onClose={handleClose} title={mode === 'login' ? 'Log In' : 'Create Account'}>
      {message && (
        <p className="text-sm text-text-secondary mb-4 bg-surface-light rounded-xl px-3 py-2.5">{message}</p>
      )}

      {mode === 'login' && (
        <div className="grid grid-cols-2 gap-1 p-1 mb-5 rounded-xl bg-surface-light" role="tablist" aria-label="Log in as">
          {[['user', 'User', User], ['astrologer', 'Astrologer', Sparkles]].map(([id, label, Icon]) => (
            <button key={id} type="button" role="tab" aria-selected={role === id}
              onClick={() => { setRole(id); setError('') }}
              className={`inline-flex items-center justify-center gap-1.5 rounded-lg py-2 text-sm font-semibold transition-colors ${role === id ? 'bg-orange text-white shadow' : 'text-text-secondary hover:text-text-primary'}`}>
              <Icon size={15} /> {label}
            </button>
          ))}
        </div>
      )}

      <form onSubmit={handleSubmit} className="flex flex-col gap-4">
        {mode === 'register' && (
          <div>
            <label htmlFor="auth-name" className="block text-sm font-medium mb-1.5">Full Name</label>
            <input
              id="auth-name"
              type="text"
              value={form.name}
              onChange={(e) => setForm((f) => ({ ...f, name: e.target.value }))}
              placeholder="Enter your full name"
              className="input-field"
              required
            />
          </div>
        )}
        <div>
          <label htmlFor="auth-email" className="block text-sm font-medium mb-1.5">Email</label>
          <input
            id="auth-email"
            type="email"
            value={form.email}
            onChange={(e) => setForm((f) => ({ ...f, email: e.target.value }))}
            placeholder="you@example.com"
            className="input-field"
            required
          />
        </div>
        <div>
          <label htmlFor="auth-password" className="block text-sm font-medium mb-1.5">Password</label>
          <input
            id="auth-password"
            type="password"
            value={form.password}
            onChange={(e) => setForm((f) => ({ ...f, password: e.target.value }))}
            placeholder="At least 6 characters"
            className="input-field"
            minLength={6}
            required
          />
        </div>

        {mode === 'register' && (
          <div>
            <label htmlFor="auth-ref" className="block text-sm font-medium mb-1.5">Invite code (optional)</label>
            <input
              id="auth-ref"
              type="text"
              value={form.referralCode}
              onChange={(e) => setForm((f) => ({ ...f, referralCode: e.target.value.toUpperCase() }))}
              placeholder="e.g. GVAB12CD"
              className="input-field uppercase"
              maxLength={16}
            />
            {invitedBy && <p className="text-xs text-success mt-1">Invited by {invitedBy}</p>}
          </div>
        )}

        {error && <p className="text-sm text-error">{error}</p>}

        <button type="submit" className="btn-primary w-full inline-flex items-center justify-center gap-2" disabled={loading}>
          {loading && <Loader2 size={16} className="animate-spin" />}
          {loading ? 'Please wait…' : mode === 'login' ? (role === 'astrologer' ? 'Log In as Astrologer' : 'Log In') : 'Create Account'}
        </button>
      </form>

      <p className="text-sm text-text-secondary text-center mt-4">
        {mode === 'login' ? (
          <>
            New here?{' '}
            {role === 'astrologer' ? (
              <a href={`${ASTRO_PORTAL}/register`} className="text-orange font-semibold hover:underline">
                Join as an astrologer
              </a>
            ) : (
              <button type="button" onClick={() => setMode('register')} className="text-orange font-semibold hover:underline">
                Create an account
              </button>
            )}
          </>
        ) : (
          <>
            Already have an account?{' '}
            <button type="button" onClick={() => setMode('login')} className="text-orange font-semibold hover:underline">
              Log in
            </button>
          </>
        )}
      </p>
    </Modal>
  )
}
