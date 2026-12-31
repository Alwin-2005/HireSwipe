<?php /* Email, phone and password fields shared by both registration forms. Expects $old and $errors. */ ?>
<h2 class="field-wide">Your account</h2>

<div class="field">
    <label for="email">Email</label>
    <input type="email" id="email" name="email" maxlength="190" autocomplete="email" value="<?= v($old, 'email') ?>" required>
    <?php err($errors, 'email'); ?>
</div>

<div class="field">
    <label for="phone">Mobile number</label>
    <input type="tel" id="phone" name="phone" inputmode="numeric" maxlength="16" autocomplete="tel" placeholder="10-digit number" value="<?= v($old, 'phone') ?>" required>
    <?php err($errors, 'phone'); ?>
</div>

<div class="field">
    <label for="password">Password</label>
    <input type="password" id="password" name="password" minlength="8" maxlength="72" autocomplete="new-password" required>
    <p class="hint">At least 8 characters with an uppercase letter, a lowercase letter and a number.</p>
    <?php err($errors, 'password'); ?>
</div>

<div class="field">
    <label for="password2">Confirm password</label>
    <input type="password" id="password2" name="password2" minlength="8" maxlength="72" autocomplete="new-password" required>
    <?php err($errors, 'password2'); ?>
</div>
