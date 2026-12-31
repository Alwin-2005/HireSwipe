<?php
/*
 * Accounts stored in the database: sign in, register, session user.
 * Requires includes/helpers.php (for the session and go()) and includes/db.php.
 */
require_once __DIR__ . '/helpers.php';
require_once __DIR__ . '/db.php';

/** Looks an account up by email or by a 10-digit phone number. */
function find_user_by_identifier($identifier)
{
    $needle = strtolower(trim($identifier));
    $digits = substr(preg_replace('/\D+/', '', $needle), -10);
    if (strpos($needle, '@') !== false) {
        return db_one('SELECT * FROM users WHERE email = ? AND is_active = 1', [$needle]);
    }
    if (strlen($digits) === 10) {
        return db_one('SELECT * FROM users WHERE phone = ? AND is_active = 1', [$digits]);
    }
    return null;
}

/**
 * Loads the role profile merged with the account row. Besides the database columns it adds the
 * keys the prototype pages already read (image, logo, experience, salary, industry, size), so
 * profile.php and the cards keep working while the other pages are moved to the database.
 */
function load_profile(array $user)
{
    unset($user['password_hash']);
    $id = (int) $user['id'];
    if ($user['role'] === 'employer') {
        $p = db_one('SELECT p.*, i.name AS industry FROM employer_profiles p JOIN industries i ON i.id = p.industry_id WHERE p.user_id = ?', [$id]);
        if ($p) {
            $p['logo'] = $p['logo_path'] ?: logo_uri($id);
            $p['size'] = $p['company_size'];
        }
    } else {
        $p = db_one('SELECT p.*, i.name AS industry FROM employee_profiles p JOIN industries i ON i.id = p.industry_id WHERE p.user_id = ?', [$id]);
        if ($p) {
            $p['name']       = $p['full_name'];
            $p['image']      = $p['image_path'] ?: avatar_uri($p['full_name'], $id);
            $p['experience'] = $p['experience_years'];
            $p['salary']     = $p['expected_salary'];
        }
    }
    return array_merge($p ?: [], $user, ['id' => $id]);
}

/** Starts the logged-in session for an account row from the users table. */
function begin_session(array $user)
{
    db_exec('UPDATE users SET last_login_at = NOW() WHERE id = ?', [$user['id']]);
    if (!headers_sent()) {
        session_regenerate_id(true);
    }
    $_SESSION['user_id'] = (int) $user['id'];
    $_SESSION['role']    = $user['role'];
    $_SESSION['user']    = load_profile($user);
}

/** Checks the password and starts the session. Returns the role on success, or null. */
function login($identifier, $password)
{
    $user = find_user_by_identifier($identifier);
    if (!$user || !password_verify($password, $user['password_hash'])) {
        return null;
    }
    if (password_needs_rehash($user['password_hash'], PASSWORD_DEFAULT)) {
        db_exec('UPDATE users SET password_hash = ? WHERE id = ?', [password_hash($password, PASSWORD_DEFAULT), $user['id']]);
    }
    begin_session($user);
    return $user['role'];
}

function current_user_id()
{
    return isset($_SESSION['user_id']) ? (int) $_SESSION['user_id'] : 0;
}

/** Creates the account row. Returns the new user id, or throws PDOException on a duplicate email or phone. */
function create_user($email, $phone, $password, $role)
{
    return db_insert(
        'INSERT INTO users (email, phone, password_hash, role) VALUES (?, ?, ?, ?)',
        [strtolower(trim($email)), preg_replace('/\D+/', '', $phone), password_hash($password, PASSWORD_DEFAULT), $role]
    );
}

function email_taken($email)
{
    return (bool) db_value('SELECT 1 FROM users WHERE email = ?', [strtolower(trim($email))]);
}

function phone_taken($phone)
{
    return (bool) db_value('SELECT 1 FROM users WHERE phone = ?', [preg_replace('/\D+/', '', $phone)]);
}

/* ---------- dummy OTP (replace the code check with real SMS or email later) ---------- */

const DUMMY_OTP = '123456';

/** Stores a dummy code for the email or phone and returns it. */
function issue_otp($identifier, $channel, $purpose, $userId = null)
{
    db_exec('UPDATE otp_codes SET consumed_at = NOW() WHERE identifier = ? AND purpose = ? AND consumed_at IS NULL', [$identifier, $purpose]);
    db_insert(
        'INSERT INTO otp_codes (user_id, identifier, channel, purpose, code, expires_at) VALUES (?, ?, ?, ?, ?, DATE_ADD(NOW(), INTERVAL 10 MINUTE))',
        [$userId, $identifier, $channel, $purpose, DUMMY_OTP]
    );
    return DUMMY_OTP;
}

/** True if the code matches the latest unused, unexpired OTP. Counts attempts (max 5). */
function verify_otp($identifier, $purpose, $code)
{
    $row = db_one(
        'SELECT id, code, attempts FROM otp_codes WHERE identifier = ? AND purpose = ? AND consumed_at IS NULL AND expires_at > NOW() ORDER BY id DESC LIMIT 1',
        [$identifier, $purpose]
    );
    if (!$row || $row['attempts'] >= 5) {
        return false;
    }
    if (!hash_equals($row['code'], (string) $code)) {
        db_exec('UPDATE otp_codes SET attempts = attempts + 1 WHERE id = ?', [$row['id']]);
        return false;
    }
    db_exec('UPDATE otp_codes SET consumed_at = NOW() WHERE id = ?', [$row['id']]);
    return true;
}

/* ---------- login form protection ---------- */

/** Token for hidden form fields. One per session. */
function csrf_token()
{
    if (empty($_SESSION['csrf'])) {
        $_SESSION['csrf'] = bin2hex(random_bytes(32));
    }
    return $_SESSION['csrf'];
}

function csrf_field()
{
    return '<input type="hidden" name="csrf" value="' . e(csrf_token()) . '">';
}

function csrf_ok($sent)
{
    return !empty($_SESSION['csrf']) && is_string($sent) && hash_equals($_SESSION['csrf'], $sent);
}

const LOGIN_MAX_FAILS   = 5;
const LOGIN_LOCK_MINUTES = 10;

/** Minutes left on the lock after too many wrong passwords in this browser session, or 0. */
function login_locked_minutes()
{
    $until = $_SESSION['login_lock_until'] ?? 0;
    return $until > time() ? (int) ceil(($until - time()) / 60) : 0;
}

function login_failed()
{
    $_SESSION['login_fails'] = ($_SESSION['login_fails'] ?? 0) + 1;
    if ($_SESSION['login_fails'] >= LOGIN_MAX_FAILS) {
        $_SESSION['login_lock_until'] = time() + LOGIN_LOCK_MINUTES * 60;
        $_SESSION['login_fails'] = 0;
    }
}

function login_reset_fails()
{
    unset($_SESSION['login_fails'], $_SESSION['login_lock_until']);
}
