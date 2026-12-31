<?php
require __DIR__ . '/includes/registration.php';

if (!empty($_SESSION['role']) && !empty($_SESSION['user_id'])) {
    go(home_for($_SESSION['role']));
}

$pending = reg_pending();
if (!$pending) {
    go('register.php');
}

$showDemo = (getenv('HIRESWIPE_SHOW_DEMO') ?: '1') === '1';   // set HIRESWIPE_SHOW_DEMO=0 to hide the demo code
$error    = '';
$notice   = '';
$phone    = $pending['phone'];
$masked   = '+91 ' . str_repeat('•', 6) . substr($phone, -4);

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $action = $_POST['action'] ?? '';

    if (!csrf_ok($_POST['csrf'] ?? '')) {
        $error = 'Your session expired. Try again.';
    } elseif ($action === 'cancel') {
        reg_discard_pending();
        go('register.php');
    } elseif ($action === 'resend') {
        if (($_SESSION['pending_registration']['resends'] ?? 0) >= MAX_OTP_RESENDS) {
            $error = 'Too many codes requested. Start again in a few minutes.';
        } else {
            $_SESSION['pending_registration']['resends']++;
            issue_otp($phone, 'phone', 'register');
            $notice = 'A new code was sent.';
        }
    } elseif ($action === 'verify') {
        $code = preg_replace('/\D+/', '', $_POST['code'] ?? '');
        if (!preg_match('/^[0-9]{6}$/', $code)) {
            $error = 'Enter the 6-digit code.';
        } elseif (!verify_otp($phone, 'register', $code)) {
            $error = 'That code is not right or has expired.';
        } else {
            [$ok, $result] = reg_complete();
            if ($ok) {
                $role = $pending['role'];
                begin_session(db_one('SELECT * FROM users WHERE id = ?', [$result]));
                $_SESSION['flash'] = $role === 'employer'
                    ? 'Your company is registered. Here are the employees on HireSwipe.'
                    : 'Your profile is created. Here are the companies that sent you requests.';
                go(home_for($role));
            }
            $error = $result;
            if (!reg_pending()) {
                $_SESSION['flash'] = $error;
                go('register.php');
            }
        }
    }
}

$title = 'Verify your number';
include __DIR__ . '/includes/head.php';
?>
<header class="topbar">
    <div class="topbar-inner">
        <?php include __DIR__ . '/includes/brand.php'; ?>
    </div>
</header>

<main class="page">
    <h1>Verify your number</h1>
    <p class="lead">We sent a 6-digit code to <?= e($masked) ?>. It is valid for 10 minutes.</p>

    <?php if ($error): ?>
        <p class="banner banner-error" role="alert"><?= e($error) ?></p>
    <?php elseif ($notice): ?>
        <p class="banner banner-ok" role="status"><?= e($notice) ?></p>
    <?php endif; ?>

    <?php if ($showDemo): ?>
        <p class="hint">Demo mode: no real SMS is sent. Use the code <strong><?= e(DUMMY_OTP) ?></strong>.</p>
    <?php endif; ?>

    <form method="post" class="form-card">
        <?= csrf_field() ?>
        <input type="hidden" name="action" value="verify">
        <div class="field field-wide">
            <label for="code">Verification code</label>
            <input type="text" id="code" name="code" inputmode="numeric" pattern="[0-9]{6}" maxlength="6" autocomplete="one-time-code" autofocus required style="letter-spacing:.4em;font-size:1.4rem;max-width:12rem">
        </div>
        <div class="actions field-wide">
            <button type="submit" class="btn btn-primary">Verify and create account</button>
        </div>
    </form>

    <form method="post" class="actions" style="margin-top:16px">
        <?= csrf_field() ?>
        <button type="submit" name="action" value="resend" class="btn btn-ghost">Send a new code</button>
        <button type="submit" name="action" value="cancel" class="btn btn-ghost">Change my details</button>
    </form>
</main>
<?php include __DIR__ . '/includes/foot.php'; ?>
