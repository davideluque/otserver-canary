#!/bin/bash
# In a throwaway database: Canary's schema brings a default administrator, our SQL removes it, and the test accounts work.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
image=$(grep -om1 'mariadb@sha256:[0-9a-f]*' "$repo/ardora/docker/compose.yml") name=ardora-dbtest-$$
export ARDORA_PASSWORD_COMMAND="bash '$repo/ardora/server.sh' store-password"
trap 'docker rm -f "$name" >/dev/null 2>&1' EXIT
docker run -d --rm --name "$name" --network none --cpus=1 --memory=1g --tmpfs /var/lib/mysql \
  -e MARIADB_ALLOW_EMPTY_ROOT_PASSWORD=1 -e MARIADB_DATABASE=ardora "$image" >/dev/null
sql() { docker exec -i "$name" mariadb -N -uroot ardora; }
for _ in $(seq 60); do docker exec "$name" healthcheck.sh --connect --innodb_initialized >/dev/null 2>&1 && break; sleep 0.5; done
expect() { [ "$2" = "$3" ] || { echo "FAILED: $1: expected $2, got $3" >&2; exit 1; }; }
count() { sql <"$repo/ardora/sql/count-default-accounts.sql"; }
sql <"$repo/schema.sql"
[ "$(count)" -gt 0 ] || { echo "FAILED: the check does not see Canary's default account" >&2; exit 1; }
sql <"$repo/ardora/sql/remove-default-accounts.sql"
expect "default accounts left" 0 "$(count)"
expect "accounts in a new database" 0 "$(sql <<<'SELECT COUNT(*) FROM accounts')"
expect "players in a new database" 0 "$(sql <<<'SELECT COUNT(*) FROM players')"
hash_of() { sql <<<"SELECT password FROM accounts WHERE name='$1'"; }
# How many are stored in the new form, each with its own salt, and are the right password? Input: account, password, stored text, with tabs between.
right() {
  docker run --rm -i --pull=never --network none --log-driver none --cap-drop=ALL --memory=128m -v "$repo/ardora/scripts/password.py:/password.py:ro" \
    "${ARDORA_API_IMAGE:-ardora-api:1}" python3 -I -c 'import base64, re, sys
sys.path.insert(0, "/")
from password import stored
salts = set()
for line in sys.stdin:
    account, password, text = line.rstrip("\n").split("\t")
    form = re.fullmatch(r"\$([A-Za-z0-9+/]{22})\$[A-Za-z0-9+/]{43}", text) or sys.exit(f"{account}: not the new form")
    stored(password, base64.b64decode(form[1] + "==")) == text or sys.exit(f"{account}: another password")
    salts.add(form[1])
print(len(salts))'
}
is_right() { printf '%s\t%s\t%s\n' "$1" "$2" "$(hash_of "$1")" | right; }
in_file() { python3 -I -c 'import json,sys
for row in json.load(open(sys.argv[1])): print(row["account"], row["password"], sep="\t")' "$1" | while IFS=$'\t' read -r who secret; do printf '%s\t%s\t%s\n' "$who" "$secret" "$(hash_of "$who")"; done; }
not_new() { sql <<<"SELECT IFNULL(GROUP_CONCAT(name ORDER BY id),'none') FROM accounts WHERE password NOT REGEXP '^[$][A-Za-z0-9+/]{22}[$][A-Za-z0-9+/]{43}$'"; }
make() { OWNER_PASSWORD=a CLIENT_PASSWORD=b BOT_PASSWORD=c GM_PASSWORD=d python3 -I "$repo/ardora/scripts/accounts.py" | sql; }
make; first=$(sql <<<"CHECKSUM TABLE accounts, players"); make
expect "accounts, passwords and characters after a second run" "$first" "$(sql <<<"CHECKSUM TABLE accounts, players")"
expect "test accounts" 24 "$(sql <<<'SELECT COUNT(*) FROM accounts')"
expect "their passwords" 24 "$(sql <<<"SELECT name, CASE WHEN name='owner' THEN 'a' WHEN name LIKE 'client%' THEN 'b' WHEN name LIKE 'bot%' THEN 'c' ELSE 'd' END, password FROM accounts" | right)"
expect "test characters" 34 "$(sql <<<'SELECT COUNT(*) FROM players')"
expect "administrators" gm "$(sql <<<'SELECT GROUP_CONCAT(name) FROM accounts WHERE type > 1')"
expect "default accounts after that" 0 "$(count)"

# Accounts for people and bots, made with the same commands as on the real server.
sql <<<"INSERT INTO towns (id,name) VALUES (3,'Rookgaard'),(8,'Thais') ON DUPLICATE KEY UPDATE name=VALUES(name)"
# Two accounts from before Argon2: they stay as they are until they get a new password. The sleeper gets none before the move.
sql <<<"INSERT INTO accounts (name,email,password,type) VALUES ('veteran','veteran@ardora.invalid',SHA1('an-older-one'),1),('sleeper','sleeper@ardora.invalid',SHA1('an-older-two'),1)"
people() { python3 -I "$repo/ardora/scripts/people.py" "$@" -- docker exec -i "$name" mariadb -uroot ardora; }
refused() { ! people "$@" <<<"long-enough-1" >/dev/null 2>&1 || { echo "FAILED: accepted: $*" >&2; exit 1; }; }
people new-account friend <<<"long-enough-1" >/dev/null
expect "password of the new account" "1 1" "$(is_right friend long-enough-1) $(sql <<<"SELECT type FROM accounts WHERE name='friend'")"
people new-character friend "Anna Bell" female >/dev/null
expect "new character" "1 0 3 0 0 150" "$(sql <<<"SELECT CONCAT_WS(' ',level,vocation,town_id,experience,sex,health) FROM players WHERE name='Anna Bell'")"
refused new-account friend; refused new-account "x'; --"; refused new-character nobody "Some Name" male
refused new-character friend "Anna Bell" female; refused new-character friend "gm Bob1" male
! people new-account short <<<"short" >/dev/null 2>&1 || { echo "FAILED: a short password was accepted" >&2; exit 1; }
folder=$(mktemp -d); printf 'robot1\tRobo One\tmale\tknight\tThais\t20\nrobot2\tRobo Two\tfemale\tdruid\tRookgaard\t8\n' >"$folder/list"
people new-bots "$folder/list" "$folder/out" >/dev/null
expect "bots" "20 4 8,8 2 3" "$(sql <<<"SELECT GROUP_CONCAT(CONCAT_WS(' ',level,vocation,town_id) ORDER BY name) FROM players WHERE name LIKE 'Robo %'")"
expect "the bots' passwords" 2 "$(in_file "$folder/out" | right)"
expect "who can read them" 600 "$(stat -c %a "$folder/out")"
printf 'maren\tMaren Holt\tfemale\tnone\tRookgaard\t1\nrobot3\tRobo Three\tmale\tpaladin\tThais\t8\n' >"$folder/beginners"
people new-bots "$folder/beginners" "$folder/out2" >/dev/null; people new-account like <<<"a-long-password" >/dev/null; people new-character like "Like Maren" female >/dev/null
start_of() { sql <<<"SELECT CONCAT_WS(' ',level,vocation,town_id,sex,looktype,health,mana,cap,experience) FROM players WHERE name='$1'"; }
expect "a beginner starts like everybody else" "$(start_of "Like Maren")" "$(start_of "Maren Holt")"; expect "and that is" "1 0 3" "$(start_of "Maren Holt" | cut -d' ' -f1-3)"
for bad in 'none\tThais\t1' 'none\tRookgaard\t8' 'none\tRookgaard\t2' 'knight\tRookgaard\t1' 'knight\tThais\t7' 'none\tRookgaard'; do
  printf "robot9\tRobo Nine\tmale\t$bad\n" >"$folder/bad"; refused new-bots "$folder/bad" "$folder/never"; [ ! -e "$folder/never" ] || { echo "FAILED: a file for a refused line" >&2; exit 1; }
done
sql <<<"DELETE FROM accounts WHERE name IN ('maren','robot3','like')"
refused new-bots "$folder/list" "$folder/again"; [ ! -e "$folder/again" ] || { echo "FAILED: a password file without accounts" >&2; exit 1; }
# New passwords: one that somebody types, and random ones for accounts that nobody should open with their old one.
others() { sql <<<"SELECT SUM(CRC32(CONCAT_WS('|',id,name,password,type,creation))) FROM accounts WHERE name NOT IN ('friend','robot1','gm')"; }
before=$(others) old1=$(hash_of robot1) old2=$(hash_of gm)
people new-password friend <<<"another-long-one" >/dev/null
expect "changed password" 1 "$(is_right friend another-long-one)"; changed=$(hash_of friend)
refused new-password nobody; refused new-password "x'; --"; ! people new-password friend <<<"short" >/dev/null 2>&1 || { echo "FAILED: a short new password was accepted" >&2; exit 1; }
expect "password after a refusal" "$changed" "$(hash_of friend)"
owner=$(hash_of owner)
unlocked() { # what, answer, accounts: nothing may change
  local what=$1 answer=$2; shift 2; ! people lock "$@" <<<"$answer" >/dev/null 2>&1 || { echo "FAILED: locked: $what" >&2; exit 1; }
  expect "passwords after: $what" "$old1 $old2 $owner" "$(hash_of robot1) $(hash_of gm) $(hash_of owner)"
}
unlocked "an account that is not there" yes robot1 nobody; unlocked "the owner in a list" yes robot1 owner; unlocked "a plain yes for the owner" yes owner
for answer in "" no y Yes; do unlocked "the answer '$answer'" "$answer" robot1 gm; done
people lock robot1 gm <<<"yes" >"$folder/said"
grep -q 'robot1: Robo One (level 20)' "$folder/said" && grep -q 'gm: Ardora Tester' "$folder/said" || { echo "FAILED: the list does not show the characters" >&2; exit 1; }
[ "$(hash_of robot1)" != "$old1" ] && [ "$(hash_of gm)" != "$old2" ] && [ "$(hash_of gm)" != "$(hash_of robot1)" ] || { echo "FAILED: locked accounts keep a password" >&2; exit 1; }
expect "other accounts after that" "$before" "$(others)"
# Bots that came along: new passwords, only in a file
kept=$(sql <<<"SELECT SUM(CRC32(CONCAT(id,name,password))) FROM accounts WHERE name NOT IN ('robot1','robot2')")
people bot-passwords "$folder/moved" robot1 robot2 >"$folder/said"
expect "file for bots that came along" "robot1:Robo One robot2:Robo Two 600" "$(python3 -I -c 'import json,sys
print(*(row["account"]+":"+row["character"] for row in json.load(open(sys.argv[1]))))' "$folder/moved") $(stat -c %a "$folder/moved")"
in_file "$folder/moved" >"$folder/hashes"; expect "their passwords" 2 "$(right <"$folder/hashes")"; cut -f2 "$folder/hashes" >"$folder/secret"
! grep -qFf "$folder/secret" "$folder/said" || { echo "FAILED: a bot's password was shown" >&2; exit 1; }
now=$(hash_of robot1); refused bot-passwords "$folder/moved" robot1; refused bot-passwords "$folder/other" robot1 nobody; refused bot-passwords "$folder/other" owner robot1; refused bot-passwords "$folder/other"
expect "after refusals" "$now $kept no" "$(hash_of robot1) $(sql <<<"SELECT SUM(CRC32(CONCAT(id,name,password))) FROM accounts WHERE name NOT IN ('robot1','robot2')") $([ -e "$folder/other" ] && echo yes || echo no)"
people lock owner <<<"lock owner" >/dev/null; [ "$(hash_of owner)" != "$owner" ] || { echo "FAILED: the owner's account cannot be locked on purpose" >&2; exit 1; }
expect "accounts that are not in the new form" veteran,sleeper "$(not_new)"; expect "the account from before" 1 "$(sql <<<"SELECT password=SHA1('an-older-one') FROM accounts WHERE name='veteran'")"
people new-password veteran <<<"a-newer-one-1" >/dev/null; expect "its new password" 1 "$(is_right veteran a-newer-one-1)"; expect "accounts that are not in the new form then" sleeper "$(not_new)"
# After a move: every password is replaced, nothing else. Two that we know, one in each form, fit before and not afterwards.
expect "known passwords before a move" "1 1" "$(sql <<<"SELECT password=SHA1('an-older-two') FROM accounts WHERE name='sleeper'") $(is_right friend another-long-one)"
all() { sql <<<"SELECT COUNT(*), SUM(CRC32(CONCAT_WS('|',id,name,type,creation))) FROM accounts"; }
number=$(all); sql <<<"SELECT password FROM accounts" >"$folder/old"; people lock-all >/dev/null
expect "old passwords to look for" "$(cut -f1 <<<"$number")" "$(grep -cE '^([0-9a-f]{40}|[$][A-Za-z0-9+/]{22}[$][A-Za-z0-9+/]{43})$' "$folder/old" || true)"
expect "accounts after a move" "$number" "$(all)"; expect "old passwords after a move" 0 "$(sql <<<"SELECT password FROM accounts" | grep -cFf "$folder/old" || true)"
expect "the password in the old form after a move" "sleeper: another password" "$(is_right sleeper an-older-two 2>&1 || true)"
expect "the password in the new form after a move" "friend: another password" "$(is_right friend another-long-one 2>&1 || true)"
expect "a different one for each" "$(cut -f1 <<<"$number")" "$(sql <<<"SELECT COUNT(DISTINCT password) FROM accounts")"; expect "accounts that are not in the new form after a move" none "$(not_new)"
rm -r "$folder"
# The list of contents: the same after a backup and a restore, another one after any change.
contents() { bash "$repo/ardora/scripts/contents.sh" docker exec -i "$name" mariadb -uroot "$1"; }
# Some of everything that could change on the way to another processor: every byte, large and negative numbers, umlauts, a time, nothing.
{ echo "SET @every=UNHEX('$(printf '%02x' {0..255})');"; cat <<'S'; } | sql
INSERT INTO player_items (player_id,pid,sid,itemtype,count,attributes) SELECT id,3,101,2160,100,@every FROM players WHERE name='Anna Bell';
INSERT INTO player_items (player_id,pid,sid,itemtype,count,attributes) SELECT id,101,102,2148,-1,'' FROM players WHERE name='Anna Bell';
INSERT INTO houses (id,owner,name,town_id) SELECT 1,id,'Größe 1',3 FROM players WHERE name='Anna Bell';
INSERT INTO coins_transactions (account_id,type,amount,description,timestamp) SELECT id,1,4000000000,'x','2026-03-29 02:30:00' FROM accounts WHERE name='friend';
INSERT INTO tile_store (house_id,data) SELECT id,REPEAT(@every,300) FROM houses LIMIT 1;
INSERT INTO kv_store (key_name,timestamp,value) VALUES ('größe.ß',9007199254740993,REVERSE(@every)),('small',-1,'');
UPDATE players SET balance=9007199254740993, conditions=@every, posx=65535 WHERE name='Anna Bell';
S
contents ardora >/tmp/contents-$$; docker exec "$name" sh -c 'mariadb -uroot -e "CREATE DATABASE moved"; mariadb-dump -uroot --routines --triggers ardora | mariadb -uroot moved'
expect "contents after a move" "$(cat /tmp/contents-$$)" "$(contents moved)"
sql <<<"UPDATE moved.players SET soul=soul+1 WHERE name='Anna Bell'"
expect "tables that differ after a change" players "$(diff /tmp/contents-$$ <(contents moved) | awk '/^>/ {print $2}')"; docker exec "$name" mariadb -uroot moved -e "DROP TRIGGER oncreate_accounts"
expect "a trigger that did not come along" "players trigger:oncreate_accounts" "$(diff /tmp/contents-$$ <(contents moved) | awk '/^[<>]/ {print $2}' | sort -u | xargs)"; { echo "DROP TRIGGER ondelete_players;"; echo "DELIMITER //"; sed -n '/CREATE TRIGGER `ondelete_players`/,/^END$/p' "$repo/schema.sql" | sed 's/BEFORE DELETE/BEFORE UPDATE/'; echo "//"; } | docker exec -i "$name" mariadb -uroot moved
expect "a trigger that works at another time" 1 "$(diff /tmp/contents-$$ <(contents moved) | grep -c '^> trigger:ondelete_players')"; rm /tmp/contents-$$
docker exec "$name" sh -c 'mariadb -uroot -e "CREATE DATABASE nobody; CREATE TABLE nobody.accounts LIKE ardora.accounts"'
python3 -I "$repo/ardora/scripts/people.py" lock-all -- docker exec -i "$name" mariadb -uroot nobody || { echo "FAILED: a server without accounts cannot move" >&2; exit 1; }
# For the live test on another processor: ARDORA_FIXTURE=ardora/tests/moved bash ardora/tests/database_test.sh, on an ARM machine
if [ -n "${ARDORA_FIXTURE:-}" ]; then
  mkdir -p "$ARDORA_FIXTURE"; docker exec "$name" mariadb-dump -uroot --routines --triggers ardora | gzip -n >"$ARDORA_FIXTURE/move.sql.gz"; contents ardora >"$ARDORA_FIXTURE/move.txt"
fi
echo "database: ok"
