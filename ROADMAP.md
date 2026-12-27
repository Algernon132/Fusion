# Fusion Overdrive — Full co-op roadmap

**Status:** planning baseline, 2026-12-27. [All work tickets](https://github.com/Algernon132/Fusion/issues).

## Goal and baseline

The goal is a two-player linked co-op modification that can support a continuous campaign session, with each player independently controlling their character using the existing native movement, collision, and animation, and a shared, consistent game world. Preserve the integrated Link Mode menu and standalone story mode. Do not distribute the original game, modified ROMs, extracted game assets, saves, or BIOS. Contributors supply their own supported clean ROM locally; repository changes are original patch-building code, tests, and documentation only.

**Working baseline:** v4 loads the native chamber on both endpoints, independently simulates each local player's movement, transmits four tagged words with a checksum, and draws a remote avatar with separate graphics/palette; local cameras are independent. It isolates the room, suppresses actors, and avoids saving. Native room entry and visuals were smoke-tested; modeled packet tests cover basic errors and reconnect. The tester reported the latest build worked. The exact linked-emulator setup, duration, and tested scenarios still need recording (F01). This does not establish synchronized combat or campaign completion.

Existing reference points: `coop.s`, `coop_build.py`, `build.py`, `tests/test_coop.py`, `tests/test_link.py`, `tests/test_build.py`, `README.md`. Keep the version 4 build reproducible rather than silently replacing its semantics. Do not use live GBA link interoperability claims based on modeled SIO tests alone.

## Recommended design (provisional, ratify at F02/F03)

- **Two linked devices or emulator instances, one player per instance.** Native local mechanics and individual cameras remain responsive. No custom emulator core, split-screen, online matchmaking, four-player support, or split-room exploration is required for the first full co-op release.
- **Host-authoritative shared world:** host arbitrates shared entities, damage outcomes, rooms, unlocks, events and checkpoint state. Guests send intent and player snapshots; both endpoints render their own player locally. Define how the host validates player-owned inputs and how guest visuals reconcile. Avoid running two independently authoritative enemy AI/RNG simulations.
- **Transport:** retain a lightweight latest-wins movement channel, add a reliable ordered or causally constrained critical-event channel with bounded retransmission, version handshake, session ID and room epoch. Every shared event has stable identity and idempotent application. Measure actual SIO capacity/frame timing before choosing packet sizes, snapshot frequency or budgets.
- **State domains:** per-player position/pose, HP, ammo and controls; session-shared world state, persistent flags, ability unlocks and collected-item identities. Proposed defaults: shared progression/abilities, independent HP/ammo, no friendly fire, nonblocking teammate overlap, both-ready transition barrier; finalize revive/defeat, pause and checkpoint policy when the corresponding tickets begin.
- **Transitions and persistence:** initial supported model is both players in the same room, even when offscreen from one another. A transition is a coordinated transaction with agreed destination, readiness/load acknowledgement, fresh room epoch and safe spawns. Unsupported or interrupted transitions stop safely rather than diverging. Co-op persistence is isolated from existing story slots.
- **Resource constraints:** the existing v4 code uses private IWRAM scratch, ROM patch space and temporary swaps of native graphics context. Audit every new allocation, ABI, DMA/IRQ boundary and graphics reservation; no new hook or address is considered confirmed merely because it appears plausible.

## Work queue

Tickets are intentionally unassigned. Sizes M/L/XL are complexity bands, not delivery estimates. A dependency means an agreed interface plus a working prerequisite before dependent integration; exploratory investigation and isolated tests can start earlier if they do not alter shared hooks.

| Ticket | Workstream | Size | Blocked by |
|---|---|---|---|
| [F01 / #1](https://github.com/Algernon132/Fusion/issues/1) | Record v4 baseline and reproducible linked-emulator test harness | M | Ready |
| [F02 / #2](https://github.com/Algernon132/Fusion/issues/2) | Publish engine hook, memory and ownership contract | M | Ready |
| [F03 / #3](https://github.com/Algernon132/Fusion/issues/3) | Design versioned reliable link transport and state synchronization | L | [F01 / #1](https://github.com/Algernon132/Fusion/issues/1), [F02 / #2](https://github.com/Algernon132/Fusion/issues/2) |
| [F04 / #6](https://github.com/Algernon132/Fusion/issues/6) | Session lifecycle, lobby, roles and deterministic reconnect | L | [F03 / #3](https://github.com/Algernon132/Fusion/issues/3) |
| [F05 / #5](https://github.com/Algernon132/Fusion/issues/5) | Harden second-player movement representation and graphics | L | [F02 / #2](https://github.com/Algernon132/Fusion/issues/2), [F03 / #3](https://github.com/Algernon132/Fusion/issues/3) |
| [F06 / #8](https://github.com/Algernon132/Fusion/issues/8) | Synchronize room actors and enemies under host authority | XL | [F02 / #2](https://github.com/Algernon132/Fusion/issues/2), [F03 / #3](https://github.com/Algernon132/Fusion/issues/3), [F04 / #6](https://github.com/Algernon132/Fusion/issues/6) |
| [F07 / #7](https://github.com/Algernon132/Fusion/issues/7) | Coordinate room transitions, spawn and camera independence | XL | [F02 / #2](https://github.com/Algernon132/Fusion/issues/2), [F03 / #3](https://github.com/Algernon132/Fusion/issues/3), [F04 / #6](https://github.com/Algernon132/Fusion/issues/6) |
| [F08 / #9](https://github.com/Algernon132/Fusion/issues/9) | Implement projectiles, authoritative hits and multiplayer damage | XL | [F03 / #3](https://github.com/Algernon132/Fusion/issues/3), [F05 / #5](https://github.com/Algernon132/Fusion/issues/5), [F06 / #8](https://github.com/Algernon132/Fusion/issues/8) |
| [F09 / #10](https://github.com/Algernon132/Fusion/issues/10) | Synchronize pickups, upgrades and shared progression state | XL | [F03 / #3](https://github.com/Algernon132/Fusion/issues/3), [F04 / #6](https://github.com/Algernon132/Fusion/issues/6), [F07 / #7](https://github.com/Algernon132/Fusion/issues/7) |
| [F10 / #11](https://github.com/Algernon132/Fusion/issues/11) | Adapt scripted progression, gates and interactive world events | XL | [F06 / #8](https://github.com/Algernon132/Fusion/issues/8), [F07 / #7](https://github.com/Algernon132/Fusion/issues/7), [F09 / #10](https://github.com/Algernon132/Fusion/issues/10) |
| [F11 / #12](https://github.com/Algernon132/Fusion/issues/12) | Support boss encounters and co-op encounter balancing | XL | [F06 / #8](https://github.com/Algernon132/Fusion/issues/8), [F08 / #9](https://github.com/Algernon132/Fusion/issues/9), [F09 / #10](https://github.com/Algernon132/Fusion/issues/10), [F10 / #11](https://github.com/Algernon132/Fusion/issues/11) |
| [F12 / #13](https://github.com/Algernon132/Fusion/issues/13) | Separate co-op checkpoints, saves and recovery from story slots | XL | [F04 / #6](https://github.com/Algernon132/Fusion/issues/6), [F07 / #7](https://github.com/Algernon132/Fusion/issues/7), [F09 / #10](https://github.com/Algernon132/Fusion/issues/10), [F10 / #11](https://github.com/Algernon132/Fusion/issues/11) |
| [F13 / #14](https://github.com/Algernon132/Fusion/issues/14) | Integrate co-op menus, HUD, partner status and pause/recovery UX | L | [F04 / #6](https://github.com/Algernon132/Fusion/issues/6), [F05 / #5](https://github.com/Algernon132/Fusion/issues/5), [F08 / #9](https://github.com/Algernon132/Fusion/issues/9), [F12 / #13](https://github.com/Algernon132/Fusion/issues/13) |
| [F14 / #4](https://github.com/Algernon132/Fusion/issues/4) | Measure performance, run compatibility and full-run regression gates ([QA matrix](docs/qa-matrix.md); initial CI and linked v4 measurements recorded, release gate open) | L | [F01 / #1](https://github.com/Algernon132/Fusion/issues/1), [F02 / #2](https://github.com/Algernon132/Fusion/issues/2) |
| [F15 / #15](https://github.com/Algernon132/Fusion/issues/15) | Integrate and ship patch-only co-op release | L | [F05 / #5](https://github.com/Algernon132/Fusion/issues/5), [F06 / #8](https://github.com/Algernon132/Fusion/issues/8), [F07 / #7](https://github.com/Algernon132/Fusion/issues/7), [F08 / #9](https://github.com/Algernon132/Fusion/issues/9), [F09 / #10](https://github.com/Algernon132/Fusion/issues/10), [F10 / #11](https://github.com/Algernon132/Fusion/issues/11), [F11 / #12](https://github.com/Algernon132/Fusion/issues/12), [F12 / #13](https://github.com/Algernon132/Fusion/issues/13), [F13 / #14](https://github.com/Algernon132/Fusion/issues/14), [F14 / #4](https://github.com/Algernon132/Fusion/issues/4) |

## Milestones and exit gates

| Gate | Scope | Required evidence |
|---|---|---|
| G0 — Baseline | [F01 / #1](https://github.com/Algernon132/Fusion/issues/1), [F02 / #2](https://github.com/Algernon132/Fusion/issues/2) | Repeatable v4 linked test; verified hook/memory contract; solo regression baseline. |
| G1 — Reliable two-player session | [F03 / #3](https://github.com/Algernon132/Fusion/issues/3), [F04 / #6](https://github.com/Algernon132/Fusion/issues/6), [F05 / #5](https://github.com/Algernon132/Fusion/issues/5) | Independent player inputs/poses, stable handshake and room-scoped link, recoverable disconnect; measured transfer timing. |
| G2 — Combat vertical slice | [F06 / #8](https://github.com/Algernon132/Fusion/issues/8), [F08 / #9](https://github.com/Algernon132/Fusion/issues/9) | A live enemy encounter where both can attack and take damage; shared outcomes converge, duplicate events do not multiply damage. |
| G3 — Traversal & progression | [F07 / #7](https://github.com/Algernon132/Fusion/issues/7), [F09 / #10](https://github.com/Algernon132/Fusion/issues/10) | Repeated travel through a connected test route, synchronized pickups/progression and safe room transitions. Work on this gate may overlap G2. |
| G4 — Campaign alpha | [F10 / #11](https://github.com/Algernon132/Fusion/issues/11), [F11 / #12](https://github.com/Algernon132/Fusion/issues/12), [F12 / #13](https://github.com/Algernon132/Fusion/issues/13) | Mandatory route/encounter inventory exercised, including co-op checkpoint recovery; both players can progress through supported content without blocking desync. |
| G5 — Full co-op release | [F13 / #14](https://github.com/Algernon132/Fusion/issues/14), [F14 / #4](https://github.com/Algernon132/Fusion/issues/4), [F15 / #15](https://github.com/Algernon132/Fusion/issues/15) | Complete linked campaign from start through ending with repeatable builds, understandable UI, safe reconnect/pause/quit, protected story saves and no known blocking issue. Evidence and remaining platform limitations documented. |

Gates are integration milestones, not strict calendar phases. F14 begins immediately after G0 and runs throughout all remaining gates; it closes only after integrated regression results. A successful single-room test is not a completed full co-op release.

## Parallel contributor model

1. **Now:** one owner for F01 (test baseline), one for F02 (engine/layout contract). QA owner may draft F14's matrix while G0 is underway.
2. **After G0:** transport owner F03 and independent QA owner F14. Other contributors may investigate actor, door and graphics integration points read-only, and prepare isolated test fixtures after agreeing ownership.
3. **After F03:** session owner F04 and avatar/graphics owner F05 in parallel. After F04, actor F06 and room F07 can run concurrently. These should not edit the shared serial implementation.
4. **After the relevant APIs land:** combat F08 and progression F09 run in parallel. Event F10 builds on the shared world APIs, then boss F11 and persistence F12 can run in parallel.
5. **Final:** F13 consumes the stable interfaces, F14 verifies the complete integrated build, and F15 is the maintainer's release integration. Keep a stable branch during QA, not one long-lived branch per subsystem.

### Suggested module boundaries

The current v4 assembly is concentrated in one file. F02 should propose the smallest safe refactor and interface layout (module/include names are proposals, not existing files). Use one owner for assembly aggregation and build/hook veneers. Transport, session, remote render, actors, combat, rooms, progression, script/encounter adapters, persistence and UI provide explicit interfaces; tests can follow those boundaries. Do not introduce a new public hook or write to a shared/native global without documenting ownership, entry/exit state, memory/IRQ safety and vanilla fallback. Avoid parallel edits to `coop.s` until the integration owner has defined nonoverlapping boundaries.

### Contribution workflow

- Claim a ready GitHub issue by assignment if permitted or by comment; state your intended scope, branch, test environment, and expected deliverables. Do not take a ticket already claimed without coordinating.
- Start from current `main`; use a focused branch like `work/f07-room-transitions`. Rebase or merge upstream regularly. Keep experimental work separate from the stable v4 path.
- Open a PR referencing the issue; include a summary, affected hooks/memory/ABI, interface changes, test evidence, known limitations and dependencies. Use `Closes #N` only when the entire ticket meets its acceptance criteria.
- Shared contract changes need owner review before dependent work lands. The integration maintainer resolves shared-file conflicts, runs regression tests, and merges in dependency order. If blocked, comment on the issue with the missing interface or evidence rather than forking another incompatible implementation.
- Split XL issues into linked implementation subissues after discovery if multiple contributors are available; do not duplicate the parent scope. Use small reviewable PRs, one behavioral change at a time.
- Test with `python -m unittest discover -s tests -v`. Tests that require a locally supplied clean ROM must be clearly separated from ROM-independent tests. Record exact emulator version and link mode, clean ROM checksum, patch commit/version, steps and outcome. Keep private input ROMs, patched ROMs, saves and game-derived assets out of Git, logs, screenshots and CI artifacts.

## Risks and mitigations

| Risk | Mitigation / primary owner |
|---|---|
| Low bandwidth or high latency | Measure on linked emulator; prioritize critical events and bound queues; F03. |
| Divergent actors or duplicate events | Host authority, stable identities, idempotency, room epochs and resync; F04/F06/F08/F09. |
| Fixed assumptions in native singleton player logic | Context/ABI audit, local native input, narrowly scoped adapters and restore checks; F02/F05. |
| GBA memory/graphics/IRQ resource exhaustion | Allocation ledger, budgets and profiling; F02/F14. |
| Campaign event softlocks | Both-ready barriers, compatibility matrix, supported-route tests and recovery; F07/F10/F11. |
| Save corruption | Isolated checkpoint design, byte comparisons, interrupted-write recovery; F12. |
| Integration conflicts | One owner per shared contract, explicit dependencies, small PRs and maintainer integration; all. |
| Emulator-specific behavior | Distinguish modeled tests, actual linked-emulator tests and physical hardware tests; F01/F14. |

## Open decisions

Before implementing related tickets, document tradeoffs and get agreement on: co-op death/revive and checkpoint reset rules; simultaneous transition acceptance; support for guest migration or disallowing it; shared ability policy and recovery; minimum emulator/hardware target and actual SIO performance; save capacity and checkpoint ownership. Proposed defaults above are starting points, not a user-approved final design. Online play and multi-room play remain stretch goals to revisit after the first full co-op release.

## Definition of done

Two independently controlling players can start a fresh co-op session, advance through every mandatory campaign segment, use unlocked abilities, defeat required encounters, recover from death/link interruptions or safely resume, and reach the ending without a blocking divergence. Native story-mode behavior and original saves remain intact. A repeatable source build, documented supported configurations and complete integration evidence are required. A patch-only release should not contain third-party game assets or a modified game ROM.
