-- Once, with the server stopped: every paladin who has played and owns no quiver gets one in the backpack,
-- with the arrows that lie loose in the backpack. Paladins who never logged in get theirs at the first login.
CREATE TEMPORARY TABLE new_quiver AS
SELECT p.id AS player_id, bag.sid AS bag, (SELECT MAX(sid) + 1 FROM player_items x WHERE x.player_id = p.id) AS sid
FROM players p JOIN player_items bag ON bag.player_id = p.id AND bag.pid = 3
WHERE p.vocation IN (3, 7) AND p.lastlogin > 0
	AND NOT EXISTS (SELECT 1 FROM player_items q WHERE q.player_id = p.id AND q.itemtype = 35562);
INSERT INTO player_items (player_id, pid, sid, itemtype, count, attributes)
SELECT player_id, bag, sid, 35562, 1, '' FROM new_quiver;
UPDATE player_items i JOIN new_quiver n ON n.player_id = i.player_id AND i.pid = n.bag SET i.pid = n.sid WHERE i.itemtype = 3447;
SELECT p.name, n.sid AS quiver, (SELECT SUM(count) FROM player_items a WHERE a.player_id = p.id AND a.pid = n.sid) AS arrows
FROM new_quiver n JOIN players p ON p.id = n.player_id;
