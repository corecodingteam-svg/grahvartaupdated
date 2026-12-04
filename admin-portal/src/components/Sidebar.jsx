import React from 'react';
import { NavLink, useNavigate } from 'react-router-dom';
import { LayoutDashboard, Users, Star, FileText, Wallet, Bell, LogOut, ArrowDownCircle, MessageSquare, UserCheck, Gift, ShieldCheck, ShieldAlert, ScrollText, Inbox, TicketPercent, CalendarClock, Flower2, Share2, PlayCircle, Smartphone } from 'lucide-react';
import { useAuth } from '../context/AuthContext';
import toast from 'react-hot-toast';

// Shown as one A–Z list (Dashboard first); the groups below just keep the source tidy.
const navGroups = [
  { title: null, items: [
    { to: '/',                   icon: LayoutDashboard, label: 'Dashboard',        permission: 'dashboard', end: true },
  ] },
  { title: 'People', items: [
    { to: '/agent-messages',     icon: Inbox,           label: 'Agent Messages',   permission: 'hirings' },
    { to: '/astrologers',        icon: Star,            label: 'Astrologers',      permission: 'astrologers' },
    { to: '/hirings',            icon: UserCheck,       label: 'Hirings',          permission: 'hirings' },
    { to: '/users',              icon: Users,           label: 'Users',            permission: 'users' },
  ] },
  { title: 'Bookings', items: [
    { to: '/scheduled-sessions', icon: CalendarClock,   label: 'Advance Sessions', permission: 'scheduled_sessions' },
    { to: '/poojas',             icon: Flower2,         label: 'Pooja',            permission: 'poojas' },
  ] },
  { title: 'Money & Offers', items: [
    { to: '/coupons',            icon: TicketPercent,   label: 'Coupons & Offers', permission: 'coupons' },
    { to: '/recharge-offers',    icon: Gift,            label: 'Recharge Offers',  permission: 'recharge_offers' },
    { to: '/referrals',          icon: Share2,          label: 'Refer & Earn',     permission: 'coupons' },
    { to: '/transactions',       icon: Wallet,          label: 'Transactions',     permission: 'transactions' },
    { to: '/withdrawals',        icon: ArrowDownCircle, label: 'Withdrawals',      permission: 'withdrawals' },
  ] },
  { title: 'Content & App', items: [
    { to: '/onboarding',         icon: Smartphone,      label: 'App Onboarding',   permission: 'onboarding' },
    { to: '/community',          icon: MessageSquare,   label: 'Community',        permission: 'community' },
    { to: '/notifications',      icon: Bell,            label: 'Notifications',    permission: 'notifications' },
    { to: '/reports',            icon: FileText,        label: 'Reports',          permission: 'reports' },
    { to: '/tutorials',          icon: PlayCircle,      label: 'Tutorial Videos',  permission: 'tutorials' },
  ] },
  { title: 'Safety & Admin', items: [
    { to: '/audit-logs',         icon: ScrollText,      label: 'Audit Log',        permission: null }, // null = superadmin only
    { to: '/violators',          icon: ShieldAlert,     label: 'Rule Violators',   permission: 'moderation' },
    { to: '/sub-admins',         icon: ShieldCheck,     label: 'Sub-admins',       permission: null },
  ] },
];

export default function Sidebar() {
  const { admin, logout, hasPermission } = useAuth();
  const navigate = useNavigate();

  const handleLogout = () => {
    logout();
    toast.success('Logged out');
    navigate('/login');
  };

  const canSee = (item) => (item.permission === null ? admin?.role === 'superadmin' : hasPermission(item.permission));
  // One flat list: Dashboard pinned on top, everything else A–Z by label
  const allItems = navGroups.flatMap(g => g.items).filter(canSee);
  const visibleGroups = [{
    title: null,
    items: [
      ...allItems.filter(i => i.to === '/'),
      ...allItems.filter(i => i.to !== '/').sort((a, b) => a.label.localeCompare(b.label)),
    ],
  }].filter(g => g.items.length);

  return (
    <aside className="w-60 min-h-screen bg-surface border-r border-border flex flex-col shrink-0">
      <div className="px-6 py-5 border-b border-border">
        <div className="flex items-center gap-3">
          <img src={`${import.meta.env.BASE_URL}/brand/logo-96.png`.replace('//', '/')} alt="Grahvarta" className="w-10 h-10 shrink-0" />
          <div>
            <span className="text-lg font-bold text-white leading-tight">Grahvarta</span>
            <p className="text-xs text-text-muted mt-0.5">Admin Panel</p>
          </div>
        </div>
      </div>

      <nav className="flex-1 px-3 py-4 overflow-y-auto">
        {visibleGroups.map(group => (
          <div key={group.title || 'main'} className="mb-3">
            {group.title && <p className="px-3 pt-2 pb-1 text-[11px] font-semibold uppercase tracking-wider text-text-muted">{group.title}</p>}
            <div className="space-y-1">
        {group.items.map(({ to, icon: Icon, label, end }) => (
          <NavLink
            key={to}
            to={to}
            end={end}
            className={({ isActive }) =>
              `flex items-center gap-3 px-3 py-2.5 rounded-xl text-sm font-medium transition-colors ${
                isActive
                  ? 'bg-orange/15 text-orange'
                  : 'text-text-secondary hover:text-white hover:bg-surface-light'
              }`
            }
          >
            <Icon size={18} />
            {label}
          </NavLink>
        ))}
            </div>
          </div>
        ))}
      </nav>

      <div className="px-3 py-4 border-t border-border">
        <div className="px-3 py-2 mb-2">
          <p className="text-sm font-medium text-white truncate">{admin?.name}</p>
          <p className="text-xs text-text-muted truncate">{admin?.email}</p>
        </div>
        <button
          onClick={handleLogout}
          className="flex items-center gap-3 px-3 py-2.5 w-full rounded-xl text-sm font-medium text-text-secondary hover:text-error hover:bg-error/10 transition-colors"
        >
          <LogOut size={18} />
          Logout
        </button>
      </div>
    </aside>
  );
}
