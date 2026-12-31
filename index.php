<?php
require __DIR__ . '/includes/auth.php';   // session, helpers, database login
require __DIR__ . '/includes/data.php';   // only used for the decorative cards on the left
require __DIR__ . '/includes/cards.php';

if (!empty($_SESSION['role']) && !empty($_SESSION['user_id'])) {
    go(home_for($_SESSION['role']));
}

$showDemo   = (getenv('HIRESWIPE_SHOW_DEMO') ?: '1') === '1';   // set HIRESWIPE_SHOW_DEMO=0 to hide
$error      = '';
$identifier = '';

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $identifier = trim($_POST['identifier'] ?? '');
    $password   = $_POST['password'] ?? '';
    $locked     = login_locked_minutes();

    if (!csrf_ok($_POST['csrf'] ?? '')) {
        $error = 'Your session expired. Try again.';
    } elseif ($locked > 0) {
        $error = 'Too many wrong attempts. Try again in ' . $locked . ($locked === 1 ? ' minute.' : ' minutes.');
    } elseif ($identifier === '' || $password === '') {
        $error = 'Enter your email or phone number and your password.';
    } elseif (strlen($identifier) > 190 || strlen($password) > 200) {
        $error = 'Email, phone number or password is incorrect.';
    } else {
        $role = login($identifier, $password);
        if ($role !== null) {
            login_reset_fails();
            go(home_for($role));
        }
        login_failed();
        $error = 'Email, phone number or password is incorrect.';
    }
}

$title = 'Log in';
include __DIR__ . '/includes/head.php';
?>
<div class="auth">
    <aside class="auth-art">
        <?php include __DIR__ . '/includes/brand.php'; ?>
        <?php render_deck(); ?>
        <p class="art-line">Find the right people. Or the right company.</p>
    </aside>

    <main class="auth-main">
        <div class="auth-panel">
            <h1>Log in</h1>

            <?php if ($error): ?>
                <p class="banner banner-error" role="alert"><?= e($error) ?></p>
            <?php elseif (($msg = flash()) !== ''): ?>
                <p class="banner banner-ok" role="status"><?= e($msg) ?></p>
            <?php endif; ?>

            <form method="post" class="stack" autocomplete="on">
                <?= csrf_field() ?>
                <div class="field">
                    <label for="identifier">Email or phone number</label>
                    <input type="text" id="identifier" name="identifier" value="<?= e($identifier) ?>" maxlength="190" autocomplete="username" autofocus required>
                </div>
                <div class="field">
                    <label for="password">Password</label>
                    <input type="password" id="password" name="password" maxlength="200" autocomplete="current-password" required>
                </div>
                <button type="submit" class="btn btn-primary">Log in</button>
            </form>

            <p class="switch">New to HireSwipe? <a href="register.php">Register</a></p>

            <?php if ($showDemo): ?>
            <div class="demo">
                <p class="demo-title">Demo logins (password for both: <strong><?= e(DEMO_PASSWORD) ?></strong>)</p>
                <p>Employee: <code>priya.mehta@example.com</code></p>
                <p>Employer: <code>hr@kirantextiles.example</code></p>
            </div>
            <?php endif; ?>
        </div>
    </main>
</div>
<?php include __DIR__ . '/includes/foot.php'; ?>
