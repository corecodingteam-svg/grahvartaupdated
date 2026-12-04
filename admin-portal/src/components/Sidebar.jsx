import React, { useEffect, useState } from 'react';
import { NavLink, useLocation, useNavigate } from 'react-router-dom';
import { LayoutDashboard, Users, Star, FileText, Wallet, Bell, LogOut, ArrowDownCircle, MessageSquare, UserCheck, Gift, ShieldCheck, ShieldAlert, ScrollText, Inbox, TicketPercent, CalendarClock, Flower2, Share2, PlayCircle, Smartphone, ChevronDown, Ticket } from 'lucide-react';
import { useAuth } from '../context/AuthContext';
import toast from 'react-hot-toast';

// Dashboard on top, then collapsible sections. Sections and the items inside them are shown A–Z.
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
    { to: '/astrologer-coupons', icon: Ticket,          label: 'Astrologer Coupon Codes', permission: 'coupons' },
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

  const { pathname } = useLocation();
  const canSee = (item) => (item.permission === null ? admin?.role === 'superadmin' : hasPermission(item.permission));
  const byLabel = (a, b) => a.label.localeCompare(b.label);
  const visibleGroups = navGroups
    .map(g => ({ ...g, items: g.items.filter(canSee).sort(byLabel) }))
    .filter(g => g.items.length)
    .sort((a, b) => (a.title === null ? -1 : b.title === null ? 1 : a.title.localeCompare(b.title)));

  const isActive = (to) => (to === '/' ? pathname === '/' : pathname === to || pathname.startsWith(to + '/'));
  const activeGroup = visibleGroups.find(g => g.title && g.items.some(i => isActive(i.to)))?.title;

  // Which sections are open is remembered in this browser
  const [open, setOpen] = useState(() => {
    try { return JSON.parse(localStorage.getItem('admin_sidebar_open') || '{}'); } catch { return {}; }
  });
  useEffect(() => { localStorage.setItem('admin_sidebar_open', JSON.stringify(open)); }, [open]);
  // The section holding the current page always opens
  useEffect(() => {
    if (activeGroup && !open[activeGroup]) setOpen(o => ({ ...o, [activeGroup]: true }));
  }, [activeGroup]); // eslint-disable-line react-hooks/exhaustive-deps
  const toggle = (title) => setOpen(o => ({ ...o, [title]: !o[title] }));

  const renderItem = ({ to, icon: Icon, label, end }) => (
    <NavLink
      key={to}
      to={to}
      end={end}
      className={({ isActive: active }) =>
        `flex items-center gap-3 px-3 py-2.5 rounded-xl text-sm font-medium transition-colors ${
          active ? 'bg-orange/15 text-orange' : 'text-text-secondary hover:text-white hover:bg-surface-light'
        }`
      }
    >
      <Icon size={18} />
      {label}
    </NavLink>
  );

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

      <nav className="flex-1 px-3 py-4 overflow-y-auto space-y-1">
        {visibleGroups.map(group => {
          if (!group.title) return <div key="main" className="space-y-1 mb-2">{group.items.map(renderItem)}</div>;
          const expanded = !!open[group.title];
          const hasActive = group.title === activeGroup;
          return (
            <div key={group.title}>
              <button
                type="button"
                onClick={() => toggle(group.title)}
                aria-expanded={expanded}
                className={`w-full flex items-center justify-between px-3 py-2 rounded-xl text-[11px] font-semibold uppercase tracking-wider transition-colors hover:bg-surface-light ${
                  hasActive && !expanded ? 'text-orange' : 'text-text-muted hover:text-white'
                }`}
              >
                <span>{group.title}</span>
                <span className="flex items-center gap-2">
                  {!expanded && <span className="text-[10px] font-medium normal-case tracking-normal opacity-70">{group.items.length}</span>}
                  <ChevronDown size={14} className={`transition-transform ${expanded ? '' : '-rotate-90'}`} />
                </span>
              </button>
              {expanded && <div className="space-y-1 mt-1 mb-2 pl-2">{group.items.map(renderItem)}</div>}
            </div>
          );
        })}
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
