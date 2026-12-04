const router = require('express').Router();
const { body } = require('express-validator');
const validate = require('../middleware/validate');
const { authenticateAdmin, requirePermission } = require('../middleware/adminAuth');
const ctrl = require('../controllers/adminController');
const moderation = require('../controllers/moderationController');
const { auditAdminActions } = require('../middleware/auditLog');

// Every state-changing admin request (including login attempts) is written to admin_audit_logs
router.use(auditAdminActions);

// Auth (no middleware)
router.post('/login', [
  body('email').trim().isEmail().withMessage('Enter a valid email address').normalizeEmail(),
  body('password').isString().notEmpty().withMessage('Password is required'),
], validate, ctrl.login);

// All routes below require admin token
router.use(authenticateAdmin);

// Helper: require superadmin access
const requireSuperAdmin = (req, res, next) => {
  if (req.admin.isSuperAdmin) {
    return next();
  }
  res.status(403).json({ success: false, message: 'Superadmin access required' });
};

// Sub-admins may only use the sections they were granted (the admin panel
// hides other menus, but the API itself must refuse them too). Superadmins
// pass everything. Keys match admin-portal SubadminsPage PERMISSIONS.
const SECTION_PERMISSIONS = [
  ['/dashboard', 'dashboard'],
  ['/users', 'users'],
  ['/astrologers', 'astrologers'],
  ['/withdrawals', 'withdrawals'],
  ['/reports', 'reports'],
  ['/transactions', 'transactions'],
  ['/wallet', 'transactions'],
  ['/community', 'community'],
  ['/notifications', 'notifications'],
  ['/hirings', 'hirings'],
  ['/agent-messages', 'hirings'],
  ['/recharge-offers', 'recharge_offers'],
  ['/moderation', 'moderation'],
  ['/coupons', 'coupons'],
  ['/scheduled-sessions', 'scheduled_sessions'],
  ['/session-prices', 'scheduled_sessions'],
  ['/poojas', 'poojas'],
  ['/pooja-bookings', 'poojas'],
  ['/pooja-support', 'poojas'],
  ['/tutorials', 'tutorials'],
  ['/onboarding', 'onboarding'],
  ['/referrals', 'coupons'],
  ['/astrologer-coupons', 'coupons'],
];
router.use((req, res, next) => {
  if (req.admin?.isSuperAdmin) return next();
  const section = SECTION_PERMISSIONS.find(([prefix]) => req.path === prefix || req.path.startsWith(prefix + '/'));
  if (!section) return next(); // superadmin-only routes are guarded separately below
  if (Array.isArray(req.admin?.permissions) && req.admin.permissions.includes(section[1])) return next();
  return res.status(403).json({ success: false, message: 'You do not have permission for this section' });
});

// Dashboard
router.get('/dashboard', ctrl.getDashboardStats);

// User Management
router.get('/users', ctrl.listUsers);
router.get('/users/:id', ctrl.getUser);
router.post('/users/:id/ban', ctrl.banUser);
router.post('/users/:id/unban', ctrl.unbanUser);

// Astrologer Management
router.get('/astrologers', ctrl.listAstrologers);
router.post('/astrologers/:id/approve', ctrl.approveAstrologer);
router.post('/astrologers/:id/reject', ctrl.rejectAstrologer);
router.put('/astrologers/:id/rates', ctrl.setAstrologerRates);
router.put('/astrologers/:id', ctrl.updateAstrologerProfile);
router.post('/astrologers/:id/toggle-online', ctrl.toggleAstrologerOnline);
router.post('/astrologers/:id/ban', ctrl.banAstrologer);
router.post('/astrologers/:id/unban', ctrl.unbanAstrologer);
router.get('/astrologers/:id/earnings', ctrl.getAstrologerEarnings);

// Reports Management
router.get('/reports', ctrl.listReports);
router.post('/reports', ctrl.createReport);
router.put('/reports/:id', ctrl.updateReport);
router.delete('/reports/:id', ctrl.deleteReport);
router.post('/reports/:id/toggle', ctrl.toggleReport);
router.get('/reports/:id/stats', ctrl.getReportStats);

// Wallet & Transactions
router.get('/transactions', ctrl.listTransactions);
router.post('/wallet/credit', [
  body('user_id').isUUID().withMessage('Valid user_id required'),
  body('amount').isFloat({ gt: 0, max: 1000000 }).withMessage('Amount must be a positive number').toFloat(),
], validate, ctrl.manualCredit);
router.post('/wallet/debit', [
  body('user_id').isUUID().withMessage('Valid user_id required'),
  body('amount').isFloat({ gt: 0, max: 1000000 }).withMessage('Amount must be a positive number').toFloat(),
], validate, ctrl.manualDebit);
router.post('/transactions/:id/refund', ctrl.refundTransaction);

// Withdrawal Requests
router.get('/withdrawals', ctrl.listWithdrawals);
router.post('/withdrawals/:id/approve', ctrl.approveWithdrawal);
router.post('/withdrawals/:id/reject', ctrl.rejectWithdrawal);

// Community Moderation
router.get('/community', ctrl.listCommunityPosts);
router.post('/community/:id/approve', ctrl.approvePost);
router.post('/community/:id/reject', ctrl.rejectPost);
router.delete('/community/:id', ctrl.deletePostAdmin);

// Push Notifications
router.post('/notifications/broadcast', [
  body('title').trim().notEmpty().withMessage('Title is required'),
  body('body').trim().notEmpty().withMessage('Message is required'),
], validate, ctrl.sendBroadcastNotification);
router.post('/notifications/segment', [
  body('title').trim().notEmpty().withMessage('Title is required'),
  body('body').trim().notEmpty().withMessage('Message is required'),
], validate, ctrl.sendSegmentedNotification);

const hiringCtrl = require('../controllers/hiringController');
router.get('/hirings', hiringCtrl.listApplications);
router.patch('/hirings/:id', hiringCtrl.updateStatus);
router.put('/hirings/:id/profile', hiringCtrl.updateProfile);
router.post('/hirings/:id/activate-as-astrologer', hiringCtrl.activateAsAstrologer);
router.post('/hirings/:id/resend-email', hiringCtrl.resendWelcomeEmail);
router.post('/hirings/:id/reset-password', hiringCtrl.resetPassword);

// Agent "Write to Us" messages (Hirings permission)
const agentMessages = require('../controllers/agentMessageController');
router.get('/agent-messages', agentMessages.adminList);
router.patch('/agent-messages/:id', agentMessages.adminUpdate);

// Recharge Offers Management
const walletCtrl = require('../controllers/walletController');
router.get('/recharge-offers', walletCtrl.adminListOffers);
router.post('/recharge-offers', walletCtrl.adminCreateOffer);
router.put('/recharge-offers/:id', walletCtrl.adminUpdateOffer);
router.delete('/recharge-offers/:id', walletCtrl.adminDeleteOffer);

// Coupons
const coupons = require('../controllers/couponController');
router.get('/coupons', coupons.adminList);
router.post('/coupons', coupons.adminCreate);
router.put('/coupons/:id', coupons.adminUpdate);
router.delete('/coupons/:id', coupons.adminDelete);
router.get('/coupons/:id/redemptions', coupons.adminRedemptions);

// Advance (scheduled) sessions + their prices
const sched = require('../controllers/scheduledSessionController');
router.get('/scheduled-sessions', sched.adminList);
router.get('/scheduled-sessions/:id', sched.adminGet);
router.post('/scheduled-sessions/:id/assign', sched.adminAssign);
router.post('/scheduled-sessions/:id/cancel', sched.adminCancel);
router.post('/scheduled-sessions/:id/complete', sched.adminComplete);
router.get('/session-prices', sched.adminListPrices);
router.post('/session-prices', sched.adminCreatePrice);
router.put('/session-prices/:id', sched.adminUpdatePrice);
router.delete('/session-prices/:id', sched.adminDeletePrice);

// Pooja catalog + bookings
const pooja = require('../controllers/poojaController');
{
  // Pooja pictures (images only; SVG excluded — it can carry script)
  const path = require('path');
  const fs = require('fs');
  const multer = require('multer');
  const { v4: uuidv4 } = require('uuid');
  const dir = path.join(__dirname, '../../uploads/pooja');
  if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
  const EXT = { 'image/jpeg': '.jpg', 'image/png': '.png', 'image/webp': '.webp' };
  const up = multer({
    storage: multer.diskStorage({ destination: (_, __, cb) => cb(null, dir), filename: (_, f, cb) => cb(null, `${uuidv4()}${EXT[f.mimetype]}`) }),
    limits: { fileSize: 5 * 1024 * 1024 },
    fileFilter: (_, f, cb) => (EXT[f.mimetype] ? cb(null, true) : cb(new Error('Only JPG, PNG or WebP images'))),
  });
  router.post('/poojas/upload-image', (req, res, next) => up.single('image')(req, res, (err) => (err ? res.status(400).json({ success: false, message: err.message }) : next())), (req, res) => {
    if (!req.file) return res.status(400).json({ success: false, message: 'No image received' });
    const base = process.env.APP_URL || 'https://api.grahvarta.com';
    res.json({ success: true, data: { url: `${base}/uploads/pooja/${req.file.filename}` } });
  });
}
router.get('/poojas', pooja.adminList);
router.post('/poojas', pooja.adminCreate);
router.put('/poojas/:id', pooja.adminUpdate);
router.delete('/poojas/:id', pooja.adminDelete);
router.get('/pooja-bookings', pooja.adminListBookings);
const features = require('../controllers/featuresController');
router.get('/pooja-bookings/:id/care', features.adminPoojaCare);
router.patch('/pooja-support/:id', features.adminReplyPoojaSupport);
router.get('/tutorials', features.adminListTutorials);
router.post('/tutorials', features.adminCreateTutorial);
router.put('/tutorials/:id', features.adminUpdateTutorial);
router.delete('/tutorials/:id', features.adminDeleteTutorial);
router.get('/onboarding', features.adminListOnboarding);
router.post('/onboarding', features.adminCreateOnboarding);
router.put('/onboarding/:id', features.adminUpdateOnboarding);
router.delete('/onboarding/:id', features.adminDeleteOnboarding);
router.get('/referrals', features.adminGetReferral);
router.put('/referrals', features.adminUpdateReferral);
router.get('/astrologer-coupons', features.adminGetAstrologerCoupons);
router.put('/astrologer-coupons', features.adminUpdateAstrologerCoupons);
router.patch('/pooja-bookings/:id', pooja.adminUpdateBooking);

// Rule violators: astrologers / users who tried to share contact details
router.get('/moderation/violators', moderation.listViolators);
router.get('/moderation/:userId', moderation.getSubjectHistory);
router.post('/moderation/:userId/warn', moderation.warn);
router.post('/moderation/:userId/hold', moderation.hold);
router.post('/moderation/:userId/release', moderation.release);
router.post('/moderation/:userId/lock', moderation.lock);
router.post('/moderation/:userId/unlock', moderation.unlock);

// Audit log (superadmin only)
router.get('/audit-logs', requireSuperAdmin, ctrl.listAuditLogs);
router.get('/audit-logs/filters', requireSuperAdmin, ctrl.getAuditLogFilters);

// Sub-admin Management (superadmin only)
router.get('/sub-admins', requireSuperAdmin, ctrl.listSubAdmins);
router.post('/sub-admins', requireSuperAdmin, [
  body('name').trim().notEmpty().withMessage('Name is required'),
  body('email').trim().isEmail().withMessage('Enter a valid email address'),
  body('password').isLength({ min: 6 }).withMessage('Password must be at least 6 characters'),
], validate, ctrl.createSubAdmin);
router.put('/sub-admins/:id', requireSuperAdmin, ctrl.updateSubAdmin);
router.delete('/sub-admins/:id', requireSuperAdmin, ctrl.deleteSubAdmin);

module.exports = router;
