import ambiguous from "$project/tests/fixtures/ambiguous-timeline.kdl?raw";
import { fixture } from "$project/tests/fixtures/structured-encounter";
import { compileEncounter } from "$src/content/compile-encounter";
import { verifyContent } from "$src/engine/authoring/verify-content";
import { chatRules } from "$src/engine/chat/chat-rules";
import { router } from "$src/engine/encounter-router";
import { inputAdapter } from "$src/engine/input/input-adapter";
import { replay } from "$src/engine/replay";
import { session } from "$src/engine/session/session";
import { world } from "$src/engine/world/world";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const sourceId = "structured-host",
  log = (sequence: number, elapsedMs: number, line: string) => ({
    elapsedMs,
    imported: false,
    kind: "log",
    line,
    sequence,
    sourceId,
  }),
  echo = (sequence: number, elapsedMs: number, text: string) =>
    log(sequence, elapsedMs, `[12:00:00.000] ChatLog 00:0038::${text}`),
  tick = (sequence: number, elapsedMs: number) => ({ elapsedMs, kind: "tick", sequence, sourceId }),
  castLog = (sequence: number, elapsedMs: number, id: string) =>
    log(
      sequence,
      elapsedMs,
      `[12:00:00.000] StartsCasting 14:40000001:Boss:${id}:Cast:10000001:Player:1.0:0:0:0:0`,
    ),
  beginning = [
    log(1, 0, "[12:00:00.000] Territory 01:123:Fixture"),
    echo(2, 0, "start-structured"),
  ],
  start = () => replay.runOrdered(fixture.encounter, sourceId, beginning).current,
  advance = (state: ReturnType<typeof start>, input: unknown) =>
    inputAdapter.step(state, input).state;

it("skips only unresolved cross-clock sync corrections while continuing the session", () => {
  const encounter = {
      zoneId: "123",
      timeline: `timeline 2 "Clock conflict" {
    start "StartsUsing" id="A000"
    event "root" 2 name="Root" {
        sync 2 "StartsUsing" id="A001"
    }
    phase fight {
        step main {
            enter "StartsUsing" id="A000"
            event phase 3 name="Phase" {
                sync 3 "StartsUsing" id="A001"
            }
        }
    }
}
`,
    },
    { frames, current } = replay.runOrdered(encounter, sourceId, [
      beginning[0],
      castLog(2, 0, "A000"),
      castLog(3, 1000, "A001"),
      tick(4, 4000),
    ]);
  expect(frames[2]?.state.session.structured?.frame.diagnostics).toContainEqual({
    id: "sync",
    kind: "ambiguous",
  });
  expect(frames[2]?.state.session.structured?.frame.clocks.map(({ originMs }) => originMs)).toEqual(
    [0, 0],
  );
  expect(current.session.structured?.frame.running).toBe(true);
});

// Keep the boundary cases together so received-order behavior can be compared directly.
describe("structured timelines in ordered sessions", () => {
  it("registers derived exact subscriptions and reports all inactive-path translations", async () => {
    const missing = await verifyContent.inspect(fixture.encounter, {
      en: "[messages]",
      ko: "[messages]",
    });
    expect(chatRules.fromEncounter(fixture.encounter).map((rule) => rule.text)).toEqual([
      "start-structured",
      "wipe-structured",
      "left-structured",
      "right-structured",
      "merge-structured",
      "cycle-structured",
      "exit-structured",
    ]);
    expect(await verifyContent.inspect(fixture.encounter, fixture.catalogs)).toEqual({
      en: [],
      ko: [],
    });
    expect(missing.en).toContain("openingWarning");
    expect(verifyContent.inspectTimeline(fixture.encounter, { en: "", ko: "" }).en).toContain(
      "opening/main/order/right/right",
    );
  });

  it("projects structured rows and delivers a delayed lead exactly once", () => {
    const initial = start(),
      lead = advance(initial, tick(3, 1000)),
      alert = advance(lead, tick(4, 1500)),
      active = advance(alert, tick(5, 2500));
    expect(session.upcoming(initial.session).map((row) => row.id)).toEqual([
      "opening/main/opening",
      "root",
    ]);
    expect(lead.session.alerts).toEqual([]);
    expect(alert.session.alerts).toMatchObject([
      {
        dueMs: 1500,
        messageKey: "openingWarning",
        severity: "alert",
      },
    ]);
    expect(alert.session.alerts[0]?.timelineOwner?.occurrenceId).toBeTypeOf("string");
    expect(active.session.alerts).toEqual([]);
    expect(session.upcoming(active.session)[0]).toMatchObject({
      active: true,
      id: "opening/main/opening",
      progress: 0.5,
      remainingMs: 500,
    });
  });

  it("filters player-specific rows before limiting and uses the same audience for cues", () => {
    const { encounter } = compileEncounter(
        {
          id: "player-audience",
          zoneId: "123",
          timelineAudience: { "opening/main/opening": { roles: ["tank"], requiresPlayer: true } },
          triggers: [
            {
              id: "opening",
              on: { kind: "timelineCue", eventId: "opening/main/opening", beforeMs: 1000 },
              alert: { messageKey: "openingWarning" },
            },
          ],
        },
        fixture.encounter.timeline,
        fixture.catalogs,
      ),
      initial = replay.runOrdered(encounter, sourceId, beginning).current,
      player = advance(initial, log(3, 10, "[12:00:00.000] ChangePrimaryPlayer 02:10000001:One")),
      stats =
        "[12:00:00.000] PlayerStats 0C:21:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:DEADBEEF",
      tank = advance(player, log(4, 1000, stats)),
      late = advance(player, log(4, 1001, stats));
    expect(session.upcoming(initial.session, 1)).toEqual([{ id: "root", remainingMs: 10_000 }]);
    expect(session.upcoming(player.session, 1)[0]?.id).toBe("root");
    expect(session.upcoming(tank.session, 1)).toEqual([
      { id: "opening/main/opening", remainingMs: 1000, values: { player: "One" } },
    ]);
    expect(tank.session.alerts).toMatchObject([
      { dueMs: 1000, messageKey: "openingWarning", values: { player: "One" } },
    ]);
    expect(late.session.alerts).toEqual([]);
  });

  it("synchronizes a hidden audience row without delivering its cue", () => {
    const encounter = {
        zoneId: "123",
        timeline: `timeline 2 "Audience" {
    start "GameLog" code="0038" line="start-structured"
    event "opening" 2 name="Opening" {
        sync 2 "GameLog" code="0038" line="sync" before=1 after=1
    }
    event "root" 4 name="Root"
}
`,
        timelineAudience: { opening: { roles: ["healer"] } },
        timelineTriggers: [{ entryId: "opening", beforeMs: 0, messageKey: "openingWarning" }],
      },
      { current } = replay.runOrdered(encounter, sourceId, [...beginning, echo(3, 1500, "sync")]);
    expect(session.upcoming(current.session)).toEqual([{ id: "root", remainingMs: 2000 }]);
    expect(current.session.alerts).toEqual([]);
  });

  it("cancels undelivered option alerts on merge while preserving earlier logical deliveries", () => {
    const selected = advance(start(), echo(3, 3000, "left-structured")),
      merged = advance(selected, echo(4, 6000, "merge-structured")),
      after = advance(merged, tick(5, 7500)),
      earlier = {
        ...fixture.encounter,
        timelineTriggers: [
          {
            beforeMs: 0,
            delayMs: 1000,
            entryId: "opening/main/order/left/left",
            messageKey: "leftWarning",
          },
        ],
      },
      result = replay.runOrdered(earlier, sourceId, [
        ...beginning,
        echo(3, 3000, "left-structured"),
        echo(4, 6000, "merge-structured"),
      ]);
    expect(merged.session.pending).toEqual([]);
    expect(after.session.alerts).toEqual([]);
    expect(merged.session.structured?.frame.history[0]?.optionId).toBe("left");
    expect(session.upcoming(merged.session).map((row) => row.id)).toEqual([
      "opening/main/order/merge/merged",
      "root",
    ]);
    expect(result.current.session.alerts).toMatchObject([
      { dueMs: 5000, messageKey: "leftWarning" },
    ]);
  });

  it("preserves root ownership across phases and rearms repeated cues with new occurrences", () => {
    const cycle = advance(start(), echo(3, 8000, "cycle-structured")),
      first = advance(cycle, tick(4, 10_000)),
      second = advance(first, tick(5, 13_000));
    expect(first.session.alerts.map((alert) => [alert.messageKey, alert.dueMs])).toEqual([
      ["rootWarning", 9000],
      ["pulseWarning", 9700],
    ]);
    expect(second.session.alerts).toMatchObject([{ dueMs: 12_700, messageKey: "pulseWarning" }]);
    expect(first.session.alerts[1]?.timelineOwner?.occurrenceId).not.toBe(
      second.session.alerts[0]?.timelineOwner?.occurrenceId,
    );
  });

  it.each(["reset", "sourceLost"])("clears pending structured work on %s", (kind) => {
    const pending = advance(start(), tick(3, 1000)),
      cleared = advance(pending, { elapsedMs: 1200, kind, sequence: 4, sourceId }),
      later = advance(cleared, tick(5, 3000));
    expect(cleared.session.cleared).toBe(true);
    expect(later.session.alerts).toEqual([]);
    expect(session.upcoming(later.session)).toEqual([]);
  });

  it("resets on source gaps, zone exit and player replacement without matching imported logs", () => {
    const imported = inputAdapter.step(start(), {
        ...echo(3, 1000, "wipe-structured"),
        imported: true,
      }),
      lost = inputAdapter.step(imported.state, tick(5, 1200)),
      zone = advance(start(), log(3, 1000, "[12:00:00.000] Territory 01:124:Other")),
      player = advance(start(), log(3, 500, "[12:00:00.000] ChangePrimaryPlayer 02:10000001:One")),
      changed = advance(player, log(4, 1000, "[12:00:00.000] ChangePrimaryPlayer 02:10000002:Two"));
    expect(imported.outcome).toBe("skippedImport");
    expect(imported.state.session.structured?.frame.running).toBe(true);
    expect(lost.outcome).toBe("discontinuity");
    expect(lost.state.session.structured?.frame.running).toBe(false);
    expect(zone.session.structured?.frame.running).toBe(false);
    expect(changed.session.structured?.frame.running).toBe(false);
  });

  it("keeps duplicate territory behavior and the same-source received order explicit", () => {
    const notice = log(3, 500, "[12:00:00.000] Territory 01:123:Fixture"),
      duplicate = advance(start(), notice),
      routed = replay.runRouted([{ id: "structured", encounter: fixture.encounter }], sourceId, [
        ...beginning,
        notice,
      ]),
      lead = advance(duplicate, tick(4, 1000)),
      wipe = advance(lead, echo(5, 1500, "wipe-structured"));
    for (const current of [duplicate.session, routed.current.session]) {
      expect(current.cleared).toBe(true);
      expect(current.structured?.frame.running).toBe(true);
    }
    expect(wipe.session.alerts).toEqual([]);
    expect(wipe.session.cleared).toBe(true);
    expect(() => advance(start(), { ...tick(3, 500), sourceId: "different" })).toThrow("source");
  });

  it.each([
    log(3, 500, "[12:00:00.000] Territory 01:123:Fixture"),
    {
      elapsedMs: 500,
      imported: false,
      kind: "overlayEvent",
      payload: JSON.stringify({ type: "ChangeZone", zoneID: 291, zoneName: "Fixture" }),
      sequence: 3,
      sourceId,
    },
  ])("honors explicit ChangeZone exit on a same-territory $kind notification", (notice) => {
    const encounter = {
        ...fixture.encounter,
        timeline: `timeline 2 "Territory lifecycle fixture" {
    start "GameLog" code="0038" line="start-structured"
    zone-exit "ChangeZone" id="123" name="Fixture"
    event "opening" 2 name="Opening"
}
`,
        timelineTriggers: [],
      },
      inputs = [...beginning, notice],
      ordered = replay.runOrdered(encounter, sourceId, inputs),
      routed = replay.runRouted([{ id: "structured", encounter }], sourceId, inputs);
    for (const { frames, current } of [ordered, routed]) {
      expect(frames[1]?.state.session.structured?.frame.running).toBe(true);
      expect(current.session.structured?.frame.running).toBe(false);
      expect(current.session.zoneId).toBe("123");
      expect(current.session.cleared).toBe(true);
    }
  });

  it("uses the same session through routing and repeatable ordered replay", () => {
    const inputs = [...beginning, tick(3, 1500)],
      replayed = replay.runOrdered(fixture.encounter, sourceId, inputs),
      repeated = replay.runOrdered(fixture.encounter, sourceId, inputs);
    let routed = router.create([{ encounter: fixture.encounter, id: "structured" }], sourceId);
    for (const input of inputs) {
      routed = router.step(routed, input).state;
    }
    expect(routed.selectedId).toBe("structured");
    expect(routed.sessions[0]?.session.alerts).toEqual(replayed.current.session.alerts);
    expect(repeated.current).toEqual(replayed.current);
  });

  it("measures a delayed cue from the received start and cancels it on a wipe", () => {
    const encounter = {
        ...fixture.encounter,
        timelineTriggers: [
          {
            ...fixture.encounter.timelineTriggers[0],
            elapsedValueKey: "elapsed",
            resolve: () => ({ messageKey: "openingWarning", values: { player: "Player" } }),
            resolveParameters: ["elapsed", "player"],
            waitMs: 100,
          },
        ],
      },
      started = replay.runOrdered(encounter, sourceId, [...beginning, tick(3, 1600)]).current,
      early = advance(started, tick(4, 1699)),
      delivered = advance(early, tick(5, 1750)),
      wiped = advance(early, echo(5, 1750, "wipe-structured"));
    expect(started.session.alerts).toEqual([]);
    expect(early.session.alerts).toEqual([]);
    expect(delivered.session.alerts).toMatchObject([
      {
        dueMs: 1750,
        messageKey: "openingWarning",
        values: { elapsed: 150, player: "Player" },
      },
    ]);
    expect(advance(delivered, tick(6, 1800)).session.alerts).toEqual([]);
    expect(wiped.session.alerts).toEqual([]);
    expect(advance(wiped, tick(6, 1800)).session.alerts).toEqual([]);
  });

  it("rejects legacy fields and unsupported bindings before registration", () => {
    expect(() => session.create({ entries: [], zoneId: "123" })).toThrow("Unrecognized key");
    expect(() => session.create({ ...fixture.encounter, syncAbilityId: "ABCD" })).toThrow(
      "Unrecognized key",
    );
    expect(() =>
      session.create({
        ...fixture.encounter,
        timelineAudience: { typo: { requiresPlayer: true } },
      }),
    ).toThrow("Unknown timeline audience event");
    expect(() =>
      session.create({
        ...fixture.encounter,
        timeline: 'timeline 2 "Unavailable" { start "RSVData";}',
      }),
    ).toThrow("RSVData");
    expect(() =>
      session.create({
        ...fixture.encounter,
        timelineTriggers: [{ beforeMs: 0, entryId: "unknown", messageKey: "openingWarning" }],
      }),
    ).toThrow("Unknown");
  });

  it.each([
    [1000, true],
    [2000, false],
    [3000, false],
  ] as const)("applies delay %s before the exact scope-closure boundary", (delayMs, delivered) => {
    const encounter = {
        ...fixture.encounter,
        timelineTriggers: [
          {
            beforeMs: 0,
            delayMs,
            entryId: "opening/main/order/left/left",
            messageKey: "leftWarning",
          },
        ],
      },
      result = replay.runOrdered(encounter, sourceId, [
        ...beginning,
        echo(3, 3000, "left-structured"),
        echo(4, 6000, "merge-structured"),
      ]);
    expect(result.current.session.alerts.length > 0).toBe(delivered);
    expect(result.current.session.pending).toEqual([]);
  });

  it("preserves received-record order for a tick and a later wipe at the same source time", () => {
    const delivered = advance(start(), tick(3, 1500)),
      wiped = advance(delivered, echo(4, 1500, "wipe-structured")),
      wipeFirst = advance(start(), echo(3, 1500, "wipe-structured")),
      afterWipe = advance(wipeFirst, tick(4, 1500));
    expect(delivered.session.alerts.map((alert) => alert.messageKey)).toEqual(["openingWarning"]);
    expect(wiped.session.alerts).toEqual([]);
    expect(afterWipe.session.alerts).toEqual([]);
    expect(wiped.session.cleared).toBe(true);
    expect(delivered.session.structured?.frame.running).toBe(true);
  });

  it("keeps job receipt evidence until identity or source invalidation", () => {
    const stats =
        "[12:00:00.000] PlayerStats 0C:21:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:DEADBEEF",
      encounter = {
        ...fixture.encounter,
        encounterLogRules: [
          {
            alert: { messageKey: "jobObserved" },
            condition: ({ world: observations }: { world: ReturnType<typeof world.queries> }) =>
              observations.player.job(0).kind === "available",
            id: "job-observed",
            on: { eventKind: "playerStats" },
            scope: "encounter",
          },
        ],
      },
      { frames } = replay.runOrdered(encounter, sourceId, [
        ...beginning,
        log(3, 100, stats),
        { kind: "reset", elapsedMs: 200, sequence: 4, sourceId },
        log(5, 300, "[12:00:00.000] ChangePrimaryPlayer 02:10000001:First Player"),
        log(6, 400, stats),
        { kind: "sourceLost", elapsedMs: 500, sequence: 7, sourceId },
      ]),
      samples = frames
        .slice(2)
        .map(({ state }) =>
          world.queries(state.session.world, state.session.elapsedMs).player.job(99),
        );
    expect(frames[2]?.state.session.alerts).toMatchObject([{ messageKey: "jobObserved" }]);
    expect(frames[5]?.state.session.alerts).toMatchObject([{ messageKey: "jobObserved" }]);
    expect(samples).toMatchObject([
      {
        ageMs: 0,
        kind: "available",
        observation: { job: 21, source: "playerStats", sequence: 3 },
        definition: { combatRole: "tank" },
      },
      { ageMs: 100, kind: "stale", observation: { sequence: 3 } },
      { kind: "unobserved" },
      { ageMs: 0, kind: "available", observation: { sequence: 6 } },
      { kind: "unobserved" },
    ]);
  });

  it("uses numbered game combat flags for lifecycle even when the ACT flags disagree", () => {
    const encounter = {
        ...fixture.encounter,
        timeline: `timeline 2 "Combat lifecycle fixture" {
    start "InCombat" inGameCombat="1" isGameChanged="1"
    finish "InCombat" inGameCombat="0" isGameChanged="1"
    event "opening" 2 name="Opening"
}
`,
        timelineTriggers: [],
      },
      inputs = [
        ...beginning.slice(0, 1),
        log(2, 1000, "[12:00:00.000] 260 104:1:0:1:0"),
        log(3, 2000, "[12:00:00.000] 260 104:0:1:0:1"),
        { elapsedMs: 2200, kind: "combatStateUnavailable", sequence: 4, sourceId },
        log(5, 2500, "[12:00:00.000] 260 104:1:0:1:1"),
      ],
      { frames } = replay.runOrdered(encounter, sourceId, inputs);
    expect(frames.slice(1).map((frame) => frame.state.session.structured?.frame.running)).toEqual([
      false,
      true,
      true,
      false,
    ]);
    expect(frames[2]?.state.session.world.combat?.event.inGameCombat).toBe(true);
    expect(frames[3]?.state.session.world.combat).toBeUndefined();
    const available = frames[2]?.state.session,
      unavailable = frames[3]?.state.session;
    expect(available && world.queries(available.world, 2200).combatState(200)).toMatchObject({
      ageMs: 200,
      kind: "available",
      observation: { kind: "log", sequence: 3 },
    });
    expect(available && world.queries(available.world, 2200).combatState(199)).toMatchObject({
      ageMs: 200,
      kind: "stale",
    });
    expect(unavailable && world.queries(unavailable.world, 2200).combatState()).toEqual({
      kind: "unobserved",
    });
  });

  it.each([
    ["", {}, true],
    [' isGameChanged="1"', {}, false],
    [' isGameChanged="1"', { isGameChanged: true }, false],
    [' isACTChanged="1"', { isACTChanged: true }, false],
  ] as const)(
    "matches callback combat predicate %s with extra fields %j",
    (predicate, extra, running) => {
      const encounter = {
          ...fixture.encounter,
          timeline: `timeline 2 "Combat callback fixture" {
          start "InCombat" inACTCombat="0" inGameCombat="1"${predicate}
        }`,
          timelineTriggers: [],
        },
        { current } = replay.runOrdered(encounter, sourceId, [
          ...beginning.slice(0, 1),
          {
            elapsedMs: 1000,
            imported: false,
            kind: "overlayEvent",
            payload: JSON.stringify({
              inACTCombat: false,
              inGameCombat: true,
              type: "InCombat",
              ...extra,
            }),
            sequence: 2,
            sourceId,
          },
        ]);
      expect(current.session.structured?.frame.running).toBe(running);
    },
  );

  it("subscribes to sequence starts and replaces pending alerts at an ordered restart", () => {
    const encounter = {
        ...fixture.encounter,
        timeline: `timeline 2 "Sequence host fixture" {
    start "GameLog" code="0038" line="start-structured"
    phase opening {
        step main {
            enter "GameLog" code="0038" line="start-structured"
            reaction reaction {
                on "GameLog" code="0038" line="react-structured"
                event opening 1 name="Reaction"
            }
        }
    }
}
`,
        timelineTriggers: [
          {
            beforeMs: 500,
            delayMs: 1000,
            entryId: "opening/main/reaction/reaction/opening",
            messageKey: "openingWarning",
          },
        ],
      },
      first = replay.runOrdered(encounter, sourceId, [
        ...beginning,
        echo(3, 1000, "react-structured"),
        tick(4, 1500),
      ]).current,
      // At 2500 the old warning is due, but cancellation takes precedence.
      restarted = advance(first, echo(5, 2500, "react-structured")),
      delivered = advance(restarted, tick(6, 4000));
    expect(chatRules.fromEncounter(encounter).map((rule) => rule.text)).toContain(
      "react-structured",
    );
    expect(first.session.pending).toHaveLength(1);
    expect(restarted.session.pending).toEqual([]);
    expect(restarted.session.alerts).toEqual([]);
    expect(delivered.session.alerts).toMatchObject([{ dueMs: 4000, messageKey: "openingWarning" }]);
  });

  it("suspends ambiguous timelines while ordinary triggers process the same input", () => {
    const encounter = {
        ...fixture.encounter,
        timeline: ambiguous,
        timelineTriggers: fixture.encounter.timelineTriggers.filter(
          (trigger) => trigger.entryId === "opening/main/opening",
        ),
        encounterLogRules: [
          {
            id: "ordinary",
            on: { eventKind: "StartsUsing", match: { abilityId: "AB" } },
            alert: { messageKey: "stillRunning" },
          },
        ],
      },
      pending = replay.runOrdered(encounter, sourceId, [...beginning, tick(3, 1000)]).current,
      before = JSON.stringify(pending),
      cast = log(
        4,
        1200,
        "[12:00:00.000] StartsCasting 14:40000001:Boss:AB:Cast:10000001:Player:1.0:0:0:0:0",
      );
    expect(pending.session.pending).toHaveLength(1);
    const stopped = advance(pending, cast);
    expect(stopped.session.structured?.frame.timelineError?.kind).toBe("ambiguous");
    expect(stopped.session.pending).toEqual([]);
    expect(stopped.session.alerts.map((alert) => alert.messageKey)).toEqual(["stillRunning"]);
    expect(JSON.stringify(pending)).toBe(before);
  });
});
