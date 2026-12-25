-- Settings of the real server. They win over config.lua and stay when you update. No password is needed here.
-- After a change: sudo ardora restart

-- Your decision: players below this level cannot be attacked by players, and cannot attack them.
-- 8 lets newcomers grow up in peace: Rookgaard ends at level 8. 1 means danger from the first minute.
protectionLevel = 8

-- Only this machine can connect. The website's proxy, the bots and the dashboard all run here.
ip = "127.0.0.1"
bindOnlyGlobalAddress = true
loginProtocolPort = 7171
legacy860GameProtocolPort = 7172
gameProtocolPort = 7173
statusProtocolPort = 7174
legacy1100GameProtocolPort = 7175

-- The database knows the server by its system user, so there is no password.
mysqlHost = "localhost"
mysqlUser = "tibia"
mysqlPass = ""
mysqlSock = "/run/mysqld/mysqld.sock"
