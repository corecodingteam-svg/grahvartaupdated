const router = require('express').Router();
const { authenticate } = require('../middleware/auth');
const ctrl = require('../controllers/featuresController');

// Store (shops.grahvarta.com) and tutorials: public
router.get('/store/products', ctrl.storeProducts);
router.post('/store/session', authenticate, ctrl.storeSession); // shop single sign-on
router.post('/store/astrologer-coupon/check', ctrl.storeCheckAstrologerCoupon); // shop server only (X-SSO-Secret)
router.get('/tutorials', ctrl.listTutorials);
router.get('/onboarding', ctrl.listOnboarding);

// Referrals
router.get('/referrals/me', authenticate, ctrl.myReferral);
router.post('/referrals/check', ctrl.checkReferralCode);

// Astrologer coupon codes
router.get('/astrologer-code/me', authenticate, ctrl.getMyAstrologerCode);
router.get('/astrologer-code/:astrologerId', ctrl.getAstrologerCode);

// Astrologer's own coupon code (pooja bookings + store orders)
router.get('/astrologer-coupon/me', authenticate, ctrl.myAstrologerCoupon);
router.get('/astrologer-coupon/:astrologerId', ctrl.getAstrologerCoupon);

// Pinned chat card (pooja + product + astrologer code)
router.get('/chat-card', authenticate, ctrl.getChatCard);
router.put('/chat-card', authenticate, ctrl.setChatCard);

// Astrologer messages a past client
router.get('/approach', authenticate, ctrl.listApproaches);
router.post('/approach', authenticate, ctrl.approachUser);

// Pooja booking feedback (after completion) and support (any time)
router.get('/poojas/bookings/:id/care', authenticate, ctrl.getPoojaCare);
router.post('/poojas/bookings/:id/feedback', authenticate, ctrl.submitPoojaFeedback);
router.post('/poojas/bookings/:id/support', authenticate, ctrl.createPoojaSupport);

module.exports = router;
