#!/bin/bash
set -euo pipefail
# Run inside the MySQL container at first startup (passwords generated with safe alphabet).
for value in "$MYSQL_PASSWORD" "$ADMIN_PASSWORD" "$RO_PASSWORD" "$METRICS_PASSWORD"; do
  [[ "$value" =~ ^[a-zA-Z0-9!]+$ && ${#value} -ge 15 ]] || { echo "Invalid generated password" >&2; exit 1; }
done
export MYSQL_PWD="$MYSQL_ROOT_PASSWORD"
mysql -uroot <<SQL
INSTALL COMPONENT 'file://component_validate_password';
SET PERSIST validate_password.length = 15;
SET PERSIST validate_password.policy = 'MEDIUM';
SET PERSIST validate_password.special_char_count = 1;
CREATE USER IF NOT EXISTS 'admin'@'%' IDENTIFIED BY '$ADMIN_PASSWORD';
CREATE USER IF NOT EXISTS 'app_ro'@'%' IDENTIFIED BY '$RO_PASSWORD';
GRANT ALL PRIVILEGES ON campus.* TO 'admin'@'%';
REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'app_rw'@'%';
GRANT SELECT, INSERT, UPDATE, DELETE ON campus.* TO 'app_rw'@'%';
GRANT SELECT ON campus.* TO 'app_ro'@'%';
CREATE USER IF NOT EXISTS 'metrics'@'%' IDENTIFIED BY '$METRICS_PASSWORD' WITH MAX_USER_CONNECTIONS 3;
GRANT PROCESS, REPLICATION CLIENT, SELECT ON *.* TO 'metrics'@'%';
SQL
unset MYSQL_PWD
