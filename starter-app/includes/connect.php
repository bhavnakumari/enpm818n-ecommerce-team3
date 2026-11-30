<?php

$dbHost = getenv('DB_HOST');
$dbName = getenv('DB_NAME');
$dbUser = getenv('DB_USER');
$dbPassword = getenv('DB_PASSWORD');

foreach ([$dbHost, $dbName, $dbUser, $dbPassword] as $value) {
    if ($value === false || $value === '') {
        error_log('Missing required database configuration.');
        http_response_code(500);
        exit('Database unavailable.');
    }
}

mysqli_report(MYSQLI_REPORT_ERROR | MYSQLI_REPORT_STRICT);

try {
    $con = new mysqli();
    $con->ssl_set(null, null, '/etc/ssl/certs/enpm818n-rds-ca.pem', null, null);
    $con->real_connect(
        $dbHost,
        $dbUser,
        $dbPassword,
        $dbName,
        3306,
        null,
        MYSQLI_CLIENT_SSL | MYSQLI_CLIENT_SSL_VERIFY_SERVER_CERT
    );
    $con->set_charset('utf8mb4');
} catch (mysqli_sql_exception $exception) {
    error_log('Database connection failed.');
    http_response_code(500);
    exit('Database unavailable.');
}