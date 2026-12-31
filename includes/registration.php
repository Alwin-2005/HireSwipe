<?php
/*
 * Registration helpers shared by register-employee.php, register-employer.php and verify.php.
 *
 * Flow: form is validated -> details wait in the session ("pending") with the image in uploads/tmp
 * -> an OTP is issued -> verify.php checks it -> reg_complete() writes the account, profile and
 * default notification settings in one transaction and moves the image into place.
 */
require_once __DIR__ . '/auth.php';

const UPLOAD_DIR          = __DIR__ . '/../uploads';
const PENDING_MINUTES     = 30;
const MAX_OTP_RESENDS     = 5;
const MAX_IMAGE_BYTES     = 2 * 1024 * 1024;

/* ---------- account fields (email, phone, password) ---------- */

/** Validates the shared account fields. Returns [email, phone, password]; fills $errors. */
function reg_validate_account(array $in, array &$errors)
{
    $email = strtolower(trim($in['email'] ?? ''));
    if (strlen($email) > 190 || !filter_var($email, FILTER_VALIDATE_EMAIL)) {
        $errors['email'] = 'Enter a valid email address.';
    } elseif (email_taken($email)) {
        $errors['email'] = 'This email is already registered. Log in instead.';
    }

    $phone = preg_replace('/\D+/', '', $in['phone'] ?? '');
    if (strlen($phone) === 12 && substr($phone, 0, 2) === '91') {
        $phone = substr($phone, 2);                      // accept +91 98240 10001
    }
    if (!preg_match('/^[6-9][0-9]{9}$/', $phone)) {
        $errors['phone'] = 'Enter a 10-digit mobile number.';
    } elseif (phone_taken($phone)) {
        $errors['phone'] = 'This phone number is already registered. Log in instead.';
    }

    $password = $in['password'] ?? '';
    if (strlen($password) < 8 || strlen($password) > 72
        || !preg_match('/[a-z]/', $password) || !preg_match('/[A-Z]/', $password) || !preg_match('/[0-9]/', $password)) {
        $errors['password'] = 'Use 8 to 72 characters with an uppercase letter, a lowercase letter and a number.';
    } elseif (!hash_equals($password, $in['password2'] ?? '')) {
        $errors['password2'] = 'The two passwords do not match.';
    }

    return [$email, $phone, $password];
}

/* ---------- image upload ---------- */

/** True when uploads/tmp, uploads/employees and uploads/employers exist and the web server can write to them. */
function reg_uploads_ready()
{
    foreach (['tmp', 'employees', 'employers'] as $d) {
        $dir = UPLOAD_DIR . '/' . $d;
        if (!is_dir($dir) && !@mkdir($dir, 0755, true)) {
            error_log("HireSwipe: upload folder missing and cannot be created: $dir");
            return false;
        }
        if (!is_writable($dir)) {
            error_log("HireSwipe: upload folder is not writable by the web server user: $dir");
            return false;
        }
    }
    return true;
}

/**
 * Saves an optional uploaded image to uploads/tmp and returns its file name.
 * Returns null when nothing was chosen (no error: the image can be added later) or when the
 * file is not acceptable (then $errors[$key] is set).
 */
function reg_save_image($key, array &$errors)
{
    $f = $_FILES[$key] ?? null;
    if (!$f || $f['error'] === UPLOAD_ERR_NO_FILE) {
        return null;
    }
    if ($f['error'] !== UPLOAD_ERR_OK || $f['size'] > MAX_IMAGE_BYTES || !is_uploaded_file($f['tmp_name'])) {
        $errors[$key] = 'The file must be an image under 2 MB.';
        return null;
    }
    $info = @getimagesize($f['tmp_name']);
    $ext  = ['image/jpeg' => 'jpg', 'image/png' => 'png', 'image/webp' => 'webp'][$info['mime'] ?? ''] ?? null;
    if (!$info || !$ext) {
        $errors[$key] = 'Use a JPG, PNG or WebP image.';
        return null;
    }
    $dir = UPLOAD_DIR . '/tmp';
    if (!is_dir($dir) || !is_writable($dir)) {
        error_log('HireSwipe: upload folder is not writable: ' . $dir);
        $errors[$key] = 'Images cannot be saved on this server right now. Leave the image empty and add it later.';
        return null;
    }
    $name = bin2hex(random_bytes(16)) . '.' . $ext;
    if (!@move_uploaded_file($f['tmp_name'], $dir . '/' . $name)) {
        error_log('HireSwipe: could not move upload to ' . $dir . '/' . $name);
        $errors[$key] = 'The image could not be saved. Leave it empty and add it later.';
        return null;
    }
    return $name;
}

/* ---------- pending registration (kept in the session until the OTP is verified) ---------- */

function reg_pending()
{
    $p = $_SESSION['pending_registration'] ?? null;
    if (!$p || $p['created'] < time() - PENDING_MINUTES * 60) {
        reg_discard_pending();
        return null;
    }
    return $p;
}

function reg_discard_pending()
{
    $p = $_SESSION['pending_registration'] ?? null;
    if ($p && !empty($p['image_tmp']) && preg_match('/^[a-f0-9]{32}\.(jpg|png|webp)$/', $p['image_tmp'])) {
        @unlink(UPLOAD_DIR . '/tmp/' . $p['image_tmp']);
    }
    unset($_SESSION['pending_registration']);
}

/** Stores the validated registration and sends the (dummy) OTP. */
function reg_start($role, $email, $phone, $password, array $profile, $imageTmp)
{
    reg_discard_pending();
    $_SESSION['pending_registration'] = [
        'role' => $role, 'email' => $email, 'phone' => $phone,
        'password_hash' => password_hash($password, PASSWORD_DEFAULT),
        'profile' => $profile, 'image_tmp' => $imageTmp,
        'created' => time(), 'resends' => 0,
    ];
    issue_otp($phone, 'phone', 'register');
}

/* ---------- final step ---------- */

/**
 * Creates the account, profile, default notification settings and a welcome message.
 * Returns [true, userId] or [false, message].
 */
function reg_complete()
{
    $p = reg_pending();
    if (!$p) {
        return [false, 'Your registration expired. Please start again.'];
    }
    $role   = $p['role'];
    $folder = $role === 'employer' ? 'employers' : 'employees';
    $final  = null;

    try {
        $tmp = (string) ($p['image_tmp'] ?? '');
        if ($tmp !== '') {
            if (!preg_match('/^[a-f0-9]{32}\.(jpg|png|webp)$/', $tmp) || !is_file(UPLOAD_DIR . '/tmp/' . $tmp)) {
                $tmp = '';                                   // image went missing: register without it
            } else {
                $dest = 'uploads/' . $folder . '/' . $tmp;
                if (@rename(UPLOAD_DIR . '/tmp/' . $tmp, __DIR__ . '/../' . $dest)) {
                    $final = $dest;
                }                                            // could not move it: register without it
            }
        }

        $userId = db_transaction(function () use ($p, $role, $final) {
            $industryId = db_value('SELECT id FROM industries WHERE name = ?', [$p['profile']['industry']]);
            if (!$industryId) {
                throw new RuntimeException('Unknown industry.');
            }
            $uid = db_insert(
                'INSERT INTO users (email, phone, password_hash, role, phone_verified) VALUES (?, ?, ?, ?, 1)',
                [$p['email'], $p['phone'], $p['password_hash'], $role]
            );
            $f = $p['profile'];
            if ($role === 'employee') {
                db_exec(
                    'INSERT INTO employee_profiles (user_id, full_name, image_path, experience_years, expected_salary, gender, dob, industry_id, job_type, location)
                     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                    [$uid, $f['full_name'], $final, $f['experience'], $f['salary'], $f['gender'], $f['dob'], $industryId, $f['job_type'], $f['location']]
                );
                $types = ['requests', 'jobs', 'interviews', 'updates'];
                $welcome = 'Welcome to HireSwipe. Swipe right on a request to move it to Interview.';
            } else {
                db_exec(
                    'INSERT INTO employer_profiles (user_id, logo_path, details, company_name, company_size, industry_id, about)
                     VALUES (?, ?, ?, ?, ?, ?, ?)',
                    [$uid, $final, $f['details'], $f['company_name'], $f['size'], $industryId, $f['about']]
                );
                $types = ['profiles', 'jobs', 'interviews', 'updates'];
                $welcome = 'Welcome to HireSwipe. Swipe right on an employee to move them to Interview.';
            }
            foreach ($types as $t) {
                db_exec('INSERT INTO notification_preferences (user_id, type) VALUES (?, ?)', [$uid, $t]);
            }
            db_exec("INSERT INTO notifications (user_id, type, message) VALUES (?, 'updates', ?)", [$uid, $welcome]);
            return $uid;
        });
    } catch (Throwable $ex) {
        if ($final) {
            @rename(__DIR__ . '/../' . $final, UPLOAD_DIR . '/tmp/' . $p['image_tmp']);   // put it back
        }
        if ($ex instanceof PDOException && (int) ($ex->errorInfo[1] ?? 0) === 1062) {
            reg_discard_pending();
            return [false, 'That email or phone number was just registered by someone else.'];
        }
        if ($ex instanceof PDOException && ($ex->errorInfo[0] ?? '') === '45000') {
            return [false, $ex->errorInfo[2] ?? 'Check your details and try again.'];
        }
        error_log('HireSwipe registration failed: ' . $ex->getMessage());
        return [false, 'Something went wrong. Please try again.'];
    }

    unset($_SESSION['pending_registration']);
    return [true, $userId];
}
