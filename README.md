# Fusion Overdrive

**Desktop Preview 07** is the primary development path on this branch. [Windows setup, controls and milestones](desktop/README.md) cover local co-op from the ship through Arachnus and Morph Ball into Sector 1 through the first atmospheric stabilizer to room 32, with paired room retries. The standalone app requires a clean US ROM. The following release notes describe the separate GBA builds.

An experimental Metroid Fusion ROM hack for the US release. This repository contains the patch-building source and development notes. Supply your own clean ROM locally. No original or patched ROMs, extracted assets, saves, or BIOS files belong in this repository.

**v15 is the default GBA build.** It reads native Main Deck connections from your clean ROM. Campaign progression beyond the second briefing is experimental. v14 remains the reproducible fallback. Arachnus practice is still separate. See the [route and controls](#release-history) below.

**Experimental v16** adds timer-paced transfers and a matching arrival check for each door visit. Rebuild both sides together. Earlier v16 images use an incompatible handshake. Use `python build.py clean.gba --version 16` on a clean input. See [measurements and limitations](docs/link-bursts.md). Both players need the same version.

## Co-op development roadmap

See the [co-op architecture](docs/coop-architecture.md) for current limitations, the proposed door handshake and the testing plan.

See [ROADMAP.md](ROADMAP.md) for the full co-op architecture, integration milestones, and independently claimable [GitHub work tickets](https://github.com/Algernon132/Fusion/issues). Start by claiming an unblocked issue and following the contribution workflow.

## Build

Python 3.10+ is required. Install the pinned assembler and test dependency, then build from the repository root:

```sh
python -m pip install -r requirements.txt
python build.py "/path/to/your/clean.gba"
```

The builder checks the input is exactly 8 MiB and has SHA-1 `ca33f4348c2c05dd330d37b97e2c5a69531dfe87` (US game code AMTE). Other ROM revisions and already-patched ROMs are not supported.

The default build now writes `dist/Fusion-Overdrive-v15.gba` and `dist/Fusion-Overdrive-v15.ips`. Run the GBA in two linked mGBA instances with the same version, or apply the IPS to the clean ROM. Use `--version 14` for the previous playtest. Versions 1 through 15 remain available. Use `--out` to change the output directory.

Run `sh tests/run_linked_v6.sh 15` for the established v14 return-route smoke coverage on two linked mGBA cores. Set `FUSION_ROM` to your clean US ROM path to include the optional native graph check in unit tests.

## Verify the baseline

```sh
python -m unittest discover -s tests
python build.py "/path/to/your/clean.gba" --version 13
sh tests/run_linked_v6.sh 13
sh tests/run_linked_v6.sh 13 stress
```

Unit tests run without a ROM. The last two commands require the local v13 build, curl, sha256sum, tar, CMake, a C compiler and timeout. Each builds pinned mGBA 0.11.0 from source. The first linked run covers 13 startup offsets and two late joins. The stress run disconnects the guest for 150 frames in three independent runs at offset 42, during the bay fight, the practice transition and the missile sequence. It checks timeout, recovery, matching rooms and roles, then completes the normal encounter and save checks. The harness uses the [mGBA driver workaround](tests/stress_v11.md). Physical cable recovery remains unverified.

Expected SHA-256 digests for v13

```text
14ae6c2187f16cb18bbbd5e5901217603582e1df2fe861257a79b1a002a2b26b  Fusion-Overdrive-v13.gba
f6bd5abc873891030e51477589109fc994870191b6ecdaa235edef1fbe35ae2c  Fusion-Overdrive-v13.ips
```

## Release history

### v15 – Native Main Deck connections

Use v15 on both systems. Follow the v14 instructions below for the ship, Navigation, Quarantine Bay, return briefing and Habitation Deck. The linked mGBA smoke run covers this round trip. The Arachnus practice shortcut in the bay is L + Select + Up.

The builder verifies the clean image, then follows the Main Deck door pointer and destination indices. It scans 205 records. The current room list supports 62 directed connections among 30 native rooms. Practice shares a room with the campaign boss. These counts describe the table, not a completed playthrough.

- `campaign_route.py` defines supported rooms, progression gates and optional controls. Native door coordinates and destinations come from the local image. A second door between the same pair of rooms needs a selector before it can be supported.
- `campaign.s` checks inputs and progression, transmits the selected destination, and positions both players for the native loader. The host leads. Select shortcuts skip the approach walk. Lifts are coordinated transfers.
- Native door records alone do not describe every progression event, lock or safe landing. Other areas, missile acquisition, the full boss path and rewards still need linked validation.

### v14 – Return briefing and Habitation Deck lift

Use v14 on both systems. From EXIT press Right to select LINK MODE. Start + Select ends the session.

1. Lead left from the ship. At the first shaft use Select + Up. Continue left and advance Navigation with A on both systems.
2. Go left, use Select + Up in the west shaft, then Select + Down to reach Quarantine Bay. Jump the crates and defeat the Hornoad. Wait for the X to appear.
3. Go right. Use Select + Up in the access room, then Select + Down in the west shaft. Read the second briefing on both screens with A. Let both players finish.
4. Exit right to the central shaft. Take its upper left door or press Select + Up. The same shortcut takes the team up the lift. Release between rooms to stop at the lower landing.
5. Walk right into the side room and left to return. Select + Down on the upper landing returns both players to the lower landing. Head right to rejoin the central shaft.

The lift uses a coordinated room change and places both players on a ledge. Missile acquisition and the full campaign route to Arachnus are still pending. The separate v13 practice shortcut remains available. Avoid mixing releases. v14 uses handshake words 0x5f41–0x5f43 and reserves room indices 11–13 for this branch.

### v13 – Quarantine Bay and optional Arachnus practice

Build with `python build.py "<clean ROM>" --version 13`. Both sides must run v13. From EXIT, press Right and choose LINK MODE on each console. Start + Select exits during gameplay.

1. Player 1 leads left from the ship. Walk right up to the hatch and hold toward it. The lead player now has to get 19 pixels closer at the ship and 36 pixels closer at the upper shaft exit. The partner still follows from anywhere.
2. At the first shaft, take the upper left exit (Select + Up shortcut). Continue left to the Navigation Room. Advance with A on both systems.
3. Leave left into the west shaft. Take its upper left exit (Select + Up), then the lower left-facing exit in the next room (Select + Down) into Quarantine Bay. Jump over the crates. Either player can damage the Hornoad.
4. To backtrack, exit right. The access room's Select + Up and the west shaft's Select + Down lead back toward Navigation. The normal route currently ends at Quarantine Bay.
5. For a separate boss preview, Player 1 can hold L + Select + Up in Quarantine Bay. Both players start in the Arachnus chamber with missiles enabled and energy restored to their current maximum. Use R + B for missiles. This jumps over the intervening missions and starts a one-way practice encounter. Exit Link Mode on both systems to start over.

Only the Quarantine Bay Hornoad and Arachnus share damage. Each side tracks damage from its own native hits and repeats an absolute contribution. Peer totals only increase within an encounter. Native actor slot 2 is checked against the expected room and ID. Host position corrections reduce drift, but AI decisions, attack phases, contact damage, X movement and pickups still run locally. Boss victory, Morph Ball progression, further missions and campaign saving are unverified or incomplete.

The v13 wire format uses four route bits plus a two-bit action and complement. Encounter updates use the 0x4 prefix with a parity bit, encounter bit, two-bit field and eight-bit value. IWRAM 0x03006680–0x03006693 stores the actor, previous health, two totals and send phase. Projectile X resolution is four pixels to cover the wider arena.

Run `python -m unittest discover -s tests` and `sh tests/run_linked_v6.sh 13`. The linked script uses the shortcuts, checks a guest-only Hornoad defeat and shared boss health, then exits and compares private saves. No full boss clear or hardware test is implied.

### v12 – First Navigation Room

Build with `python build.py "<clean ROM>" --version 12`. Use v12 on both consoles. From EXIT press Right and choose LINK MODE. The original starting equipment and intro skip carry over from v11.

- Player 1 leads both players left from the ship. At the first tall shaft, climb to the upper left or hold Select + Up to use the shortcut. Continue left through the upper hallway and across the bottom of the next shaft.
- Both players dock automatically on their first visit to the Navigation Room. Advance the original Quarantine Bay briefing with A on **each** console. The partner is hidden during the briefing. An amber indicator while waiting is expected. Player 1 can leave after both consoles finish and reconnect.
- Go left into the west shaft or right to backtrack. From the west shaft use the lower right door. Returning through the Navigation Room does not force another docking. Use Select + Down in the first tall shaft for the return shortcut. Start + Select exits during gameplay.
- Seven rooms are connected, in Main Deck order 0, 3, 6, 7, 18, 16, 20. The route stops in the west shaft. The Quarantine Bay itself, further exits, shared enemy damage, inventory and campaign saves remain outside this build.

The room report uses the last three route indices. Only the Navigation Room allows a self-target (6,6), indicating local completion. The local stage at IWRAM 0x030060e4 tracks first docking, console pose and return to control for this session. The game runs its native dialogue on each side. No event or save data is copied between players.

Run `python -m unittest discover -s tests` and `sh tests/run_linked_v6.sh 12` after building. The input test delays P2's A presses, attempts to leave early, visits the west shaft, backtracks to the ship and compares both story saves. It uses the shaft shortcuts.

### v11 – Original starting equipment and remote Power Beam

Build with `python build.py "<clean ROM>" --version 11` and load v11 on both sides. Use the same Link Mode menu, ship start and four-room route as v10 below. Link Mode still skips the intro. In story mode Start still skips the opening.

- Start with 99 energy and the basic Power Beam. The clean game's internal missile reserve is 10, with the launcher unavailable and the missile HUD hidden. No early Charge, Wide, High Jump, Morph Ball or Bombs. Energy recovery uses the original code. Existing saves are not downgraded.
- The receiver draws the Power Beam using native object tiles and palette. The running horizontal shot travels 9 pixels per frame, the stationary one 6. The v11 handshake separates these builds because bit 8 of the shot X field now carries running speed. The current four rooms fit in the remaining eight bits at two pixels per step. Revisit this limit before supporting wider rooms.
- Remote shots are visual and may lag by a few frames. They do not cause local damage. Shared campaign progression is still pending. Use the Select shortcuts in the shaft if needed with the starting equipment.

Run `python -m unittest discover -s tests` and `sh tests/run_linked_v6.sh 11`. The linked run checks equipment, both received running shots, the round trip and both private saves.

### v10 – Main Deck exploration

Build with `python build.py "<clean ROM>" --version 10`. Load the same v10 build in both linked mGBA windows. On each menu, move to EXIT, press Right, then choose LINK MODE with A. Wait for a green check. Both players start at Samus’ ship with Link Mode equipment. The opening story sequence is skipped.

- Player 1 leads. Walk left against the exit to bring both players into the approach corridor. Continue left into the tall shaft. The upper-left exit leads into one more Main Deck hallway. Player 2 can move independently and follows automatically through doors.
- For quick travel in the shaft, Player 1 can hold Select + Up to take the upper exit or Select + Down to take the lower exit. To return from the upper hallway, go right into the shaft, take the lower-right exit, then go right to the ship.
- The partner may disappear during room loads. Wait for the link to settle before taking the next door. Press Start + Select on each side to leave.
- Only these four rooms and the three connections between them are supported. Other exits are closed. Native actors run locally. Shared story events, enemies, items and campaign saves are outside this build. Use v9 for the wave and revive challenge.

The v10 handshake is separate from v9. Room reports carry the current route index and an optional adjacent host destination. The receiver checks the complement and suppresses partner rendering until both peers report the same room. The vertical pose field covers the tall shaft at four-pixel resolution.

Run `python -m unittest discover -s tests` and `sh tests/run_linked_v6.sh 10` after building. The linked test uses the shaft shortcuts, visits both landings, returns to the ship, exits and compares both saves. A full manual climb remains a playtest item.

### v9 – Three-wave rescue challenge

Build with `python build.py "<clean ROM>" --version 9` and load the same v9 build on both sides of mGBA multiplayer. From EXIT press Right and choose LINK MODE on both screens. Wait for the green check. Face inward.

- **Player 1 holds R and taps Select** to start or restart the challenge. Release R to fire beams. L + Select still starts the single sentinel and Select alone returns to practice. Start + Select exits.
- Each player starts with 36 energy. One, two and then three drones move and fire together. Hit any drone to damage the formation's shared shield of 8, 10 or 12 points. A shot scores once. Jump or use Morph Ball when the wings flash. Even overlapping bolts cost at most 12 energy per volley.
- **HELP** means a player is down. Move within 24 horizontal pixels and 16 vertical pixels of the red cross's player for 45 continuous gameplay frames. No button is needed. The player returns with 24 energy and about 1.5 seconds of protection. Both down shows **KO**. Restart with R + Select.
- **CLEAR** gives the team a short break. Entering the next wave restores 12 energy per player, capped at 36. Rescue your teammate before advancing. **WIN** marks a completed challenge. Returning to a previous mode restores pre-challenge arena energy.

This is an isolated Link Mode activity. The drones share a clock and shield. They do not pursue separate targets or die independently. A downed player stays in the native room at one energy with movement and attack inputs suppressed. The displayed rescue progress is estimated separately on each screen. Link delay can briefly affect the indicators.

#### Implementation and checks

- Handshake 0x5e01–03. A 0111 report contains two folded check bits, local down status, three mode bits, two round bits and a four-bit absolute score. The host chooses the wave and shield. The guest reports cumulative damage. Only matching reports in a live session count toward rescue. The small epoch assumes an ordered cable and wraps after four rounds.
- Additional private IWRAM 0x030060a0–0x030060bb and room-only OBJ tiles 987–1007. No new hooks.
- Run `python -m unittest discover -s tests` and `sh tests/run_linked_v6.sh 9` after building v9. The linked run includes previous practice and sentinel checks, then a guest rescue, victory, second challenge, team KO, restored practice energy, rejoin and unchanged saves.

### v8 – Sentinel encounter

Build with `python build.py "<clean ROM>" --version 8`. Launch v8 on **both** sides of mGBA multiplayer. From EXIT press Right, then A on LINK MODE. Once connected, face each other from the starting positions.

- **Player 1 holds L and taps Select** to start or restart the sentinel. Release L to aim straight ahead. Select alone switches back to v7 target practice. Start+Select exits.
- The drone patrols between the players. When its wings start flashing, jump or roll into Morph Ball to avoid the two plasma bolts. Each volley can cost each player 12 energy once. Damage stops at one energy. Restarting the encounter leaves current player energy intact.
- Both players can shoot the same eight-point health bar. Use B for one damage or release a charged shot for three. Missiles and nearby bomb blasts deal two. At zero the drone breaks apart and stays down.

This is one scripted Link Mode enemy. Each console checks its own hits and energy. Player 1 owns enemy HP and periodically corrects the guest's patrol clock. A few frames of disagreement are possible, especially near a hit or knockout. The encounter does not synchronize campaign actors, progression or saves.

#### Implementation and checks

- Handshake 0x5d01–03. Host sentinel reports repeat the six payload bits in the v7 check field. Practice and guest damage retain the complemented field. Phase words carry prefix 0100, two folded check bits, the two-bit round and an eight-bit clock. Once locked, corrections outside ±6 ticks are ignored until timeout. Auxiliary packets cannot keep the partner connected.
- The arena uses additional IWRAM 0x03006088–0x0300609f, OBJ tiles 1020–1022 and OBJ palette 14 entries 8–11. Only the local current energy halfword at 0x03001310 takes plasma damage. No new hooks.
- Run `python -m unittest discover -s tests` and, after a local build, `sh tests/run_linked_v6.sh 8`. The linked suite checks the v7 practice sequence, patrol positions, rendered wings and bolts, separate player damage, a jump dodge, both players' hits, shared knockout, reconnection and save integrity.

### v7 – Remote projectiles and shared target practice

Build with `python build.py "<clean ROM>" --version 7`. Start the same v7 build on both players and enter Link Mode as in v6. The green check means the partner is connected. Remote weapons work without activating the target.

After connecting, **Player 1 taps Select** to start or reset a round. Face each other from the starting positions and press B to fire across the orange target. Each of the eight green blocks is one point. Normal beams take one point, charged beams three, missiles and nearby bomb blasts two. The core flashes on a hit, breaks apart at zero and stays down until another round. Start+Select still exits. There is no friendly fire, save change, enemy AI or campaign integration.

The remote player sees simplified effects. The native game handles the shooter's own shots. The partner sees the primary beam rather than each spread component. Remote trajectories are estimated between samples, so impact timing and clipping can differ. Only local native shots can register hits. During heavy fire, pose updates share bandwidth with projectile data. The target is stationary and shots pass through it.

#### Reproduction and implementation

- `python -m unittest discover -s tests` includes synthetic slot, parity, timeout, mixed-version, duplicate, lost-report and round-reset checks.
- After building v7, `sh tests/run_linked_v6.sh 7` runs the pinned mGBA 0.11.0 linked suite with combat enabled. It checks both screens for projectile colors, target health, motion, cursor and arrows, then verifies reconnection and unchanged saves. Omitting the argument keeps the original v6 run.
- Handshake 0x5c01–03. After a complete pose the sender may insert one auxiliary packet. Projectile word one uses prefix 00, parity, four-bit slot and nine-bit X (511 clears). Word two uses prefix 0110, two-bit weapon, three-bit direction and seven-bit Y. Cosmetic updates expire independently. Only valid poses keep active movement data fresh.
- A target report carries prefix 0111, six inverse check bits, a two-bit round and a four-bit absolute value. The host publishes HP. The guest repeats cumulative damage and the host applies only increases during that round. Reports repeat on an ordered link. This is a limited practice protocol, not general reliable delivery. Round IDs wrap after four starts.
- No new engine hooks. Version 7 dispatches poll, draw and VBlank via the existing extension base, +4 and +8. New private IWRAM offsets from 0x03006000 are 0x64–0x87 for staging, scheduling, target and graphics state, 0x480–0x57f for local slot observations and 0x580–0x67f for remote visuals. Read-only local projectiles begin at 0x03000960. Room-only graphics use OBJ tiles 1008–1019 and palette 14 entries 0–7. Effects stop appending at 120 shadow OAM entries. Recheck these allocations before enabling ordinary actors.

### v6 – Link Mode playtest

Build with `python build.py "<clean ROM>" --version 6`. Use this build on **both** players. Start fresh instances in mGBA multiplayer, load the same build in each, then navigate down to EXIT and press Right for LINK MODE. The helmet should move beside the label. Press A on each. Start+Select exits to the title.

| Indicator | Meaning |
| --- | --- |
| Amber dots | Waiting for valid partner data |
| Green check | Receiving the partner within the horizontal camera range |
| Yellow arrow | Partner is offscreen to that side |
| Red X | Incompatible handshake. Check both builds and restart the session. |

The room and controls are the same as v4. Running, somersaults, jumps, crouching and Morph Ball movement are represented remotely. The five-bit motion field selects a bounded pose and frame combination, with standing aim as fallback. Some transitions, aim while moving, and exact animation timing are simplified. Combat, enemies and shared progression remain outside this build.

Both hooks poll. The early hook starts one exchange per frame. A changed idle SIOMULTI0/1 pair can also signal completion when the native IRQ handler has already cleared serial IF. An unchanged pair with no interrupt cannot refresh the connection. The handshake uses 0x5b01–03 to reject mismatched v5 motion encoding. V6 adds two words to the private scratch area at offsets 0x5c (latched pair) and 0x60 (badge). The room appends at most one extra shadow OAM entry if capacity remains, reserves OBJ tile 1023 and uses OBJ palette 15 entries 1–2. Review those reservations before enabling actors. No new engine hooks.

After building v6, run `sh tests/run_linked_v6.sh` on Linux with curl, CMake, a C compiler and standard tar/core utilities. The script builds the pinned mGBA 0.11.0 core and tests 13 guest clock offsets plus two delayed room entries. It checks the helmet, both suit colors on both screens, positions, offscreen arrows, disconnect, rejoin and unchanged private saves. The phase offsets are emulator loop steps, not video frames. Desktop UI and hardware remain separate checks. The original v4 and v5 builds remain reproducible.

### v5 – Experimental compact transport (not default)

Build with `python build.py "<clean ROM>" --version 5`. Use the same revision on both peers. The extension at `0x087A1000` uses HELLO/READY/WELCOME tokens, two tagged words per snapshot, 8-unit coordinate steps, render smoothing and a 60-poll timeout. Both hooks check for completion. Only the early tick starts a transfer.

- The two pose bits encode native poses 0–3 at animation frame zero. Other poses fall back to pose 0. Aim is independent. Full animation and ledge direction remain incomplete.
- The two-bit counter rejects duplicates and one-step replays across wraparound. A gap of two is accepted to tolerate one missed snapshot. Older packets can alias fresh ones, so this assumes an ordered cable.
- A bad protocol token clears the remote pose. After 60 quiet polls the peers can negotiate again. Invalid data tags and serial errors cannot keep a stale pose alive.

Linked mGBA 0.10.5 (`-DCOOP_V5`, `tests/link_metrics.py --coordinate-quantum 8`) passed movement, timeout, rejoin and both save comparisons. In separate 60-frame windows, host and guest movement produced 13 and 10 matched remote changes respectively, zero unmatched changes and 2–3 frames of sampled delay in both directions. Each window contained 60 transfers with alternating tags. These measurements cover committed coordinates before smoothing. Visuals, hardware and desktop multiplayer remain unverified.

### v4 – Native-engine co-op room

- Link Mode is a new selectable item beside EXIT on the existing SAMUS DATA screen. Navigate down to EXIT, then right to LINK MODE and press A.
- Both consoles independently load the real Zazabi chamber in Sector 2 (area 2, room 18). The normal room loader, camera, collision, Samus physics, controls, animation and local weapons are used. High Jump, Morph Ball, Bombs, Missiles and Charge Beam are available in the arena.
- Four tagged serial words transmit a coherent snapshot of world position, facing, weapon selection, pose, animation frame, and arm direction, with a checksum. The remote avatar is drawn through the native Samus graphics and OAM routines using independent graphics tiles and a warm-tinted palette. The local player retains the exact original engine behavior. Remote motion is sampled, not a second physics simulation.
- The room loads immediately; the partner appears after valid snapshots arrive and disappears after a link timeout. Start+Select returns to the original title sequence without saving. Story slots are not used for Link Mode.
- Boss and other room actors are intentionally disabled, the room is isolated, and pause is disabled. There is no enemy synchronization, remote projectile rendering, shared damage, progression, or player collision yet. Both participants must use v4. The v3 protocol is incompatible.
- The original cinematic skip and story-mode starting equipment changes remain; Wide Beam is not granted early.

**Verification:** mGBA single-instance smoke tests confirmed the native menu, chamber entry, native running/jumping, scrolling, restart to title, and the story path through intro skip. SRAM dumps before and after the co-op session were identical. Injected valid remote snapshots rendered a second native avatar with its own palette alongside the controllable player. Unicorn tests execute the compiled v4 packet routine in two modeled endpoints, including checksum rejection, disconnect, and reconnect. Two headless mGBA 0.10.5 cores also passed a linked room, movement, timeout, re-entry and save comparison test. See the [v4 test guide](tests/README.md) for reproduction steps and the separate desktop and hardware checks.

### v3 – Link arena prototype

- Keeps the cinematic Start skip, Charge Beam, starting energy, starting missile capacity, and recovery changes. Wide Beam is no longer granted early.
- New startup selector offers Story Mode (original game flow) and Link Mode. This is a separate screen before the original title menu.
- Link Mode configures GBA SIO multiplayer mode at 115200 baud, waits for a valid two-device exchange, and opens a fixed-screen test room using tiles and a standing sprite referenced directly from the supplied local ROM.
- D-pad left/right moves, A jumps, Select returns to the selector. Player colors distinguish IDs 0 and 1. Sprites are standing poses with facing flips, not full movement animations. No combat, collision between players, camera scrolling, or story saves in Link Mode.
- The host sends one packed position/facing word per available frame; the child responds via SIOMULTI. Both consoles hide the players after roughly 90 frames without a valid packet, and automatically reconnect when communication resumes.

To test, launch the same v3 ROM on both linked GBA instances, select Link Mode on both and wait for LINK ACTIVE. Use a GBA multiplayer-link capable emulator (ordinary RetroArch local controller inputs are insufficient). Link Mode does not require a save.

**Verification:** mGBA single-instance smoke tests verified startup menu, waiting room, story path with intro skip, and visual rendering of both sprites with injected test positions. Unicorn executes the compiled ARM logic in two instances with a modeled GBA SIO cable, checking connection, remote position, jump, timeout and reconnect. A real cable or linked emulator session has not yet been tested.

### v2

- 199 starting energy, 30 starting missile capacity, and doubled energy recovery from X.
- Charge Beam and Wide Beam available from the start, through a gameplay hook that preserves other beam flags.
- Press Start during the opening cinematic to advance to the normal mission briefing.

Opening gameplay, beam charging/firing, and both intro paths were smoke-tested in mGBA. Later progression and upgrade interactions are untested.

### v1

Initial proof of concept. Energy and missile capacity changes and doubled recovery. The starting beam flags were reset before gameplay, so early Charge/Wide did not work and were corrected in v2.

## Development

- `build.py` contains release-specific patch records and the local ROM/IPS builder.
- `coop.s` and `coop_build.py` contain the v4 native engine hooks and serial snapshots.
- `link_protocol.py` and `docs/link-protocol.md` are an unintegrated vNext
  protocol proposal/reference model; they do not change the v4 runtime.
- `docs/qa-matrix.md` tracks evidence tiers, regression scenarios and
  unmeasured resource gates; ROM-independent tests also run in CI.
- `tests/test_coop.py` exercises the compiled v4 protocol against two modeled SIO endpoints.
- `link_mode.s` contains the ARM-state startup selector, test room, hardware serial protocol and sprite drawing.
- `link_build.py` assembles the code and includes an original bitmap font.
- `tests/test_build.py` checks record boundaries, rejects incompatible ROMs, and verifies the v2/v3 IPS release checksums.
- `tests/test_link.py` models two SIO endpoints and executes the actual compiled game loop.
- ROM offsets are zero-based. GBA ROM addresses start at 0x08000000.
- Keep generated binaries, emulator captures, ROM-derived assets, disassemblies and save files local. Commit patch source, tests and notes only.

Run tests with:

```sh
python -m unittest discover -s tests -v
```

The refactored builder was tested against the supported local input; both v2 artifacts match the previously delivered files byte for byte.
