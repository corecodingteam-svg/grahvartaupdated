const router = require('express').Router();
const path = require('path');
const fs = require('fs');
const multer = require('multer');
const IMAGE_EXT = /^\.(jpe?g|png|gif|webp|heic|heif)$/i;
const safeImageExt = (file) => {
  const ext = path.extname(file.originalname || '').toLowerCase();
  if (IMAGE_EXT.test(ext)) return ext;
  const fromMime = { 'image/jpeg': '.jpg', 'image/png': '.png', 'image/gif': '.gif', 'image/webp': '.webp', 'image/heic': '.heic', 'image/heif': '.heif' }[file.mimetype];
  return fromMime || '.jpg';
};
// Images only (SVG excluded — it can carry script). Some Android pickers send
// application/octet-stream, which is accepted only with an image extension.
const isAllowedImage = (file) =>
  (/^image\/(jpeg|png|gif|webp|heic|heif)$/.test(file.mimetype)) ||
  (file.mimetype === 'application/octet-stream' && IMAGE_EXT.test(path.extname(file.originalname || '')));
const { v4: uuidv4 } = require('uuid');
const db = require('../config/database');
const { authenticate } = require('../middleware/auth');
const { recordEnd } = require('../utils/consultationEnd');

const uploadDir = path.join(__dirname, '../../uploads/chat');
if (!fs.existsSync(uploadDir)) fs.mkdirSync(uploadDir, { recursive: true });

const chatUpload = multer({
  storage: multer.diskStorage({
    destination: (_, __, cb) => cb(null, uploadDir),
    filename: (_, file, cb) => cb(null, `${uuidv4()}${safeImageExt(file)}`),
  }),
  limits: { fileSize: 10 * 1024 * 1024 },
  fileFilter: (_, file, cb) => {
    if (isAllowedImage(file)) cb(null, true);
    else cb(new Error('Only images are allowed'));
  },
});

router.post('/upload-image', authenticate, (req, res, next) => {
  chatUpload.single('image')(req, res, (err) => {
    if (err) return res.status(400).json({ success: false, message: err.message });
    next();
  });
}, (req, res) => {
  if (!req.file) return res.status(400).json({ success: false, message: 'No image received' });
  const baseUrl = process.env.APP_URL || 'https://api.grahvarta.com';
  res.json({ success: true, data: { url: `${baseUrl}/uploads/chat/${req.file.filename}` } });
});

// Encrypted chat images: the client encrypts the picture before upload, so the
// server only ever stores opaque bytes (.bin, always served as a download).
const encUpload = multer({
  storage: multer.diskStorage({
    destination: (_, __, cb) => cb(null, uploadDir),
    filename: (_, __, cb) => cb(null, `${uuidv4()}.bin`),
  }),
  limits: { fileSize: 12 * 1024 * 1024 },
});
router.post('/upload-encrypted', authenticate, (req, res, next) => {
  encUpload.single('file')(req, res, (err) => {
    if (err) return res.status(400).json({ success: false, message: err.message });
    next();
  });
}, (req, res) => {
  if (!req.file) return res.status(400).json({ success: false, message: 'No file received' });
  const baseUrl = process.env.APP_URL || 'https://api.grahvarta.com';
  res.json({ success: true, data: { url: `${baseUrl}/uploads/chat/${req.file.filename}` } });
});

// Added for the website's user portal — no user-facing "list my
// consultations" endpoint existed before (only the astrologer-side
// equivalent in astrologerController.getConsultationHistory). Read-only,
// reuses the existing consultations table, scoped to the caller's own id.
router.get('/history', authenticate, async (req, res) => {
  try {
    const page = Math.max(1, parseInt(req.query.page, 10) || 1);
    const limit = Math.min(100, Math.max(1, parseInt(req.query.limit, 10) || 20));
    const offset = (page - 1) * limit;
    // Optional ?type=chat|voice|video filter (chat-history tabs in the apps and website).
    const type = ['chat', 'voice', 'video'].includes(req.query.type) ? req.query.type : null;

    const [result, countResult] = await Promise.all([
      db.query(
        `SELECT c.*, a.display_name AS astrologer_name, a.avatar_url AS astrologer_avatar_url,
                a.avatar_url AS astrologer_avatar
         FROM consultations c
         JOIN astrologers a ON a.id = c.astrologer_id
         WHERE c.user_id = $1 AND ($4::text IS NULL OR c.type = $4)
         ORDER BY c.created_at DESC
         LIMIT $2 OFFSET $3`,
        [req.user.id, limit, offset, type]
      ),
      db.query(`SELECT COUNT(*) FROM consultations WHERE user_id = $1 AND ($2::text IS NULL OR type = $2)`, [req.user.id, type]),
    ]);

    res.json({
      success: true,
      data: result.rows,
      total: parseInt(countResult.rows[0].count, 10),
      page: parseInt(page, 10),
      limit: parseInt(limit, 10),
    });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
});

router.patch('/:id/end', authenticate, async (req, res) => {
  try {
    await recordEnd(req.params.id, 'ended', 'user');
    await db.query(
      `UPDATE consultations SET status = 'completed', ended_at = NOW() WHERE id = $1 AND user_id = $2 AND status != 'completed'`,
      [req.params.id, req.user.id]
    );
    await db.query(
      `UPDATE consultation_queue SET status = 'cancelled' WHERE consultation_id = $1`,
      [req.params.id]
    );
    res.json({ success: true });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
});

module.exports = router;
