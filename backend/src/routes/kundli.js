const router = require('express').Router();
const ctrl = require('../controllers/kundliController');
const { authenticate } = require('../middleware/auth');

router.get('/places', authenticate, ctrl.places);
router.post('/', authenticate, ctrl.forDetails);
router.post('/matching', authenticate, ctrl.matching);
router.get('/image', authenticate, ctrl.detailsImage);
router.get('/consultation/:id', authenticate, ctrl.forConsultation);
router.get('/consultation/:id/image', authenticate, ctrl.consultationImage);
router.put('/consultation/:id/intake', authenticate, ctrl.updateConsultationIntake);
router.get('/scheduled/:id', authenticate, ctrl.forScheduled);
router.get('/scheduled/:id/image', authenticate, ctrl.scheduledImage);

module.exports = router;
