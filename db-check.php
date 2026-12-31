<?php
/* Open http://localhost:8000/db-check.php to confirm the database works. Delete this file before going online. */
require __DIR__ . '/includes/db.php';
header('Content-Type: text/plain; charset=utf-8');

echo "Connected to database: " . db_value('SELECT DATABASE()') . "\n\n";
foreach (['users', 'employee_profiles', 'employer_profiles', 'jobs', 'job_requests', 'job_applications', 'employer_decisions', 'interviews', 'notifications'] as $t) {
    printf("%-20s %d rows\n", $t, db_value("SELECT COUNT(*) FROM `$t`"));
}
