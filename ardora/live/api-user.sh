#!/bin/bash
# The API may only read, and only the columns in ardora/sql/api-user.sql. Here it logs in as a system user, without a password.
set -euo pipefail
sed -e "s/'ardora_api'@'%'/'ardora_api'@'localhost'/g" -e "s/IDENTIFIED BY '@PASSWORD@'/IDENTIFIED VIA unix_socket/g" "$(dirname "$0")/../sql/api-user.sql" | mariadb
