const router = require('express').Router();
const ctrl = require('../controllers/poojaController');
const { authenticate } = require('../middleware/auth');

router.get('/', ctrl.list);
router.get('/bookings/mine', authenticate, ctrl.myBookings);
router.get('/bookings/assigned', authenticate, ctrl.assignedToMe);
router.post('/bookings/:id/cancel', authenticate, ctrl.cancelMine);
router.post('/:id/book', authenticate, ctrl.book);
router.get('/:idOrSlug', ctrl.get);

module.exports = router;
