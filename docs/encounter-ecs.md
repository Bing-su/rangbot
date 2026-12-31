# Should the world use an ECS?

Keep direct lookups for the current engine. In the [event systems comparison](encounter-external-systems.md), independent inputs helped a rule describe what it reads. An entity index addresses a different question. Which repeated searches over the same population can share work?

## What lives long enough to query?

[ActorPositions](../src/engine/world/ActorPositions.res) already indexes a position or a withdrawal by normalized actor ID. It distinguishes a missing observation from an invalidated one and checks freshness at read time. A second ID index cannot answer any of those questions on its own.

In [R12S Idyllic](../src/content/encounters/07-dt/raids/r12s/R12sIdyllic.res), a tether captures direction at receipt. A later change in position must leave that direction intact. The [replication model](../src/content/encounters/07-dt/raids/r12s/R12sReplicationModel.res) also joins a boss ability by source ID and other abilities by direction. Joining everything on one actor would change the answer. First observation order, duplicate handling and conflicting evidence belong to the occurrence. Keeping eight complete clone assignments remains useful even when an alert reads one.

The [inventory screen](experiments/ecs/screen.py) covers the 1,121 historical paths in [the state model](encounter-state-models.csv). It leaves progress (251), solutions (33), time (36) and delivery (33) separate. Among 768 fact and evidence paths, the guide descriptions mention only actor or property vocabulary on 100, only relationship vocabulary on 95, both on 12 and neither on 561. This selects candidates for reading. It cannot assign ownership. Several fields share one description, and a phrase like “position” covers both examples above. The historical inventory is not a recount of current source.

## Integration trial

An initial replacement of the frozen position map with an opaque table failed to compile the [runtime immutability test](../tests/rescript/unit/ActorObservations_test.res). That test calls Map.clear and expects it to throw. It tests both representation and immutability. A replacement could change the representation test while retaining the guarantee. This trial kept the test unchanged.

The [patch](experiments/ecs/ecs.patch) diverts position reads including invalidation, player-to-clone and player-to-lock lookup, and ability selection through four typed ReScript bindings. A WeakMap keys each derived index by the existing immutable snapshot. No index survives into a new occurrence by actor ID alone. The same indexed data is tested three ways.

- Plain Map stores records by actor ID.
- [Miniplex 2.0.0](https://github.com/hmans/miniplex) stores objects and selects entities with an ability component. A Map still locates actors by log ID.
- [bitECS 0.4.0](https://github.com/NateTheGreatt/bitECS) maps log IDs to numeric entities and filters by component. A separate [native relation trial](experiments/ecs/relations.mjs) uses cloneOf(player) in place of the clone scan. Its control is a [player-keyed Map](experiments/ecs/player.mjs). Both rely on the collector rejecting a second assignment for the same player.

The adapters preserve the original ability order explicitly. Iteration order in a component store cannot decide which matching observation wins. The ReScript call sites remain typed but the JS implementations depend on record field names. No author-facing API or production dependency changed.

## Cost at eight actors

One Node 26.15.1 run. Each time is the median of seven batches of 100 iterations in milliseconds. An iteration reads all eight clones on either a fresh or reused collection, or looks up one position on a newly built eight-entry map. Assertions are included. Bytes are standalone minified gzip sizes from esbuild 0.28.2 including the adapter. The direct control uses existing operations with zero added code. The two clone-only rows omit position and ability support.

| Implementation              | Fresh clones | Reused clones | Fresh position | Bytes |
| --------------------------- | -----------: | ------------: | -------------: | ----: |
| Direct find and get         |         0.16 |          0.07 |           0.02 |     0 |
| Player Map, clone only      |         0.24 |          0.05 |              — |   140 |
| Actor Map                   |         0.20 |          0.08 |           0.26 |   429 |
| Miniplex                    |         1.24 |          0.09 |           0.48 | 4,377 |
| bitECS components           |         3.97 |          0.82 |           0.45 | 4,902 |
| bitECS relation, clone only |        12.32 |          0.29 |              — | 4,801 |

The tiny warm timings are noisy. The fresh runs include rebuilding an index whenever the snapshot changes. This deliberately measures the cost of keeping the current snapshot semantics. It says little about a long-lived mutable ECS with incremental updates, browser frame time or full application bundle size. A mutable implementation would need a separate answer for historical reads and reset. The strongest reason to keep the direct model is that all the game-specific decisions remained, even with native relations.

## Verification and reproduction

Each of the three actor indexes passed all 7,785 tests across 350 files on the production baseline at `cef574b6`. The earlier scoped authoring patches were excluded. With the actor Map handling the other reads, both the player Map and native relation passed 341 R12S tests across 15 files each. The benchmark checks that an earlier partial collection remains partial and that deleting a position in a later snapshot leaves the earlier one readable. No live ACT or browser run was performed.

Run from the repository root with dependencies installed and CACTBOT_SOURCE pointing to an absolute path to the reference checkout (tested with e79ea7f). The [runner](experiments/ecs/run.sh) patches only a disposable archive. Run the benchmark in its scratch copy because it writes backend.mjs.

```sh
(
  set -eu
  root=$(git rev-parse --show-toplevel)
  python3 docs/experiments/ecs/screen.py
  mkdir -p .cache
  temp=$(mktemp -d "$root/.cache/ecs-XXXXXXXX")
  mkdir "$temp/repo"
  git archive cef574b6 | tar -x -C "$temp/repo"
  ln -s "$root/node_modules" "$temp/repo/node_modules"
  cp -R docs/experiments/ecs "$temp/trial"
  cd "$temp"
  echo '{"private":true,"type":"module"}' >package.json
  npm install --ignore-scripts --no-audit --no-fund miniplex@2.0.0 bitecs@0.4.0 esbuild@0.28.2
  (cd trial && node bench.mjs)
  bash trial/run.sh
)
```

Revisit a shared query when several encounters independently maintain the same changing actor membership across multiple properties. Compare an incremental query with a direct filter on those real consumers. Keep event-time evidence in the mechanic even if the world eventually adopts an ECS.

## Reversing ownership — an incremental world

The first trial built an index from a snapshot. In this second trial the actor store is the source of truth for **positions and jobs**. No position Map or job dictionary is copied alongside it. Status applications and raw status lists keep their existing stores. The production branch remains unchanged.

### Start with a log, an actor and a time

An actor ID locates a slot. A fresh spawn can reuse that slot, so a reference also carries the observed generation. A position system writes observations and withdrawals. A job system owns provenance, generation and roster withdrawal. Both operate on the same actor store. They run in log order before the mechanic reads the resulting view. A movement changes one actor. A roster refresh may affect several. Identity replacement clears jobs without throwing away position evidence.

The public read remains `world.actorPosition`, `world.actor` or `world.player`. R12S still records direction when a tether arrives and still owns the assignment. Moving a clone later must not rewrite that decision. No ECS scheduling, extra rule authoring or global relationship registry was needed.

[Map](experiments/live-ecs/map.mjs) stores one record per actor. [Miniplex](experiments/live-ecs/mini.mjs) updates an entity and reindexes on component membership changes. [bitECS](experiments/live-ecs/bit.mjs) maps log IDs to numeric entities and writes the changed component. The [ReScript trial](experiments/live-ecs/live.patch) shares a single opaque ActorStore type between the two systems. The outer state still carries job diagnostics next to that handle. Four tests that inspected the old storage layout now check observations, source, keys or mutation rejection through the new representation. The old Map-specific assertion was deliberately removed.

### One live store, several times

A mutable world cannot be captured directly by a delayed callback. The [frame implementation](experiments/live-ecs/store.mjs) gives readers frozen handles. On write the old handle keeps the affected ID, its previous record and a link to the next handle. The newest handle owns the store and has no backward link. Reading an old handle follows changes until it finds that actor's previous value or reaches the live store. A write or enumeration on an old frame reconstructs an independent store, using the earliest change for each ID. Empty worlds start independently.

This has a real cost. A retained old handle can keep the entire subsequent change chain alive. An unchanged actor is the worst case for historical lookup. A [second policy](experiments/live-ecs/reconstruct.patch) reconstructs and caches the old store on a historical read when the first change is for another actor. It trades the first traversal and a copy for cheap subsequent reads. It does not bound retention before that read. The JS private fields also require an explicit export path if frames must survive serialization. The trial only exercises in-process frames.

### Measurements

Bun 1.5.0, identical generated WorldState entry points and synthetic events. Each timed batch feeds 4,096 ActorMove events and reads the moved actor's position after each one. Initial spawns and input generation are outside the timer. Times in ms are medians of seven runs after warmup. The historical test retains a frame and moves a different actor 32,768 times. Cold is a single first lookup. Warm is the median of five batches of 100 more lookups.

| Store                        | 8 actors | 64 actors | 256 actors | Cold historical | Warm historical ×100 |
| ---------------------------- | -------: | --------: | ---------: | --------------: | -------------------: |
| Existing engine              |    10.23 |     29.43 |     102.77 |           0.077 |                 0.01 |
| Live Map                     |     7.16 |      6.09 |       5.81 |           1.107 |                30.30 |
| Live Miniplex                |     7.75 |      6.40 |       6.25 |           0.904 |                29.20 |
| Live bitECS                  |     7.81 |      7.31 |       6.93 |           2.145 |                46.09 |
| Map with reconstruction      |     5.85 |      6.49 |       5.83 |           1.529 |                 0.02 |
| Miniplex with reconstruction |     7.98 |      6.45 |       6.60 |           1.584 |                 0.02 |
| bitECS with reconstruction   |     8.09 |      8.69 |       7.83 |           1.110 |                 0.03 |

The scaling difference is consistent with removing a whole-map copy per movement. Tiny differences between incremental stores are weak evidence. This benchmark excludes parsing, rendering and real encounter input frequencies. It does not establish a production bottleneck or measure retained heap.

### What a component query actually knows

A [combined query](experiments/live-ecs/join.patch) asks for actors with both job and position records. After removal it still finds the departed actor because both records preserve evidence of departure. After time passes a remaining actor may have a stale position without any change in membership. In the [seven-step probe](experiments/live-ecs/join.mjs) all three stores produced the same candidates. Existing freshness and validity checks narrowed those candidates to the correct answers. Requiring only component presence would give wrong advice. Maintaining a second membership for fresh actors would require time and a caller-specific age policy.

**Decision.** Keep direct author-facing queries. If profiling identifies movement copying as material, try a small incremental actor store first. Before adopting it, measure the oldest retained frame in real sessions and compare memory use with a persistent map. Consider an ECS library again when multiple independent systems need the same changing component intersections. The library removed neither the time policy nor the actor lifetime decisions in this trial.

### Verification and reproduction

Each live store passed 7,785 tests in 350 files, including R12S. Each reconstruction variant passed 470 focused tests in 21 files. Both policies on every backend matched the original [across 513 retained frames](experiments/live-ecs/branches.mjs), with 16 branches and 11 actor IDs per frame, comparing job, generation and position after roster changes, player resets, removal and reuse. The joint query was a separate seven-check probe per backend. No live ACT or browser run was performed.

From the root with installed dependencies and absolute CACTBOT_SOURCE as above, run in a disposable copy. The [runner](experiments/live-ecs/run.sh) switches stores between fresh processes.

```sh
(
  set -eu
  root=$(git rev-parse --show-toplevel)
  mkdir -p .cache
  tmp=$(mktemp -d "$root/.cache/live-ecs-XXXXXXXX")
  cp -R docs/experiments/live-ecs "$tmp/trial"
  cd "$tmp"
  echo '{"private":true,"type":"module"}' >package.json
  npm install --ignore-scripts --no-audit --no-fund miniplex@2.0.0 bitecs@0.4.0
  for dir in control live; do
    mkdir "$dir"
    git -C "$root" archive 8850aac6 | tar -x -C "$dir"
    ln -s "$root/node_modules" "$dir/node_modules"
  done
  (cd control && node_modules/.bin/rescript build)
  cd live
  patch --fuzz=0 -p1 <../trial/live.patch
  cp ../trial/store.mjs src/engine/world/
  cp ../trial/map.mjs src/engine/world/backend.mjs
  node_modules/.bin/rescript build
  bash ../trial/run.sh
)
```

## Can mechanics own all the history?

**Keep the value of a World that is still in use. Drop the engine-managed chain of changes.** A mechanic knows which direction to remember from a tether. Only the scheduler knows which inputs had arrived at a deadline. A replay caller can also retain a frame and advance two independent futures from it. These are three different reasons to remember something.

### Who reads which time?

A source scan at `8850aac6` found five direct calls constructing WorldState query views in production ReScript. The encounter tree mentions world in 260 files, with no direct construction there. These are entry points, not proof that arbitrary callbacks cannot retain a view.

| Reader                                                                         | Required observation boundary                               |
| ------------------------------------------------------------------------------ | ----------------------------------------------------------- |
| [SessionRules.receive](../src/engine/session/SessionRules.res)                 | Accepted input, including its own observations              |
| [RuleCallbacks](../src/engine/session/RuleCallbacks.res), scheduled resolution | Due time, using the snapshot chosen by the scheduler        |
| RuleCallbacks, watch expiry                                                    | Expiry time, with the last query outcome carried separately |
| [SessionCueBinding](../src/engine/session/SessionCueBinding.res)               | Cue time, including cues crossed before a later input       |
| [Runtime](../src/lib/shell/Runtime.res)                                        | Current event's job diagnostics                             |

[RuleTask.t](../src/engine/session/RuleTask.res) carries the event, capture, owner, timing and watch/query data. It has no required World field. [CombatSession](../src/engine/session/CombatSession.res) observes the new input before SessionRules.advanceEarlier drains earlier deadlines against the previous frame. Routed sessions share source observations. A mechanic cannot fix this ordering by remembering the role at cast time. A job change between the cast and deadline can legitimately change the answer.

[ActorJobTriggers](../tests/rescript/unit/ActorJobTriggers_test.res) gives the smallest counterexample. A removal at 20 ms must leave the heal due at 13 ms intact. A removal at 13 ms must invalidate it before the closing tick. With only the latest actor table the first replay emitted nothing. The second still passed. Neither input is malformed.

### Remove one guarantee at a time

All variants use the preceding live trial's ReScript bindings and representation test changes. Only position and job storage varies. Status data, author code and scheduling stay fixed.

| Actor storage                                                      | ActorJobTriggers |  Full suite | Retained frames                            |
| ------------------------------------------------------------------ | ---------------: | ----------: | ------------------------------------------ |
| [Current table only](experiments/world-history/current.mjs)        |            11/12 | 7,749/7,785 | Earlier reads silently see later writes    |
| [One input of undo](experiments/world-history/window.mjs)          |            12/12 | 7,733/7,785 | Rejects expired reads and forks            |
| [Immutable.js Map 5.2.1](experiments/world-history/persistent.mjs) |            12/12 | 7,785/7,785 | 513 frames × 11 actors agree with baseline |

The window remembers the first pre-write row per changed ID during [one CombatSession.advance](experiments/world-history/window.patch). It restores the deadline case. Direct world fixtures that bypass advance do not get input boundaries. The window also refuses old-frame enumeration and branching. Its larger failure count reflects explicit rejection and shared fixture reuse. The 36 and 52 failures are not counts of distinct gameplay defects. For example, [RaidReplicaPosition](../tests/rescript/encounters/RaidReplicaPosition_test.res) derives several scenarios from one observed world. Mutating that world contaminates subsequent cases.

[Immutable.js Map](https://immutable-js.com/docs/v5/Map/) uses a hash-array mapped trie. Each frozen frame handle keys its own map root in a WeakMap. A changed row gets a new value, unchanged structure can be shared and no root points to a future frame. No undo log, old-frame reconstruction or special branch operation is needed. The differential compares job, generation and position values directly, since comparing opaque tokens alone would be insufficient. It includes 16 forks.

### Is retaining values expensive?

Same Bun 1.5.0 movement and historical probes as above, rerun together. Times are ms. Historical columns use 32,768 intervening updates to another actor.

| Store                | 8 actors | 64 actors | 256 actors | Cold historical | Warm historical ×100 |
| -------------------- | -------: | --------: | ---------: | --------------: | -------------------: |
| Existing engine      |    11.24 |     31.48 |     107.33 |           0.036 |                 0.01 |
| Persistent actor map |     6.45 |      7.82 |       6.98 |           0.031 |                 0.02 |

A standalone minified ESM bundle of the persistent adapter with esbuild 0.28.2 measured 19,001 gzip bytes, compared with 407 for the intentionally incomplete current-only control. This is a dependency cost estimate. There was no application bundle, retained heap or live ACT measurement. The JS handle requires in-process identity. Map enumeration order also deserves a separate check before any consumer treats it as observation order.

**Recommendation.** Keep the current public API and mechanic-owned evidence. If real movement profiles justify changing storage, compare a persistent map with a smaller implementation behind the existing read interface. The experiments do not justify a new encounter callback, a general history API or an ECS scheduler.

Run `bash docs/experiments/world-history/run.sh` from the project root with the same prerequisites as the preceding trial. The [runner](experiments/world-history/run.sh) builds disposable archives and checks the two intentionally failing controls before the persistent candidate. Failure totals can depend on test order. Inspect the per-variant logs when reproducing.

## Effects and status lists on the same actor

The [status trial](experiments/status-store/status.patch) moves the remaining two actor-indexed stores into the same persistent table as job and position. The original World already exposed status queries. The change is where updates and searches happen. A normalized actor ID selects one row. That row holds position, job, effect observations and raw status lists by family. A gain copies only that target's effect dictionary inside the row. The outer table is the experimental variable.

An exact application still uses target, effect and source. Refresh establishes a new application sequence, an isolated loss is evidence of removal, and losing the latest alternative cannot revive an older one. A raw list with unknown coverage cannot establish absence. The three families remain separate from gain/loss evidence. A replacement clears both status fields on that actor, while job and position retain their generation and withdrawal rules. No mechanic, alarm or callback changed.

### Five implementations

- [Copy](experiments/status-store/copy.mjs) clones a native Map of all actor rows per write. It isolates the benefit of grouping observations by target without a specialized persistent collection.
- [Pages](experiments/status-store/pages.mjs) copies a directory of at most 32 pages and one native Map per write. It selects a page from the low five ID bits.
- [Mixed pages](experiments/status-store/mixed.patch) changes just that selection to the high five bits of a 32-bit product. In the stride-32 workload the original puts 64 actors in one page. Mixing spreads them across 20 pages with at most five actors per page. Both keep the entire ID as the key. Neither bounds the worst-case page size.
- [Immutable.js 5.2.1](experiments/status-store/immutable.mjs) and [hamt_plus 1.0.2](experiments/status-store/hamt.mjs) provide the persistent outer map via the same [adapter](experiments/status-store/store.mjs). Each retained handle keeps one root, with no forward chain or reverse deltas.

All five passed the full suite of 7,785 tests across 350 files. The [differential replay](experiments/status-store/probe.mjs) also compared 513 retained frames with the unmodified baseline at receipt and 15 ms later, across five actor IDs and 16 forks. It includes refresh, two sources, duplicate loss, an unpaired loss, all three list families, actor replacement and exact expiry. It checks the public answers, including current player effect, latest application, position, job and generation.

### Measurements

Node 26.15.1. The [timing probe](experiments/status-store/measure.mjs) processes 1,024 synthetic gains and refreshes, reading immediately after each event. Each column is the median across three fresh processes with varied execution order, each reporting the median of five warmed runs. Times are ms per batch. The first three columns use four effects per target and latest-application lookup. Stride uses 64 targets 32 IDs apart. Dense uses 128 effects on one target. Exact uses 64 targets and a direct identity lookup. These are separate workloads.

| Store           |     8 |    64 |    256 | Stride | Dense | Exact |
| --------------- | ----: | ----: | -----: | -----: | ----: | ----: |
| Existing engine | 12.84 | 65.19 | 171.20 |  67.89 | 35.55 | 39.47 |
| Copy            |  6.18 |  6.18 |  14.08 |   6.47 | 37.04 |  7.02 |
| Pages           |  4.91 |  5.41 |   5.42 |   8.91 | 37.72 |  4.00 |
| Mixed pages     |  5.31 |  5.04 |   5.18 |   7.46 | 38.38 |  4.03 |
| Immutable.js    |  5.74 |  5.58 |   5.56 |   6.54 | 38.20 |  4.03 |
| hamt_plus       |  5.25 |  6.64 |   5.31 |   7.12 | 38.37 |  3.86 |

The memory probe keeps either the last World or every World from the 64-target workload. It measures the change in V8 heapUsed after forced GC, excluding the prebuilt input stream. The table uses the same median-of-medians procedure. Values are estimates of retained heap in KiB, excluding native memory and peak allocations. The last column is standalone adapter plus backend size from esbuild 0.28.2, minified and gzipped, in bytes.

| Store           | Last frame | All 1,024 frames | Gzip bytes |
| --------------- | ---------: | ---------------: | ---------: |
| Existing engine |         63 |           11,294 |          — |
| Copy            |        148 |            2,408 |        525 |
| Pages           |        151 |            1,071 |        590 |
| Mixed pages     |        151 |            1,069 |        606 |
| Immutable.js    |        160 |            1,221 |     19,121 |
| hamt_plus       |        145 |            1,214 |      3,472 |

### Decision

Group effect observations by target if profiling supports a change. Even Copy cuts the 64-target latest-application workload from 65.19 to 6.18 ms. The different outer maps are much closer to each other. The dense case removes the benefit because copying and searching one large inner dictionary remains. The current engine also retained less heap when only the newest frame survived. The all-frame case is a stress test, not evidence that a live session holds that many Worlds.

For another trial take mixed pages and hamt_plus forward together. Mixed pages has the smallest retained history in this run and no runtime dependency. Its distribution and page count are ours to maintain. The library avoids that decision with a small adapter. Close timings do not establish a winner. Before adoption, measure actual simultaneous targets, effects per target, ID distribution and live frame retention. Check library maintenance and compatibility separately. No browser, live ACT, production bundle or end-to-end latency measurement was performed.

### Reproduction

Use the repository dependencies, Node with registerHooks and an absolute CACTBOT_SOURCE as above. The [runner](experiments/status-store/run.sh) accepts `--measure-only` to skip the five full suite runs. The [loader](experiments/status-store/load.mjs) supplies the raw resources normally imported by Vite.

```sh
(
  set -eu
  root=$(git rev-parse --show-toplevel)
  mkdir -p .cache
  tmp=$(mktemp -d "$root/.cache/status-store-XXXXXXXX")
  cp -R docs/experiments/status-store "$tmp/trial"
  cd "$tmp"
  echo '{"private":true,"type":"module"}' >package.json
  npm install --ignore-scripts --no-audit --no-fund immutable@5.2.1 hamt_plus@1.0.2 esbuild@0.28.2
  for dir in control candidate; do
    mkdir "$dir"
    git -C "$root" archive 8850aac6 | tar -x -C "$dir"
    ln -s "$root/node_modules" "$dir/node_modules"
  done
  (cd control && node_modules/.bin/rescript build)
  cd candidate
  patch --fuzz=0 -s -p1 <"$root/docs/experiments/live-ecs/live.patch"
  patch --fuzz=0 -s -p1 <../trial/status.patch
  cp ../trial/store.mjs src/engine/world/
  cp ../trial/copy.mjs src/engine/world/backend.mjs
  node_modules/.bin/rescript build
  bash ../trial/run.sh
)
```

## Replay of an ACT recording — The Abyssal Fracture (Extreme)

The [cactbot timeline guide](https://github.com/OverlayPlugin/cactbot/blob/e79ea7f/docs/TimelineGuide.md) uses this recording as an example. The local checkout at `e79ea7f` supplied one 104,744-line file with three notices for territory 491. These sections are not three independent encounters or three verified pulls. The [runner](experiments/log-world/run.sh) checks the file digest and leaves the recording outside this repository.

### What could be replayed

All final checksum fields were empty. The [input preparation](experiments/log-world/setup.mjs) appends a fixed 16-digit placeholder for the reader's shape check. It does not recover or authenticate a checksum. File order is preserved. Relative time uses milliseconds from the first row, clamped to the running maximum on 16,361 rows. The result is a replay clock. Precise receipt latency cannot be inferred from it.

The engine parsed 70,504 events and ignored 13 rows. It rejected 34,227 rows. The runner excludes these before advancing the accepted sequence, so each rejection does not also inject a source discontinuity. A contiguous sequence describes this filtered stream only.

| Excluded type                               |   Rows |
| ------------------------------------------- | -----: |
| 21 and 22, actions                          | 18,201 |
| 261, combatant memory additions and changes | 15,120 |
| 31, gauge                                   |    884 |
| 12, player stats                            |     15 |
| 260                                         |      7 |

The 261 rows have no populated fields after the ID. The 495 removals parsed. No missing fields or actions were synthesized. All 9,509 gains, 5,954 losses, 16,267 StatusEffect lists and two StatusList3 records parsed. This is useful coverage for effect storage. Missing additions and changes can affect identities, lifetimes and rule outcomes. Neither matching outputs nor successful parsing proves gameplay correctness.

### Population and lifetime

The [baseline profiler](experiments/log-world/profile.mjs) samples after every accepted input starting at the first territory notice. Percentiles are weighted by input, so a long silence contributes no extra samples. A row is the union of actor IDs in job, position, effect and raw list evidence, including withdrawal records. The job count excludes removed records. Neither measures visible actors. Active means the latest evidence for a target/effect/source key is a gain still within its duration at the replay clock.

| Per-input measurement                   | Median | p95 | Peak |
| --------------------------------------- | -----: | --: | ---: |
| Distinct actor rows                     |    140 | 228 |  244 |
| Job records without removal             |     64 |  75 |   85 |
| Stored effect keys                      |    389 | 547 |  574 |
| Targets with stored effects             |     11 |  12 |   14 |
| Largest effect dictionary on one target |     55 |  74 |   82 |
| Estimated active effects                |     55 |  95 |  138 |
| Largest active count on one target      |      9 |  13 |   18 |
| Raw list records                        |     11 |  13 |   15 |
| Scheduled log tasks                     |      0 |   1 |    3 |

The three territory sections peaked at 215, 244 and 232 rows, respectively. The corresponding effect key counts peaked at 574, 544 and 500. The earlier four-effects-per-actor benchmark misses both the concentration on a few targets and the amount of removal or expiry evidence retained. Deleting those records on expiry would change what the engine knows about a later removal or an older alternative.

The [retention probe](experiments/log-world/live.mjs) watches session frames, World objects and job record roots (the shared actor-store handle on candidates) via weak references. It excludes shared empty roots. After yielding to the event loop it asks Node for two collections every 4,096 raw rows, on increases in scheduled task count and at the end. In 79 checks, 56 with pending tasks, median and p95 were one surviving object of each kind. One mixed-page run reached two World objects and two actor roots, while another reached one. The longest observed remaining task delay was 54 seconds. A long delay did not correspond to a long series of retained Worlds.

World identity changed after a median of one accepted input and p95 of six. Elapsed gaps between changes had median 0 ms and p95 269 ms. These gaps include silent periods and time clamping. They measure how long a value remains current, not object lifetime after replacement. Forced collection gives sampled reachability, not a precise deallocation time or a heap peak. The standalone adapter omits live routing, UI, recording, host queries and independent ticks. The live connection can still hold both sides of a step while handling position requests, and earlier deadlines still need the previous frame.

### Cost with the recorded distribution

The [timing harness](experiments/log-world/bench.mjs) prepares the accepted inputs once. Each Node 26.15.1 process warms up with one replay and reports three timed replays. Values below are median milliseconds for the entire accepted stream. CombatSession.advance includes input application and player job resolution. CombatSession.stepPrepared additionally runs execution tracking, lifecycle, timeline, rules and delivery. These are separate measurements. Neither includes parsing or real-time waiting.

The [adapter replay](experiments/log-world/live.mjs) separately compiled the actual English and Korean catalogs, timeline and Zeromus Extreme encounter. On the existing engine, mixed pages and hamt_plus it emitted 82 alerts with identical ordered tuples of accepted sequence, message key, due time, severity and values. The comparison checks a digest of those tuples and counts, with zero content failures and no sequence discontinuities. It covers neither translated display text nor the missing action rows.

| Store           | Advance | With rules | With-rules range |
| --------------- | ------: | ---------: | ---------------: |
| Existing engine |   1,468 |     10,860 |    10,761–10,968 |
| Copy            |     490 |          — |                — |
| Pages           |     282 |          — |                — |
| Mixed pages     |     292 |      8,862 |      8,788–9,132 |
| Immutable.js    |     296 |          — |                — |
| hamt_plus       |     300 |      8,946 |      8,842–9,107 |

**Recommendation.** Keep the per-target grouping and persistent values as the next implementation candidate. Including rules reduced elapsed time by about 18% versus the existing engine in this filtered replay. The two candidates' ranges overlap. This does not select a hashing strategy, establish a live performance problem or warrant dropping historical reads. Prefer evaluating hamt_plus for integration first if its maintenance and compatibility check out. Keep mixed pages as a dependency-free control. Prioritize actual live heap and latency over the cost of retaining every frame. Before adoption, repeat with a current producer recording that includes actions and movement, ideally in an encounter that also consumes status evidence on delayed decisions.

Run `bash docs/experiments/log-world/run.sh` with an absolute CACTBOT_SOURCE pointing to the reference checkout. The script builds fresh archives and compares aggregate output. Only the scripts and aggregate findings are committed.

## Engine decision — persistent actors in World

A world represents one point in the ordered input stream. Its [actor index](../src/engine/world/ActorStore.res) maps normalized IDs to [typed observations](../src/engine/world/Actor.res). Each actor can independently have a job generation, a position sample or withdrawal, status applications and raw status lists. A status gain can arrive before the first job or position observation. The index needs no entity registration step.

- World owns player identity, party, combat, gauge and the decision about which actor changed. Job diagnostics belong to the collection because an invalid observation may have no usable ID.
- The actor stores evidence. Position freshness, application expiry and encounter sequence floors are evaluated at query time. Delayed rules keep their existing time semantics. Encounter authors still read `world.player` and the same queries.
- Replacing an actor clears its status evidence and starts a new generation. The replacement packet may already supply a new position. Switching players clears jobs while preserving independent position and status observations. Withdrawing a roster only withdraws jobs learned from that roster.

Belt.Map.String shares unchanged branches between versions. Immer freezes the new tree path at publication and skips frozen subtrees. This lets a retained world stand on its own without the prototype's JavaScript adapter, token registry or extra package. Small effect and snapshot dictionaries still copy on write within one target. Roster withdrawal still scans the index. These costs are worth revisiting if large parties or many effects per actor dominate a recording.

### Verification against the previous engine

The differential probe agreed on 513 branched worlds at two times for five actors. The recorded replay above produced the same 82 ordered alerts and zero content failures. The 34,227 rejected rows remain outside this comparison. No live ACT or recent movement-heavy recording was verified.

With the same prepared 70,517 inputs, one warm-up and three timed passes of [CombatSession.advance](experiments/log-world/bench.mjs), the previous engine took 1,465 / 1,423 / 1,454 ms and the typed index took 301 / 305 / 315 ms. These timings exclude parsing and encounter rule execution. The earlier prototype measurements use different storage and cannot establish end-to-end speed for this implementation.

## Which mechanic memories can World answer?

At `1acb5d81` the new index changes the cost of reading actor evidence. The public questions and their time semantics are unchanged. The best migration candidates were already expressible with the query used by Sephirot Unreal.

I screened all 499 ReScript files under `src/content/encounters`. Literal references to GainsEffect occur in 131 files, LosesEffect in 25, actorPosition or ActorPositionEvidence in 27, ActorMove, ActorSetPos or CombatantMemory in 26, and AddedCombatant in 51. These overlapping counts include declarations and helper names. I reviewed all 30 LosesEffect mentions for paired writes and followed selected consumers. This screen can miss helpers that hide event names and gain-only caches. It does not reclassify every field of the historical inventory.

### Three substitutions

The [scratch patch](experiments/log-world/ownership.patch) runs on a clean copy of that revision. Apply it there with `git apply docs/experiments/log-world/ownership.patch`, build with `node_modules/.bin/rescript build`, then run `node_modules/.bin/vp test run tests/rescript/encounters/*{Strayborough,R10s,CloudOfDarkness}*.res.js` in Bash or Zsh. The patch includes the failing comparison deliberately.

| Consumer                                              | Change tried                                                                                                                    | Result                                 |
| ----------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------- |
| Strayborough, Ill Intent, Fleshbuster and Ghostduster | Read F6D at each cast. Drop the ghost flag and both bookkeeping rules. Keep solid line order.                                   | Passed                                 |
| R10S, Cutback Blaze, Sickest Take-Off and fire checks | Read the latest active 136E or 136F using the existing element table. Keep the gain announcement, drop the loss rule and field. | Passed                                 |
| Cloud of Darkness Chaotic, same-side art              | Read 1052 while retaining the separate player position reference.                                                               | Lost a warning after actor replacement |

The first two suites passed 140 tests together. Across all seven files 180 of 181 passed. In the [Cloud test](../tests/rescript/encounters/AllianceCloudOfDarknessChaotic_test.res), 1052 arrives at 100 ms. CombatantMemory adds the player at 1,250 ms, removes and adds it again at 1,315 and 1,317 ms. A fresh side observation restores position evidence. There is no second gain. The original rule emits thirdArtStart at 5,600 ms, the trial stays silent. This is a tested recovery expectation. Its incidence in normal gameplay remains unknown. Keep the local assignment until that question is settled. Weakening World replacement semantics would affect unrelated actors.

The original flags follow gain and loss packets. The query also observes estimated expiry, actor replacement, the player and encounter sequence floors, and source-specific removal. Check actual gain-to-cast intervals against reported duration before adopting either passing substitution. A passing fixture alone cannot settle those distinctions.

### What survives the screen

| Question                                         | Examples and decision                                                                                                                                                                                                                                                              |
| ------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Which effect is active now?                      | Try Strayborough first, then R10S. P12S Pangenesis tilt and Mad Bowels wind also have phase gates. Verify their reset boundaries before broadening a read.                                                                                                                         |
| What did this application mean?                  | Zoraal Ja Extreme accepts 830 only in Knockaround with original duration over ten seconds. R8S Wolves assigns a group from duration. Euphrosyne needs the final ten seconds of march. Preserve those decisions even if World supplies a raw application.                           |
| Which occurrence is being resolved?              | TOP Hello World consumes rot on other events and clears the set at a latent defect. South Tablet waits six seconds after loss and checks for a new application. Smileton can clear color on a mix. South Stars compares against pre-damage stacks. Keep the occurrence boundaries. |
| Which actors belong to this mechanic?            | Mad Accretion uses both active and previously observed targets. DSR Doom counts four distinct targets to infer absence. R12S Rot distinguishes unknown from a witnessed alternative. The latest personal effect cannot establish any of these.                                     |
| Where was the actor when the mechanic committed? | R12S Idyllic fixes direction at tether receipt. R3S Tag Team selects clones by tether. Doomtrain Hail selects a tracked actor and movement number. World can supply coordinates while the mechanic retains the selection and observation time.                                     |

Several loss packets are themselves instructions, including Shadowcaster wards, FRU Ice Veil, Jeuno interrupts and R12S Curtain. Removing a redundant field does not justify removing an alert, a scheduled action or a transition. No shared status flag helper or new actor component is required by these trials.

## Gains without a corresponding loss rule

At `8370fc77` the [registration screen](experiments/log-world/gains.mjs) loaded 201 encounter entry points including shared helpers and grouped event rules. After a ReScript build, run `bun docs/experiments/log-world/gains.mjs` from the repository root. The JSON output includes each gain's encounter file, rule, selector IDs, callback names and overlap with explicit loss IDs in the same encounter. Shared rules count once per registration. The screen found 421 gain registrations and 38 loss registrations.

| Explicit loss coverage | Gains | Interpretation                                                                                             |
| ---------------------- | ----: | ---------------------------------------------------------------------------------------------------------- |
| None                   |   388 | Across 88 encounters. 93 specify updateState, 218 postRun, 146 delayMs and 61 guard. These counts overlap. |
| Partial                |     3 | P12S engrave-two-assignment and pangenesis-assignments, R12S flesh-chains. Check individual IDs and phase. |
| All                    |    29 | Matching IDs alone do not establish that the loss clears this gain.                                        |
| Predicate              |     1 | Dancing Mad tele-portent-pair and tele-portent-move-away both use isLocalArrow without a selector ID.      |

These are registration counts. A postRun can update state, an updateState can advance a round, and a delayed guard can consult World without a dedicated loss rule. The screen is exhaustive for these declarations. The following consumer review is selective.

### Five substitutions in a separate build

| Mechanic             | What the consumer actually asks                                                                            | Decision                                                                                                       |
| -------------------- | ---------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| R6S Color Riot       | A tank chooses a color from 1163 or 1164. Other roles use different instructions.                          | Strongest candidate. The gain rule only stores tint. Confirm persistence through the last relevant cast.       |
| Windurst Shinryu     | 14E8 or 14E9 announces an aspect immediately. Nebula later picks vertical safety.                          | Retain the immediate alert. A shared effect table could drive both reads if the effect still exists at Nebula. |
| R4S Basic Witch Hunt | 24B reverses the bait. The answer is emitted 200 ms after 95DE.                                            | Keep the assignment. Querying at delivery introduces a new timing dependency.                                  |
| R4S Electron Stream  | The door phase assigns color. The wall phase reuses FA0 and FA1.                                           | Preserve phase ownership and the previous side.                                                                |
| R12S Mutation        | 12A1 or 12A3 gives an immediate instruction and determines later shapes, black hole and near/far guidance. | Keep alpha/beta as a guide concept. Three later consumers benefit from the named assignment.                   |

In the R4S, R6S and Windurst suites, 459 of 460 existing tests passed. The Stream test gives FA1, enters the wall phase with 95F2, gives FA0 and then casts 95D6. Reading current color changed north to south. This isolates the phase filter. The checked-in R4S timeline places the Stream casts before the transition. The test does not establish that a later Stream happens in a normal pull.

In the R12S suites, 340 of 341 existing tests passed. The Meteor test directly inspected the removed sharedState.mutation field. Replacing that one assertion with a check for 12A1 on the same live and routed frames gave 341 passes. This checks that the input survives, not that every future consumer sees alpha. The Mana fixtures exercise short intervals. The timeline places B507 at 18.4 s and B52B/B52C at 43.8 s. Neither timestamp gives the actual expiry of the player's mutation.

### What timing changes

Nine synthetic probes used a ten-second gain. In the three affected test files the control passed 99 of 99 and the substitution passed 94 of 99. Four probes agreed before expiry. At expiry Color Riot fell back to a generic tank cleave and both Nebula variants fell back to unknown. Witch Hunt changed far to near twice, once with a cast 200 ms before expiry and once at expiry. The cast 201 ms before expiry still agreed. These are semantic boundaries, not measured game timings.

The local state can also end **earlier** than the status. Orthos 91–100 invalidates temperature at Paradoxum and separately checks the stored identity for loss or expiry. Euphrosyne consumes the spinner once. P6S resets the predation side at Cachexia reset. Queen Eternal seeds floating from EE6 and then follows system messages 2940 and 2941. R12S uses current effect evidence for the delayed Portent guard while retaining meteor targets and assignments. These mechanisms need different end conditions even though all begin with a gain.

Before moving a field, identify the last consumer and the event that ends the assignment. For R6S and Windurst, compare the actual application, refresh, loss and reported duration with that consumer in a normal recording. No such recording was used here. The existing currentPlayerEffect query is sufficient for testing the hypothesis. There is no reason yet to introduce a generic last-gain query.

### Reproduction

Use two clean copies of `8370fc77` with dependencies installed. Apply [the nine probes](experiments/log-world/gain-checks.patch) to both. Apply [the five substitutions and Meteor assertion change](experiments/log-world/gain-reads.patch) only to the candidate. Run `node_modules/.bin/rescript build` in each copy. The following commands use Bash or Zsh. The first command intentionally exposes five differences in the candidate. The second exposes the phase difference. To reproduce the original suite counts, omit the probes and exclude the Meteor test file from the substitution patch.

```sh
node_modules/.bin/vp test run tests/rescript/encounters/{RaidR6s,WickedThunderSavageWitchHunt,AllianceWindurstThirdWalk}_test.res.js
node_modules/.bin/vp test run tests/rescript/encounters/{RaidR6s,WickedThunderSavage,AllianceWindurstThirdWalk}*.res.js
node_modules/.bin/vp test run tests/rescript/encounters/RaidR12s*.res.js
```

## Can the author read the lifetime in guide order?

At `8f330416` the next question was whether an author could find what starts a mechanic, what remains available to later steps, and what stops each warning. I kept the observations and decisions in guide order and changed only where three mechanics remember their evidence. This is a source and behavior comparison. No human author was timed.

### Three edits using the existing API

| Guide instruction  | First useful observation                                                      | End of the remembered value                                                           | End of scheduled work                                                                                                                                |
| ------------------ | ----------------------------------------------------------------------------- | ------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- |
| R6S Color Riot     | A personal 1163 or 1164 assigns tint. A cast can still arrive first.          | A new personal gain replaces it. Two attacks can read it.                             | Both reads are immediate.                                                                                                                            |
| Windurst Nebula    | A personal aspect both assigns light or dark and announces it.                | The next assignment replaces it. Nebula leaves it intact.                             | Immediate. A cast before the first assignment still gives unknown safety.                                                                            |
| Euphrosyne Spinner | A personal gain arms the normal warning. A tether offers an earlier deadline. | The first resolution consumes the stored identity and checks activity before warning. | A fresh accepted gain replaces the normal task and cancels the old tether task. The other deadline can still run after consumption and find nothing. |

The first two preserve an assignment past the synthetic expiry from the previous experiment. An author can read the gain and the next cast together. The ordinary rules already had this order. Moving the field into [Mechanic.make](../src/content/MechanicHandler.res) confines writes to that group and removes a field and its initializer from another file. It still requires choosing between collect (R6S), postRun (Windurst, where the gain also speaks), and preRun (Spinner, where an accepted gain must store its identity before scheduling). Grouping alone does not explain these choices. The changes across each pair of source files were +2, +3 and zero lines respectively.

For Spinner the preview stays independent with its own suppression. Both competing deadlines call the same consumer. This is the stronger reason to group them. A reader can verify the two paths to the single-use value together. In contrast, R12S Mutation is a named assignment used across files, and the [Bonds experiment](encounter-api-proposal.md) requires an ordinal that survives the next start. Keep those facts accessible to their consumers.

### Two controls on Spinner

The gain at 2,000 ms sets a normal warning for 20,000 ms. The tether at 3,000 ms sets an accelerated warning for 14,500 ms.

- Removing only the clear in useSpinner repeated global.stopEverything at the normal deadline. One of 19 tests failed.
- Keeping the clear and removing only cancelOn emitted the **new** lookAwayNymeia instruction at the **old** tether deadline. Both replacement tests failed, with a new gain at 14,499 or 14,500 ms. The new warning should wait until 18 seconds after its own gain.

These controlled sequences establish the scheduling semantics. They do not claim that two such gains occur in a regular pull. [SessionRules](../src/engine/session/SessionRules.res) settles a task with the current local state. Clearing the field after a read cannot prevent a stale reader from taking the next assignment. The [round boundary](../src/engine/session/SessionRoundWork.res) discards grouped local state and queued tasks together. P7S Harvest and TOP Unlimited Wave Cannon already use that stronger boundary. It also changes admission before the opener, so it cannot silently replace a handler that accepts an early cast.

### A mismatch visible to a first-time author

All three attempts compiled with a bare nullable local value initialized to `Null.null`. Thirteen of the first 115 checks then failed. [RuleCallbacks](../src/engine/session/RuleCallbacks.res) validates the initializer before admission. [SessionCodecs](../src/engine/session/SessionCodecs.res) requires a record with nonempty keys and JSON values, while the public generic initializer accepts a scalar. Wrapping each value in a record with an optional field passed all 115. The same absence now reads as an empty record.

```rescript
type pending = {spinner?: StatusEffects.identity}
let emptySpinner = (): pending => {}
```

For now, show a named record in the first author example. Before adding lifetime syntax, test whether invalid initializers can be reported with the mechanic ID at registration or whether scalar locals can be supported without changing the saved representation. Registration must not invoke a stateful initializer merely to inspect it.

### Authoring decision and reproduction

Describe each ending at the step that causes it. Leave the field untouched for another read, replace it on a new assignment, clear it in the consuming decision, and declare cancellation next to the deadline that must not survive. Use a whole round when admission, local evidence and tasks share a boundary. The existing [input readers](../src/content/MechanicInput.res) already distinguish clearing on an attempt from clearing after a decision without a diagnostic. A universal reset option would hide those differences.

Apply [the lifetime checks](experiments/log-world/lifetime-checks.patch) to a clean copy of the revision above. The patch includes the six relevant expiry checks from the previous study. Apply [the grouped variant](experiments/log-world/lifetime-owners.patch) only for the second run. In each copy run the following from Bash or Zsh.

```sh
node_modules/.bin/rescript build
node_modules/.bin/vp test run tests/rescript/encounters/{RaidR6s,AllianceWindurstThirdWalk,AllianceEuphrosyne}*.res.js
```

Both versions passed 119 tests in six files, including two repeat-and-replace scenarios and two tether replacement boundaries. The assertions do not establish identical trace IDs or ordering against unrelated simultaneous alerts. [EncounterCompiler](../src/content/EncounterCompiler.res) assigns group order and generates member IDs. The patches are research artifacts, not a proposed wholesale migration.

## Can the mechanic own a value directly?

A [scratch engine and seven encounter edits](experiments/log-world/native-locals.patch) at `ce81cadc` let a rule with a local initializer use a JSON value as its entire local state. The author still uses `Mechanic.make`. Only the experimental build changes. The initializer gives the callbacks a ReScript type. At runtime validation checks the representation, not membership in that type.

### What ECS contributes

The actor index answers questions about a normalized actor ID. The session already has a different identity for a mechanic instance. [RuleTask](../src/engine/session/RuleTask.res) combines a group or rule ID, scope owner and optional instance. [SessionRules](../src/engine/session/SessionRules.res) looks up this key before invoking a rule. An assignment shared across eight clones can have one such key. Two mechanics acting on the same player can have different keys.

| Stored fact                                       | Owner             | What can change it                                             |
| ------------------------------------------------- | ----------------- | -------------------------------------------------------------- |
| Latest status evidence                            | Actor in World    | Gain, loss, replacement and world reset. Reads check age.      |
| Color assigned for a later attack                 | Mechanic instance | A qualifying gain, consumption or the end of the owning scope. |
| Pending warning, suppression and round membership | Session           | Scheduling, replacement, cancellation and round transitions.   |

This separation is useful even without an ECS library. A counter reaching zero does not end the instance or erase its scheduling metadata. No new entity registry, component lookup or author-supplied storage strategy was needed. Keep the persistent Belt index for World. The session continues to copy or filter its existing map and freeze committed values. This experiment did not establish a performance case for changing that map.

### Authoring results

| Mechanic                     | Value tried               | What changed for the author                                                                                                         |
| ---------------------------- | ------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| R6S Color Riot               | `Unknown \| Warm \| Cool` | A cast before the first gain has a named outcome. The later cast can read the assignment again.                                     |
| Windurst Nebula              | Nullable light or dark    | One gain returns the aspect and the preview. A later cast reads the value directly.                                                 |
| Euphrosyne Spinner           | Nullable status identity  | Both deadlines can explicitly clear with null. Omitting an update preserves the current identity. Cancellation remains independent. |
| Byakko Highest Stakes        | Integer starting at zero  | Increment on the cast and return zero on delayed cleanup. The alert uses the incremented count.                                     |
| Pilgrims' Traverse Touchdown | Array of directions       | Append unique directions and restore the empty array on execution.                                                                  |
| R5S Let's Dance              | Array of directions       | Read the eight entries and clear on either successful or incomplete resolution. Hustle keeps its compound record.                   |
| R4N blast sequence           | Variant with payloads     | The first hit can end collection even with an incomplete prefix. A later gain cannot extend a firing sequence.                      |

The R4N example makes the distinction clearest. A reader can determine which data is meaningful at each step from the state type.

```rescript
type state =
  | Idle
  | Collecting(blastPlan, directions)
  | Firing(directions)
```

The original record stored a nullable plan and an array. The variant version added six lines, including extracting the directions for the first hit. It keeps plan access inside the collecting case. A record remains appropriate when fields vary independently, such as the Hustle wave and pending cleaves. R12S Mutation still has consumers across files. Sharing a named assignment there is a separate decision from the shape of a private value.

### Compatibility and limits

The first trial changed every local validator to JSON. One of 7,796 tests failed. An ordinary response without an initializer returned `localState: true`, which previously rejected the whole completion including its warning. The broader validator let it through. The second trial kept the original record contract for rules without an initializer, encounter state, captures and timer envelopes. It selected the broader schema for initialized local values at admission, collection, preRun and completion, including [response completion](../src/content/ResponseCompiler.res). The original rejection test stayed unchanged.

There are limits to the second design.

- An explicit initializer is a runtime signal, not proof that all members of a hand-built group have the same contract. The scratch code selects validators in several places. A production design should select one contract per owner during compilation and pass it through both response and ordinary execution. Never evaluate an initializer just to infer a shape.
- Native null is representable. ReScript `None` commonly becomes JavaScript `undefined`. It fails as an initializer and an undefined optional decision field means no update. Use a named variant or an explicit nullable value when clearing is meaningful.
- Direct probes rejected functions, non-finite numbers, BigInt, Map and Date. A JSON object with an empty top-level key passed the new validator, whereas the old record required nonempty keys. Verify that compatibility choice before adoption. An arbitrary JavaScript value, a persistent Belt tree or a reference to World is not an intended state contract.
- The existing one-field record is a viable fallback with no engine changes. An internal wrapper would preserve the record format but would have to unwrap values consistently for all callbacks and distinguish a missing update from a null update. This alternative was assessed by inspection only.

### Verification

Apply [lifetime checks](experiments/log-world/lifetime-checks.patch) and [native locals](experiments/log-world/native-locals.patch) together to a clean copy of `ce81cadc`. The native patch already includes the encounter edits. Do not layer the earlier lifetime-owners patch on top. Build with `node_modules/.bin/rescript build`, then run `node_modules/.bin/vp test run --maxWorkers=4` with CACTBOT_SOURCE pointing to the reference checkout. The scoped build passed 7,799 tests in 350 files, including three additional response and frame checks. The browser bundle built successfully.

Run `node docs/experiments/log-world/local-forks.mjs` from each built tree with the [same probe](experiments/log-world/local-forks.mjs). The Byakko cast at 1,000 ms starts one counter. From that retained frame a cast at 11,000 ms reports two. An independent cast at 21,001 ms reports one after the original cleanup. Each branch matched a fresh replay for alerts and local entries within its implementation. The retained entries stayed unchanged and both branches reused the same actor collection. A separate test observed a frozen array in an earlier frame after a later append. These checks cover synthetic session input and replay. They do not test live ACT, cross-version snapshot loading or identical rule IDs across the two implementations.

## Can one mechanic choose how its state is stored?

The [registration experiment](experiments/log-world/owned-memory.patch) revisits the same seven mechanics. The useful ECS distinction here is between the key that identifies a row and the code that understands its contents. The session already keys a local row by group, lifetime owner and instance. A mechanic can describe its value once for all its handlers. The session still decides which row to read, when to expire it and which immutable frame receives the write. A blast sequence belongs to a particular occurrence of the mechanic. Making it a component on Wicked Thunder would still require identifying that occurrence.

### Three trials

1. Wrapping every callback at registration passed 114 focused tests. Copying contexts required preserving fields outside the typed subset. Installing absent hooks as undefined also broke strict rule validation. Every new callback would need a corresponding adapter.
2. Moving restoration to context construction allowed condition, delay, capture and delivery to read the same authored type. Wrapping every existing mechanic's record in a value field broke two R12S Replication One tests that inspect debuffs and conflicting in retained frames.
3. Keeping the existing record path as the default fixed both tests unchanged. An optional storage argument to Mechanic.make selects a pair of functions once. The initializer still runs lazily. The prototype adapts initial, collect, preRun and explicit postRun writes before record validation. It restores a frozen view on admission, after preRun and at delivery. Selection happens once, conversion still costs work per access.

Six mechanics use the same small record around a value. Windurst stores an explicit null, Byakko starts at zero, R6S uses a tint, and Let's Dance and Touchdown use arrays. Nymeia starts with None and clears the spinner after use. A separate four-event rule observed the following sequence through a real session.

| Input | Value read | Decision        |
| ----- | ---------- | --------------- |
| 1     | None       | Set Some(7)     |
| 2     | Some(7)    | Omit localState |
| 3     | Some(7)    | Set None        |
| 4     | None       | Omit localState |

The typed decision still distinguishes Some(None) from an absent update. Unwrap that outer option before serialization. An empty cell then means a stored None. This relies on the ReScript representation at the binding boundary. It does not establish a general serialization format for nested options.

R4N instead maps Idle, Collecting and Firing to the existing collecting and blasts record. After cast 92AD and B9A counts 2D3, 2D4, branch the retained frame with either count. Both resulting sequence3 alerts and all local entries matched the original build byte for byte under JSON serialization. Each branch matched fresh replay and left its prefix unchanged. The mapping assumes Firing always has a remaining direction. The last hit already transitions to Idle. Maintaining that invariant in a second representation is a real cost.

### Recommendation and verification

Keep the owner-level decision internally. Keep ordinary records for existing mechanics. The extra storage choice on each new declaration buys little when a single record field already reads naturally. Reserve a custom conversion for a demonstrated need to preserve a stored shape. Before exposing this as an API, address the erased binding casts and the lack of a static guarantee that a custom save produces a valid record. This trial covers Mechanic.make handlers only.

Apply [lifetime checks](experiments/log-world/lifetime-checks.patch) and the registration experiment to a clean copy of 0d55ac43. Skip the earlier native-locals patch. Use the build and test commands above and run the Byakko fork probe. The browser bundle built and 7,797 tests passed across 350 files, including the ten lifetime probes and the new four-event test. The previous native experiment had three different extra tests. No live ACT run, cross-version snapshot import or performance comparison was attempted.

## Can the author supply only the initializer?

Yes for the seven trials. Keep the public signature of Mechanic.make. Its existing type parameter connects the factory and every handler. A negative compilation probe with an integer initializer and a Mechanic.handler<string> failed at the handler array. The initializer stayed lazy in the four-event test. No new type inference mechanism was needed.

R4N explains why sampling the initializer would be misleading. Idle compiles to a string. Collecting and Firing compile to objects with different fields. Nymeia starts with None, which provides no sample of a spinner identity. Choose a single storage rule at registration and apply it to each write. This preserves one decision per owner even when a component changes representation during a pull.

The [automatic storage trial](experiments/log-world/automatic-memory.patch) removes all seven storage arguments and the R4N conversion. Ordinary records pass through by identity. Scalars, arrays and null go into a record marked with an own `$local` field. A missing value in that envelope encodes None. An authored record already containing the marker gets wrapped once and restored one level. A JSON round trip covered both marker values, an ordinary value field, None, null, false, zero and an array. No existing content source used the marker. Old external records containing that key would still be ambiguous on import.

The two R4N branches again matched fresh replay and retained the prefix. Their alerts matched the original implementation. The stored prefix now contains the compiler's Collecting tag and payload slots. The original collecting and blasts fields are gone. Preserving the shape of an unchanged record and migrating a rewritten mechanic's historical snapshots are separate requirements. Only the previous explicit mapping demonstrated the latter shape for this example.

Keep storage details out of encounter declarations. The prototype still wraps callbacks, relies on erased JavaScript values and recognizes a private field on read. The next engine decision is whether the session needs a record at all for a typed mechanic. Before adopting this encoding, compare a dedicated local value slot with the existing record checks for ordinary responses. Keep the existing rejection of malformed response completions. Actor storage and session ownership need no changes for this experiment.

To reproduce, apply lifetime-checks.patch, owned-memory.patch and automatic-memory.patch in that order to e54f80ba, then repeat the preceding build, test and Byakko fork commands. Clean application reproduced the tested sources. All 7,798 tests in 350 files passed, including the unchanged R12S memory checks. The browser bundle and Byakko fork probe passed. These are synthetic checks with no live ACT or snapshot migration run.

## Does a typed mechanic need a record in the session?

The [direct value trial](experiments/log-world/direct-memory.patch) kept the same seven authored mechanics as automatic storage. The Byakko prefix makes the difference visible in the actual session row.

| At the first Highest Stakes cast | Stored localState           |
| -------------------------------- | --------------------------- |
| Automatic storage                | `{"$local":true,"value":1}` |
| Direct value                     | `1`                         |

The existing row still owns suppressions, lifetime and round identity. Its local field can hold the component value directly. As in the ECS experiments, changing the component representation leaves actor identity, actor storage and the session's scheduling order alone.

### Where validation belongs

Mechanic.make marks its installed bindings internally. An initializer alone no longer opts a raw rule into value semantics. Two shared contracts in SessionCodecs each supply a local reader, a decision schema and its response completion schema. Admission, collection, preRun and completion consult the same selector. The registration decision is shared, though the selector still runs at each boundary. A direct write undergoes validation and freezing. There is no per-callback storage adapter, private key in authored data or restoration pass.

| Probe                                                                         | Observation                                                                                       |
| ----------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------- |
| Ordinary response with a valid record initializer, warning and boolean update | Rejected the whole result, including the warning                                                  |
| Value response with false, zero, empty text, null, array or tagged object     | Stored the value and emitted the warning                                                          |
| Value response with infinity                                                  | Rejected the result                                                                               |
| Initial None, set 7, omit, clear, omit                                        | Read None, 7, 7, None                                                                             |
| Set 1 at 1 ms, collect 2 at 2 ms, deliver at 11 ms                            | Delivery saw 2 and cleared it. The two earlier frames retained 1 and 2                            |
| Byakko and R4N forks                                                          | Both branches of each matched fresh replay. R4N entries and alerts also matched automatic storage |

There are three distinct questions. Does the row exist? Did the callback request a write? What is the value? The session map answers the first. The optional decision field answers the second. The value reader explicitly accepts undefined as a successful ReScript None. The postRun path relies on the compiler's representation of an explicit optional field containing None surviving JSON validation. This passed both ordinary mechanic delivery and delayed response completion in the tested build. It does not define a portable snapshot format. JSON serialization can drop an undefined field.

### Decision

Prefer direct values for in-memory mechanic state. Keep record validation for ordinary rules, shared encounter state, captures and timer payloads. The internal flag is an experiment in carrying ownership through compilation. A raw binding can supply it too. It provides no runtime proof that a value matches the initializer's ReScript type. The next design check is whether compilation can derive this choice from a single group owner, including hand-built groups with several handlers. No timing or allocation advantage was measured.

To reproduce on add87241, apply lifetime-checks.patch, native-locals.patch and direct-memory.patch in that order. This starts from the earlier native trial. Skip the owned-memory and automatic-memory patches. A clean application reproduced the tested ReScript sources byte for byte. The ReScript build, browser bundle, Byakko probe and 7,802 tests across 350 files passed. This suite includes the three native checks, the omission test and two new response checks. The envelope collision test applies only to automatic storage. Live ACT and cross-version snapshot import remain untested.

## Can the compiler choose a contract from the state owner?

Yes for groups with a single initializer. The [owner experiment](experiments/log-world/owner-contract.patch) moves the initializer from the handler bindings to the group created by Mechanic.make. All seven encounter declarations from the direct value trial stay unchanged. Timed listeners no longer need an initializer argument. Reset handlers can still use the factory to restart a mechanic.

| Declaration                                                   | Compiler decision                                                                                                                       |
| ------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| Event group with a group initializer                          | Select the direct value contract once before expanding event kinds. Share the factory and runtime functions across the resulting rules. |
| Event group with only handler initializers                    | Preserve each handler's initializer and the record contract.                                                                            |
| Single trigger, including one expanded into several log kinds | Preserve its record contract even when the generated rules share a group ID.                                                            |
| Both group and handler declare an initializer                 | Reject the conflicting declaration during compilation. This is a prototype policy.                                                      |

The response compiler uses the chosen completion schema. The session calls the compiled read and finish functions directly. The per-binding valueLocal flag and the runtime choice between validators disappear. The compiled rules still carry references to the functions. A shared group ID alone says too little about ownership. For example, R12S Idyllic's spawn-order trigger has a local announcement record, and the doorboss orb handler has its own notification record. Their presence does not authorize value semantics for other rules.

### Evidence and counterexamples

- R4N's StartsUsing, GainsEffect and ActionExecution rules for blast-sequence shared one factory and one runtime contract by reference. Both fork snapshots and alerts matched the direct trial. Byakko still stored the number 1 and passed both fork checks.
- In a hand-written group the second handler ran first, initialized zero and added ten. The first handler then delivered one warning and incremented the same row to eleven. The initializer ran once during the session and zero times during compilation.
- A handler override failed compilation. A legacy hand-written group with a handler initializer still rejected a boolean update and withheld its warning.
- A draft that assigned an absent group initializer over the handler factory broke four execution tests. The generated object contained an explicit undefined property. The compiler now falls back to the binding's initializer before merging fields.
- The runtime schema recognizes two contract objects by identity. A default object was copied on parse and failed a second validation. A default factory now returns the shared instance. This fix covers repeated validation in one module instance. Copies across module boundaries remain a limitation.

Keep the group as the declaration site and the session as the owner of row lifetimes. This is the same distinction as a component definition and its instances in the ECS experiments. The contract can be shared across encounters while every pull and active instance keeps its own value. A raw group can still declare a factory without proving handler type agreement. The compiler's selection only establishes the storage domain. ReScript checks handler agreement through Mechanic.make.

Apply lifetime-checks.patch, native-locals.patch, direct-memory.patch and owner-contract.patch in order to a clean copy of 23f97af1. Repeat the direct trial's build and test commands. Clean application reproduced the tested ReScript files byte for byte. The ReScript build, browser bundle and all 7,806 tests in 350 files passed. This adds four checks to the direct trial. Live ACT, cross-version snapshot loading and performance remain unverified.

## Phase 1 — where does entity storage pay for itself?

**Decision for the first independent engine** — Start with C. Keep the shipped persistent ActorStore for game evidence. Use a persistent Belt string map of occurrence records for mechanic memory and an explicit schedule. Keep the schedule behind operations for admitting, cancelling, draining and closing work. Retain owner and task identity independently. The choice of a map for memory does not prescribe how to index deadlines.

The previous owner experiment established which declaration decides the contract. This trial asks how to retain values and pending work after that choice. The [small executor](experiments/engine/kernel.mjs) shares an owner object across ordered rules. The second declared handler can establish an instance. A missing row calls the factory, an omitted update keeps the value and an explicit undefined clears it. The ordinary response path rejects a boolean before publishing its warning. This JavaScript probe tests runtime behavior. It does not check the ReScript authoring types.

### What was compared

| Store | Representation and restoration                                                                                                                                                                           |
| ----- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| A     | Miniplex 2.0.0 entities for positions, occurrences, solved assignments, tasks and outputs. Save a frozen array of immutable entities. Restore by indexing those entities in a fresh private World.       |
| B     | ActorStore plus separate Immutable.js 5.2.1 component maps for values and pending work keyed by occurrence. Closing an occurrence drops the associated task bucket. Finding deadlines scans the buckets. |
| C     | ActorStore plus explicit value records and an independent flat schedule. The base run copies a frozen object on write.                                                                                   |
| Cbelt | C with the existing Belt.Map.String and frozen new paths for values.                                                                                                                                     |
| Cmap  | C with Immutable.js for values. Compare with B to separate the task index from the choice of value map.                                                                                                  |

The [stores](experiments/engine/stores.mjs) share a single set of [workload declarations](experiments/engine/pilots.mjs). Adding a second handler, changing the reminder delay or changing the target key edits the same declaration on every backend. A needs an extra fact for the component split, the field containing the assignment relation. The other stores keep the eight-player plan intact. No candidate requires an author to choose an execution mode. This comparison deliberately holds callback syntax constant. Copying and editing whole encounter files remains a phase 3 exercise.

### Correctness evidence

The [runner](experiments/engine/run.mjs) consumes four synthetic traces from the [reference tests](../tests/rescript/encounters/EngineReference_test.res). It strips expected results from the inputs before execution. At each of 60 input positions it compares stack count, completed plan, ordered deadlines and selected alerts by key, severity, values and logical due time with the phase 0 comparator. It also restores each preceding frame and repeats the next input. All five stores passed.

- R4N uses the existing volley callbacks. Byakko uses an equivalent counter and delayed clear. Leaving the territory removes the previous pull's work.
- R12S uses the existing spawn and tether handlers with a minimal actor view, fixed Idyllic phase and default strategy. The opening raidwide is outside this slice. An early adapter lost the spawn handler's local announced flag when the shared record was rebuilt. The repeated first-direction alert exposed the loss. The adapter now carries that local fact explicitly.
- Two continuations share a prefix with seven locks. Moving the last clone onto a conflicting direction before its lock prevents the plan. The changed branch matches fresh replay. Moving after completion leaves all eight assignments unchanged. The Byakko branch independently checks a cast before and after cleanup.
- A separate group initializes from its second handler. Two keys have independent clocks. Clearing one value and reading it again must leave the initializer count unchanged. With 64 instances, closing every other owner removes exactly 32 tasks and preserves the remaining owners through delivery.

The kernel covers fixed delays and the observed matcher subset. It assumes normalized IDs and ordered time. It has no general suppression, retry, expiry, timeline, presentation, parser or failure recovery implementation. Its validation exception is only a rejection probe. A real session must report the failure and remain usable. No live ACT or full-fight parity follows from this run.

### Cost and decision

Node 26.15.1 on a Ryzen 7 7840HS. Medians in microseconds per workload after two warm-up rounds and seven measured rounds with rotating backend order. The fork workload includes forward execution and restarting each edge from its retained parent. Inputs are prebuilt and compilation, parsing and assertions are excluded. The last two columns estimate retained V8 heap in KiB per workload with every frame held, using the median of five forced-GC samples of 50 copies each.

| Store | Four pilots | Pilots with forks | 8 keys | 64 keys | 64 keys, close half | Pilot KiB | 64-key KiB |
| ----- | ----------: | ----------------: | -----: | ------: | ------------------: | --------: | ---------: |
| A     |        1090 |              2408 |     42 |     427 |                 567 |        68 |         60 |
| B     |         923 |              1888 |     20 |     281 |                 369 |        89 |        118 |
| C     |         921 |              1893 |     19 |     364 |                 594 |        73 |         76 |
| Cbelt |         916 |              1863 |     23 |     317 |                 402 |        75 |         87 |
| Cmap  |         923 |              1870 |     16 |     197 |                 283 |        84 |        103 |

A retained the least heap in these probes. Its reconstruction and assignment conversion added work on the fork path. B and the C variants overlap on the pilots. For example, B ranged from 908 to 964 µs and Cbelt from 899 to 1095 µs. Cmap's advantage at 64 keys was larger, including against B with the same value map. This says something about repeated scans of grouped tasks in this implementation. It does not rank ECS libraries generally.

A second process measured 921 µs for B, 939 µs for Cbelt and 931 µs for Cmap on the pilots. The small ranking change supports treating these as comparable. Cmap again led at 64 keys (199 µs versus 310 µs for Cbelt).

Choose Cbelt for the first integration because the actor index already uses the same map, it avoids copying every key on each write and it needs no additional runtime dependency. Keep Immutable.js as a measured alternative if real recordings show sustained high concurrency. Count live occurrences, pending work per owner and cancellations before adding a second index. Revisit B if owner cleanup dominates. The dense inputs are stress cases, not claims about typical fights. No WASM boundary or event index is justified by these storage measurements.

### Reproduction

Run at the repository root after installing project dependencies. The extra libraries stay in the ignored experiment directory. The opt-in export uses only synthetic fixtures.

```sh
mkdir -p .cache/ecs
npm install --prefix .cache/ecs --no-save --ignore-scripts miniplex@2.0.0 immutable@5.2.1
ENGINE_PILOTS=write bun run test --run EngineReference_test
node --expose-gc --import ./docs/experiments/log-world/load.mjs docs/experiments/engine/run.mjs
```

The command exits on an assertion failure and prints JSON timings including the range on success. Omitting the GC flag skips the heap probe. Keep the experiment outside production imports.
