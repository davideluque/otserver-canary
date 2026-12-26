# Ardora

A private game server for a few friends: the real world of Tibia as it is today, only faster. You play it in the browser.

This repository is the game server. It is [Canary](https://github.com/opentibiabr/canary), a free Tibia server, with a few small changes of our own. [Canary's own README](../README.md) tells you about the rest.

| Part of Ardora | Where |
|---|---|
| Game server | here, on the branch `ardora` |
| The game in the browser | [otclient-web](https://github.com/davideluque/otclient-web) |
| Bots that play along | [ot-player-ai](https://github.com/davideluque/ot-player-ai) |

## Start it on your own machine

You need Linux with Git, Docker with Compose, `rsync` and Python 3.10 or newer, about 10 GB of free disk, and the map from Canary's release. [Build, run, back up, update](../docs/ardora/server.md) has the commands. Everything listens on this machine only.

## Where to read on

| You want to | Read |
|---|---|
| know where things stand | [STATUS](../docs/STATUS.md) |
| work on it, as a person or an agent | [CLAUDE](../CLAUDE.md) |
| put the server online | [go-live](../docs/ardora/go-live.md) |
| write a client or a bot for it | [canary-profile](../docs/ardora/canary-profile.md) and the [recorded messages](../docs/ardora/messages) |
| read what happens in the game | [the game API](../docs/ardora/api.md) |
| let friends make an account in the browser | [signup](../docs/ardora/signup.md) |

How fast the game is, is all in one file: [`ardora/pace.lua`](../ardora/pace.lua).

Canary's licence, GPL-2.0, counts here too. Tibia is a trademark of CipSoft GmbH; this project has nothing to do with them.
