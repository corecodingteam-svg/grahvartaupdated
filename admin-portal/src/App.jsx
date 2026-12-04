import React from 'react';
import { Routes, Route, Navigate } from 'react-router-dom';
import { AuthProvider, useAuth } from './context/AuthContext';
import Layout from './components/Layout';
import LoginPage from './pages/LoginPage';
import DashboardPage from './pages/DashboardPage';
import UsersPage from './pages/UsersPage';
import UserDetailPage from './pages/UserDetailPage';
import AstrologersPage from './pages/AstrologersPage';
import ReportsPage from './pages/ReportsPage';
import TransactionsPage from './pages/TransactionsPage';
import NotificationsPage from './pages/NotificationsPage';
import WithdrawalsPage from './pages/WithdrawalsPage';
import CommunityPage from './pages/CommunityPage';
import HiringsPage from './pages/HiringsPage';
import AgentMessagesPage from './pages/AgentMessagesPage';
import RechargeOffersPage from './pages/RechargeOffersPage';
import SubadminsPage from './pages/SubadminsPage';
import ViolatorsPage from './pages/ViolatorsPage';
import AuditLogsPage from './pages/AuditLogsPage';
import CouponsPage from './pages/CouponsPage';
import ScheduledSessionsPage from './pages/ScheduledSessionsPage';
import PoojasPage from './pages/PoojasPage';
import TutorialsPage from './pages/TutorialsPage';
import OnboardingPage from './pages/OnboardingPage';
import ReferralsPage from './pages/ReferralsPage';
import AstrologerCouponsPage from './pages/AstrologerCouponsPage';

function ProtectedRoute({ children }) {
  const { admin, loading } = useAuth();
  if (loading) return <div className="min-h-screen bg-background flex items-center justify-center"><div className="w-8 h-8 border-2 border-orange border-t-transparent rounded-full animate-spin" /></div>;
  return admin ? children : <Navigate to="/login" replace />;
}

function SuperAdminRoute({ children }) {
  const { admin, loading } = useAuth();
  if (loading) return <div className="min-h-screen bg-background flex items-center justify-center"><div className="w-8 h-8 border-2 border-orange border-t-transparent rounded-full animate-spin" /></div>;
  if (!admin) return <Navigate to="/login" replace />;
  return admin.role === 'superadmin' ? children : <Navigate to="/" replace />;
}

function AppRoutes() {
  const { admin } = useAuth();
  return (
    <Routes>
      <Route path="/login" element={admin ? <Navigate to="/" replace /> : <LoginPage />} />
      <Route path="/" element={<ProtectedRoute><Layout /></ProtectedRoute>}>
        <Route index element={<DashboardPage />} />
        <Route path="users" element={<UsersPage />} />
        <Route path="users/:id" element={<UserDetailPage />} />
        <Route path="astrologers" element={<AstrologersPage />} />
        <Route path="withdrawals" element={<WithdrawalsPage />} />
        <Route path="reports" element={<ReportsPage />} />
        <Route path="transactions" element={<TransactionsPage />} />
        <Route path="community" element={<CommunityPage />} />
        <Route path="notifications" element={<NotificationsPage />} />
        <Route path="hirings" element={<HiringsPage />} />
        <Route path="agent-messages" element={<AgentMessagesPage />} />
        <Route path="recharge-offers" element={<RechargeOffersPage />} />
        <Route path="violators" element={<ViolatorsPage />} />
        <Route path="coupons" element={<CouponsPage />} />
        <Route path="scheduled-sessions" element={<ScheduledSessionsPage />} />
        <Route path="poojas" element={<PoojasPage />} />
        <Route path="referrals" element={<ReferralsPage />} />
        <Route path="astrologer-coupons" element={<AstrologerCouponsPage />} />
        <Route path="tutorials" element={<TutorialsPage />} />
        <Route path="onboarding" element={<OnboardingPage />} />
        <Route path="sub-admins" element={<SuperAdminRoute><SubadminsPage /></SuperAdminRoute>} />
        <Route path="audit-logs" element={<SuperAdminRoute><AuditLogsPage /></SuperAdminRoute>} />
      </Route>
      <Route path="*" element={<Navigate to="/" replace />} />
    </Routes>
  );
}

export default function App() {
  return (
    <AuthProvider>
      <AppRoutes />
    </AuthProvider>
  );
}
