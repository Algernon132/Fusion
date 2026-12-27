# Fusion Overdrive — Arena PvP (experimental v5)

This is a separate, optional branch of development from the campaign co-op
roadmap. It keeps the existing isolated native room and changes the arena
only. The default build is still v4; `coop.s` and `coop_build.py` are unchanged.
Use the arena to explore reusable link, presentation and combat techniques
before integrating any of them into the campaign.

## Build and play

From repository root, with the supported clean US ROM supplied locally:

```sh
python -m pip install -r requirements.txt
python build.py "/path/to/clean.gba" --version 5
python -m unittest discover -s tests -v
```

The build outputs the v5 IPS and local playable image. The v5 IPS must be applied
to the original supported clean US AMTE ROM, not a v4-patched ROM. SHA-1 of
the source ROM: `ca33f4348c2c05dd330d37b97e2c5a69531dfe87`.

Both linked instances must use v5. V4/v5 cannot communicate. Use the same
GBA multiplayer-link setup that worked for v4. In SAMUS DATA, move down to
EXIT, then right to Link Mode and press A. Left/up returns the selected
helmet to EXIT. Start+Select returns to title. No arena story-save slot is
used.

Start with the existing arena abilities and play as before. Each player
owns native moves/shot creation, physics, ammo and local camera. Both can
attack the other player. This is an endless sparring mode, not a scored match.

| Weapon | Arena damage |
|---|---:|
| Beam | 12 HP |
| Charged beam | 32 HP |
| Missile | 24 HP |
| Bomb explosion | 16 HP |

These provisional values are tunable. A projectile can hit once, with a
12-frame per-sender hit cooldown to limit overlapping fire. Morph poses
observed in the prototype have a shorter approximate hitbox. A knockout
refills energy and missiles, returns the player to their starting position,
and grants 75 frames of protection. A short impact marker appears locally
and near the target on the shooter's screen. The existing energy HUD
reports each player's health. Players can overlap; no physical body blocking,
native knockback or win screen yet.

## Changes and architecture

* **Cursor:** run the native menu rendering update even for the custom
  selection, temporarily exposing a legal EXIT selection and suppressing
  the handled input. Restore the custom selection afterward. This fixes the
  stale native OAM in the previous bypass.
* **Transport:** three non-IRQ poll opportunities per gameplay frame rather
  than two. Actual exchanges depend on emulator/cable readiness. Freeze the
  payload for the complete four-word exchange, including while no transfer
  completes. Swap middle wire tags to make v4/v5 incompatible. Replace the
  XOR checksum with CRC-8/ATM (seed A5) over the three normalized little-endian
  payload words and a rolling damage counter. Timeout counts render frames
  rather than the number of polls.
* **Player presentation:** interpolate world position across the measured
  interval between valid snapshots (2–12 render frames); large corrections
  snap. Interpolate animation index only within monotonic known frames of
  the same pose; pose changes/wraps snap. Render at the native frame cadence
  without predicting an unvalidated pose or extrapolating player position.
* **Projectiles:** scan native local slots at `03000960`, 16 entries of
  32 bytes, select primary beam/charge, missile and bomb types, and send
  actual world-coordinate snapshots or slot removal. Prefer fresh and
  removal states; round-robin live updates. Projectile packets alternate with
  pose packets while shots are available. Remote visual effects use fresh,
  simple original 8x8 sprites and bounded dead reckoning, not native remote
  projectile execution. Native local graphics and collision remain intact.
* **Combat:** the shooter checks the actual live primary projectile position
  against an approximate sampled/interpolated partner hitbox. An accumulated
  modulo-64 counter in units of 4 HP is included in **every** valid packet,
  making duplicates harmless and short packet loss recoverable. Receiver
  updates native energy, handles the provisional knockout/respawn rule, and
  establishes a fresh baseline after reconnect. A half-range limit rejects
  implausibly large/backwards cumulative jumps. This is deliberately not the
  proposed campaign host-authoritative combat API.
* **Memory:** existing v4 scratch remains `03006000..030067ff`; arena tracker
  ranges `+480..+57f` and `+580..+67f` hold sender/receiver projectile
  state. The arena reserves OBJ tiles 3F0–3F3 and palette bank 15 for the
  original effects; these writes are gated by active Link Mode. Hook veneer
  and patch-record overlap checks include v5. No new native resources are
  embedded in the repository.

### Packet layout

Each transfer is one 16-bit tagged word per endpoint. Four words form a
packet; normalized tags are 0,1,2,3, but v5 sends tags 0,2,1,3 on the wire.

| Normalized tag | Pose packet | Projectile packet |
|---|---|---|
| 0 | x(12), facing(1), weapon(1) | x(12), slot low 2 |
| 1 | y(11), aim(3) | y(11), slot high 2, facing(1) |
| 2 | pose(6), frame(7), ledge flag | 48+aim(6), kind(3), reserved(5) |
| 3 | CRC8, cumulative damage units(6) | CRC8, cumulative damage units(6) |

Projectile kinds: 1 beam, 2 charge, 3 missile, 4 bomb, 5 removal. All
received addresses and coordinates are derived from bounded fields, never
arbitrary network-provided pointers. A projectile packet cannot establish a
connection; a valid pose must establish the connection first.

## Verification (2026-12-27)

- All 15 tests in the repository pass, including v2/v3/v4 compatibility,
  v5 disjoint/bounded records, v4 byte-identical IPS, and eight new arena
  tests exercising actual assembled routines under Unicorn on two modeled
  SIO endpoints. Scenarios include smoothing, frame-based timeout, simultaneous
  projectile snapshots, visual OAM, removal, bidirectional damage, checksum
  errors, retransmission/duplicates, counter wrap, bomb fuse, KO recovery,
  frozen payload, v4 incompatibility and reconnect.
- Single-instance mGBA libretro smoke: native cursor moves right to Link
  Mode and left to EXIT, room entry and native local beam firing work,
  injected peer and projectile state render onscreen (different cameras),
  three native beam shots hitting an injected partner increment the
  damage total 3, 6, 9 units, and Start+Select returns to title.
- Blank initialized SRAM matched before and during arena play. The native
  title reset writes initialization/signature metadata on the first reset
  (same byte changes observed in unmodified v4); this is not evidence of
  a story-slot write. Existing real user save data was not tested.
- The original v4 IPS is byte-for-byte unchanged. The early story menu
  and intro transition smoke matched v4; no complete story run was performed.

**Not yet verified:** two actual linked mGBA instances for v5, real hardware,
actual visual refresh rate under live link, heavy-fire latency/bandwidth,
all possible native projectile variants, exact target collision for all
poses, and campaign compatibility. The model is not an emulator link test.
Remote projectile effects may lag, skip short-lived shots, or visually
predict a little beyond a native wall until the next snapshot/removal.
Damage is shooter-authoritative and intentionally approximate; it is not
anti-cheat or a fully reliable event protocol under prolonged loss. A
disconnect/reconnect can discard outstanding damage when baselining. The
arena remains single-room; leave story co-op tasks open.

## First real two-player test checklist

1. Load this same v5 release into both linked instances. Confirm visible
   selection on each and enter the arena.
2. Move/jump across the chamber while the other player watches. Report
   whether the remote motion is less choppy than v4 and whether animation
   or position is the remaining limitation.
3. Fire beam, charged beam, missile and bombs, in both directions. Check
   remote effects and native local firing, including vertical/diagonal aim.
4. Shoot the standing partner, then a morphed partner, verify energy drops
   once per hit; fire at a wall/miss on purpose. Verify no self-damage.
5. Fight until a knockout; look for refill/respawn and brief immunity.
6. Test disconnect/reconnect, simultaneous sustained fire, and title exit.
   Keep real story saves backed up before testing this experimental build.
7. If a test fails, record emulator and link mode versions, approximate
   circumstances, and whether the host or child display was affected.

No ROMs, generated binaries, extracted game data or save data are committed.
