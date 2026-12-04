import { useEffect, useState } from 'react'
import { Loader2 } from 'lucide-react'
import Modal from '../ui/Modal'
import { useAuth } from '../../context/AuthContext'
import { ApiError } from '../../lib/api'
import { checkReferralCode, pendingRefCode, clearRefCode } from '../../lib/features'

const emptyForm = { name: '', email: '', password: '', referralCode: '' }

export default function LoginModal({ open, onClose, onSuccess, message, initialMode = 'login' }) {
  const { login, register } = useAuth()
  const [mode, setMode] = useState('login')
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
    onClose()
  }

  async function handleSubmit(e) {
    e.preventDefault()
    setError('')
    setLoading(true)
    try {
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
          {loading ? 'Please wait…' : mode === 'login' ? 'Log In' : 'Create Account'}
        </button>
      </form>

      <p className="text-sm text-text-secondary text-center mt-4">
        {mode === 'login' ? (
          <>
            New here?{' '}
            <button type="button" onClick={() => setMode('register')} className="text-orange font-semibold hover:underline">
              Create an account
            </button>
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
