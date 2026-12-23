# Online play (LA-Online) in the co-op build

LegendarySavageGamer's **LA-Online** puts players on other PCs into your game: each one is a
Shadow Link actor dressed as Link ("puppet"), moved to where that player is, with story progress,
items, keys, souls and a randomizer seed shared between the PCs' saves, plus chat, PvP and
Z-targeting. Source: <https://github.com/LegendarySavageGamer/Link-s-Awakening-Recomp-Online>.

This branch carries its **online core** from **V15.2** (repository commit d2712f2a, 2026-11-13; the
repository's later commits change its README only), moved from upstream `beta_5.4` (fb45ad6d) onto
v0.6.0 with local co-op, and kept on upstream's `develop` since ("Upstream merges" below). His own
later releases (V15.3, V15.4, V16.0: 2026-11-20 to 11-27) aren't merged: their source isn't in his
repository. Online play is off unless a relay is set - on the Online page's Relay tab, or as `server`
in `laonline.ini` next to the game - or `laonline.ini` (or `LAONLINE_MODE`) sets a mode: `echo` (one PC,
a puppet replays your own path 1.5 s late), `host` / `join` (two PCs, direct), `server` (a relay).

## What came over, and what didn't

- **Taken, as he wrote them** (line endings aside): `runtime/hle/laonline*.c/.h`,
  `dev_flag_names.inc`, `ztarget.c`; `runtime/dev_events.c/.h`, `laonline_build.h`,
  `laonline_progression.cpp/.h`, `laonline_seed.cpp`; `runtime/nvn/pool_registry.h`; `runtime/ui/laonline_overlay.mm`, `laonline_map_art.mm/.h`,
  `laonline_item_icons.mm/.h`, `laonline_map_state.h`, `laonline_chat_ui.h`,
  `laonline_ui_policy.h`, `coop_version.h`, `laonline_seed_share.h`, `lao_icons.h`.
- **Taken, redrawn:** his lobby (`session_ui.mm`: host / join / browse sessions, the room's Ready and Start) as the
  menu's **Online** page, `runtime/ui/laonline_lobby.mm` - its relay protocol and rules as he wrote them, drawn with
  the menu's own widgets, in the game instead of before it (below).
- **Not taken:** his start screen and menus (`launcher.mm`, `menu.mm` tabs, `tropical_ui`,
  `v10_ui`, `settings_look`, `settings_reset`; Global and the leaderboards are tabs of the Online page instead, its seed
  picker the Randomizer page), the self-updater
  (`lao_updater`, `release_updates.h`), log upload and the report screen (`laonline_logs`,
  `laonline_report`, `laonline_report_send`), the D-pad shortcuts, his artwork, and his randomizer
  tracker fixes in `tracker_overlay.mm` (missing logic rooms, checks without a collected flag, the
  bag rules, hand marks: upstream bugs, better offered there on their own), and `shadow_skin.c` (Shadow
  Link's textures swapped for Link's as they upload: its hook in the texture upload wasn't taken, and the
  puppets take Link's own model resource instead, `laonline_look.c`). No images: his item icons are drawn
  in code, and his map art loads from files the player supplies.

## Changes to his files (for merging his later versions)

- **Game addresses** (all files): every raw `MAIN_BASE + 0x...` is a named entry in
  `runtime/game_addresses/{patches,runtime}_v1_0_{0,1}.h` (`LAONLINE_*`), and every
  `strcmp(version->key, "v1_0_0")` gate is gone: a feature needs its entries, not a version name.
  His instruction checks before each call are kept. Game 1.0.1 / 1.1.0 values were checked against
  that game's code: the same instructions, calls and vtable slots (through its relocations); two
  functions moved by 0xd0 (`LAONLINE_COLLIDER_SET_ENABLED` 0x10b5d40 -> 0x10b5e10,
  `LAONLINE_MESH_SET_VISIBLE` 0x104fae0 -> 0x104fbb0). Before, on 1.0.1 these were off: item and
  pickup sharing (`laonline_coop.c`), shared progress / PvP (`laonline_v12.c` `save_ready`), the
  remote players' looks, recovery hearts, death notices. `tools/test_game_addresses.py --game
  v1_0_0=<1.0.0 files> --game v1_0_1=<1.0.1 files>` re-derives the 1.0.1 table from 1.0.0's.
  Kept on 1.0.0 only: `laonline_look_diag` (a log of a few 1.0.0 strings, research only).
- **His hooks** (`runtime/gen/patches.cpp`, and `tools/patches.py`, the Python reference): `LAONLINE_SHADOW_UPDATE_SITE`, `LAONLINE_ANIMATION_SITE`
  (patches), `LAONLINE_GAMEOVER_SITE` (a hook, through `runtime/hle/hooks.c`'s table - his
  `rt_hook` checked a raw address on 1.0.0).
- `laonline.c`: `launch_from_config` (a mode in `laonline.ini` / `LAONLINE_MODE` starts online
  co-op at the first game frame - his start screen did this); `report_url` and the report include
  removed (the report sender isn't taken). The relay (`mode = server`) only with a lobby named by
  `LAONLINE_LOBBY` (tests; his installer writes a `lobby =` into every player's laonline.ini, and his game never
  joined it by itself, so the ini's doesn't count): otherwise the session is picked on the menu's Online page, which starts online play
  in it (`laonline_session_override` + `laonline_launch_mode`, as his start screen did), and configuration alone never
  starts it, as in his build. Online play counts as set up (`laonline_configured`) when `laonline.ini` names a relay
  (`server`) as well as when it sets a mode: his installer writes the relay. No default relay (it was a LAN address
  of his own).
- `runtime/ui/laonline_lobby.mm` (from his `session_ui.mm`): the session service (relay opcode 0x30,
  `docs/laonline-protocol.md` 6a) as he wrote it - the requests, the 2 s room poll, a press during a poll sent after
  it, the rejoin token. Changed: a page of the game's menu (`menu.mm`: the bar's Online entry, tab 12, shown only while
  online play is set up), drawn with the menu's widgets; the room polled each frame the game draws
  (`laonline_lobby_frame`), so a session the host starts begins with the menu closed too; a room being left is
  no longer this player's from that moment (`g_leaving`), not once the relay's answer comes - in between, the room
  still listed as started began the session again (`tools/coop_tests/online_flows.sh`); the seed a Co-op
  Randomizer room needs is the one being played, or comes from the host (next). `laonline_lobby_config` gives it the ini's name and relay.
  `tools/coop_tests/online_lobby.sh`.
- A Co-op Randomizer room's seed (his V13 / V15.2): his transfer, in the game itself
  (`runtime/laonline_seed_transfer.cpp`; his ran in a Python seed helper, which no build has any more). The host's game uploads
  the room's seed while hosting (his keepalive: 15 s after the room is known, every minute for 10 minutes, then every
  5); a joiner's downloads it (every 20 s until it is there) and switches to it (`rando_select` + the in-place reboot,
  as the Randomizer page does) - the room stays joined through the reboot, and the session begins once the seed
  matches. A seed is now its record (`seed.json`: every decision its game files are built from, on each machine,
  from that player's own files) and its code patches (`exefs/*.pchtxt`), so the package is the seed folder's own
  files (not its saves); his patches against each player's game files had been for seeds that held their changed game
  files (`romfs/`). No game file travels either way. The world checksum (`runtime/laonline_seed.cpp`) hashes a
  record seed's `seed.json` and `exefs/` (its own schema); an older seed is hashed as V15.2 did - and isn't sent
  (made before the record, its folder holds game files: the page says to make it again). The relay side is his,
  unchanged: the manifest names LAO-WORLD-PATCH-1 and the baseline the relay accepts, plus
  `"seed_format": "lasrecomp-seed-1"`. `tools/coop_tests/online_seed.sh` (the game's upload, the package's contents,
  the download checked against the checksum, the switch).
  Two more tabs, his start screen's: **Global** (Join / Leave Global: launch mode 3 with his variant - Global
  Randomizer while a seed is played - and the player count, relay 0x33) and **Leaderboards** (the completed runs,
  filters, pages, Submit a run: relay 0x32, his V12 fallback kept). `tools/coop_tests/online_global.sh`.
- `laonline_ui.c`: no D-pad shortcut condition. Its menu / pause check (the game's UI page list, read
  fault-safe with Windows' `ReadProcessMemory`) was Windows-only. It now reads
  fault-safe through a pipe on macOS, Linux and Android (the kernel answers EFAULT for an unmapped
  address), the same walk everywhere. Not yet run off Windows.
- `laonline.c`: `laonline_configured` (and `g_laonline_on`): whether online play is set up at all,
  worked out once at boot (below).
- `laonline.c`: this PC's player id (`g_my_id`) comes from the OS's random source (`arc4random`). It was
  `rand()` (never seeded) ^ a variable's address ^ the frame: two copies started alike got the same id and
  each dropped the other's states as its own - direct host / join never connected on one PC
  (`tools/coop_tests/online_net.sh`, 2026-11-17). A fix for him too.
- `laonline_v12.c`, `laonline_coop.c`: what the team shares is granted through the game's own `AddItem`
  (`native_grant`), not written into the save (LAS Recomp's review, point 2): the item bits (k_item_bit_id),
  the capacity upgrades 123..125, the Seashell Sensor 116, golden leaves (23, index = the leaf), the trade
  step (`trade_item`: 1..12 -> 29..40, 13 / 14 -> 42 / 43, as the game's SetWarashibeItem), the
  bracelet / shield / sword levels (13/14, 2/3, 0/1), shared rupees and ammo (`laonline_v12_resource`,
  now given the Cpu), the shared recovery heart (`AddItem` 100). Each checked on 1.0.1 by giving it
  (`LARECOMP_GIVE_ITEM`) and comparing the save before and after. A grant made this way is a teammate's:
  `laonline_coop_remote_grant` keeps it from being reported back as this player's pickup. The rupee
  "undone a frame later" rewrite is gone: an `AddItem` of rupees from the same tick stayed (100 -> 156,
  kept 5 s); a revert is logged ("shared rupees undone"), not written over.
- `keysanity.c` `rt_add_item`: his observer (as V15.2 has it): the item a pickup adds, reported to the team
  (`laonline_coop_pickup`) and checked by the journal. Behind `laonline_configured`.
- `laonline.c`: `LAONLINE_SERVER`, `LAONLINE_NAME` and `LAONLINE_LOBBY` override the ini's, as `LAONLINE_MODE` /
  `PEER` / `PORT` do (two copies on one PC share the data root's `laonline.ini`).
- Players 2..8 of this PC (local co-op) on the relay as players of their own:
  `runtime/hle/laonline_local.c` (ours). His protocol has one player per relay connection, so each
  local player in the game gets a connection of his own (name "<Player 1's> P<n>", his colour, his
  Link's position, facing, animation and hearts, and his PvP - below); nothing else goes out on it (progress,
  pickups, deaths, chat stay Player 1's: one save per PC). No change to the protocol or the relay.
  In `laonline.c`: `laonline_relay_login` (the login the main connection uses), the main connection
  leaving these ids out (`laonline_local_peer_message` in `srv_handle`, `laonline_local_hide` after
  each message), the animation hook recording the other local Links' too, the map / room passed on.
  Each connection keeps the login it joined with: when Player 1's changes (online play stopped, another session picked
  on the Online page) it leaves at once and joins the new one.
  In Global too (`laonline_relay_login` gives Global's lobby and no password; its HELLO is 0x31).
  Relay mode only; direct host / join stays one player a side (its state packet has one).
- PvP for each of this PC's players (`laonline_v12.c`): what V15.2 kept for Player 1 alone - his buttons
  (`laonline_v12_input`), switch, attacks, cooldowns, hits taken, knockback, stagger - is a `PvpSelf` each, [0]
  Player 1 and [1..7] players 2..8 (`laonline_v12_input_of` from `input.c` `coop_fill`, the stagger there too). Each
  turns his own PvP on with his R3 (Player 1: F6 too); a player 2..8's switch, attack visuals and hits go out on his
  own connection (`laonline_local_push`), so the relay names him the attacker; hits on him come in on it
  (`laonline_local.c` -> `laonline_v12_hit_for`). His rules are unchanged (ranges, cones, delays, cooldowns, the spin,
  bomb arrows, the dash, the stomp, knock-outs and the kill feed). The flash and the rumble stay Player 1's (his
  screen, his pad).
- PvP damage (`pvp_take`) is taken as the game takes its own hits, no longer written (LAS Recomp's review, point 2):
  the difficulty setting (`rt_damage`: Hero Mode doubles it), local co-op's split (`rt_coop_damage_of`, as at the
  game's damage sites: with own hearts a player 2..8's hit comes off his own and knocks him out at 0, for a revive),
  then what is left off the game's hearts as its damage command takes it (main+0xd7c870: PlayerStatus+0x84). His two
  writes (`pvp_set_hp`: PlayerStatus+0x84 and the save's 0x5544) were one value - PlayerStatus is in the live save at
  0x54C0 (`docs/save-format.md`). The 6 s safety net after a knock-out still puts the hearts back if the game's own
  death never starts.
- Z-targeting (`ztarget.c`) for each of this PC's players: his own lock (his ZL; Player 1's L3 / F8 too), his Link
  turned to it (`laonline_link_set_yaw`, his facing `laonline_link_yaw`), his stick circling it
  (`ztarget_stick_of`), his PvP attacks aimed at it, his own reticle (players 2..8 in their co-op colour). What is
  learned (the position in a transform, the yaw convention, the stick directions) is the same for every Link and the
  one camera: still learned from Player 1. This PC's own Links are never targets - they move, so they were taken for
  enemies.
- `laonline_overlay.mm`: no update notice (his updater), no lobby seed keepalive (the lobby), the
  drawn circle for the death-notice portrait (his menu art).
- Kept byte-identical for compatibility with his players: the seed-share strings
  (`game=1.0.0` in `laonline_seed_share.h`, `laonline_seed.cpp`'s schema).

- **After the merge with upstream's develop** (2026-12-23):
  - Seed tables (pots, bushes, quick pickups, tracker, flags) through the seed's record (`runtime/rando/seed.h`): V15.2
    opened the `*.tsv` files, which seeds made since `seed.json` don't have, so nothing in the world was shared.
  - "Share the world" uses up a spot for everyone only when everyone gets what lies there; Small Keys as in
    `docs/laonline-protocol.md` 5.5. The sword / shield / bracelet level cap counts what the seed starts with.
    `tools/coop_tests/online_late.sh`.
  - The mode is the one this start plays (`laonline_launch_choice`), not the saved setting; the co-op part sets itself up
    again when it changes. Pickups and death notices from every player id.
  - Rupees refused for want of the wallet, and the wallet itself, are not reported to the team: each player finds his own.
  - This PC's own other players are recognised by name in JOIN, before their connection knows its id: no "joined" notice.

## Where it meets the game and the rest of the build

Every call from the rest of the game into online play is behind `laonline_configured()` (in game code
patches, `g_laonline_on`): without a mode or a relay (or a relay hosted at every start) none of it runs. The menu's
Online entry is always there, for its Relay tab.

`warp.c` (the per-frame ticks, `laonline_level_ready`), `input.c` (PvP / Z-targeting / stagger on
each of this PC's players, F6-F8, `input_hit_rumble`), `bindings.c` (F6-F8 reserved), `miniboss.c`
(puppets: no Appear event, no chamber music; Z-target actors), `souls.c` (`souls_flag_at`, actor
notes), `movie.c` (the ending), `fs.c` / `main.c` / `dispatch.c` / `vulkan/device.c` (his
diagnostic journal), `settings.c/.h` (`k_online`: the online settings, one table row each),
`widescreen.c` (`widescreen_world_to_ndc`), `menu.mm` (the chat box's state, the overlay and the
Z-target reticle drawn), `tracker_overlay.mm` (the map page's transform for his markers),
`vulkan/imgui_glue.cpp` (UI images freed with their context; their generation).

## Against LAS Recomp's review (Peiikai, 2026-11-12)

The rules the review set for this fork's co-op, checked for online play (2026-11-17):

- **Hooks and versions** (its "What works well"): his three sites are in `runtime/gen/patches.cpp` and
  `tools/patches.py` with an instruction check each, the hook through `hooks.c`'s table; every address is named, for 1.0.0 and
  1.0.1, in `runtime/game_addresses` (`tools/test_game_addresses.py` checks them and the patch output).
- **Off by default, play identical with it off** (point 4): nothing of online play runs unless a mode or a
  relay is set (and a session runs only once picked on the Online page, or a lobby named) - no journal (`logs/`, `dev-events-log.txt`: his diagnostic journal used to start for everyone,
  read the live save every 6 frames and re-read every save file written), no Z-targeting (ZL used to lock
  on in normal play), F6 to F8 free to bind, no per-animation or per-actor calls (`g_laonline_on` in the
  patches). `tools/coop_tests/online.sh` checks it (no online log line, no journal file).
- **The global player** (point 1): online play never writes `GAME_MGR+0x4b8`.
- **Actors by name**: none - its string checks are level names, UI page names and config keys.
- **Game files**: none shipped; his item icons are drawn in code, his map art loads from the player's own
  files; `shadow_skin.c` (textures copied from the player's own game files) isn't taken.
- **General fixes as their own changes** (point 5): `imgui_glue.cpp` (UI images freed with their context,
  an image leaked when its view failed) is its own commit, for upstream on its own.
- **Tests in the repository** (point 9): `tools/coop_tests/online.sh`, `online_net.sh`, `online_relay.sh`,
  `online_lobby.sh`, `online_pvp.sh`, `online_global.sh`, `online_seed.sh`, `online_flows.sh`, `online_soak.sh`.
- **Mobile** (point 10): the menu / pause check above now runs off Windows too.
- **Licence and credit**: MIT (c) ThyHeroOfTime, `LICENSE-LA-Online` (shipped beside `LICENSE`), the
  README's online paragraph, and the log's `[fork]` line names it.

- **Save safety** (point 2): shared items, levels, rupees, ammo and recovery hearts through the game's
  `AddItem` (above); PvP damage as the game's own hits (above).

The save-safe grants, local players on the relay and the Online page above were tested against a stand-in relay
(`tools/laonline_relay.py`, written from his client: `docs/laonline-protocol.md`), not his relay, which isn't public.
PvP and Z-targeting act for every player of a PC (`tools/coop_tests/online_pvp.sh`).

## Against LA-Online's own relay (2026-11-18)

Its developer sent the relay he runs (Docker: `server.py`, `protocol.py`, `report_backend.py`; V15.2's - not in this
repository). Read in full, then run here through `tools/laonline_real_relay.py` (it unchanged; wrapped only to log the
stand-in's lines, so every online test runs against it: `LAO_RELAY=<its folder>`, `tools/coop_tests/README.md`).

- **A session room's lobby admits only the room's members, by name** (`Directory.admit`). Local players 2..8 were
  turned away from it every few seconds ("Join this session through its room code or public listing first.") - the
  stand-in had let them in. Each now takes a place in the room (`runtime/ui/laonline_lobby.mm`, "this PC's other
  players' places"): joins it by its code with his online name and colour, is Ready when Player 1 is, keeps the place
  with a poll every 5 s (the relay takes Ready from a member unseen for 10 s, the place after 2 minutes), gives it back
  when he leaves the game or Player 1 the room; his token is kept in `laonline-rejoin-local.txt`. His connection
  (`laonline_local.c`) opens only with it (`laonline_lobby_seat_ok`). The relay's 4 places then count every player, as
  its 4-player lobby (`--max-players 4`) does anyway; one who finds it full plays on his PC only (a note on the page).
  The host's Start waits for a player from another PC (this PC's own don't count).
- **PvP frames only after the V12 query** - the relay drops a connection that sends one before. Each local player's
  connection now asks, as Player 1's does.
- **In a Co-op Randomizer lobby a STATE counts only once its sender's world is registered and matches.** Each local
  player's connection registers Player 1's world (`laonline_coop_world_frame`: the same WORLD frame).
- **Local connections open once Player 1's is in the same lobby** (`laonline_relay_on`: the lobby of his last WELCOME),
  so his is the lobby's first - the relay's lobby host, whose world the lobby takes. His connected status alone wasn't
  enough: moving from a session to Global, his old connection still counted while it closed, and his Player 2 was in
  Global before him.
- **A PvP knock-out froze both games** (his V15.2 too): `online_soak.sh` against it knocked Bob out (half a heart a
  hit there - the stand-in gave a quarter, so no one had been), and both games stopped drawing frames. gdb on the
  frozen games (`tools/coop_tests/online_pvp_ko.sh` makes it happen every time: Bob put at half a heart before a hit,
  `LARECOMP_TEST_HP`): Player 1's relay thread handles a message with `g_srv_lock` held, and a death notice's handler
  (`laonline_death_message`) names a PvP knock-out's killer (`laonline_v12_pvp_killer`) through `laonline_v12_peer`,
  which takes `g_srv_lock` - the thread waited on itself, and the game thread on it at its next frame. The relay sends
  a death notice to everyone in the lobby, its sender too: both games. Now `srv_handle` passes the notice on once it
  has let the lock go (the handler reads nothing of the session); that also ends the other order the two locks were
  taken in there (`g_srv_lock` then PvP's `mx`, where the game thread takes `mx` then `g_srv_lock`). The stand-in
  sends death notices to their sender too, as the relay does.
- The stand-in now follows these rules too (room lobbies, 4 per lobby, a name once per lobby and room, PvP's query and
  rate limits, start once all are Ready, members pruned), and names room lobbies as the relay does (`V10-<code>`).

## Upstream merges

Upstream's `develop` is merged into this branch from time to time. What each merge changed for co-op and online play:

- **2026-11-19** (the C++ generator, the randomizer in the app):
  - Co-op's and online play's patches are in the C++ generator (`runtime/gen/patches.cpp`): the damage split
    (`damage_lsl`, `damage_fixed`), online play's two patches (`laonline_shadow_update`, `laonline_animation`) and Game
    Over hook, every co-op hook site, and the reads of "Link" (`player_read`). The reads' list is a header,
    `runtime/game_addresses/coop_player_reads_v1_0_1.h` (`COOP_PLAYER_READ(address, word)`), compiled into the
    generator and read by the Python the same: the app makes its game code with no repository files beside it.
    `tools/test_gen_cpp.py`: the C++ output is the Python's, every file, main in both SIMD modes (on Windows gen.py
    writes CRLF: compared without).
  - The seed transfer is native (above).
  - Co-op's and online play's settings are in `settings_apply`, so `--set` and `--list-settings` know them.
  - The menu's stick rule (one direction at a time, `ui_stick_dir`) is fed by every controller's furthest push.
- **2026-12-06** (achievements, crash reports, Discord, the menu hint, controller pop-ups): Online keeps its entry in the
  menu bar, with Achievements beside it. Online's crash journal hooks into upstream's `fatal_text()`.
- **2026-12-23** (up to upstream #1126, b9d2521c: the saves manager, sharp text and HUD, Arabic text, the wallet,
  AVX-512, the updater, frame pacing): both sides kept in the hook sites, the address tables, the game tick and the spawn
  hooks. Frame Generation's replays run this fork's copy of the frame's commands, then upstream's sharp UI cut
  (`runtime/nvn/vulkan/exec.c`). Upstream's save tests have stand-ins for online play (`tools/test_host_fs.h`). Checked
  after it: the address tests, `dropin.sh`, `hud_check.sh` and `online_lobby.sh`. The other online tests weren't repeated.

`make gen` rebuilds the generator first when its source changed (upstream's Makefile doesn't: run `make lasgen` there).

## Teleport to a teammate

Online play in a co-op session only (a room, or a lobby laonline.ini names; not Global: there each player is in a
world of their own, and a teammate's spot may be somewhere the player's save can't be yet). A button (Controls >
Online > Teleport button; Automatic: D-pad Up, which the game doesn't use in play, or Minus + D-pad Up when the D-pad
moves Link or uses items; F5) opens a picker along the top of the screen: a card per teammate with their name in their
colour, where they are and their hearts (`laonline_teammates`). Left / Right picks, Confirm teleports, Back or the
button again closes it; while it is up Player 1's controls are its (`input.c`, as for the menu). With Minus in the
button, Minus is held back from the game while down and given to it as a press when let go alone (the map opens on
release). The teleport is the warp tab's: the game's level jump to the arrival point of their level nearest them
(`warp_data.h`: their square of the island or dungeon room by name, else by the 15 x 12 grid), then Link put where
they stand (`warp_request_place`); co-op brings the local players along. Refused (the card or the line under the
cards says why): Player 1 not free to move (co-op's event check, `coop_p1_free`), the area loading, either side in a
boss's arena (`rt_boss_arena_at`, the Escape Bottle's table), the teammate knocked out or somewhere without an arrival
point. `runtime/ui/laonline_teleport.mm`, `runtime/hle/laonline_teleport.h`; `tools/coop_tests/online_teleport.sh`.

## Relays: choosing one, adding one, hosting one

The Online page has a **Relay** tab. It is always there, also when online play isn't set up yet (no laonline.ini).

- **The list.** LA-Online's own relay is always first and can't be removed (`LAO_OFFICIAL_RELAY`, `runtime/laonline_build.h`:
  empty in this build, so it's shown greyed out). Then laonline.ini's relay (its `server`), if it names another, then a relay this PC
  hosts, then the ones added here. The chosen one is saved in larecomp.ini (`laonline_relay`) and used over
  laonline.ini's; the added ones too (`laonline_relays`: `<name>|<host:port>` each, `;` between). `LAONLINE_SERVER`
  still wins over both (the tests).
- **Add a relay**: a name (optional) and its address, `host:port` (47620 when no port is given). It's added and
  chosen. Remove takes it off the list (only the added ones have Remove).
- **On your network**: "Find relays on your network" asks every network this PC is on (UDP broadcast, port 47620:
  `LAOFIND1`; a hosting game answers `LAOHOST1`, its TCP port, how many are connected and the host's name) and lists
  what answers within 1.5 s. Use adds and chooses one.
- **Host a relay on this PC** (runtime/laonline_host.cpp): the game runs a relay itself, on the port given (47620 by
  default), and chooses it. Its rules are LA-Online's relay's, as the stand-in's (tools/laonline_relay.py): rooms of 4,
  session lobbies only for their members once started, a name once per lobby, PvP's rate limits, Global and the
  leaderboards (kept while it runs), a Co-op Randomizer room's seed. The tab then shows this PC's addresses for the
  others on its network, and what the others over the internet need: TCP port forwarded on the router to this PC, and
  the public IP address. Windows asks once to let the game through its firewall. "Host whenever the game starts"
  keeps it on (`laonline_host`, `laonline_host_port`).
- **A relay alone**: `lasrecomp --relay [port] [max players]` runs only the relay (no window, no game files), its log
  lines on stdout - a dedicated relay for a PC that doesn't play.

The relay can't change while a session is on: the tab says to leave it first. A relay chosen when online play wasn't
set up at all when the game started needs a restart (online play is set up as the game starts: laonline_configured).

Tests: `tools/coop_tests/online_host.sh` (a game hosting, another finding it and joining a session on it), and every
online test against the game's relay instead of the stand-in with `LAO_NATIVE_RELAY=1` (tools/laonline_relay.py then
runs `build/lasrecomp.exe --relay`).

What the game's relay doesn't have of LA-Online's own: lobbies kept on disk (its progress is kept while it runs - each
player's save keeps his own), the kill tallies, bug reports and log bundles, the seed descriptors (opcode 0x15: no
caller in this client), the capability check before a frame (it answers the capability queries as LA-Online's does,
but takes the frames without them) and its exact messages (the session service's answers are the stand-in's). It
follows the stand-in, frame for frame (`relay_parity.py`), and the game works with both alike (every online test).
