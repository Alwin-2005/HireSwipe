<?php
/*
 * Database settings for HireSwipe.
 *
 * Defaults match the local setup (database HireSwipe, user "student").
 * Put your real password in the DB_PASS environment variable, or copy this file's
 * values into config/database.local.php (it overrides everything here and should
 * never be shared or committed).
 */
$config = [
    'host'    => getenv('DB_HOST') ?: '127.0.0.1',
    'port'    => (int) (getenv('DB_PORT') ?: 3306),
    'name'    => getenv('DB_NAME') ?: 'student',
    'user'    => getenv('DB_USER') ?: 'student',
    'pass'    => getenv('DB_PASS') !== false ? getenv('DB_PASS') : 'student',
    'charset' => 'utf8mb4',
];

$local = __DIR__ . '/database.local.php';
if (is_file($local)) {
    $config = array_merge($config, require $local);
}

return $config;
