-- The account service's database user: it can do one thing, make a new account with a level 1 character. It cannot read or change any table.
-- Run at every start, so the rights are always exactly these. Kept outside the game's database, so backups of the game do not contain it.
CREATE DATABASE IF NOT EXISTS ardora_signup CHARACTER SET utf8mb4;
DELIMITER //
CREATE OR REPLACE PROCEDURE ardora_signup.make(new_account VARCHAR(20), new_password VARCHAR(255), new_character VARCHAR(25), new_sex INT, max_accounts INT)
  MODIFIES SQL DATA SQL SECURITY DEFINER
BEGIN
  DECLARE taken VARCHAR(20) DEFAULT 'account_taken';
  DECLARE EXIT HANDLER FOR 1062 BEGIN ROLLBACK; SELECT taken; END; -- a name that is already there
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
  IF (SELECT COUNT(*) FROM ardora.accounts) >= max_accounts THEN
    SELECT 'full';
  ELSE
    START TRANSACTION;
    INSERT INTO ardora.accounts (name, email, password, type, creation)
      VALUES (new_account, CONCAT(new_account, '@ardora.invalid'), new_password, 1, UNIX_TIMESTAMP());
    SET taken = 'character_taken';
    -- the same beginner as in ardora/scripts/people.py, in Rookgaard (town 3)
    INSERT INTO ardora.players (account_id, name, sex, looktype, lookhead, lookbody, looklegs, lookfeet, level, vocation, health, healthmax,
                                mana, manamax, cap, soul, town_id, conditions)
      VALUES (LAST_INSERT_ID(), new_character, IF(new_sex = 1, 1, 0), IF(new_sex = 1, 128, 136), 78, 69, 58, 76, 1, 0, 150, 150, 55, 55, 400, 100, 3, '');
    COMMIT;
    SELECT 'made';
  END IF;
END//
DELIMITER ;
CREATE USER IF NOT EXISTS 'ardora_signup'@'%' IDENTIFIED BY '@PASSWORD@';
ALTER USER 'ardora_signup'@'%' IDENTIFIED BY '@PASSWORD@' WITH MAX_USER_CONNECTIONS 3;
REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'ardora_signup'@'%';
GRANT EXECUTE ON PROCEDURE ardora_signup.make TO 'ardora_signup'@'%';
