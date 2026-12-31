<?php
require __DIR__ . '/includes/helpers.php';

$_SESSION = [];
session_destroy();                     // the old session (and its login) is gone

session_id(session_create_id());       // brand-new session id, sent to the browser as a new cookie
session_start();
$_SESSION['flash'] = 'You have been logged out.';
go('index.php');
