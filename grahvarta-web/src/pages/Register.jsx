import { useEffect } from 'react'
import { Navigate, useSearchParams } from 'react-router-dom'
import toast from 'react-hot-toast'
import { useAuth } from '../context/AuthContext'
import { useOpenLogin } from '../context/RequireAuthContext'
import { rememberRefCode } from '../lib/features'

// Invite links: https://grahvarta.com/register?ref=CODE. Remembers the code and opens sign-up
// with it filled in (the code also survives a later visit until the person signs up).
export default function Register() {
  const [params] = useSearchParams()
  const { user, loading } = useAuth()
  const openLogin = useOpenLogin()
  const ref = params.get('ref') || ''

  useEffect(() => {
    if (ref) rememberRefCode(ref)
    if (loading) return
    if (user) {
      if (ref) toast('You already have an account, so the invite code can’t be used.')
      return
    }
    openLogin(ref ? 'You were invited to GrahVarta. Create your account to get started.' : '', 'register')
  }, [ref, user, loading]) // eslint-disable-line react-hooks/exhaustive-deps

  if (loading) return null
  return <Navigate to="/" replace />
}
