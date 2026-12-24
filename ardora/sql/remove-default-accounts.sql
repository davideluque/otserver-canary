-- Canary's schema.sql comes with an administrator with a known password and sample characters.
DELETE FROM `accounts` WHERE `id` = 1 OR `name` = 'god' OR `email` = '@god' OR `password` = '21298df8a3277357ee55b01df9530b535cf08ec1';
DELETE FROM `players` WHERE `name` LIKE '% Sample';
