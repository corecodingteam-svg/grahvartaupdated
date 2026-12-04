const crypto = require('crypto');
const db = require('../config/database');

const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // no 0/O/1/I

function newCode() {
  const bytes = crypto.randomBytes(6);
  return 'GV' + Array.from(bytes, b => CODE_ALPHABET[b % CODE_ALPHABET.length]).join('');
}

/** The user's invite code, created on first use. */
async function ensureReferralCode(userId) {
  const cur = await db.query('SELECT referral_code FROM users WHERE id = $1', [userId]);
  if (cur.rows[0]?.referral_code) return cur.rows[0].referral_code;
  for (let i = 0; i < 6; i++) {
    const code = newCode();
    try {
      const r = await db.query(
        'UPDATE users SET referral_code = $2 WHERE id = $1 AND referral_code IS NULL RETURNING referral_code',
        [userId, code]
      );
      if (r.rows.length) return r.rows[0].referral_code;
      const again = await db.query('SELECT referral_code FROM users WHERE id = $1', [userId]);
      if (again.rows[0]?.referral_code) return again.rows[0].referral_code;
    } catch (e) {
      if (e.code !== '23505') throw e; // code collision: try another
    }
  }
  throw new Error('Could not create a referral code');
}

module.exports = { ensureReferralCode };
