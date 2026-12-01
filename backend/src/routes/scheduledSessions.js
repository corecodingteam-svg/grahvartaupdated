const router = require('express').Router();
const ctrl = require('../controllers/scheduledSessionController');
const { authenticate } = require('../middleware/auth');

router.get('/prices', ctrl.listPrices);
router.post('/quote', authenticate, ctrl.quote);
router.post('/', authenticate, ctrl.create);
router.get('/mine', authenticate, ctrl.listMine);
// Astrologer side (before /:id)
router.get('/astrologer/open', authenticate, ctrl.listOpenForAstrologer);
router.get('/astrologer/mine', authenticate, ctrl.listMineForAstrologer);
router.get('/:id', authenticate, ctrl.getOne);
router.post('/:id/cancel', authenticate, ctrl.cancelByUser);
router.post('/:id/apply', authenticate, ctrl.apply);
router.post('/:id/withdraw', authenticate, ctrl.withdraw);

module.exports = router;
