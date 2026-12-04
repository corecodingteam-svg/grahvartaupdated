import { Navigate, useLocation } from 'react-router-dom'
import { webPathFor } from '../lib/appLinks'

// /app/TARGET[/ID] — the shared deep-link format. With the app installed, the
// phone opens the app instead; everyone else lands on the matching web page.
export default function AppLink() {
  const { pathname } = useLocation()
  const [, , target, id] = pathname.split('/')
  return <Navigate to={webPathFor(target || 'home', id ? decodeURIComponent(id) : undefined)} replace />
}
