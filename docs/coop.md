# Local co-op

Two to eight Links on one PC, one controller each, after the Switch mod
[The Legend of Zelda: Link's Awakening Multiplayer](https://gamesdb.launchbox-app.com/games/details/422143-the-legend-of-zelda-links-awakening-multiplayer)
by Estuko and Geek Joystick ([trailer](https://www.youtube.com/watch?v=1JfE42xE-4k)), its build
LA_Coop_ExactStack_360 (the "8 Players" build, game 1.0.1). It works with game
versions 1.0.1 and 1.1.0 (address table `v1_0_1`). Version 1.0.0 has every
`COOP_*` address at 0x0, so co-op stays off there and its option is greyed out.

Everything is in `runtime/hle/coop.c` (game logic: laid out in parts,
`runtime/hle/coop/*.inc` - hearts, camera, players, targets, spawn, events,
field - included by it in order as one translation unit, since they share the
players' state and each other's helpers), `runtime/ui/coop_hud.mm`
(the other players' hearts, the "Zzz" bubbles) and hook sites in the game
code generator - `runtime/gen/patches.cpp` (the C++ one every build and the
app's setup run) and `tools/patches.py` (`_COOP_HOOKS`; the Python one it is
checked against, byte for byte: `tools/test_gen_cpp.py`). Co-op is off by default: with
`coop_players = 1`, every hook returns 0 and runs its own instruction, so the
game plays exactly as without the feature. Turned on, it stays dormant - the
same - while Player 1 plays alone (until someone joins: "Drop-in") - unless "Zoom out" is set to
Always, when the zoom's own hooks run alone (`alone_hook`, under "Camera
zoom"), or right after a session with co-op this boot, until the controller
manager's player limit is back to 1 ("Controllers"). The other players' Links
don't outlive the session ("Making the Links").

## How it works

Player 1 is the game's own Link: the game manager's player (`[GAME_MGR]+0x4b8`),
the one the camera, the HUD, events and the save follow. The other players'
Links are extra actors of the same class. They keep their own controllers,
hearts and colours, and the game still sees one "Link" everywhere else.

**Making the Links.** The player creator (an event action, `COOP_CREATE_SITE`)
runs once for each extra player, then for Player 1, so `+0x4b8` ends up holding
Player 1's Link, as without co-op. The creator's zone set-up runs for Player 1
only (`COOP_ZONE_SITE`), and its "a Link exists already" check is let through
while the extras are made (`COOP_DUP_SITE`). Player 1 has to be last: the
scene's camera is the last Link made's. Made first, the camera would show the
ground somewhere else.

The creator can run again for one area: a dungeon loaded fresh, a door's
failed entry. A player whose Link is alive keeps it (the run makes only the
missing ones). When play ends - a Game Over, the game's return to its title:
the game manager lets its player go, `game_in_play` - the game kills its own
Link, and the next file's creator makes him again. The other players' Links
are killed with his (`play_ended`, the game's own `ACTOR_KILL`, on the game
thread as `pets.c` kills a follower), and the creator makes theirs again too:
none is left over, with fewer players or co-op turned off.

**Drop-in.** With co-op on, a file starts with Player 1 alone; the others join
and leave in play with their controllers. There is no player count to set: as
many play as there are controllers.

- Who is in: `g_joined` in `coop.c`, a bit per player (bit 0, Player 1, always).
  `g_n` is the highest player's number, so the loops over players go to it; a
  player who left is a gap - no Link (`g_extra` 0), everything kept for him
  cleared (`slot_reset`), skipped by the HUD's rows, the action slots
  (`doaction_frame`) and the hearts (`in_game`). Numbers stay: the others keep
  theirs (and their colours) when one leaves, and the next to join takes the
  lowest free number - or the one his controller had before, if it is free
  (`coop_pad_path_N`, `pad_saved_player`). Those who are in stay in for the
  next file (a Game Over, Quit to Start Screen); co-op turned off leaves Player
  1 alone from the next file.
- Joining (`input.c`: `coop_waiting`, `coop_join_pad`): in play, a controller
  that is neither Player 1's nor a player's waits. Its Plus held 0.75 s
  (`JOIN_HOLD_MS`, `coop_wait_press`) asks to join (`coop_join_want`); let go
  sooner, nothing comes of it, and nothing else of it reaches the game. Player 1's controller
  doesn't move to another one in play then (`pad_pinned`): a spare one's press
  is for joining. Out of play (the title, file select) it does, as upstream
  (#455). The controller is the player's while the ask is pending and once he
  is in; it waits again when he is out (`coop_drop_poll`).
- The benched (`g_bench`): with co-op on, the player creator makes a Link for
  every other player as the level loads (`coop_create`: players 2..8), and
  those who aren't in are benched (`bench`): parked out of sight (y -1000, as a
  lost player is), switched off with their own items (the actor's virtual
  `+0xc0`: flags `&= ~0x700`, its components' too), and their updates skipped -
  the Link's, his camera's (`+0x318`) and his items' (`bench_of`,
  `COOP_ACTOR_EXEC_SITE`). They are kept switched off every frame
  (`coop_tick`): a level load switches on every actor it has, some 70 frames
  after a file load and after each level change. The game makes Links as levels
  load: one made in play misses something that load gives the actors made then
  ("The hookshot and the boomerang" below), and every Link a player plays is
  one made at a load this way. Alone, the creator's hooks act while it makes
  another player's Link (`g_creating`), the creation and the skipping of
  benched updates run too (`alone_hook` 0, 15, 16). When play ends the benched
  are killed with the others and made again with the next file. The seven made
  at a file load cost no load time measurable in the tests.
  A switched-off actor is still drawn, as its model last was - the model
  follows the actor's position in his update. So a player who leaves
  (`coop_leave`: `bench` settling) keeps updating, parked, for `BENCH_SETTLE`
  (3) frames - his model goes down with him - and only then is switched off
  (`coop_tick`); at once, he would stay drawn where he left
  (`tools/coop_tests/stray.sh`). Those benched as they are made were never
  drawn: off at once.
- The join itself (`coop_join`, game thread, `joins_tick`): once Player 1 is on
  his feet in play (no event, walk-in or level change: `link_state_kind` 0). His
  benched Link is woken (`wake`: switched on - the actor's virtual `+0xc8` - with
  his items, put beside Player 1) and he is in. Only with none benched (co-op
  turned on in play, no load since) is one made in play: the
  player creator is run for the new player, as when the level loads, with an
  empty event action - only the zone set-up reads it, and that is Player 1's
  only (`COOP_ZONE_SITE`). The player counts as in from the start of it (rolled
  back if no Link comes of it): the co-op hooks the creator meets have to act,
  and with Player 1 alone until then they are dormant (the zone set-up crashes
  without them). The creator makes its Link the game manager's player and switches the
  scene camera to it: the switch is skipped for a join (`COOP_JOIN_CAMERA_SITE`,
  the `bl main+0xbfda0` at `main+0x83a5e4`, its result an empty shared_ptr), and
  Player 1's Link is set back as the manager's player with the game's own
  setter (`COOP_SET_PLAYER`, `main+0x8387c0`, a reference to him held
  meanwhile). The new Link is then put beside Player 1 (`ride_on_host`). (Its
  hookshot goes through the enemies until the next level load.)
- Leaving: a player's Minus held on its own: after 0.33 s (`LEAVE_WAIT_MS`) a
  ring over his Link fills in his colour for 2 s (`LEAVE_HOLD_MS`), then he
  is out - 2.33 s in all. Any other button pressed with it ends that hold
  without leaving, and a colour change (below) done within the 0.33 s shows no
  ring. The ring's fill is worked out from when Minus went down as it is drawn
  (`coop_leave_progress`, `runtime/ui/coop_hud.mm`, with either hearts
  setting), so it doesn't fill in steps. His Link is benched (`bench`), to be
  woken if he joins again; all kept for him forgotten.
- Colour: Minus with L or R steps that player's colour back or on (saved;
  the tunic follows at once). His L and R don't reach the game while his Minus
  is down.

Tests: `tools/coop_tests/dropin.sh` (test controllers - virtual ones SDL lists
like real ones, `LARECOMP_HOST_INPUT` `vpad:<n>/<button>` - hold Plus, Minus,
R: two join, a Plus tapped joins nobody, a colour steps, one leaves after 3.1 s
and joins again);
`LARECOMP_COOP_JOIN` / `LARECOMP_COOP_LEAVE=<frame>:<player>,...` ask for joins
and leaves directly. Checked on Field_13P: a leave down to Player 1 alone, a
join into the gap above (player 3, then player 2), the camera staying Player
1's throughout, the joined player moving with his own input. Played with real
controllers too. Not checked: a join in a dungeon or a side-view room.

**Spawns.** A placement at a spawn point (`COOP_PLACE_SITE`) is run for each
player on the same spot, Player 1 last (`COOP_PLACE_PLAYER_SITE` picks the
Link). A spawn check whose object is gone with more Links is skipped
(`COOP_SPAWN_CHECK_SITE`). Knocked-out players stand up again in a new area.

**Controllers.** `runtime/hle/input.c` opens the second, third... SDL gamepads
for players 2.. (npad ids 1..7, `GetNpadStyleSet` reports them as FullKey).
`COOP_CTRL_SITE` gives each Link his own entry of the npad list.
The controller manager's player limit is the player count (`COOP_PAD_STATE_SITE`,
in its update: its `+0x4e8`, the controller applet's `+0x1c8`, which the game
makes 1 at `main+0x881d8c`; back to 1 with co-op off). With more controllers
connected than that, it asks for the Switch's controller applet
(`main+0x16038`), which the app doesn't show: the game would wait for it for
good. `COOP_APPLET_*` still give the applet's arguments the player count, should
it be shown. A knocked-out player's
input is blocked. Both sticks pressed in (L3+R3) puts a player on Player 1.
Player 1's own controller follows the one in use (#455: a press, or a stick
pushed while his rests, on another pad makes it his), but never one that
another player has: their pads' events go to their slots before that check,
and neither a pad added nor the one left when his is unplugged becomes his if
it's in a slot (`tools/test_active_pad.c`, with two players and three pads).
- The settings menu takes every controller's sticks (`runtime/ui/menu.mm`):
  each controller's are kept apart, and the furthest any of them pushes a way
  is what the menu's stick rule gets (`ui_stick_dir`, `runtime/ui/pad_nav.mm`:
  one direction at a time, on from 0.5, off below 0.3). One pad's resting stick
  can't undo another's held direction, nor step the menu by itself.
- The slots follow who is in (`coop_joined`; "Drop-in"): a controller whose
  player is out is let go and waits to join.
- A pad gets its own open before a slot takes it, also when the count changed
  before its "added" event (set with the menu up): the slot's open was its only
  one, and letting the slot go would close it until it was plugged in again.
- A quick tap (pressed and released before the game polls) reaches players
  2.. as it reaches Player 1 (`coop_event_press`, `note_press`).
- `+` and `-` (the pause menu, the map) are Player 1's: the other players' are
  not passed on.
- Rumble: npads 1..7 rumble the other players' own controllers
  (`rumble_slot`; IPC 211 reports theirs mounted while they have one).
- Whose controller is whose: the Controls tab's "Player N controller" rows.
  Chosen, the row waits for a button (`input_assign_begin`); the next press,
  on any controller, gives that one to the player, taken from whoever had it
  (they get the player's own). The press is taken before the menus see it
  (`input_assign_event`, first in the event loops); Escape or 10 s gives up.
  Each player's is remembered (`coop_pad_path_N` in the ini, `pad_key`): on
  the desktop by SDL's device path (for an Xbox-type pad its XInput slot,
  which follows the order they connect in); on a phone or tablet, or where SDL
  gives no path (iOS, macOS's MFi pads, Android), by the controller's GUID
  ("guid:..."): its kind, so two of the same kind aren't told apart there and
  the first to connect goes to the first player it was assigned to. As they
  connect, one with a player's key goes to him, a slot whose player's
  controller is connected is kept for it, and Player 1's isn't taken over by a
  press on a spare one. Only with co-op on (2 players or more): alone, Player
  1's controller is whichever one is used, as upstream's (#455).
- On the start screen, before the game has taken the controllers, the Controls
  tab names the ones connected in the order they'll be taken.
- Windows: SDL reads Xbox-type controllers through XInput, 4 at most (its
  RawInput and WGI drivers are off by default). A fifth isn't seen: an 8BitDo
  SN30 Pro in X-input mode over Bluetooth, with four Xbox 360 pads in, didn't
  even start in Windows (Device Manager: code 10). In its Switch or D-input
  mode it isn't an XInput device. The colour rows of players 5.. without a
  controller say so.

The game reads which controllers are connected when the npad's "style set
changed" event is signalled. A controller turned on after the game had read
them (at the start screen) would give a Link that never moves. So those events are kept
(`hid_bind_style_event`), and `input_style_changed()` signals them again
whenever the player count changes out of play.

**Colours** (`coop_tunic_tint`; no edited game file). Every player's tunic is
coloured as it is drawn. The
game's Link material samples his tunic map (`MI_body_alb.0`, `.1`, `.2` in
`Playerlink.bfres`: green, Red Mail, Blue Mail - recognised on upload,
`texpatch_tunic_kind`). Each Link's draws carry his bone matrices (uniform
buffer 3), and the first one's translation is his position (found with a
probe: within 0.05 of it), so the renderer (Vulkan `exec.c`, Metal
`renderer.m`) asks for each such draw whose Link it is, and that player's
colour comes from the per-draw HSV tint the Cosmetics tab's live recolours use
(`runtime/nvn/recolour.c`): the green tunic's hue window (or the Cosmetics
tab's tunic colour's, the green map being recoloured to it on upload) moved
to his colour, its saturation and value scaled, the shading kept; the leather,
skin and hair, outside the window, stay. The other players wear the green
tunic (`COOP_COLOR_SITE`: frame 0) and take their colour this way; Player 1
keeps the game's own tunic (the Red and Blue Mail stay as they are) and is
tinted only when he chose another colour than Green. Checked with 8 players
(the default colours): green (Player 1's Blue Mail), red, blue, yellow,
purple, pink, black and white tunics, each shaded as the game's.
- The players' positions for it are taken as each frame starts (game thread,
  `tunic_tick`); a draw goes to the nearest within 0.75.
Red is a deeper crimson (0x8b1a2b) than the game's heart red, so a red
player's hearts don't read as the game's own.

**Walking through each other.** Every character controller gets the other
characters as user capsules in its PhysX sweep (TouchedGeomType 1). With
player collision off, a Link's sweep skips any Link's capsule
(`COOP_CCT_SWEEP_SITE_0/1`, `cct_sweep`). Stacked Links share one spot, so the
check is "is it a Link", not "which Link".

With player collision on, Links arriving on Player 1's spot would push each
other apart, and ones left standing at a door would keep Player 1 from going
back in. So a player put on Player 1 (a spawn, a door, being brought back,
L3+R3) passes through the others (`g_pass`) until he walks off the spot
himself: 0.8 from where he was put, clear of every other Link (`pass_tick`).
Until then the sweep skips a capsule where a passing player is, and every Link
capsule in a passing player's own sweep. In side-view rooms (the camera zone
thin in z: `game_side_view`, `widescreen.c`) Links never block each other: one
jumping onto another would stand on his head.

**Doors and exits.**
- Player 1 walks in through a door (`COOP_ENTER_SITE`) and the others ride on
  him, so everyone arrives together and nobody is left in the doorway to walk
  everyone back out.
- With `coop_host_exits` on (the default), only Player 1 leads everyone out.
  An `AreaLevelOpen` (doors, loading zones) records any touching player actor
  whose `+0x43` bit 6 is clear, then plays the exit for the manager's player.
  Stairs (`AreaUpstairs` / `AreaDownstairs`) work the same way. At those checks
  (`COOP_EXIT_TOUCH_SITE`, `COOP_STAIRS_TOUCH/LEAVE_SITE`) another player's Link
  reads as one with the bit set.
- When a contact with a door ends, the door forgets its pending exit, whoever
  left (`main+0x76b20`). Another player's Link leaving doesn't make it forget
  (`COOP_EXIT_LEAVE_*`) - with `coop_host_exits` off his own touch is kept, so
  then his leaving drops it, as Player 1's does.
- **New rooms.** When Player 1's camera scrolls to a new camera area indoors,
  or he moves more than 10 units in one frame as the view turns side-on or back
  within half a second (stairs into a side-view room, or out of one), the
  others follow him (`room_follow_tick`). A jump alone isn't a new room: put
  back at a room's entry after a pit, everyone else stays where they are. The
  follow waits for Player 1 to stand
  in the room (state kind 0, no event), then puts each player more than 4
  units away on him once that player is on his own feet (put on him while the
  stairs still carry him, he would end up in the floor). For a player still
  falling the game's fall respawn would undo the move. Each
  player gets at most 10 s. A knocked-out player stands up in a new room
  indoors (`room_changed`).

**Camera areas.** Every Link gets his own camera (`actor+0x318`), and every
camera listens to the camera-area manager, which follows Player 1. A camera
whose `+0x515` is set answers a new scroll area with the "ZeldaScroll" event,
which walks Player 1 on. Indoors every camera has it set, so only Player 1's
camera answers (`COOP_CAMERA_SCROLL_SITE`). The mod renamed the ZeldaScroll
event for this. The recompiled code can't catch the game's "not found" throw
that renaming causes, so `COOP_SCROLL_SITE` leaves the event alone.
The benched Links' cameras listen too: the manager calls every camera, so
skipping a benched camera's update doesn't stop it answering, and as they never
get the level's set-up (`camera_setup_tick` is for the players in), `+0x515`
stays set, in the Field as well. The scroll event's steps: a level jump within
the level, then an event action (main+0x111400: `direction`, `speed`,
`distance`, `timeOut`) walks Link through main+0xd6eb50 into the walk-in
(main+0xd555b0: state 0x10, 2.25 a second). Answered by a benched Link's camera
right after a load, it walks Player 1 half a tile on. So "only Player 1's camera
answers" holds whenever other Links exist, benched ones too (hook 25 is an
`alone_hook` while any is benched; `tools/coop_tests/crowd.sh`: alone, Player 1
stays on the spawn and walks as with co-op off).

**The cameras' level set-up** (`camera_setup_tick`). As a level starts, the
game sets up the camera of the game manager's Link only (main+0x855040):
`+0x508` gets the level's kind (the Field is 3; houses, caves and dungeons are
below), and `+0x515` is set for a kind below 3, whose areas scroll. The other
Links' cameras would keep a new camera's 0 and 1, an indoor camera's, with two
effects on the Field:
- They scroll at every camera-area line (in front of the Trendy Game's door
  this turned Player 1 back on every step).
- A camera of a kind up to 2 that is told of a new area (`+0x4fc`, the one
  before at `+0x500`) tells the screen manager from its update (main+0xc7fd0,
  run on the camera's `+0x3b0`). The screen manager (main+0x866130) then makes
  every loaded screen outside that area fresh (main+0x8e5e60): a room change,
  where the rooms left are new when you come back. Player 1's camera never does
  this on the Field; another's would at every camera area Player 1 steps into,
  and what had been cut or lifted in the area just left comes back in view.

So each frame the other cameras get Player 1's camera's `+0x508` and `+0x515`.
Indoors nothing changes: they keep the scroll flag (still skipped), and a kind
up to 2 does what their 0 did.

The kept box's sides (`COOP_KEEP_BOX_SITE`) are offsets from its centre, west
and north negative: `keep_reach` takes each out to the reach to the other
players, away from the centre.

**A-button actions** (lifting, throwing, opening chests, talking, reading).
- An object that can be acted on has a DoAction component. Its update
  (`COOP_DOACTION_SITE`) checks it against "Link" (`+0x4b8`): in reach, in
  front of him, able to act. The best one of the frame goes into one slot,
  which the frame's end (`COOP_DOACTION_FRAME_SITE`) makes the current one:
  what Link's state code acts on when A is pressed (`COOP_DOACTION_GET_SITE`)
  and what the HUD's A label shows.
- With one slot, every player's A would act on what Player 1 can act on, from
  wherever that player stands. So each player has his own slots. The other players' slots are kept in
  coop.c and swapped into the game's while it works on theirs: every
  component is checked once per player, with "Link" being him for the
  check (the game's reads of `+0x4b8` give him: `rt_coop_player`, below); the
  frame's end runs once per player; and another player's own update
  (`COOP_ACTOR_EXEC_*`) acts on his own slot. A component also keeps what its
  last check found (score, "can act"), so each player's findings are put back
  into it while the game works on his.
- One taker per object: when a player's A takes something, it is nothing to
  the others for half a second (`CLAIM_FRAMES`). Two players beside the same
  rock pressing A together don't both lift it.
- Actions that play an event (a chest, a sign, talking: any type but the
  lift, 4, and a lever's pull, 3 - the player's own states) play it on
  "Link", Player 1. The Link whose A starts one waits in his "open" state for
  the event to move him on, which for another player never comes. So another
  player's A on one starts the component's action itself (`DOACTION_TRIGGER`)
  and his Link stays as he is: on a press of A made while he can act
  (`a_press_tick`; a held A would start the talk again as it ends), and as the
  game's own check allows it (`doaction_can`: the component's flags, the
  countdown after an action). Items from chests go
  into the shared inventory, and Player 1 holds the item up in the item-get
  scene, whoever opened the chest.
- **Talking.** A talk another player starts plays on Player 1 too. While it
  plays, the talker's A, B and directions reach Player 1's input as well
  (`coop_talker`, `runtime/hle/input.c`), so he reads it through and answers
  its questions himself. A talk walks Player 1 up to the one talked to with the
  walk-in state (kind 16), which puts everyone on Player 1 at a door: from an A
  that starts an event (anyone's talk, chest or sign: `talk_started`) until
  that event ends, nobody is moved (`coop_enter`, the walk-in ride in
  `coop_tick`); doors and room changes still bring everyone along.
- **Shops** deal with Player 1: the shopkeeper sells what "Link" carries. So
  the goods (`ObjShopItem`) are nothing to the other players' A. Rupees are
  shared anyway.
- "Link" is only another player for the components' checks. The camera, the
  HUD, events, saving and the camera areas still follow Player 1.

**Events** (`p1_event_tick`). While Player 1 is in an event (walked by a
cutscene, an item held up, a talk), the others get no input
(`coop_input_blocked`, which also blocks the scripted test input). Link's
state kind tells it: slot `+0x4ed`, states at `+0x1340`, kind at the state's
`+0x28`. The event kinds are the ones the game's "can he go" check
(`main+0xd58d70`) holds apart by its mask `0x4ec0000`: 18, 19, 21, 22, 23 and
26 (the check also looks past the kind for some others - 1, 3, 11 - which the
copy doesn't).

**Walk-ins.** Through a door and at a dungeon's room change Player 1 is walked
in (Link state kind 16). For the whole walk-in the others stay on him and get
no input, as in the other events (the game's "can he go" check lets that kind
go: they would walk on ahead of him into the next room).

**Event boxes.** An `AreaEventBox` (a fight room's lock, a boss's or mini-boss's
start, a cutscene's trigger) is a bare collision shape whose contact calls the
box's fire (`main+0x67210`) for any Link that walks in: a boss's start would
play once per player, and another player a step ahead of Player 1 would shut a
fight room's doors with Player 1 still in the doorway, which puts everyone back
in the room before. Only Player 1's contact fires a box (`COOP_EVENT_BOX_SITE`),
or that of a player standing on his spot (put there by an event's walk or a
door's, not moved since): a box keeps one contact (`+0x370`), the last one
begun, and fires with it the next frame (`main+0x6a980`), and with everyone
stacked on Player 1 that can be another player's.

**Collapse tiles** (the dungeons' and caves' cracked floor tiles,
`ObjDungeonCollapseTile...`). A tile checks the game manager's player in a job
of its own each frame (main+0xb01a40, x19 the tile), not in the actors' update
where the enemies' "Link" is given: within 1.35 across of its middle, the
drop starts (main+0xb005b0). `COOP_TILE_PLAYER_SITE` (the job's
`ldr x8, [x20, #0x4b8]`) gives it the player nearest it instead (`tile_player`;
knocked-out players and ones away from the map aren't taken), and the game's own
check goes by him. The job's earlier check of the player's state (main+0x3ed00,
then his +0x1568) is still Player 1's. `tools/coop_tests/floor.sh`: Player 2 put
on a Catfish's Maw tile falls through it within a second and comes back up at the
pit's edge.

**Other floors that crumble** (`AC_FLOOR`: the types `ObjHouseCollapseTile`,
`ObjKataKataFloor`, `ObjMatFaceFallFloor`, `ObjBrokenFloorLv5` - see "What an
actor is") are answered as the enemies are: while one updates with another
player on it (within 1 unit of its middle across, a step up or down) and Player
1 not, "Link" is that player (`floor_player`), logged once a floor. Not checked
in the game.

**Warp holes.** An `AreaWarpHoleEventBox` keeps a player actor whose `+0x43`
bit 6 is clear, then plays the jump and the "Where to?" menu for Player 1,
whoever stepped in. Another player's Link reads as one with the bit set
(`COOP_WARP_HOLE_TOUCH/LEAVE_SITE`). The overworld's warp holes are objects of
their own with the same check (`COOP_WARP_OBJ_TOUCH/LEAVE_SITE`, main+0xcbd3e0 /
main+0xcbd250): another player stepping in would walk Player 1 - everyone riding
on him - over to the hole and jump him in. A dungeon's warp hole back to its entrance
is an exit, which Player 1 already leads (`COOP_EXIT_TOUCH_SITE`).

**Deaths.** A Link dies by his state machine (`+0x4e0`) changing to the dead
state (0x12; 0x13 is checked with it), whose start plays the game over. Hits on
the other players, and their falls into pits or deep water (`DAMAGE_FIXED_SITE`),
come off their own hearts. With each player's own hearts, another player sent to
the dead state any other way, such as an instant kill, is knocked out instead
(`COOP_DEAD_STATE_SITE`). With "game over for everyone" his last hit is let
through, and with shared hearts a death is the game's own.

**Enemies** (`coop_targets`). While an enemy's update runs
(`COOP_ACTOR_EXEC_SITE` / `COOP_ACTOR_EXEC_DONE`; enemies are told apart by
their actor type: "What an actor is"), "Link" is the Link it targets; Player 1
again after.

*How "Link" is given* (`rt_coop_player`). The game reads "Link" from its game
manager's player slot (`[GAME_MGR]+0x4b8`). Every 64-bit load at `+0x4b8` in the
main program - 696 in 1.0.1, 531 of them with the game manager as their base as
a pass through each function sees it, the rest with a base it couldn't follow;
no `ldp` reaches it - is listed in
`runtime/game_addresses/coop_player_reads_v1_0_1.h` (made by
`tools/coop_player_reads.py` from the game's main) and replaced
(`runtime/gen/patches.cpp` `player_read`, `tools/patches.py` `_player_read`: both
read that file) by a call that loads the slot and asks
`rt_coop_player(base, value)`. It gives the Link the updating enemy goes for
(`g_as_link`, set by `actor_exec_begin`, cleared by `actor_exec_end`) only on
the game thread and only when the base is the game manager; any other read -
another thread's, outside an update, co-op off, another object's `+0x4b8` -
gets what the slot holds, Player 1. The slot itself is never written: a worker
job reading "Link" during an enemy's update sees Player 1. The A-button checks
(`doaction_each`) give "Link" the same way. The 11 sites that are hooks already
(the placement's, the collapse tile's, the Like Like's nine) aren't patched:
they decide for themselves, at the read, for an object that asks outside its own
update - the Like Like's states (`COOP_LIKELIKE_SITE_0..8`: x19 holds the Like
Like) and the collapse tiles' job (`COOP_TILE_PLAYER_SITE`, x19 the tile). Which
register holds the object differs at each, so they can't be told from the code's
shape alone.

An enemy's components update on their own (the owner at `+0x48`). The one it
reacts to the player with keeps "Link" (`Zombie:ReactionComp +0x278`), so the
target is given in its reaction component (its life and reaction:
`ENEMY_LIFE_VTABLE` and its kin) and in its effect player too (see "What an
actor is"), not in the others (collision, animation): Player 1's sword hits it
whoever it targets. The reaction component also reacts to hits by "Link": it
sees the nearest player (`nearest_player`), not the one the enemy stays on, so
another player's hit knocks an enemy back from where that player stands.

The clingers are different: a Gel (`EnemyMiniZol`) and the Zols (`EnemyZolRed`,
`EnemyZolGreen`) go for the player they are on (`clinger_target`). A player one
lands on (within `CLING_REACH`, 0.5, on the ground with it) is its target, kept
while he is up and within `TARGET_ENGAGE`; past that, another player has to be
clearly nearer (1.5x). The nearest isn't enough: a Zol hops a set length, and
hopping from right on Player 2 it lands past him, by a Player 1 beside him. A
clinger's reaction component goes by that target too, not the nearest: it steers
the hops, and each hit knocks its target back past the others. So a hit from
another player knocks it back as from its target's side
(`tools/coop_tests/zol.sh`, `zolhit.sh`). The rules for other enemies:
- An enemy targets the nearest player who is up.
- Within `TARGET_ENGAGE` (6 units, about 4 tiles) it keeps him until he is
  knocked out, so an attack, a wind-up or a boss pattern plays out on one
  player - unless, after `TARGET_LOCK`, another player is right at it
  (`TARGET_MELEE`, 2.5 units) and clearly nearer (1.5x): the Armos Knight's
  room is smaller than 6 units across, and he would keep a player in the doorway
  he can't step into while the ones hitting him go ignored
  (`tools/coop_tests/armos.sh`, `tools/coop_tests/armos_fight.sh`;
  `LARECOMP_COOP_TRACE=EnemyDeguArmos` logs where he goes). Alone he follows
  Link, stops 1 to 1.5 units off him and slams every 10 s or so.
- A player away from the map for a moment (y below -500: fallen through it,
  being moved) isn't targeted.
- Otherwise it keeps him `TARGET_LOCK` (6 s), plus `TARGET_GRACE` (2 s) after
  a fight. After that it changes only to a clearly nearer player (1.5x).
- Enemies more than 30 units from everyone are left alone.

**Blade traps** (`ObjBladeTrap`: named as an object, not an enemy) are
`AC_TRAP`: in a trap's update and its reaction part's (`BladeTrap:ReactionCom`),
"Link" is the nearest player within 0.75 of its row or column (`trap_target`),
nobody: Player 1. Checked in Catfish's Maw 07E (a trap in each corner):
Player 2 put in line with the top two, Player 1 in the middle - both go for
Player 2 at once and hit him within 20 frames.

**Thrown objects.** A lifted object (a pot, a rock, a bomb: an `ACT_LIFT`
action) asks for "Link" in its own update, and flies the way he faces when
thrown (the pot's update, main+0xb27da4, through main+0xd56b80). The object
another player lifted last (`doaction_get`: `carried_by`) has him for "Link"
while it updates (`carrier`: by its address and its name, 5 minutes at most).
Checked in Marin and Tarin's house: Player 2 lifts a pot facing west, turns east
and throws - it flies east; Player 1 the same.

**The hookshot and the boomerang.** Each Link has his own (`PlayerHookshot`,
`PlayerBoomerang`: actors the player creator makes with him, `g_creating` set).
The hook reads "Link" in its own update as it hits something: another player's
own items (`AC_PLAYER_ITEM`, `player_item_made` as the creator makes them,
`g_items`) have him for "Link" in their updates (`player_item_of` in
`actor_exec_begin`).

*Why nobody plays a Link made in play.* The hookshot of a Link made in play goes
through enemies (his sword hits); any level load puts it right. That is why the
others' Links are made as the level loads, benched, and woken as players join
("Drop-in"). Only with co-op turned on in play, with no load since, is one made
in play. What the load gives is not known; what is:
- Not activation (the actor's virtual `+0xc8`, `main+0x1e8d0`: flags `+0x40 |=
  0x700`, and its components'). A Link made in play lacks it, and `coop_join`
  activates him and his items (`activate`): the hook still goes through.
- An enemy is hurt by the hook's attack collision (the engine's generic one, made
  at `main+0xd81244`, at the hook's `+0x2c8`), not its ray (`main+0xd69f10`,
  filter `[hook+0x4fc]` = 0x810200d5: surfaces only). Each attack / damage
  component has a contact callback (call operator `main+0xd76c0`) calling its
  contact handler `main+0xd67d0`. Made at a load, it runs on the hook's component
  and on the enemy's damage component (the same class, vtable `0x7001b5aef8`);
  made in play, only on the hook's: the engine never delivers the pair.
- The hook's chain (hook, component, collision object `[comp+0x170]`, its first
  shape `+0x28`, that shape's engine shape `+0x18` and engine actor) is byte for
  byte the same before and after the load that fixes it. The one difference from
  a working hook, the index in the engine shape's filter data (`+0x54` /
  `+0x64`), is a running count: one made in play keeps it through the load and
  then hits.
- The Link is made through the same spawn steps as any actor spawned in play
  (`main+0x83da50`, its slots `0x78` / `0x20`, flags `|= 8`, `main+0xfab540`: the
  same template as 412 other spawn sites), so it is the moment, not the path.
- No change from: running the registration again (slots `0x50`, `0x28`, `0x90`,
  `0x98`), placing him with the spawn placement's call (`main+0xd337a0`),
  switching him and his items off and on (`+0xc0`, `+0xc8`).

`tools/coop_tests/hook_join.sh <id> join|bench|start`: Player 2's hook at an
Octorok in Field_12D, stunned in all three (the Octorok wanders: look at the
frames it prints).

**Like Likes** read "Link" in their state handlers (main+0x4a64c0 to
main+0x4ab1d0, x19 the Like Like), which run outside its update: one that went
for Player 2 would fly onto Player 1 at the catch (main+0x4a9810). Its nine reads
of the game manager's player (`COOP_LIKELIKE_SITE_0..8`, `likelike_player`) get
the player it goes for (`kept_target`: `enemy_target`'s, read only), with
enemy targets on and two or more players; for anything that isn't a Like Like
(x19's type) they read as the game does. Checked (`tools/coop_tests/likelike.sh`):
Player 2 is hit, caught (state kind 23) and held about 3 s, then spat out; the
Like Like stays on him, Player 1 doesn't move. The game's own "Did...did that
thing eat it?!" follows (the shield is shared).

**Cut grass and thrown rocks.** On the Field the game makes a level object
again (grass, a rock) when its screen comes back into the screens it makes
around Player 1 and its actor is gone: the screens come back fresh, as on the
Game Boy. There is no "destroyed" record in the game: the thrown rock's actor
stays as a dead stub while its screen is kept, and once the screen is let go
(outside the box of screens kept around Player 1) and made again, the spawner
makes a new actor for an entry with none (its set-up: `main+0xc44a00`). Alone,
the screen made again is one well past the view. So with co-op and zoomed out:
- The view is kept inside the screens made (`zoom_room`, the boxes grown with
  the zoom: "The screens around Player 1"), and the box of screens kept
  reaches every player (`keep_reach`, `COOP_KEEP_BOX_SITE`): a screen anyone is
  in, or can see, isn't let go, so it isn't made again in view. A player can't
  be outside the screens made for long anyway: he falls through and is brought
  back (`lost_tick`).
- The other players' cameras don't reset screens ("The cameras' level set-up").
- `LARECOMP_TRACK_RESPAWN=1` logs each one made again, with SEEN when in view or
  near a player.

**Hearts** (`coop_health`).
- **Shared:** the game's one set, as without co-op.
- **Each player's own:** Player 1 keeps the game's hearts (PlayerStatus `+0x84`)
  and its HUD; the others' hearts are in coop.c. The damage patches
  (`damage_lsl` / `damage_fixed` in `runtime/gen/patches.cpp`, `DAMAGE_*` in
  `tools/patches.py`) call `rt_coop_damage_of(c, rt_damage(...),
  link)`, and a hit on players 2.. comes off their own hearts. The Link hit is
  the one the game's code holds: the enemy-hit function's x21
  (`COOP_DAMAGE_HALVED_SITE`, or the third lsl site where a version has no
  halving site), the fixed hits' (a pit, deep water) x19, the second lsl
  site's function (`main+0xd96830`) x20; the first lsl site is an event's
  "damage" command (`main+0xd7c870`) with no Link, Player 1's, as every event
  plays on him. Checked: Player 2 held in Angler's Tunnel's spikes is hit 19
  times in 25 s and Player 1 never; the Like Like's hit on Player 2 is his.
- **Halved hits:** an enemy's hit (the third `DAMAGE_LSL_SITES`) is halved by
  the game after it is computed: flag 0x6f (`main+0x8d1a30`) or PlayerStatus
  `+0x9c` negative (the Blue Clothes, a Guardian Acorn). Both ways meet at an
  `ldrh w8, [x8, #0x84]` (`COOP_DAMAGE_HALVED_SITE`) with the hit in w20, and the
  split runs there, so every player's hit is halved as Player 1's is.
- **Gains:** hearts the game's set gains go to every player who is up: a
  heart, a fairy, a potion, a container. `COOP_HEAL_SITE_0/1` read the uncapped
  total, and `PLAYER_MAX_HEALTH` is re-read.
- **Out of hearts** (`coop_knockout`): knocked out (the default) or a game over
  for everyone.
- **Knocked out:** the player lies in the `down_lp` animation (`PLAY_ANIMATION`
  on his event component, played again after each of his own updates) with a
  breathing "Zzz" bubble over him. Another player holding A beside him (within
  1.6, height too: in a side view a player swimming above him had the prompt)
  for `coop_revive_s` seconds revives him with 30% of the maximum and 2 s
  of no damage (`REVIVE_SAFE`). A player holding A there stands still (his
  stick and d-pad read 0: `coop_reviving`), and beside a knocked-out player
  his A is the revive's, not the game's (`coop_revive_reach`; the revive reads
  it as held on his controller), so a boulder there isn't lifted. An A the revive
  took stays its own until let go. A hit on him stops it (`revive_hit`): the
  progress is lost, and his A counts again only once he lets go of it. An
  "(A) Revive" prompt shows under the knocked-out player while someone who is up
  is beside him and nobody holds A (`coop_revive_prompt`), its button as the
  game's prompts show Switch A (`confirm_glyph`: an Xbox pad's B, a PlayStation
  pad's circle by default); two on one spot are stacked, each moved below the one
  it overlaps at most once (moved until clear, a rounding could loop for ever).
- **Knocked out in spikes:** a knocked-out player isn't knocked back again
  (`dead_state`: a change to a state of kind 11 stays undone; the hit that
  knocked him out plays out), and three hits that would cost him hearts, each
  within 1.5 s of the last (`DOWN_HITS`, `DOWN_HIT_FRAMES`; the spikes hit every
  30 to 60 frames), put him on Player 1's spot (`down_move_tick`): his state
  changed to the first of kind 0 through the game's own change
  (`COOP_DEAD_STATE_SITE`'s function), then taken off the map half a second and
  put on Player 1 as a player lost below the world is. (Moved while knocked back
  or falling, his state puts him back in the spikes, and writing every copy of
  his position crashes: one of those holds a pointer then.) For 2 s after, hits
  don't count (the spikes' last contact follows him), and one already on Player
  1's spot isn't moved. Hits with an enemy within 8 units of him in the last half
  second don't count either (`down_enemy_note`, as enemies update), nor does a
  knockback with nothing off: they do him nothing, and Player 1's spot may be by
  that enemy. Checked in Angler's Tunnel's spike room (06B).
- **Time unhurt after a hit:** the game's enemy-hit function takes the hit off
  its hearts and then, only for a hit of 1 or more (`main+0xd4c788`: `cmp w24,
  #1; b.lt`), runs what follows a hit for the Link hit - his controller's rumble
  and the time he can't be hit again (his `+0x1e80`). So the game sees another
  player's hit at its real size and reads its hearts as that much more
  (`COOP_DAMAGE_HALVED_SITE`, case 49): it takes nothing off them, and each Link
  gets his own time unhurt as Player 1 does. Told 0, the same contact would hit
  him again on the next frames.
- **Getting up:** a hit that knocks a player out leaves him in the knocked-back
  state (kind 11), which never ends under the lying pose. The pose waits for his
  state to be back at kind 0 (`sleep_tick`), and isn't played again after his
  update while it isn't (`coop_actor_updated`).
- **Left behind:** a knocked-out player stands up in a new room indoors, and
  after 30 s out of the camera's view (`LEASH_DOWN`), when he is also put on
  Player 1.

**HUD** (`runtime/ui/coop_hud.mm`).
- **Layout:** a "P1" tag beside the game's hearts, and the other players'
  heart rows in a corner (`coop_hud`), with no panel behind them, in their
  colours (`coop_heart_colours`, which tints Player 1's game hearts too:
  `texpatch.c`).
- **Corners:**
  - 3 rows (4 with 7 other players) go in the chosen bottom corner, the rest
    in the other one,
    from its bottom up (Player 5 in the corner, 6 above him), in the corner
    itself. While the game's "Now saving." note shows - for 2 s after a save
    (`g_save_frame`, set by `fs.c`'s commit; a warp's autosave showed it from
    20 to 70 frames after) - they move above it.
  - Top right is a single column below the X/Y items, the rupee count and the
    compass.
  - Bottom right moves up above the "Now saving" note and the run timer.
- **Zzz bubbles:** projected from Player 1's camera (`host+0x318`, else the
  one seen at `COOP_CAMERA_SITE`), with the zoom's field of view. A player
  out of view has his bubble pinned to the screen's edge on his side, with a
  rim in his colour (`player_screen`). The revive bar is green on a dark
  track, so it shows on the white player's bubble. The HUD (the UI thread)
  projects with Player 1's Link and the view camera as the frame starts
  (`g_hud_host`, `g_hud_cam`, set in `coop_tick`), not as the game thread has
  them mid-update (an enemy's update points the player slot at its target).
- **Hidden** on the pause menu's Items and Map pages.

**Camera zoom** (`coop_zoom`, `coop_camera_fit`, `coop_zoom_fit`, `zoom_tick`).
The zoom `g_zoom` is how many times further the view reaches. The base is 1.0
to 1.6 in 0.1 steps (Camera zoom, Normal to Out 60%; default Out 50%). With
"fit everyone" on, the camera zooms out further until every player who is up
is inside 70% of the view (`back_need`), up to "Fit up to" (Out 10% to Out
200%: 1.1 to 3.0; default Out 100%, 2.0; past it the overworld makes and draws
much more, for a strong PC, as the option's description says), eased in and out,
and never closer than the base. Out of play it is 1. The sky and sea margin
(`rt_skysea_margin`) grows with it (`coop_camera_reach()`).
- **On with co-op, always, or off** ("Zoom out", `coop_zoom_mode`, `zoom_on`):
  With co-op (the default) zooms with 2 players or more, so a game alone keeps
  the game's own camera. Always zooms playing alone too: of the co-op hooks only
  the zoom's run then (`alone_hook`: `COOP_CAMERA_SITE`, `COOP_CULL_SITE`, the
  three boxes of screens, the shadow map's box; the actors' updates only for
  `LARECOMP_COOP_TRACE` / `LARECOMP_TRACK_RESPAWN`). With no other player
  fit adds nothing (its rows show only with co-op). Off: 1 with co-op too. The
  section is shown without co-op ("Camera", under Players); hidden on 1.0.0.
  Switched off in play the zoom goes to 1 at once (eased, it would widen the view
  for seconds over screens no longer made), and `COOP_CAMERA_SITE` runs once more
  alone to put the camera's own values back.
- **Who counts:** players who are up, not one lost below the world (parked at
  y -1000 he would take the zoom and the boxes of screens to their largest).

**On the Field the camera is moved back** (`camera_back`, at
`COOP_CAMERA_SITE`, right after the camera's view matrix is set). The view
camera's eye (its node, camera `+0x510`, position at `+0xb0`; the culling pass
builds its own view from it) goes back along the view's back axis by Player
1's distance from it times `g_zoom - 1`, and so do the view matrix (`+0x580`)
and the renderer's copy of it (`x24 +0x20`). The eye's move is taken off
again as the next frame starts (`camera_back_undo`, from `coop_tick`, before
the camera's update): a camera that goes on from where its eye is (the walk in
through Angler's Tunnel's door glides it) would go further back every frame. With
it, by the same distance (each the game's own value plus the move, the game's own
again at 1, and put back to the game's own as the next frame starts too):
- the far plane (`+0x56c`): the far ground is cut off without;
- the shadows' reach (`+0x560`, `+0x350`, `+0x734`, 24 each): past it a wedge
  of the ground is all in shadow;
- the tilt-shift's focus (`qol.c` `rt_tilt_focus_add`: the post-process
  object's `+0x40` and `+0x80`, 26.5): Player 1 would be blurred and the band
  shown sharp near the screen's bottom.

These are kept for the camera they're in (`g_back_cam`): when the view camera
changes, the last one gets its own values back first (`camera_back_put`), and
so does the camera as play ends. They are put back as each frame starts
(`camera_back_undo`) as well: the camera eases some of them itself, and from
the moved values it never settles where it eases them to - an event waiting for
the camera to get there (the ghost's grave) would wait for ever
(`tools/coop_tests/grave.sh`).

**The culling pass gets the move too** (`COOP_CULL_SITE`, `camera_cull`).
The culling pass (main+0x8529b0) builds its view from the camera's eye and
far plane and runs once per world step; the move is made once per drawn
frame, in the view's set-up (main+0x10540, where `COOP_CAMERA_SITE` is), and
each controller read - once per step - takes it off. At 60 fps the pass
runs after the set-up. In the game's 30 fps mode (two steps a frame: the
frame pacer holds it there when frames don't fit 60) the first step's pass
runs before it, with the eye and far plane as the game left them, and would cull
for the view the game has without the zoom: zoomed out, enemies and objects past
it flicker or stay gone until moving. The hook, as the pass reads the camera,
puts the kept values back as last moved and moves the eye back along the view's
back axis by `g_back` when it isn't already (at 60 fps it is: nothing changes);
the next step's read takes it off as it does the set-up's. At 3x, 30 fps draws
the same scene as 60 (2,577 and 2,580 draws a frame at the save's start; 1,960
without the hook).

A view matrix the game hasn't set again since it was moved isn't moved again
(`g_m14_wrote`): only what the frame's start took off (the eye, the kept
values) is put back. While the pause menu is up the game leaves the matrix as
it was; moved again each frame it would go (zoom - 1) x 24.8 further back a
frame, and the game hangs once a file is loaded from the menu.

**The shadow map's box** (`COOP_SHADOW_BOX_SITE`, `shadow_box`). The game
draws one 2048 x 2048 shadow map a frame (a depth-only pass), and a
screen-space pass (704 x 396) looks each pixel up in it through a matrix in
the scene's constants. main+0x10540 makes a world box around Player 1 each
frame (his position plus a box kept relative to him: about 34 x 16 x 33 on
the Field; or the union of a list of objects' boxes) and stores it in the view
(`+0x200` min, `+0x210` max; the same values to a second view at
main+0x11228). main+0x100a460 fits the map to it: it turns its corners into
the light's space and makes their bounds the light's projection;
main+0x1009f30 then makes the lookups' matrix from it (the renderer's "View" `+0x2a0`).
Zoomed out, the view reaches past the box: the shadows at its edge run on as
dark diagonal stripes across the far ground, and past it nothing casts one. The
hook (on main+0x109b8, the store) grows the box across and deep by `g_zoom` as it
is made, as much as the view grows, so the map covers what the view shows (its
height stays). It has to be grown where it is stored: everything that reads it
then has the same box (grown only at the fit, the map doesn't match the lookups,
and from 2x most of the ground loses its shadows). At 3x the map holds the whole
view's casters at a third of the scale, and the shadows stay put from frame to
frame while walking. It costs nothing measurable: the game draws every caster
into the map anyway (the same draws a frame with and without it, GPU time within
0.2 ms). Checked clean at 1.6 to 3.0, and at 2.6 in a 16:9 window.

**Indoors** the field of view is widened instead (`rt_fovy` multiplies its tangent
by `coop_camera_zoom()`, the culling pass's too). On the Field that would run the
view's top edge toward the horizon: each step out needs far more of the world
made and drawn (at 2.5 the game's own thread, single-threaded, took 13 ms a frame
and its frame pacing held 30 fps). Moved back, the view grows evenly: 3x takes
that thread 6.6 ms with the game's own box, 11 ms with a player 40 away.

**The screens around Player 1** (`COOP_LOAD_BOX_SITE`, `COOP_KEEP_BOX_SITE`,
`COOP_ACTIVE_BOX_SITE`, `zoom_room`, `box_tick`, `active_box`). A level's
screens (on the Field 15 x 12 units each, `Field_01A.leb` .. `Field_16P.leb`)
are handled each frame by main+0x85c280, with three boxes centred on Player 1:
- A screen meeting the first gets its objects made: tall grass, grass, rocks,
  trees, enemies, and its ground (`MapStatic`, one per screen). The size comes
  from a table by the level's kind (main+0x1701e40; the Field, kind 3: 75 x
  60, which is 7 x 7 screens).
- One outside the second (90 x 72) loses them again.
- Only those meeting the third are active: their ground solid, their objects
  running (actor flag `+0x40` bit 1). It's much smaller (main+0x1701ed4 by the
  screen's type, plus a screen around another point: about 4 x 3 screens).

Zoomed out, the view would reach past the screens made (bare earth where tall
grass goes, further out the sky's black), and another player in view, one screen
past the active ones (north of Player 1 most of all, where the view reaches
furthest), would fall through the ground. With co-op on the Field:
- **The active box takes in every player** (`active_box`), and the screen
  around each, so a player stands wherever the view lets him be. (Every screen
  made can't be active: 13 x 13 screens' objects running held 30 fps at 2.5.)
  Only in play, and only players inside the screens made: as a file loads the
  Links stand at the map's origin or where they were in the level before, and
  taken in, the box wakes much of the Field at once and the game runs out of
  memory (`[heaps] standard allocation FAILED`).
- **The first two boxes grow with the zoom** (`g_box`, 1 to `BOX_MAX` 2 in
  0.25 steps, `box_tick`): the smallest that covers the zoom wanted, grown at
  once, shrunk after 5 s of wanting less. Without a camera or Player 1 yet (a
  file loading) they stay as they are (read as "too small", no room would make
  13 x 13 screens during the load).
- **The zoom stays inside the screens made** (`zoom_room`): points along their
  edge (the screens the first box meets, less 2 for a tall grass patch's
  reach), on the ground at Player 1's height, are put through the view, and the
  zoom is held below the one at which the first comes into view, at once, not
  eased. It uses the box whose screens are made by now (`g_box_ready`, 90
  frames after it grew; they come about 40 frames on), so as players spread the
  zoom stops for a moment (2.5 with a player 40 away), then goes on.

The dark ovals still seen far out at Ukuku Prairie are holes in its ground:
they're there at the normal view.

**What an actor is** (`runtime/hle/coop/targets.inc`). An actor
is told apart by the type it was made as, an enemy's part by its class, both
kept as they are made:
- Every actor class's constructor goes through the actor base class's
  (`main+0x1bdb0`, 349 callers), which copies its spawn info's key and type
  into it (`+0x98`, `+0xa0`). `COOP_ACTOR_TYPE_SITE`, its store of the type,
  keeps the actor with both; the actor base class's destructor
  (`main+0xfa7970`: `COOP_ACTOR_GONE_SITE`) forgets it. This covers every
  actor however it is made: the factory's, and the bosses and mini-bosses
  their builders make outside the factory's own call (Master Stalfos, Gohma,
  Hooker in Catfish's Maw; Rola, Hiploop, Dodongo, the Tail Cave boss) -
  hooks at the factory (`main+0x8f64d8`) or at the actor manager's add
  (`main+0xfab540`) missed those. A lookup checks the actor's own key and type
  still match.
- The kinds come from the game's own type table (`ACTOR_TYPES`,
  `main+0x1bcc898`: 0x58 bytes a type, `+0x50` its name, read once): the
  `Enemy...` types are enemies, `EnemyZolGreen`, `EnemyZolRed` and
  `EnemyMiniZol` cling, the four floors above crumble, `ObjBladeTrap` is a
  trap, and the Like Like and the shop goods are their types.
- An enemy's parts that go by "Link" are its reaction component - every one,
  an enemy's, an object's (a Blade Trap's), an NPC's, is built through one
  base class constructor (`main+0x12fae0`: `COOP_PART_SITE_0`, as it stores
  its class) and ends in one destructor (`main+0xeb410`:
  `COOP_PART_GONE_SITE_0`) - and its effect player (`TailorPlayer`: built in
  place twice, `COOP_PART_SITE_1` / `_2`; destructor `main+0xe3b510`:
  `COOP_PART_GONE_SITE_1`), whose "Link" read (`main+0xe4ffa4`) compares
  Link's zone with its owner's to decide whether its effects play. Only one
  whose owner is an enemy or a trap counts.
- The table is started afresh when the player count changes: with co-op off
  these hooks don't run.

Names don't tell them apart: the Stalfos's and the final boss's shadow parts
(`...:Shadow`, `EnemyShadow`) look like enemies and aren't, the final boss's
forms (`Lv9EnemyShadowGanon-...`) are and don't look it.

**The co-op hooks' own cost.** The actor update hooks (`COOP_ACTOR_EXEC_*`)
run for every actor and component every frame, about 21,000 a frame with the
screens made out far. So what an actor is is kept as it is made (`actor_made`, a
4-way table by address, its key and type checked) and the game thread check runs
once per thread. Measured on 2026-11-13 (i7-13700K, the seed's start on the
Field, standing; the game thread's CPU time a frame from `LARECOMP_LOG_PACE=1`;
the co-op hooks' calls counted, and one call in 256 of every hook timed), before
the benched Links and the December 2026 upstream merges:

| | game thread CPU a frame | co-op hook calls a frame | a hook call |
|---|---|---|---|
| alone, zoom off | 1.36 ms | 7,662 | about 31 ns (0.24 ms a frame) |
| alone, "Zoom out" Always (1.5) | 1.72 ms | 7,640 | |
| 4 players, zoom 1 | 1.75 ms | 6,226 | |
| 4 players, zoom 2 | 2.95 ms | 6,363 | about 79 ns (0.5 ms a frame) |
| 4 players, zoom 3 | 4.82 ms | 8,230 | |

All held 60 fps. Alone, with co-op off, the hooks still cost about 0.24 ms a
frame of the game thread (their sites run, and return at once) - about 1.4%
of a 60 fps frame here; a slower CPU pays more. That is the hook sites' dispatch
itself: the call from the game's code into `rt_hook`, the site's lookup
(`hook_id`'s cache), the switch. Taking it away with co-op off would need the
code generator (`runtime/gen/`) to check a flag at each site before the call: not
done. The zoom is the larger cost. Not measured on a weaker machine.

**Effects sized for the game's own view.** Those drawn as a mesh around the camera
would show their edge in a wider view: `widescreen_effect_stretch`, which widens
their viewport for wide windows, stretches it by the zoom too, both ways
(`exec.c`, `renderer.m`): the fog ring, haze layer and light shafts of the
Mysterious Woods, and the dungeon darkness (`LARECOMP_NO_ZOOM_STRETCH=1` shows
the fog's oval edge). With the camera moved back the woods' fog is a mesh around
Player 1, not the camera, and its near side shrinks more than its middle: it is
stretched by 1 + 1.6 (zoom - 1) then. Two aren't drawn moved back past 1.05
(`widescreen_effect_hidden`, both renderers): Yarna Desert's warm haze, a disc
around Player 1 (fragment shader `16c48ff5e6bcfea3`) that refracts the picture
behind it, so stretched it ghosts a copy of the rocks over the water; and the
woods' fog seen from outside them (`39ae199ddc1701dc`: a box of fog over their
edge, 18 vertices reading the depth, not drawn inside), whose sides would show as
a flat blue band from Mabe Village. Checked at Out 50%, Out 60%, 2 and 3; the fog
in 16:9, 21:9 and 32:9.

**Indoor zoom.** In any level but the Field (houses, caves, dungeons) the zoom is
"Indoor zoom" (`coop_zoom_indoor`, Normal by default), without fit. The game
draws only the room its camera frames, one screen: zoomed out, a room sits small
in black (`tools/coop_tests/zoom_audit.sh`, 2.0 at 40 places). The interior
backdrop (`BACKDROP_HASHES`) is stretched by the zoom both ways, so a raised
Indoor zoom shows the game's own soft glow out to the edges.

Outdoors no effect showed an edge at 2.0; at the island's east coast (Tal Tal's
east, Yarna) the sea ends in the far corner from about 1.7 (where the world
ends).

**Bring back players off screen** (`coop_leash`, `leash_tick`). A player out of
Player 1's view for 3 s (`LEASH_FRAMES`) while standing (kind 0), or for 10 s
whatever he is doing (`LEASH_ANYWAY`), is put on Player 1. A knocked-out one
waits 30 s (`LEASH_DOWN`), then is revived and put on him. Nothing happens
while Player 1 is in an event. A player more than 30 units away who isn't
brought back is logged every 10 s with the reason.

**Players lost below the world** (`lost_tick`). On the Field only the screens
around Player 1 have solid ground (see "The screens around Player 1": the active
ones take in every player, so this is for a player who gets past the screens
made). Another player past them falls through, and the game puts him back on the
spot he fell from, where he falls again, for good; a teleport doesn't stick
while he falls (the game sets his position). A player whose height drops 8 below
where he last stood (a ledge is a few units) is lost and taken off the map, and
2.5 s on (`LOST_AWAY`) put on Player 1, with bring-back on or off.
While he falls he's below the ground; as the game stands him up
where he fell from, he's parked out of sight (y -1000, his update not running)
until it's time, then put on Player 1 standing, which a teleport needs.
Teleports (`ride_on_host`) also set the Link's safe spot (`Link+0x1b40`, where
the game puts him back after a fall). Only on the Field: elsewhere the ground
is all there, and swimming down or a long ladder in a side-view room drops a
player 8 too. Forgotten at a spawn and as play ends (`lost_forget`).

**The save's restart point** (`COOP_RESTART_SITE`). Without it a file saved with
another player far away restarts Player 1 on that player's spot, or falling for
ever if that player had fallen through the ground.
- The save copies the restart point (file `+0x559c`) from the scene: the
  game manager's `+0x4a8` is the game state machine, `main+0x11b70` gives
  its scene (`+0x88`), and `main+0xdfc710` -> `main+0xdfcb90` copies the scene's
  `+0x680` (the spot, snapped to 0.75) when its `+0x694` is set, else `+0x660`
  (the arrival point).
- Each Link's update (`main+0xd355c0`, x19 the Link) looks up the scene
  (`ldr x1, [x20, #0x4a8]` at `main+0xd35778`, then `main+0x11b70`) and,
  standing on safe ground, writes its own spot into `+0x680` (and its facing
  `+0x690`, `+0x694` set): every Link does, so the last one updated would win.
- At `COOP_RESTART_SITE` another player's Link finds no scene, and the game's own
  path for none (`cbz` at `main+0xd35788`) skips that part of his update: only
  Player 1's keeps the restart point, as alone. Checked with
  `tools/coop_tests/savetest.sh`, with 2 and 3 players.

**The game's countdown** (Dampé's timed chamber challenges, `Dg_TimeCount`)
sits in the bottom left, where the hearts go. With co-op on, its pane
`N_Time_00` moves to the bottom centre. That is 4 bytes of
`region_common/ui/Game.arc`, found by name (`coop_romfs_patch`) and laid over
the game's reads of it by the RomFS index's patch list, while co-op is on
(the patch's `on`).

## Hook sites (v1_0_1)

| Site | Address | Instruction | coop.c |
|---|---|---|---|
| COOP_CREATE_SITE | 0x700083a470 | str x28, [sp, #-0x40]! | the creator, once per player (case 0) |
| COOP_ZONE_SITE | 0x700083a678 | bl main+0x83afa0 | zone set-up skipped for the extras (1) |
| COOP_DUP_SITE | 0x700083ab64 | cbnz x0 | a second Link let through (2) |
| COOP_PLACE_SITE | 0x700085d5f0 | stp x22, x21, [sp, #-0x30]! | every player on the spawn (3) |
| COOP_PLACE_PLAYER_SITE | 0x700085d610 | ldr x20, [x19, #0x4b8] | the Link placed (4) |
| COOP_SPAWN_CHECK_SITE | 0x70008ec4f8 | ldr x0, [x22, #0x208] | skipped when its object is gone (5) |
| COOP_CTRL_SITE | 0x7000d35ae4 | ldp x22, x26, [x8] | each Link's controller (6) |
| COOP_COLOR_SITE | 0x7000d35760 | blr x8 | tunic frame per player (7) |
| COOP_ENTER_SITE | 0x7000dd4950 | sub sp, sp, #0xa0 | Player 1's walk-in, the others ride (8) |
| COOP_SCROLL_SITE | 0x70000bc628 | str x8, [sp] | left as it is (9) |
| COOP_PAD_STATE_SITE | 0x7000015e5c | b.ne | the controller manager's player limit (10) |
| COOP_APPLET_SITE / _SINGLE | 0x7000881ebc / ee4 | strb | applet player count (11, 12) |
| COOP_CCT_SWEEP_SITE_0 / _1 | 0x70012a88c8 / 89d0 | cbz x8 | Link capsules skipped (13, 14) |
| COOP_ACTOR_EXEC_SITE / _DONE | 0x7000facbf8 / bfc | blr x9 / ldr x8, [sp, #8] | enemy targets, sleep pose (15, 16) |
| COOP_CAMERA_SITE | 0x7000010908 | ldr x8, [x23, #0x2a8] | camera for the bubbles; moved back on the Field (17) |
| COOP_HEAL_SITE_0 / _1 | 0x70008d0a5c / 0x70008a39d4 | strh w8, [x9, #0x84] | hearts gained (18, 19) |
| COOP_EXIT_TOUCH_SITE | 0x7000076f5c | ldrb w9, [x23, #0x43] | door touch (20) |
| COOP_STAIRS_TOUCH / LEAVE_SITE | 0x70000617e0 / 1640 | ldrb w8, [x8, #0x43] | stairs (21, 22) |
| COOP_EXIT_LEAVE_SITE / _CLEAR | 0x7000076aa0 / acc | stp x20, x19 / bl main+0x76b20 | door contact ends (23, 24) |
| COOP_CAMERA_SCROLL_SITE | 0x70000bbdcc | ldrb w8, [x19, #0x515] | only Player 1's camera scrolls (25) |
| COOP_DOACTION_SITE | 0x70000ea240 | sub sp, sp, #0x60 | a DoAction component checked for each player (26) |
| COOP_DOACTION_FRAME_SITE | 0x70000e8be0 | stp x20, x19, [sp, #-0x20]! | each player's current DoAction (27) |
| COOP_DOACTION_GET_SITE | 0x70000e8d90 | stp x20, x19, [sp, #-0x20]! | one taker per object (28) |
| COOP_EVENT_BOX_SITE | 0x7000067210 | str x19, [sp, #-0x20]! | an event box fires for Player 1 only - or a player on his spot (29) |
| COOP_WARP_HOLE_TOUCH / LEAVE_SITE | 0x700008c5ac / c410 | ldrb w8, [x8, #0x43] | warp holes (30, 31) |
| COOP_DEAD_STATE_SITE | 0x7000d34660 | sub sp, sp, #0x30 | another player's death is a knock-out (32) |
| COOP_LOAD_BOX_SITE | 0x700085c430 | adrp x23 | the box whose screens are made, grown with the zoom (33) |
| COOP_KEEP_BOX_SITE | 0x700085c628 | ld1 {v0.s}[1], [x23] | the box whose screens are kept, the same (34) |
| COOP_ACTIVE_BOX_SITE | 0x700085c848 | fsub s8, s0, s3 | the active screens' box takes in every player (35) |
| COOP_WARP_OBJ_TOUCH / LEAVE_SITE | 0x7000cbd42c / d290 | ldrb w8, [x8, #0x43] | the overworld's warp hole objects (36, 37) |
| COOP_SHADOW_BOX_SITE | 0x70000109b8 | stp q1, q0, [x8, #0x200] | the shadow map's box grown with the zoom as it is stored (38) |
| COOP_TILE_PLAYER_SITE | 0x7000b01c70 | ldr x8, [x20, #0x4b8] | a collapse tile measures the player nearest it (39) |
| COOP_LIKELIKE_SITE_0..8 | 0x70004a65f4, a7040, a7fb8, a89f4, a8ce8, a9400, a9898, aac54, ab1f0 | ldr x22/x21/x9/x8, [x20 or x21, #0x4b8] | a Like Like's "Link" is the player it goes for (40-48) |
| COOP_DAMAGE_HALVED_SITE | 0x7000d4c750 | ldrh w8, [x8, #0x84] | an enemy's hit split after the game halves it (49) |
| COOP_RESTART_SITE | 0x7000d35778 | ldr x1, [x20, #0x4a8] | a Link's update looks up the scene, for the save's restart point: only Player 1's finds it (50) |
| COOP_ACTOR_TYPE_SITE | 0x700001be64 | strh w8, [x19, #0xa0] | an actor made: kept with its type (51) |
| COOP_ACTOR_GONE_SITE | 0x7000fa7970 | stp x22, x21, [sp, #-0x30]! | an actor's base destructor: forgotten (52) |
| COOP_PART_SITE_0..2 | 0x700012fb5c, 0x7000c53ac0, 0x7000e24c1c | str x8, [x19 / x20 / x22] | a reaction component, an effect player made: kept (53-55) |
| COOP_PART_GONE_SITE_0 / _1 | 0x70000eb410 / 0x7000e3b510 | sub sp, sp, #0x30 | their destructors: forgotten (56, 57) |
| COOP_CULL_SITE | 0x7000852ad8 | ldr s10, [x27, #0x568] | the culling pass reads the view camera: the move applied (58) |
| COOP_JOIN_CAMERA_SITE | 0x700083a5e4 | bl main+0xbfda0 | the scene camera's switch to a new Link's, skipped for a join (59) |

Runtime constants: `PLAYER_VTABLE`, `PLAYER_MAX_HEALTH`, `PLAY_ANIMATION`,
`COOP_SET_PLAYER`, `DOACTION_CURRENT`, `DOACTION_PENDING`, `DOACTION_COOLDOWN`
(the slots), `DOACTION_TAKE_RET`, `DOACTION_CHECK_RET` (who asks),
`DOACTION_TRIGGER` (an action started) (`runtime_v1_0_1.h`). The `case` numbers
follow the order of the `COOP_*` entries in the `HOOK_SITES` list in
`runtime/hle/hooks.c`, which is one run from `COOP_CREATE_SITE` on: a new co-op
site goes right after the last of them, and in both `patches_v1_0_*.h` tables,
`runtime/gen/patches.cpp` and `tools/patches.py`.

## Settings (Controls tab)

Right under Inputs (`coop_options` in `runtime/ui/controls_ui.mm`): with co-op
off, the Local co-op row and the Camera heading (`zoom_options`; its zoom rows
only with "Zoom out" Always). On, four headings:

| Heading | Row | Key | Default | |
|---|---|---|---|---|
| Co-op | Local co-op | coop_players | 1 | Off (1) / On (2; any count above 1 saved before drop-in is On): other controllers join with Plus in play; greyed out on 1.0.0 |
| | Tunic colors | | | shown only when the file is missing or comes with Quit to Start Screen |
| | Player N color | coop_colours | 0,1,2,... | each player's colour set (Green, Red, Blue, Yellow, Purple, Pink, Black, White); its description names his controller; red when he has none or shares the colour, with a note after the label saying which ("no controller", "same as Player 2") |
| | Player N controller | coop_pad_path_N | (none) | choose, then press a button on the controller for that player; swapped with whoever had it, remembered by device path - for a player who isn't in, the controller joins as him |
| | (the rows) | | | Player 1, the players in the game and those a controller is remembered for, Player 2 at least |
| Co-op hearts | Hearts | coop_health | 1 | 0 shared, 1 each player's own |
| | Out of hearts | coop_knockout | 0 | 0 knocked out until revived, 1 game over for all (own hearts) |
| | Revive time | coop_revive_s | 4 | seconds of holding A to revive (knocked out) |
| | Other players' hearts | coop_hud | 0 | 0 bottom left, 1 bottom right, 2 top right (own hearts) |
| | Hearts in player colors | coop_heart_colours | 1 | hearts in each player's colour, Player 1's too (own hearts) |
| Camera | Zoom out | coop_zoom_mode | 0 | 0 with co-op (2+ players), 1 always (alone too), 2 off; shown without co-op |
| | Camera zoom | coop_zoom | 5 | the least zoom, 10% steps out: 0 normal .. 6 out 60% |
| | Zoom out to fit everyone | coop_camera_fit | 1 | further out to keep every player in view (shown with co-op) |
| | Fit up to | coop_zoom_fit | 10 | the furthest fit goes, 10% steps: 1 out 10% .. 20 out 200% (3x as far); default out 100% (2x) |
| | Indoor zoom | coop_zoom_indoor | 0 | houses, caves, dungeons: 0 normal .. 6 out 60%, no fit |
| Co-op rules | Bring lost players back | coop_leash | 1 | players off screen are brought back to Player 1 |
| | Only Player 1 triggers exits | coop_host_exits | 1 | only Player 1 leads everyone out |
| | Enemies target the nearest player | coop_targets | 1 | enemies go after the nearest player |
| | Players block each other | coop_collision | 0 | the Links block each other |

The tunic colours follow the setting as the Links are drawn. The countdown's
place (`coop_romfs_patch`, a few bytes of the game's own `Game.arc` while
co-op is on) is fixed when the game boots: after turning co-op on or off, it
moves at the next Quit to Start Screen.

## Tests

Address tables: `python tools/test_game_addresses.py`, and with game files
`--game v1_0_1=<extracted>` checks every hook's instruction word. It also checks
that a version with co-op has every `COOP_*` address (one left at 0 drops its
hook), and `tools/version_map.py` keeps the 1.0.1 tables' own values for what
1.0.0 doesn't have (0 there). The scripted runs named below are in
`tools/coop_tests/` (its README: the save seed they start from, hiding real
controllers); their logs and frames go to `build/`.

Test switches (environment):

| Variable | |
|---|---|
| `LARECOMP_COOP=<n>` | the player count, without touching the settings |
| `LARECOMP_COOP_LOG=1` | `[coop]` lines: Links made and placed, hits, knock-outs, exits, target changes, positions every 30 frames |
| `LARECOMP_COOP_DOWN=<p>,...` | those players knocked out 2 s after they are placed |
| `LARECOMP_COOP_DOWN_AT=<frame>` | with `LARECOMP_COOP_DOWN`: at that frame instead (after a warp) |
| `LARECOMP_COOP_DIE=<p>,...` | those players sent to the dead state 3 s after they are placed |
| `LARECOMP_COOP_HP=<p>:<q>` | player p's hearts set to q quarters 2 s after he is placed |
| `LARECOMP_COOP_AT=<frame>:<n>` | the player count changed to n at that frame, as from the menu (late controllers) |
| `LARECOMP_INPUT_P2..P8=<frame>:<button>:<frames>,...` | scripted input for players 2..8, as `LARECOMP_INPUT` |
| `LARECOMP_COOP_MOVE=<frame>:<p>:<x>:<y>:<z>[:hold]` | player p put there at that frame (left far away); `:hold` keeps him there |
| `LARECOMP_COOP_ZOOM=<factor>` | the camera zoom forced (`tools/coop_tests/zoom_audit.sh`) |
| `LARECOMP_COOP_TRACE=<name prefix>[,<another>...]` | `[trace]` lines: each actor so named, its position every 30 frames (a part's: its owner's), and the player it goes for whenever that changes (alone too); an enemy and its parts: `EnemyZolRed,ZolRed:` |
| `LARECOMP_COOP_TRACE_EVERY=<n>` | with `LARECOMP_COOP_TRACE`: every n frames instead |
| `LARECOMP_NO_ZOOM_STRETCH=1` | camera-attached effects not stretched by the zoom (to see what it fixes) |
| `LARECOMP_TRACK_RESPAWN=1` | `[respawn]` lines: a rock or grass actor made again under its name (came back), where, Player 1's distance and SEEN when near a player or in view; with co-op, or alone with "Zoom out" Always |
| `LARECOMP_COOP_JOIN=<frame>:<p>,...`, `LARECOMP_COOP_LEAVE=...` | that player joins / leaves at that frame, without a controller |
| `LARECOMP_HOOKSHOT_LOG=1` | `[hookshot]` lines: what each shot's ray hit |

What was checked on 1.0.1, with the test inputs above and `LARECOMP_WARP_AT`.
The runs are from October and November 2026; after the merge of upstream's
`develop` on 2026-12-23 the drop-in, HUD / revive and online lobby runs were
repeated, and passed.
- **Players and HUD:** 2, 3, 5 and 8 players, each on his own controller, and
  players turned on at the start screen. The rows, the bubbles (also pinned to the
  screen's edge), revive prompts stacked for 4 players on one spot; neither
  bubble nor prompt over the warp hole's "Where to?" map.
- **Hearts:** a real hit knocking Player 2 out, a revive, the 2 s after it, shared
  hearts, spikes, a revive stopped by a hit, a swimming player above a
  knocked-out one (no prompt).
- **Play ending:** Game Over and Continue, quitting to the start screen and
  loading again (`LARECOMP_REBOOT_AT`), a level loaded twice: one set of Links.
- **Doors and exits:** Marin & Tarin's house, the Trendy Game with 2 and 3
  players, Player 2 held at a door, at a loading zone and at stairs, a dungeon's
  door with 4 players zoomed out, a fight room's door with collision on.
- **Dungeons and 2D:** Tail Cave's rooms, stairs into a side-view room, a fall
  into a pit (the player comes back at the room's entry, Player 1 stays), Player
  2 dropped onto Player 1's head with collision on: through to the floor.
- **Triggers:** Angler's Tunnel 08E up into the fight room 07E with 3 players;
  Lanmola's pit with the others walking in first; both kinds of warp hole with
  another player on it, then Player 1.
- **A-button actions** (`tools/coop_tests/interact_check.sh`): Player 2 lifting
  and throwing a rock and a pot, opening a chest, reading a sign, pulling Angler's
  Tunnel's lever, pushing Tail Cave 05C's block; two players at one rock.
- **Talking and shops** (Mabe's shop): Player 1 buys; Player 2's A on the goods
  does nothing; Player 2 talks to the shopkeeper, closes the talk with his own A,
  and stays where he stood.
- **Enemies:** the graveyard's zombies, spear Moblins, Zols, a Like Like, blade
  traps and the Armos Knight, each going for the player it targets.
- **Saves and lost players:** `tools/coop_tests/savetest.sh`; a player in an area
  that isn't made falls and is put back on Player 1; Player 2 left behind in the
  open is back after 3 s, knocked out after 30 s.
- **Cut grass and thrown rocks:** `tools/coop_tests/rock_run.sh`,
  `zoom_solo_grass.sh`: what was made again was never in view or near a player.
- **The screens and the camera** (Field_09E, zoomed to 3): Player 2 held 40 units
  east, the zoom stops at 2.5 while the grown box's screens are made, then goes on
  to 3.0 at 60 fps; dropped 38 to 40 units away he lands and stands. The
  Mysterious Woods, Tal Tal and Yarna Desert at 2 and 3: no edges.
- **"Zoom out"** (`tools/coop_tests/zoom_solo.sh`): each mode, alone and with two
  players, outdoors and in.
- **Co-op off:** unchanged with "Zoom out" at With co-op (the default).

`tools/test_active_pad.c` and `tools/test_rumble.c` (upstream's controller tests,
with co-op cases added: two players and three pads, pads plugged in later, a
quick tap, player 2's rumble) include `runtime/hle/input.c` and don't link at
present: they lack stand-ins for online play's functions.

**ImGui.** Its checks are upstream's own (`IM_ASSERT`, ImGui's error recovery).
`third_party/imgui/imgui.cpp` has Dear ImGui 1.92.0's fix for #8525: in 1.91.9 a
controller's West button in a menu, then a keyboard key, could stop the game in
`IsNamedKey(key)` - likelier with several players pressing buttons.

## Not done or not checked

- **The randomizer's hearts:** co-op takes the maximum from the game itself
  (`PLAYER_MAX_HEALTH`, every half second), so a seed's starting hearts, heart
  pieces and containers count for every player as they do for Player 1. Not run
  with a seed.
- **Only the screens around Player 1 are made** on the Field (see "The screens
  around Player 1"). Another player who walks past them falls through and is
  put back on Player 1 (`lost_tick`): he's out of view by then.
- **The camera moved back** was checked on the Field at Field_09E, Field_06C
  and Field_02B: not in cutscenes on the Field or with the sound (the listener
  may be the camera). At the overworld's
  edges (Martha's Bay, Yarna Desert) far out, the view reaches past the map:
  black beyond it (the zoom isn't held back there).
- **Slower PCs:** 60 fps at 3x was on an i7-13700K (the game's thread is the
  limit: single-threaded game code).
- **Tunic colours on Metal** (macOS, iOS): the same call as Vulkan's
  (`renderer.m`), not run: checked on Windows (Vulkan) only.
- **Manbo's warps and falls to a lower floor** weren't examined. Manbo's warp
  points are the song's arrivals, with no touch of their own: another player
  playing the song with his ocarina may still warp everyone.
- **Instant kills:** none was found to try. The dead-state change was checked
  with `LARECOMP_COOP_DIE` for Player 2 (knocked out); sent that way Player 1
  doesn't die, so the game over itself wasn't seen.
- **A-button actions:** event actions other than chests, signs and talks are
  routed the same way (any type but the lift and the pull), unchecked.
- **Not seen in the game:** a Gel clinging (a split red Zol wasn't brought
  about by a script), the Spiked Beetle knocked back by another player's hit
  (its reaction part is followed: seen in the log).
- **Reported once, not reproduced:** other Links "stuck above the door frame" of a
  dungeon, the camera zooming in and out fast, red Zols jumping only for Player 1
  (Catfish's Maw), "slight texture glitching" at the top of the map zoomed out.
- **Enemy kinds** besides zombies, Moblins, Zols, Like Likes and blade traps
  weren't checked in a fight. One whose chasing is in a component other than its
  reaction component or effect player would still go to Player 1. Bosses other
  than the Armos Knight weren't checked.
- **Other crumbling floors** (`AC_FLOOR`: Catfish's Maw's broken floor, a
  house's collapse tiles, the Face Shrine's falling floor) weren't checked in
  the game; the collapse tiles are (`tools/coop_tests/floor.sh`).
- **Controller rows** (`coop_pad_path_N`) have no test: whether a real pad's
  SDL path stays the same across restarts and reconnects wasn't checked.
- **Zols on a knocked-out player:** one that lands on him stays and hits him
  (nothing comes off); it isn't moved off.
- **Shared hearts:** stacked Links hit by one attack each cost hearts: each
  Link hit is a hit, as for separate players (left as it is: which hits are
  "one attack" isn't known where the hearts are taken).
- **The moved countdown** was checked by its bytes, not seen in a timed
  challenge.
- **Not played with extras:** minigames (the Trendy Game's crane, the Rapids
  Ride, fishing) and cutscenes.
- **Left as they are:**
  - A walk-in (kind 16) is told from a talk's only by `g_talking` (an A that
    started an event, or 60 frames): a talk an NPC starts would put the others
    on Player 1 each frame of its walk, and a door within 60 frames of an A that
    started nothing leaves them at the door (the room follow brings them).
  - Host command memory (an out-of-memory buffer with no handler) is freed 8
    frames after the buffer gets the game's memory again: a list recorded there
    and kept to be called or sent again later would read freed memory. The
    game's own memory is reused the same way, so none is expected.
  - The co-op `Game.arc` patch is chosen as the RomFS is indexed (boot, Quit
    to Start Screen); the countdown's patch follows co-op on and off after
    that only where the game reads the file again.
  - `COOP_SCROLL_SITE` is placed and does nothing (removing it renumbers the
    sites after it).
