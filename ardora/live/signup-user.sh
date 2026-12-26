#!/bin/bash
# The account service may only make new accounts (ardora/sql/signup-user.sql). Here it logs in as a system user, without a password.
set -euo pipefail
sed -e "s/'ardora_signup'@'%'/'ardora_signup'@'localhost'/g" -e "s/IDENTIFIED BY '@PASSWORD@'/IDENTIFIED VIA unix_socket/g" "$(dirname "$0")/../sql/signup-user.sql" | mariadb
