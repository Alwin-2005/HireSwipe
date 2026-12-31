<?php
/*
 * One shared PDO connection plus small helpers.
 * Always pass user input as parameters (the second argument), never inside the SQL string.
 *
 *   $user = db_one('SELECT * FROM users WHERE email = ?', [$email]);
 *   $jobs = db_all('SELECT * FROM jobs WHERE status = ?', ['open']);
 *   $id   = db_insert('INSERT INTO job_applications (job_id, employee_id) VALUES (?, ?)', [$job, $me]);
 */

function db()
{
    static $pdo = null;
    if ($pdo !== null) {
        return $pdo;
    }
    $c   = require __DIR__ . '/../config/database.php';
    $dsn = sprintf('mysql:host=%s;port=%d;dbname=%s;charset=%s', $c['host'], $c['port'], $c['name'], $c['charset']);
    try {
        $pdo = new PDO($dsn, $c['user'], $c['pass'], [
            PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES   => false,
        ]);
        $pdo->exec("SET time_zone = '+05:30'");
    } catch (PDOException $ex) {
        error_log('HireSwipe DB connection failed: ' . $ex->getMessage());
        http_response_code(500);
        exit('Could not connect to the database. Check config/database.php.');
    }
    return $pdo;
}

function db_run($sql, array $params = [])
{
    $st = db()->prepare($sql);
    $st->execute($params);
    return $st;
}

/** All rows, or an empty array. */
function db_all($sql, array $params = [])
{
    return db_run($sql, $params)->fetchAll();
}

/** First row, or null. */
function db_one($sql, array $params = [])
{
    $row = db_run($sql, $params)->fetch();
    return $row === false ? null : $row;
}

/** First column of the first row, or null. */
function db_value($sql, array $params = [])
{
    $row = db_run($sql, $params)->fetch(PDO::FETCH_NUM);
    return $row === false ? null : $row[0];
}

/** Runs INSERT / UPDATE / DELETE. Returns the number of affected rows. */
function db_exec($sql, array $params = [])
{
    return db_run($sql, $params)->rowCount();
}

/** Runs an INSERT and returns the new auto-increment id. */
function db_insert($sql, array $params = [])
{
    db_run($sql, $params);
    return (int) db()->lastInsertId();
}

/** Runs $fn inside a transaction. Rolls back and rethrows on any error. */
function db_transaction(callable $fn)
{
    $pdo = db();
    $pdo->beginTransaction();
    try {
        $result = $fn($pdo);
        $pdo->commit();
        return $result;
    } catch (Throwable $ex) {
        if ($pdo->inTransaction()) {
            $pdo->rollBack();
        }
        throw $ex;
    }
}
