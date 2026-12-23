# LA-Online 16.0: what changed from V15.2

LA-Online 16.0, as this repository builds it, is V15.2 moved onto a newer ReAwakening (upstream's `develop`, last merged
on 2026-12-23) together with drop-in local co-op (2 to 8 players on one PC). This page is the short version, for players
and for whoever runs a relay. Every change to V15.2's own files, and why, is in [laonline-port.md](laonline-port.md); the
relay protocol the game speaks is in [laonline-protocol.md](laonline-protocol.md).

**LA-Online's developer has released a V16.0 as well** (2026-11-27). It is a build of its own, with its own start screen,
updater and log sending; its source isn't in this repository. Both builds call themselves 16.0, so they may see each
other's rooms: whether they play together hasn't been tested.

## For players

- **Local co-op and online together.** Up to 8 players on one PC, each with their own controller, and each one is a
  player online of their own: their own Link, name ("Name P2", ...), hearts and colour on everyone else's screen.
- **The Online page** in the game's menu (F1, or Minus + Plus): host a private session (with a room code) or a public
  one, join by code or from the list of public sessions, Ready, and the host starts it. Its other tabs: **Global**
  (everyone online at once, each in their own world) and **Leaderboards** (completed runs; submit your own).
- **A session holds 4 players, local ones included** (two PCs with two players each, say): each local player takes a
  place of their own in it, and is Ready when Player 1 is. One who finds it full plays on their PC only. Global has
  room for 100.
- **Co-op Randomizer:** the host's seed comes to the others' games by itself (its recipe, from which each game builds it
  out of its own game files - no game files are sent) and their games switch to it. A seed made before November 2026's
  randomizer can't be sent: make it again.
- **Teleport to a teammate.** In a co-op session, D-pad Up (keyboard F5) shows your teammates along the top of the
  screen - name in their colour, where they are, their hearts; Left / Right picks, Confirm teleports you there (the
  game's own fade), and your local players come along. Not in Global (everyone is in their own world there), not during
  a scene, a door or a talk, nor into or out of a boss fight. The button is Controls > Online > Teleport button
  (Automatic: Minus + D-pad Up instead when your D-pad moves Link or uses items), with how-tos for teleporting and
  changing your colour beside it.
- **PvP and Z-targeting for every player.** Each one turns PvP on with their own R3 (F6 for Player 1 too) and locks on
  with their own ZL.
- **Safer saves.** Shared items, upgrades, rupees and hearts are given through the game's own item code, and PvP damage
  goes through the game's own damage, instead of being written into the save.
- **Game 1.0.0 and 1.0.1** both work.
- **Relays from the game.** The Online page's **Relay** tab picks the relay: LA-Online's own (listed, greyed out until
  a build has its address), the one
  `laonline.ini` names, ones added by address (`host:port`), ones found on your network, or one this PC hosts itself
  (Start hosting: the others on your network find it or add your address; over the internet, forward its TCP port).
  `lasrecomp --relay [port]` runs only a relay, with no game, for a PC that doesn't play.
- **Set up:** nothing more is needed - the Relay tab does it (a relay chosen there the first time takes a restart of the
  game). A `laonline.ini` next to the game with `server = <address>:47620` and `name = <your name>` still works (V15.2's
  installer writes this file; its other lines are fine to keep).
- **Not in this build:** V15.2's own start screen and menus (the Online page replaces them), the self-updater, sending logs
  from the game, the D-pad shortcuts and V15.2's artwork.
- **16.0 doesn't play with V15.x.** Rooms only match the same version (V14.1's rule): 16.0's saves and shared items work
  differently from V15.2's, so the two don't share a room.

## For relay hosts

**16.0 runs on LA-Online's V15.2 relay as it is** - its `server.py`, unchanged, run as its Docker setup runs it (4
players per lobby): every online test passes against it (2026-11-19). One fix concerns V15.2 as well: a PvP
knock-out froze every game in the lobby (a lock taken twice by the death notice's handler - laonline-port.md). Nothing
in the protocol is new - 16.0 sends and expects what V15.2 does (the same HELLO, session service, seed transfer, leaderboards, Global and PvP messages). What
is new is *who* connects:

1. **Version 16.0.** Each connection's HELLO and session request carries 16.0; V15.2's relay asks for 15.2 or newer.
2. **Several players from one PC.** Each local co-op player 2..8 opens a connection of their own to the same relay,
   with the same lobby and password as that PC's Player 1, named "<Player 1's name> P<n>" (P2..P8). The relay lets
   only a room's members into its lobby, so in a session each of them also **takes a place in the room** (joins it by
   its code through the session service, Ready when Player 1 is). A room's 4 places therefore count every player - two
   PCs with two players each, say. A local player who finds the room full plays on that PC only (the Online page says
   so); in Global (100 places) and in a lobby named in `laonline.ini` (the relay's `--max-players`) there are no rooms.
3. **Many connections from one address.** Those players' connections all come from the same IP address (the relay has
   no limit per address).
4. **Their PvP** (switch, attacks, hits) comes on their own connection, after its own V12 query, so the relay names
   each of them as the attacker or the one hit, as for any player.

**A relay in the game.** Players can host a relay from the game itself (the Relay tab, or `lasrecomp --relay`):
`runtime/laonline_host.cpp`, written from the stand-in below (rooms of 4, members-only room lobbies, a name once per
lobby, PvP's limits, Global, leaderboards kept while it runs, a randomizer room's seed; the 15 s / 60 s timeouts). It
isn't V15.2's relay: no lobbies saved to disk, no kill tallies, bug reports or log bundles. `relay_parity.py` checks it
answers as the stand-in does, frame by frame, and every online test passes on it (`LAO_NATIVE_RELAY=1`). LA-Online's
own relay is always first on the Relay tab and can't be removed: its public address goes in `LAO_OFFICIAL_RELAY`
(`runtime/laonline_build.h`), empty until it is known.

The tests (`tools/coop_tests/online_*.sh`) run against a stand-in relay that follows the real one's rules
(`tools/laonline_relay.py`), or against the real one itself: `LAO_RELAY=<its folder>` (`tools/coop_tests/README.md`).

## For the developer

- **Where things are:** the online code is V15.2's (`runtime/hle/laonline*`, `runtime/ui/laonline_*`,
  `runtime/hle/ztarget.c`; his seed transfer is native now: `runtime/laonline_seed_transfer.cpp`), with each change marked "LAS Recomp Co-Op's port" in a
  comment and listed in [laonline-port.md](laonline-port.md). New files of ours: `runtime/hle/laonline_local.c` (local
  players on the relay), `runtime/ui/laonline_lobby.mm` (the Online page, from V15.2's `session_ui.mm`).
- **Addresses:** every game address is named, for game 1.0.0 and 1.0.1, in `runtime/game_addresses/`
  (`tools/test_game_addresses.py` checks them).
- **Tests:** `tools/coop_tests/online*.sh` run two copies of the game on one PC against the stand-in relay or your own
  (`LAO_RELAY`) - lobby, Global, leaderboards, PvP, the seed transfer, leaving and rejoining, the relay restarting, an
  8-minute run.
  V15.2's unit tests (`tests/*.c`) aren't carried: they check what 16.0 changed on purpose (shared items written into
  the save, PvP for one player per PC) and build against V15.2's own start screen; they stay in this repository's
  history.
- **Before release:** the log's `[fork]` line (`runtime/hle/coop.c`) and the README's bug-report link name this
  repository; change them if it moves.
