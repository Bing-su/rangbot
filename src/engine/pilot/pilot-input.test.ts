import { mechanicPilot as pilot } from "$project/tests/reference/mechanic-pilot";
import { pilotInput } from "$project/tests/reference/pilot-input";
import type { Rule } from "$src/engine/pilot/mechanic-contract";
import { world as worldState } from "$src/engine/world/world";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const sourceId = "ordered-pilot",
  rule: Rule<Record<string, never>> = {
    delayMs: 10,
    id: "position-at-deadline",
    on: { kind: "StartsUsing" },
    resolve: ({ event, world }) => ({
      alerts: [
        {
          id: "position",
          messageKey: world.actorPosition(event.sourceId ?? "", 0).kind,
        },
      ],
    }),
  },
  log = (line: string, elapsedMs: number, sequence: number) => ({
    elapsedMs,
    imported: false,
    kind: "log",
    line,
    sequence,
    sourceId,
  });

it("shares accepted world evidence without leaking later observations to overdue work", () => {
  const initial = pilotInput.create({ entries: [], zoneId: "123" }, sourceId, {
      initial: {},
      rules: [rule],
    }),
    entered = pilotInput.step(initial, log("[12:00:00.000] Territory 01:123:Example", 0, 1)),
    cast = pilotInput.step(
      entered,
      log("[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Attack:E0000000::1.5:0:0:0:0", 0, 2),
    ),
    movement = "[12:00:00.000] 271 10F:40000001:0:00:00:100:80:0",
    late = pilotInput.step(cast, log(movement, 11, 3)),
    exact = pilotInput.step(cast, log(movement, 10, 3)),
    closed = pilotInput.step(exact, { elapsedMs: 10, kind: "tick", sequence: 4, sourceId });
  expect(late.pilot.alerts.position?.messageKey).toBe("unobserved");
  expect(exact.pilot.alerts).toEqual({});
  expect(closed.pilot.alerts.position?.messageKey).toBe("available");
});

it("cancels work owned by a closed timeline scope at its deadline", () => {
  const initial = {},
    rules: Rule<typeof initial>[] = [{ ...rule, on: { kind: "timelineCue" } }],
    started = pilot.step(
      pilot.create(initial, sourceId),
      rules,
      initial,
      { atMs: 0, event: { kind: "unmapped" }, sequence: 1, sourceId },
      {
        closedScopes: [],
        cues: [
          { eventId: "cue", kind: "timelineCue", occurrenceId: "occurrence", scopeId: "phase" },
        ],
        observations: worldState.empty,
      },
    ),
    ended = pilot.step(
      started,
      rules,
      initial,
      { atMs: 10, event: { kind: "tick" }, sequence: 2, sourceId },
      { closedScopes: [{ atMs: 10, id: "phase" }], cues: [], observations: worldState.empty },
    );
  expect(started.tasks).toHaveLength(1);
  expect(ended.tasks).toEqual([]);
  expect(ended.alerts).toEqual({});
});

it("retracts only the current scope owner of a delivered alert", () => {
  const initial = {},
    rules: Rule<typeof initial>[] = [{ ...rule, delayMs: 0, on: { kind: "timelineCue" } }],
    advance = (
      previous: ReturnType<typeof pilot.create<typeof initial>>,
      sequence: number,
      accepted: Partial<NonNullable<Parameters<typeof pilot.step>[4]>>,
    ) =>
      pilot.step(
        previous,
        rules,
        initial,
        { atMs: sequence, event: { kind: "unmapped" }, sequence, sourceId },
        {
          closedScopes: [],
          cues: [],
          observations: worldState.empty,
          ...accepted,
        },
      ),
    first = advance(pilot.create(initial, sourceId), 1, {
      cues: [{ eventId: "cue", kind: "timelineCue", occurrenceId: "first", scopeId: "first" }],
    }),
    replacement = advance(first, 2, {
      cues: [{ eventId: "cue", kind: "timelineCue", occurrenceId: "second", scopeId: "second" }],
    }),
    oldClosed = advance(replacement, 3, { closedScopes: [{ atMs: 3, id: "first" }] }),
    currentClosed = advance(oldClosed, 4, { closedScopes: [{ atMs: 4, id: "second" }] });
  expect(first.changes[0]).toMatchObject({ kind: "upsert", sound: true });
  expect(replacement.changes[0]).toMatchObject({ kind: "upsert", sound: false });
  expect(oldClosed.alerts.position).toBe(replacement.alerts.position);
  expect(oldClosed.changes).toEqual([]);
  expect(currentClosed.alerts).toEqual({});
  expect(currentClosed.changes).toEqual([{ id: "position", kind: "retract", sound: false }]);
});

it("retracts an old scope before a later timer replaces its alert within a sparse frame", () => {
  const initial = {},
    rules: Rule<typeof initial>[] = [
      {
        ...rule,
        delayMs: ({ event }) => {
          if (event.scopeId === "first") {
            return 0;
          }
          return 10;
        },
        on: { kind: "timelineCue" },
      },
    ],
    opened = pilot.step(
      pilot.create(initial, sourceId),
      rules,
      initial,
      { atMs: 0, event: { kind: "unmapped" }, sequence: 1, sourceId },
      {
        closedScopes: [],
        cues: [
          { eventId: "cue", kind: "timelineCue", occurrenceId: "first", scopeId: "first" },
          { eventId: "cue", kind: "timelineCue", occurrenceId: "second", scopeId: "second" },
        ],
        observations: worldState.empty,
      },
    ),
    next = pilot.step(
      opened,
      rules,
      initial,
      { atMs: 15, event: { kind: "tick" }, sequence: 2, sourceId },
      { closedScopes: [{ atMs: 5, id: "first" }], cues: [], observations: worldState.empty },
    );
  expect(next.changes).toMatchObject([
    { id: "position", kind: "retract", sound: false },
    { id: "position", kind: "upsert", sound: false },
  ]);
  expect(next.alertScopes).toEqual({ position: "second" });
});

it("prevents a delayed effect rule from acting on a replacement application", () => {
  const identity = { effectId: "D71", sourceId: "40000001", targetId: "10000001" },
    effectRule: Rule<Record<string, never>> = {
      delayMs: 10,
      guard: ({ capture, world }) =>
        typeof capture.sequence === "number" &&
        world.statusEffect(identity, capture.sequence).kind === "active",
      id: "effect-reminder",
      on: { kind: "GainsEffect" },
      policy: "once",
      preRun: (_data, { world }) => {
        const effect = world.statusEffect(identity);
        if (effect.kind === "active") {
          return { sequence: effect.observation.applicationSequence };
        }
        return undefined;
      },
      resolve: () => ({ alerts: [{ id: "reminder", messageKey: "reminder" }] }),
    },
    initial = pilotInput.create({ entries: [], zoneId: "123" }, sourceId, {
      initial: {},
      rules: [effectRule],
    }),
    entered = pilotInput.step(initial, log("[12:00:00.000] Territory 01:123:Example", 0, 1)),
    gain =
      "[12:00:00.000] StatusAdd 1A:D71:Effect:1.00:40000001:Boss:10000001:Player:0A:50000:60000",
    first = pilotInput.step(entered, log(gain, 1, 2)),
    refreshed = pilotInput.step(first, log(gain, 5, 3)),
    withoutRefresh = pilotInput.step(first, { elapsedMs: 11, kind: "tick", sequence: 3, sourceId }),
    afterRefresh = pilotInput.step(refreshed, {
      elapsedMs: 11,
      kind: "tick",
      sequence: 4,
      sourceId,
    });
  expect(withoutRefresh.pilot.alerts.reminder?.messageKey).toBe("reminder");
  expect(afterRefresh.pilot.alerts).toEqual({});
  expect(afterRefresh.pilot.trace).toContainEqual(
    expect.objectContaining({ stage: "guard-false" }),
  );
});

it("cancels pilot work on player replacement but preserves it for a name update", () => {
  const initial = pilotInput.create({ entries: [], zoneId: "123" }, sourceId, {
      initial: {},
      rules: [rule],
    }),
    entered = pilotInput.step(initial, log("[12:00:00.000] Territory 01:123:Example", 0, 1)),
    player = pilotInput.step(
      entered,
      log("[12:00:00.000] ChangePrimaryPlayer 02:10000001:Player", 1, 2),
    ),
    queued = pilotInput.step(
      player,
      log("[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Attack:E0000000::1.5:0:0:0:0", 2, 3),
    ),
    renamed = pilotInput.step(
      queued,
      log("[12:00:00.000] ChangePrimaryPlayer 02:10000001:Renamed", 3, 4),
    ),
    replaced = pilotInput.step(renamed, {
      elapsedMs: 4,
      imported: false,
      kind: "overlayEvent",
      payload: JSON.stringify({
        charID: 268_435_458,
        charName: "Replacement",
        type: "ChangePrimaryPlayer",
      }),
      sequence: 5,
      sourceId,
    });
  expect(queued.pilot.tasks).toHaveLength(1);
  expect(renamed.pilot.tasks).toEqual(queued.pilot.tasks);
  expect(replaced.pilot.tasks).toEqual([]);
  expect(replaced.pilot.generation).toBe(renamed.pilot.generation + 1);
});

it("cancels pre-territory pilot work when the initial repository snapshot is accepted", () => {
  const initial = pilotInput.create({ entries: [], zoneId: "123" }, sourceId, {
      initial: {},
      rules: [rule],
    }),
    queued = pilotInput.step(
      initial,
      log("[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Attack:E0000000::1.5:0:0:0:0", 1, 1),
    ),
    entered = pilotInput.step(queued, {
      elapsedMs: 2,
      kind: "zoneSnapshot",
      sequence: 2,
      sourceId,
      zoneId: "123",
    });
  expect(queued.pilot.tasks).toHaveLength(1);
  expect(entered.pilot.tasks).toEqual([]);
});

it("keeps queued pilot work on duplicate territory notifications", () => {
  const initial = pilotInput.create({ entries: [], zoneId: "123" }, sourceId, {
      initial: {},
      rules: [rule],
    }),
    entered = pilotInput.step(initial, log("[12:00:00.000] Territory 01:123:Example", 0, 1)),
    queued = pilotInput.step(
      entered,
      log("[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Attack:E0000000::1.5:0:0:0:0", 1, 2),
    ),
    duplicate = pilotInput.step(queued, log("[12:00:00.000] Territory 01:123:Example", 2, 3)),
    changed = pilotInput.step(duplicate, log("[12:00:00.000] Territory 01:124:Other", 3, 4));
  expect(queued.pilot.tasks).toHaveLength(1);
  expect(duplicate.pilot.tasks).toEqual(queued.pilot.tasks);
  expect(changed.pilot.tasks).toEqual([]);
});

it.each([true, false])(
  "applies a same-zone KDL exit only to pull-scoped modules (%s)",
  (resetOnPullEnd) => {
    const initial = pilotInput.create(
        {
          timeline: `timeline 1 "Pull boundary" {
        start "StartsUsing" id="ABCD"
        zone-exit "ChangeZone"
      }`,
          zoneId: "123",
        },
        sourceId,
        {
          initial: {},
          resetOnPullEnd,
          rules: [rule],
        },
      ),
      entered = pilotInput.step(initial, log("[12:00:00.000] Territory 01:123:Example", 0, 1)),
      queued = pilotInput.step(
        entered,
        log(
          "[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Attack:E0000000::1.5:0:0:0:0",
          1,
          2,
        ),
      ),
      ended = pilotInput.step(queued, log("[12:00:00.000] Territory 01:123:Example", 2, 3));
    expect(queued.input.session.structured?.frame.running).toBe(true);
    expect(queued.pilot.tasks).toHaveLength(1);
    expect(ended.input.session.structured?.frame.running).toBe(false);
    expect(ended.pilot.tasks).toHaveLength(Number(!resetOnPullEnd));
  },
);

it.each([
  [500, 1],
  [1000, 0],
  [1500, 0],
] as const)("runs historical cue delay %s only before its phase closes", (delayMs, executed) => {
  const initial = pilotInput.create(
      {
        timeline: `timeline 1 "Sparse transition" {
          start "StartsUsing" id="ABCD"
          phase "first" {
            enter "StartsUsing" id="ABCD"
            event "cue" 1 name="Cue"
          }
          phase "second" { enter "StartsUsing" id="ABCE" from="first"; }
        }`,
        zoneId: "123",
      },
      sourceId,
      {
        initial: { count: 0 },
        rules: [
          {
            delayMs,
            id: "historical-cue",
            on: { eventId: "cue", kind: "timelineCue" },
            postRun: (data) => {
              data.count += 1;
            },
            resolve: () => ({ alerts: [{ id: "cue-alert", messageKey: "cue-alert" }] }),
          },
        ],
      },
    ),
    entered = pilotInput.step(initial, log("[12:00:00.000] Territory 01:123:Example", 0, 1)),
    started = pilotInput.step(
      entered,
      log("[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Attack:E0000000::1.5:0:0:0:0", 10, 2),
    ),
    next = pilotInput.step(
      started,
      log(
        "[12:00:00.000] StartsCasting 14:40000001:Boss:ABCE:Attack:E0000000::1.5:0:0:0:0",
        2010,
        3,
      ),
    );
  expect(next.input.session.structured?.frame.phaseId).toBe("second");
  expect(next.pilot.data.count).toBe(executed);
  expect(next.pilot.tasks).toEqual([]);
  expect(next.pilot.alerts).toEqual({});
});

it("applies adapter-detected source loss at the received clock", () => {
  const initial = pilotInput.create({ entries: [], zoneId: "123" }, sourceId, {
      initial: {},
      rules: [rule],
    }),
    entered = pilotInput.step(initial, log("[12:00:00.000] Territory 01:123:Example", 0, 1)),
    queued = pilotInput.step(
      entered,
      log("[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Attack:E0000000::1.5:0:0:0:0", 1, 2),
    ),
    gap = pilotInput.step(queued, { elapsedMs: 11, kind: "tick", sequence: 4, sourceId }),
    loss = pilotInput.step(queued, { elapsedMs: 11, kind: "sourceLost", sequence: 3, sourceId });
  expect(queued.pilot.tasks).toHaveLength(1);
  expect(gap.pilot).toEqual({ ...loss.pilot, sequence: 4 });
  expect(gap.pilot).toMatchObject({ alerts: {}, halted: true, nowMs: 11, tasks: [] });
});

it("passes an actor addition to identity rules even without a complete position", () => {
  const initial = pilotInput.create({ entries: [], zoneId: "123" }, sourceId, {
      initial: {},
      rules: [
        {
          id: "spawn",
          on: { actorId: "10FF0001", kind: "AddedCombatant" },
          resolve: ({ event }) => {
            expect(event.x).toBeUndefined();
            expect(event.y).toBe(15.896);
            return { alerts: [{ id: "spawn", messageKey: "spawn" }] };
          },
        },
      ],
    }),
    observed = pilotInput.step(
      initial,
      log(
        "[20:46:38.545] AddCombatant 03:10FF0001:Tini Poutini:24:46:0000:28:Jenova:0:0:30460:30460:10000:10000:0:0::15.896:0:-3.141593",
        1,
        1,
      ),
    ),
    closed = pilotInput.step(observed, { elapsedMs: 1, kind: "tick", sequence: 2, sourceId });
  expect(closed.pilot.halted).toBe(false);
  expect(closed.pilot.alerts.spawn?.messageKey).toBe("spawn");
});
