-- The game API's database user: it can only SELECT, and only these columns. The password comes from ardora/server.sh.
-- Run at every start, so the rights are always exactly these.
CREATE USER IF NOT EXISTS 'ardora_api'@'%' IDENTIFIED BY '@PASSWORD@';
ALTER USER 'ardora_api'@'%' IDENTIFIED BY '@PASSWORD@' WITH MAX_USER_CONNECTIONS 3;
REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'ardora_api'@'%';
GRANT SELECT (`id`, `name`, `level`, `vocation`, `experience`, `balance`, `onlinetime`, `skull`, `lastlogin`, `lastlogout`, `maglevel`, `skill_fist`, `skill_club`, `skill_sword`, `skill_axe`, `skill_dist`, `skill_shielding`, `skill_fishing`, `health`, `healthmax`, `posx`, `posy`, `posz`, `town_id`, `sex`, `looktype`, `lookhead`, `lookbody`, `looklegs`, `lookfeet`, `lookaddons`, `group_id`, `deletion`) ON ardora.players TO 'ardora_api'@'%';
GRANT SELECT (`id`, `name`, `posx`, `posy`, `posz`) ON ardora.towns TO 'ardora_api'@'%';
GRANT SELECT (`id`, `name`, `owner`, `rent`, `paid`, `town_id`, `size`, `beds`) ON ardora.houses TO 'ardora_api'@'%';
GRANT SELECT (`player_id`, `time`, `level`, `killed_by`, `is_player`, `mostdamage_by`, `unjustified`) ON ardora.player_deaths TO 'ardora_api'@'%';
GRANT SELECT (`player_id`, `itemtype`, `count`) ON ardora.player_items TO 'ardora_api'@'%';
GRANT SELECT (`player_id`, `itemtype`, `count`) ON ardora.player_depotitems TO 'ardora_api'@'%';
GRANT SELECT (`player_id`, `itemtype`, `count`) ON ardora.player_inboxitems TO 'ardora_api'@'%';
GRANT SELECT (`player_id`, `item_id`, `item_count`) ON ardora.player_stash TO 'ardora_api'@'%';
