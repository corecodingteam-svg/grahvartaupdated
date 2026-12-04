const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const db = require('../config/database');
const { uploadUrl } = require('../utils/publicUrl');

const ZODIAC_SIGNS = [
  { name: 'Capricorn', start: [12, 22], end: [1, 19] },
  { name: 'Aquarius', start: [1, 20], end: [2, 18] },
  { name: 'Pisces', start: [2, 19], end: [3, 20] },
  { name: 'Aries', start: [3, 21], end: [4, 19] },
  { name: 'Taurus', start: [4, 20], end: [5, 20] },
  { name: 'Gemini', start: [5, 21], end: [6, 20] },
  { name: 'Cancer', start: [6, 21], end: [7, 22] },
  { name: 'Leo', start: [7, 23], end: [8, 22] },
  { name: 'Virgo', start: [8, 23], end: [9, 22] },
  { name: 'Libra', start: [9, 23], end: [10, 22] },
  { name: 'Scorpio', start: [10, 23], end: [11, 21] },
  { name: 'Sagittarius', start: [11, 22], end: [12, 21] },
];

function getSunSign(dob) {
  const date = new Date(dob);
  const month = date.getMonth() + 1;
  const day = date.getDate();

  for (const sign of ZODIAC_SIGNS) {
    const [sm, sd] = sign.start;
    const [em, ed] = sign.end;
    if (sm <= em) {
      if ((month === sm && day >= sd) || (month === em && day <= ed) || (month > sm && month < em)) return sign.name;
    } else {
      if ((month === sm && day >= sd) || (month === em && day <= ed) || month > sm || month < em) return sign.name;
    }
  }
  return 'Capricorn';
}

function generateToken(userId) {
  return jwt.sign({ userId }, process.env.JWT_SECRET, { expiresIn: process.env.JWT_EXPIRES_IN || '30d' });
}

exports.register = async (req, res) => {
  try {
    const { email, password, name, date_of_birth, time_of_birth, birth_place } = req.body;

    const existing = await db.query('SELECT id FROM users WHERE email = $1', [email]);
    if (existing.rows.length > 0) {
      return res.status(409).json({ success: false, message: 'Email already registered' });
    }

    // Optional invite code from a friend (refer & earn); a wrong code is rejected so it can be fixed.
    const referralCode = typeof req.body.referral_code === 'string' ? req.body.referral_code.trim().toUpperCase() : '';
    if (referralCode) {
      const ref = await db.query('SELECT 1 FROM users WHERE UPPER(referral_code) = $1', [referralCode]);
      if (!ref.rows.length) return res.status(400).json({ success: false, message: 'This invite code is not valid', field: 'referral_code' });
    }

    const passwordHash = await bcrypt.hash(password, 12);
    const sunSign = date_of_birth ? getSunSign(date_of_birth) : null;

    const result = await db.query(
      `INSERT INTO users (email, password_hash, name, date_of_birth, time_of_birth, birth_place, sun_sign)
       VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING id, email, name, sun_sign, subscription_plan, created_at`,
      [email, passwordHash, name, date_of_birth || null, time_of_birth || null, birth_place || null, sunSign]
    );

    const user = result.rows[0];
    const token = generateToken(user.id);
    if (referralCode) await require('./featuresController').applyReferralCode(user.id, referralCode).catch(e => console.warn('referral link failed:', e.message));

    // Testing: credit the new user's wallet (see walletController.grantTestCredit)
    await require('./walletController').grantTestCredit(user.id);

    res.status(201).json({ success: true, data: { user, token } });
  } catch (err) {
    console.error('Register error:', err);
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.login = async (req, res) => {
  try {
    const { email, password, login_as = 'user' } = req.body;

    const result = await db.query('SELECT * FROM users WHERE email = $1', [email]);
    if (result.rows.length === 0) {
      return res.status(401).json({ success: false, message: 'Invalid credentials' });
    }

    const user = result.rows[0];
    const isMatch = await bcrypt.compare(password, user.password_hash);
    if (!isMatch) {
      return res.status(401).json({ success: false, message: 'Invalid credentials' });
    }

    if (user.is_banned) {
      return res.status(403).json({
        success: false,
        message: 'Your account has been locked. Please contact support@grahvarta.com for assistance.',
        code: 'ACCOUNT_LOCKED',
      });
    }

    // Role-based access control
    if (login_as === 'admin') {
      if (user.role !== 'admin') {
        return res.status(403).json({ success: false, message: 'Access denied. Admin credentials required.' });
      }
    } else if (login_as === 'astrologer') {
      const astroCheck = await db.query('SELECT id, is_banned FROM astrologers WHERE user_id = $1', [user.id]);
      if (!astroCheck.rows.length) {
        return res.status(403).json({ success: false, message: 'No astrologer account found for this email.' });
      }
      if (astroCheck.rows[0].is_banned) {
        return res.status(403).json({
          success: false,
          message: 'Your account has been banned by admin. Please contact support@grahvarta.com for assistance.',
          code: 'ACCOUNT_BANNED',
        });
      }
    } else {
      // login_as === 'user'
      if (user.role === 'admin') {
        return res.status(403).json({ success: false, message: 'Admin accounts must use the admin portal.' });
      }
      if (user.role === 'astrologer') {
        return res.status(403).json({ success: false, message: 'Astrologer accounts must use the astrologer portal.' });
      }
    }

    const token = generateToken(user.id);
    delete user.password_hash;

    res.json({ success: true, data: { user, token } });
  } catch (err) {
    console.error('Login error:', err);
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.getProfile = async (req, res) => {
  try {
    const result = await db.query(
      `SELECT id, email, name, avatar_url, date_of_birth, time_of_birth, birth_place,
              sun_sign, moon_sign, rising_sign, subscription_plan, created_at, must_change_password
       FROM users WHERE id = $1`,
      [req.user.id]
    );
    res.json({ success: true, data: result.rows[0] });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.updateProfile = async (req, res) => {
  try {
    const { name, date_of_birth, time_of_birth, birth_place, avatar_url } = req.body;
    if (name !== undefined && (typeof name !== 'string' || name.trim().length < 2 || name.trim().length > 100)) {
      return res.status(400).json({ success: false, message: 'Name must be 2–100 characters' });
    }
    const { bio } = req.body;
    if (bio !== undefined && (typeof bio !== 'string' || bio.length > 2000)) {
      return res.status(400).json({ success: false, message: 'Bio must be text up to 2000 characters' });
    }

    // Only change the fields the client actually sent (a partial update such as
    // the astrologer app's {bio} used to null out everything else and fail).
    const sets = [];
    const params = [];
    const set = (col, val) => { params.push(val); sets.push(`${col}=$${params.length}`); };
    if (name !== undefined) set('name', name.trim());
    if (date_of_birth !== undefined) { set('date_of_birth', date_of_birth || null); set('sun_sign', date_of_birth ? getSunSign(date_of_birth) : null); }
    if (time_of_birth !== undefined) set('time_of_birth', time_of_birth || null);
    if (birth_place !== undefined) set('birth_place', birth_place || null);
    if (avatar_url) set('avatar_url', avatar_url);
    if (sets.length) {
      params.push(req.user.id);
      await db.query(`UPDATE users SET ${sets.join(', ')}, updated_at=NOW() WHERE id=$${params.length}`, params);
    }
    // The astrologer app edits its public bio through this same endpoint
    if (bio !== undefined) {
      await db.query('UPDATE astrologers SET bio=$1 WHERE user_id=$2', [bio.trim(), req.user.id]);
    }
    const result = await db.query(
      'SELECT id, email, name, avatar_url, date_of_birth, time_of_birth, birth_place, sun_sign, subscription_plan FROM users WHERE id=$1',
      [req.user.id]
    );

    res.json({ success: true, data: result.rows[0] });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.uploadAvatar = async (req, res) => {
  try {
    if (!req.file) return res.status(400).json({ success: false, message: 'No file uploaded' });

    const avatarUrl = uploadUrl('avatars', req.file.filename);

    await db.query('UPDATE users SET avatar_url=$1, updated_at=NOW() WHERE id=$2', [avatarUrl, req.user.id]);
    // Keep astrologers table in sync so a.* returns the correct avatar
    await db.query('UPDATE astrologers SET avatar_url=$1 WHERE user_id=$2', [avatarUrl, req.user.id]);

    res.json({ success: true, avatar_url: avatarUrl });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

exports.changePassword = async (req, res) => {
  try {
    const { current_password, new_password } = req.body;
    if (!current_password || !new_password) {
      return res.status(400).json({ success: false, message: 'Both current and new password are required' });
    }
    if (new_password.length < 6) {
      return res.status(400).json({ success: false, message: 'New password must be at least 6 characters' });
    }
    if (new_password === current_password) {
      return res.status(400).json({ success: false, message: 'New password must be different from the current one' });
    }

    const result = await db.query('SELECT password_hash FROM users WHERE id = $1', [req.user.id]);
    const isMatch = await bcrypt.compare(current_password, result.rows[0].password_hash);
    if (!isMatch) {
      return res.status(401).json({ success: false, message: 'Current password is incorrect' });
    }

    const newHash = await bcrypt.hash(new_password, 10);
    await db.query(
      'UPDATE users SET password_hash = $1, must_change_password = FALSE WHERE id = $2',
      [newHash, req.user.id]
    );

    res.json({ success: true, message: 'Password changed successfully' });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

// ── Forgot password (email code) ─────────────────────────────────────────────
const crypto = require('crypto');
const RESET_TTL_MIN = 15;
const RESET_MAX_ATTEMPTS = 5;
const hashResetCode = (userId, code) => crypto.createHash('sha256').update(`${userId}:${code}`).digest('hex');

/** POST /api/auth/forgot-password {email} — always the same answer, so it cannot be used to
 * find out which emails have accounts. Sends a 6-digit code to a real account (at most once a minute). */
exports.forgotPassword = async (req, res) => {
  const generic = { success: true, message: 'If an account exists for this email, we have sent a 6-digit code to it.' };
  try {
    const r = await db.query('SELECT id, name, email FROM users WHERE email = $1', [req.body.email]);
    const u = r.rows[0];
    if (!u) return res.json(generic);
    const recent = await db.query(`SELECT 1 FROM password_resets WHERE user_id = $1 AND created_at > NOW() - INTERVAL '60 seconds' LIMIT 1`, [u.id]);
    if (recent.rows.length) return res.json(generic);
    const code = String(crypto.randomInt(0, 1000000)).padStart(6, '0');
    await db.query('UPDATE password_resets SET used_at = NOW() WHERE user_id = $1 AND used_at IS NULL', [u.id]); // older codes stop working
    await db.query(`INSERT INTO password_resets (user_id, code_hash, expires_at) VALUES ($1, $2, NOW() + make_interval(mins => $3))`, [u.id, hashResetCode(u.id, code), RESET_TTL_MIN]);
    try {
      await require('../utils/mailer').sendPasswordResetCode({ to: u.email, name: u.name, code });
    } catch (mailErr) {
      console.error('[forgot-password] email failed:', mailErr.message);
      return res.status(502).json({ success: false, message: 'We could not send the email right now. Please try again in a few minutes.' });
    }
    res.json(generic);
  } catch (err) {
    console.error('forgotPassword:', err);
    res.status(500).json({ success: false, message: 'Server error' });
  }
};

/** POST /api/auth/reset-password {email, code, new_password} */
exports.resetPassword = async (req, res) => {
  const bad = (message) => res.status(400).json({ success: false, message });
  try {
    const { email, code, new_password: pw } = req.body;
    if (typeof pw !== 'string' || pw.length < 6) return bad('Password must be at least 6 characters');
    const u = (await db.query('SELECT id FROM users WHERE email = $1', [email])).rows[0];
    if (!u) return bad('That code is not valid. Request a new one.');
    const r = await db.query(
      `SELECT id, code_hash, attempts FROM password_resets
       WHERE user_id = $1 AND used_at IS NULL AND expires_at > NOW() ORDER BY created_at DESC LIMIT 1`,
      [u.id]
    );
    const row = r.rows[0];
    if (!row || row.attempts >= RESET_MAX_ATTEMPTS) return bad('This code has expired or was tried too many times. Request a new one.');
    const ok = /^\d{6}$/.test(String(code || '')) && crypto.timingSafeEqual(Buffer.from(row.code_hash), Buffer.from(hashResetCode(u.id, String(code))));
    if (!ok) {
      await db.query('UPDATE password_resets SET attempts = attempts + 1 WHERE id = $1', [row.id]);
      const left = RESET_MAX_ATTEMPTS - row.attempts - 1;
      return bad(left > 0 ? `That code is not right. ${left} ${left === 1 ? 'try' : 'tries'} left.` : 'That code is not right. Request a new one.');
    }
    const hash = await bcrypt.hash(pw, 10);
    await db.query('UPDATE users SET password_hash = $1, updated_at = NOW() WHERE id = $2', [hash, u.id]);
    await db.query('UPDATE password_resets SET used_at = NOW() WHERE id = $1', [row.id]);
    res.json({ success: true, message: 'Your password has been changed. Sign in with your new password.' });
  } catch (err) {
    console.error('resetPassword:', err);
    res.status(500).json({ success: false, message: 'Server error' });
  }
};
