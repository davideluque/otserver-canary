-- The database of the real server. "unix_socket": the system user of the same name is let in, nobody else, and there is no password.
CREATE DATABASE IF NOT EXISTS ardora CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'tibia'@'localhost' IDENTIFIED VIA unix_socket;
GRANT ALL PRIVILEGES ON ardora.* TO 'tibia'@'localhost';
