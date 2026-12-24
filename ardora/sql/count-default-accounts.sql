SELECT (SELECT COUNT(*) FROM `accounts` WHERE `name` = 'god' OR `email` = '@god' OR `password` = '21298df8a3277357ee55b01df9530b535cf08ec1')
     + (SELECT COUNT(*) FROM `players` WHERE `name` LIKE '% Sample');
