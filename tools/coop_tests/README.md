# Co-op test runs

Scripted runs of the dev build for local co-op (`runtime/hle/coop.c`, [docs/coop.md](../../docs/coop.md)). Each boots
the game straight into a save with `LARECOMP_NO_LAUNCHER=1`, drives every player with the test switches
(`LARECOMP_INPUT`, `LARECOMP_INPUT_P2..P8`, `LARECOMP_WARP_AT`, `LARECOMP_COOP_*`: docs/coop.md, "Tests"), then
reads the log. They are how the co-op fixes in `docs/coop.md` were checked; most say in their header which report
they answer and what to expect.

They are Windows-only as they stand (MSYS2 UCRT64 shell, with `git` and `python` on its PATH: `run_test.sh` stops the game
with PowerShell and `cygpath`), and run the checkout's own build (`make gen`, `make`). Outputs go to `build/` (git-ignored): the log of a run as
`build/run_<id>.log`, game frames in `build/frames/`, each run's settings file in `build/test_ini/<id>.ini` (made
empty, so the defaults, when missing). They play in the checkout: its own `save/save_0/` is replaced by the seed's files on each run (keep no save of your own there), and at the end of a run every copy of the game started from the checkout is stopped. A game installed elsewhere - its settings and saves - isn't touched.

## Setup

- **A save seed** in `build/save_seed/` (git-ignored: never commit a save): a save folder whose file 1 is past the
  intro, with the Power Bracelet for the lifting runs. The runs copy it into the checkout's `save/save_0/` first,
  removing every `savedata*.bin` there (a file 3 left from another run could be loaded instead). Most runs were
  written for a seed standing at Tal Tal Heights' start, beside a boulder, with spear Moblins near: from another
  spot, the ones that walk or warp from where the seed stands won't land where their header says.
- **Real controllers:** the runs read any controller plugged into the PC. Hide them first:

  ```
  export SDL_XINPUT_ENABLED=0 SDL_JOYSTICK_RAWINPUT=0 SDL_JOYSTICK_HIDAPI=0 SDL_JOYSTICK_WGI=0 \
         SDL_JOYSTICK_DIRECTINPUT=0 SDL_JOYSTICK_GAMEINPUT=0
  ```

- **Time:** the inputs are on game frames, not seconds. Shader compilation on a first run, or a busy GPU, slows the
  game: give a run more seconds (`SECS=` for `ic.sh`) rather than moving its frames.
- `grave.sh`, `zol.sh`, `zolhit.sh` and `revive_zol.sh` replay copies of a playtester's own saves (`build/save_grave`,
  `build/save_ll3`), which aren't in the repository: they need a save at the same place (beside the ghost's grave;
  near Red Zols) to run.

## The runs

| Script | What it checks |
|---|---|
| `run_test.sh <id> <seconds> [ENV=...]` | the runner the others use: one boot, its own settings file, the log; `EXE=` runs another build (a release, the build before a change) with its own game code |
| `ic.sh <id> <players> <warp or -> <P1 inputs> <P2 inputs> <frames>` | one or two players' inputs from the seed, an optional warp at frame 2000, frames saved; `SEED=` another save folder, `SECS=` the run's length |
| `trig.sh` | the same for event-box runs (three players' inputs, a warp) |
| `full_check.sh` | the regression set in turn (about 20 minutes): `trig_check.sh`, `door_check.sh`, two A-button runs, a side-view room, `hud_check.sh` |
| `trig_check.sh` | a fight room that locks (Angler's Tunnel 07E) with 3 players, Lanmola's start, a warp hole with Player 2 then Player 1, another player's death made a knock-out |
| `door_check.sh` | doors and exits: the Trendy Game, Marin & Tarin's house, Player 2 held at a door |
| `door_collide.sh` | doors with player collision on, 4 players |
| `interact_check.sh` | A-button actions: Player 2 lifting, throwing, opening a chest, reading a sign; two players at one rock |
| `dropin.sh [id]` | drop-in through controllers (virtual ones): Plus held joins, tapped doesn't, Minus with R steps the colour, Minus held leaves, joining again |
| `stray.sh [id]` | a player who leaves leaves no Link standing where they were |
| `crowd.sh` | Player 1 alone with co-op on (the others' Links benched) stands and walks as with co-op off |
| `hook_join.sh <id> join\|bench\|start` | Player 2's hookshot stuns an Octorok: joined in play, benched through the load, in from the start |
| `play_check.sh` | 3 players in Mabe Village, Tail Cave and a side-view room, frames saved |
| `hud_check.sh` | 5 players, one knocked out and revived; the HUD frame |
| `hud_pair.sh [exe]` | 4 players on one spot, one knocked out: the revive prompts stacked without hanging |
| `revive_hit.sh`, `revive_hit2.sh` | revives: the prompt's place, the reviver standing still, a hit stopping a revive |
| `savetest.sh` | a save through the pause menu with Player 2 away keeps Player 1's spot |
| `ground_reach.sh` | how far from Player 1 the Field's ground holds another player |
| `rock_run.sh`, `rock_flash.sh` | cut grass and thrown rocks not made again where they'd be seen |
| `zoom_solo.sh`, `zoom_solo_grass.sh` | the camera zoom alone ("Zoom out": Always) and with co-op, outdoors and in |
| `zoom_audit.sh [zoom]` | one frame at a forced zoom in 40 places, for effects showing an edge |
| `fog_check.sh` | the Mysterious Woods' fog seen from Mabe Village zoomed out |
| `floor.sh` | a collapse tile dropping under Player 2 (Catfish's Maw) |
| `likelike.sh` | a Like Like catching Player 2 |
| `armos.sh`, `armos_fight.sh` | the Armos Knight's target, traced |
| `grave.sh`, `zol.sh`, `zolhit.sh`, `revive_zol.sh` | the ghost's grave's event, Red Zols' targets and hits (need the saves above) |
| `online_flows.sh` | moving between sessions and the relay going away: two copies, Alice with 2 local players; a public session found in the list and started, then each goes to Global (leaving it - once, for good); her Player 2 follows her out of the session's lobby into Global; the relay stopped and started again: everyone back by themselves; PASS / FAIL each |
| `online_seats.sh` | local players' places in a session room (the relay admits only a room's members to its lobby; 4 places): Alice with 3 players hosts, Bob with 2 joins; her Players 2 and 3 take places of their own, Bob's Player 2 finds it full; the four online, nobody turned away; her Player 3 leaves the game and Bob's Player 2 takes his place and goes online; PASS / FAIL each |
| `online_pvp_ko.sh` | a PvP knock-out in the middle of a session: as `online_pvp.sh`, with Bob put at half a heart just before Alice's Player 2's spin reaches him; the hit knocks him out, his game plays its Game Over, Alice hears of it, and both games go on drawing frames to the end; PASS / FAIL each |
| `online_teleport.sh` | teleporting to a teammate: two copies, Alice with a local Player 2; Bob warps across the island, then into a house; each time Alice's picker opens on him and she teleports - his level's arrival point nearest him, then put where he stands, her Player 2 along; a window shot of the picker (`build/frames/teleport_picker.png`); PASS / FAIL each |
| `online_soak.sh [seconds]` | a long online run (8 minutes): two copies, Alice with 2 local players, walking and swinging with PvP on; nobody dropped, no disconnects, both games drawing frames to the end, hits taken all along; PASS / FAIL each |
| `online_seed.sh` | a Co-op Randomizer room's seed (needs `rando/LaoTest`, made by this build's generator: the file's head says how): two copies, Alice hosts on the seed and her game uploads it, Bob (vanilla) joins by code, his game downloads it - checked against its world checksum - and switches to it, and the session begins for both; the package holds the seed folder's own files only (`seed_package_check.py`: no game file, no save); PASS / FAIL each |
| `online_late.sh` | a player who joins a Co-op Randomizer session late (needs `rando/LaoTest`): two copies and a script as the third player (`late_ghost.py`), which reports chests opened before and after Bob joins; which of them are used up for Alice and Bob, by what lies in them; PASS / FAIL each |
| `online_global.sh` | Global and the leaderboards from the Online page: two copies with only a relay set up, Alice with 2 local players; all three join Global's lobby (its own HELLO) and see each other's Links; Bob submits a run and reads it back from the leaderboard; PASS / FAIL each |
| `online_pvp.sh` | PvP and Z-targeting for every player of a PC: two copies, Alice with 2 local players; each turns PvP on with his own R3, Bob's spin attack reaches Alice and her Player 2, her Player 2's (on his own connection) reaches Bob; each hit taken as the game's own (her Player 2's off his own hearts); Alice and her Player 2 each lock their own Z-target on Bob; PASS / FAIL each |
| `online_host.sh` | a relay hosted by the game (the Online page's Relay tab) and the network's search: Alice's game hosts one (`laonline_host`, port 47641, this PC only) and hosts a private session on it; Bob, with only that relay added, finds it with the search, joins by code; both Ready, started, both in its lobby, each sees the other's Link; PASS / FAIL each |
| `relay_parity.py` | the game's relay (`lasrecomp --relay`) against the stand-in, frame by frame: the session service, HELLO and its refusals, everything passed on and replayed, PvP and its limits, Global, the leaderboards, a seed's upload (refused to anyone not in its room) and download, and the log lines; no game started (`--native "<command> {port}"` runs another build of it); PASS / FAIL each |
| `online_lobby.sh` | online play started from the menu's Online page: two copies with only a relay set up, the stand-in relay's session service; Alice hosts a private session, Bob joins by its code, both Ready, Alice starts it; nothing online before it starts, then both in the session's lobby and each sees the other's Link; PASS / FAIL each |
| `online_relay.sh` | online play through a relay (`tools/laonline_relay.py`, a stand-in for LA-Online's): two copies, one with 2 local players; joins, each other's Links, a pickup and shared progress granted through the game's AddItem, the local Player 2 on the relay as a player of his own; PASS / FAIL each |
| `online_net.sh` | online play between two copies of the game on this PC (direct host / join over UDP on 127.0.0.1): each sees the other connect and his Link appear; PASS / FAIL each |
| `online.sh` | online play (LA-Online) on one PC: set up nowhere it leaves no trace (no online log lines, no journal files); in echo mode a puppet spawns, alone and beside 2 local players; PASS / FAIL each |

The online tests that use a relay start the stand-in (`tools/laonline_relay.py`). To run them against LA-Online's own
relay instead (its `server.py` and `protocol.py`, which aren't in this repository: its developer's), set `LAO_RELAY` to
the folder they are in - `tools/laonline_relay.py` then runs it through `tools/laonline_real_relay.py`, which adds the
same log lines the tests read, with 4 players per lobby as the developer's Docker setup runs it (`LAO_RELAY_MAX`
changes that). Set it inside the shell that runs the test (an MSYS2 bash started from Git Bash doesn't get the
caller's environment): `bash -c 'export LAO_RELAY=D:/path/to/relay; tools/coop_tests/online_pvp.sh'`.
With `LAO_NATIVE_RELAY=1` instead they run against the game's own relay (`lasrecomp --relay`, run as `build/larelay.exe`,
a copy - `run_test.sh` stops the checkout's `lasrecomp` processes after each game).
