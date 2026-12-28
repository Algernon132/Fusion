# Co-op architecture and rollout

## What works today

See [v16 transport trials](link-bursts.md) for the opt-in prototype and its measured limits.

The v15 builder merged in [PR #35](https://github.com/Algernon132/Fusion/pull/35) builds a table of 62 directed connections from 205 Main Deck door records. The supported set contains 30 native rooms. Arachnus practice consumes an additional route ID. Zero is reserved, so all 31 usable five-bit IDs are assigned.

The linked mGBA run covered the ship, both Navigation briefings, the Quarantine Bay encounter and a Habitation lift round trip. Walking left immediately after the return briefing stalled in native room 16 at event 3, including when firing. The right exit worked. Check the intended event order before changing the threshold. Graph reachability alone cannot establish that a hatch opens, a landing is safe or an ability is granted.

The v16 follow-up checks that each side ran RoomReset and reached the selected route on the same numbered visit. It still lacks entrance validation and an explicit joint commit. See the [contributor handoff](link-bursts.md#contributor-handoff) for the measured behavior and code locations.

The following sections describe proposed changes. The [roadmap](../ROADMAP.md) tracks their order.

## Room identity and transport after the v16 experiment

Identify a room by native area and room number. Identify a crossing by its source room, source door, destination room, destination entrance and spawn policy. Keep practice mode separate so two visits to native room 38 cannot accidentally share campaign rewards. Distinguish parallel doors even when they reach the same room.

Keep native door records, story prerequisites, optional controls and spawn adjustments separate. A shortcut selects an eligible crossing and must respect its prerequisites. A compact wire index is valid only under an agreed mapping version. Reject incompatible peers before gameplay.

The runtime in `coop_v5.s` exchanges compact 16-bit words. `link_protocol.py` models reliability in Python. Use a single specification for field meanings, compatibility tokens and test vectors. Measure available transfers per frame and pose latency during a busy fight before choosing a wire format.

| Traffic | Delivery rule | Examples |
|---|---|---|
| Snapshots | Newer state replaces stale state | Position, pose, animation |
| Shared changes | Identify, acknowledge, retry within a bound and apply once | Door requests, upgrades, rewards |
| Cumulative damage | Scope totals to an encounter and sender, merge each contribution once | Simultaneous hits and duplicate reports |

Give each session a generation and each committed visit a room epoch. Returning to the same room creates a new epoch. Reject stale traffic and define rollover behavior before reusing identifiers. Keep retries bounded so movement still receives bandwidth.

## v16 door handshake

The host retains a 12-tick minimum announcement interval and waits for a matching guest token. Each endpoint masks held and newly pressed controls while waiting for matching arrivals. Native simulation continues. A watchdog can exit the waiting endpoint independently. The following stronger transaction is still proposed.

| Phase | Required behavior |
|---|---|
| Prepare | Host fixes the crossing, campaign revision and next epoch. Guest validates the source, prerequisites and destination. |
| Ready | Both finish local interactions and suspend conflicting inputs. Guest acknowledges the same request. |
| Load | Invoke the native loader once per endpoint. Repeated requests resend status without loading twice. |
| Confirm | Each side reports its actual area, room and safe arrival. Ignore late reports from a previous visit. |
| Commit | Host commits only after both arrivals match. Guest acknowledges the commit. Resume shared gameplay once agreement is established. |

Before loading, a bounded timeout can cancel if both endpoints confirm they stayed in the source room. After either side begins loading, hold shared changes and reconcile the same transaction. If agreement cannot be restored, offer a safe session exit. Checkpoint recovery becomes an option only once verified storage exists. Never apply a reward merely because a transition was requested.

## Ownership and progression

| State | Lifetime and owner |
|---|---|
| Player | Each console owns its input, movement, camera, HP and ammo. Both share acquired abilities. |
| Room | The host coordinates the epoch, actor instances, temporary blocks and transition. Reset visit-local state on committed entry. |
| Campaign | The host records shared unlocks, unique pickups, durable world changes, briefings and boss rewards. Preserve across room changes. |

Use compact flags and a revisioned snapshot plus a bounded list of outstanding changes. Each durable change needs an identity and a native application path. Replaying a missile unlock must not refill ammo or grant another tank. Preserve native respawn rules for temporary blocks. Verify both consoles can use an upgrade after leaving and re-entering.

Give each shared actor a stable spawn identity within a visit, a native sprite and slot check, an authority policy and explicit phase, death and reward rules. A reused sprite slot alone cannot identify an enemy. Keep cosmetic effects local, let the host own shared AI, and merge local collision contributions where appropriate. Validate a standard enemy and a multi-phase encounter before broadening the registry.

## Recovery, build and validation

Keep story saves isolated. Before enabling persistence, verify capacity and ownership. Evaluate alternating co-op slots with generation, checksum and a final commit marker. Preserve the last valid record through interrupted writes. Start with safe-room checkpoints containing campaign state, player resources and spawn information. Decide revive, death and reconnect rules before promising mid-fight restoration.

Extend the [memory contract](engine-contract.md) as fields change. Introduce build-time checks for overlapping fields and memory budgets. Move module selection and feature constants into a release manifest incrementally when touching shared build logic. Preserve explicit historical builds.

Use focused tests for each change. Add linked helpers that wait for observed room, readiness and ability state with a timeout. Keep timed inputs where timing itself matters. For v16, exercise a normal crossing, immediate backtrack, delayed reader, dropped acknowledgment, duplicate load request and interruption during loading. Verify matching epochs, no double load and safe failure. Reserve broader startup and reconnect sweeps for transport changes and release milestones. Record emulator and hardware evidence separately.
