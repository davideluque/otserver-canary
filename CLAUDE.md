# Working on Ardora's game server

Ardora is a private game server on [Canary](https://github.com/opentibiabr/canary). Where things stand and what the owner decided: [docs/STATUS.md](docs/STATUS.md). `AGENTS.md` is Canary's own file and stays as it is: its advice about the C++ code counts here too, but where the two differ, this file counts, and nothing is ever sent to the original project.

This repository is public: no passwords, private paths, player data, game graphics or security gaps in it.

## Commands

| Wish | Command |
|---|---|
| Quick tests | `ardora/server.sh check` |
| C++ tests | `ardora/server.sh test` |
| Build, deploy, start, back up | [docs/ardora/server.md](docs/ardora/server.md) |

## Rules

- `main` is an exact copy of an older `main` of Canary. Nothing goes there, no updates either: a push would start Canary's workflows. [How to update](docs/ardora/server.md#taking-an-update-from-canary).
- Our work is on **`ardora`**, through small pull requests into `ardora`. The person or session that opens one tests and merges it.
- Every pull request is merged with "squash and merge", and its branch is deleted afterwards. The exception is a new version of the original Canary: ask the owner first.
- Issues and pull requests go only to `davideluque/otserver-canary`, never to the original project. Name the repository in every `gh` command (`-R davideluque/otserver-canary --base ardora`), because `gh` may choose the original for a fork.
- When 8.60 and today's Tibia differ, follow today's Tibia. The exceptions are the owner's decisions in [docs/STATUS.md](docs/STATUS.md).
- Our changes stay few and small. Each one makes the next update harder. A new idea becomes an issue first.
- On `ardora` only our own workflows exist (`.github/workflows/ardora-*`): they may read, use no secrets and publish nothing.
- On this trial machine Canary runs only in containers, with ports on 127.0.0.1 only. No login of a person ever goes into a container.
- GitHub runs no checks by itself here. Run `ardora/server.sh check` and `ardora/server.sh test` yourself and say so in the pull request.

## Traps

- **Licences.** Canary is GPL-2.0: do not copy its code into the web client, which is MIT. OTClient is MIT too, but its module `game_wheel` has a closed licence and the origin of its pictures is unclear: use neither.
- **For a 15.25 client one day:** set `packetCompressionLevel = 0`, because the TV's old browser cannot unpack it, and check every packet against recordings to its last byte. Git keeps the old plan for it: `git show e8d10016d:docs/ardora/plan.md`.
- **Never switch the branch in the folder the running server was started from.** Its containers read `ardora/docker` from there. Keep it on `ardora` and work in a separate worktree.
- **`backup` comes before `stop`:** `stop` stops the database too, and a backup after it fails.
- Without `ARDORA_HOME`, `ardora/server.sh` means the folder `ardora-server` beside the repository. In a worktree next to the main one that is the **running** server. For a test copy set `ARDORA_HOME`, `ARDORA_PROJECT` and the four `PORT_...` variables of `ardora/docker/compose.yml`, and unset them afterwards.
- For the first minute after a start, the game API says `server_online: false`.
- Harmless in the log: "Player parameter for npc ... is missing" (somebody logged out before the answer), "executed as root user" (the root of a rootless container), and `io_uring` at the database's start.
- A connection that sends more than 25 packets a second is closed. Simulated players at the fast pace stayed at 12 or less.
- With today's graphics, coins are changed by using them **on themselves**; a plain use is refused.
- A character whose connection dies in a fight stays in the game until the idle timer removes it.
- A tool that raises skills must stop at the server's maximum: an endless loop there hangs the whole server.
- GitHub needs a moment after a push before a pull request can be merged, and about a minute before a new release file can be downloaded.
