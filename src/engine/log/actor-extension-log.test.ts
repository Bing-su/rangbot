import examples from "$project/tests/fixtures/protocol-log-examples.json";
import { example as encounter } from "$project/tests/fixtures/synthetic-example/encounter";
import { inputAdapter as adapter } from "$src/engine/input/input-adapter";
import { replay } from "$src/engine/replay";
import type { RuleContext } from "$src/engine/session/encounter-log-rule";
import { world } from "$src/engine/world/world";
import { describe, expect, it, vi } from "vite-plus/test";

import { logEvent } from "./log-event";
import { logInput as input } from "./log-input";

vi.setConfig({ testTimeout: 5000 });

const echo = (text: string) => `[12:00:00.000] ChatLog 00:0038::${text}`;

const cases = [
    {
      fields: {
        heading: -2.2034,
        id: "4000F1D3",
        moveType: "0014",
        x: 102.0539,
        y: 118.1982,
        z: 0.2136,
      },
      kind: "ActorMove",
      lineType: "270",
    },
    {
      fields: { heading: -2.3563, id: "4000F3B7", x: 116.2635, y: 116.2635, z: 0 },
      kind: "ActorSetPos",
      lineType: "271",
    },
    {
      fields: { animationState: "01", id: "4000226B", parentId: "E0000000", tetherId: "0000" },
      kind: "SpawnNpcExtra",
      lineType: "272",
    },
    {
      fields: {
        category: "003E",
        id: "4000A145",
        param1: "1",
        param2: "0",
        param3: "0",
        param4: "0",
      },
      kind: "ActorControlExtra",
      lineType: "273",
    },
    {
      fields: {
        category: "020F",
        id: "10001234",
        param1: "04D0",
        param2: "0",
        param3: "93E0",
        param4: "0",
        param5: "0",
        param6: "0",
      },
      kind: "ActorControlSelfExtra",
      lineType: "274",
    },
  ],
  movement = ["40000001", "-1.2500", "0002", "0014", "-10.5000", "0.0000", "25.1250"],
  control = ["10000001", "FFFF", "FFFFFFFF", "0", "00000000", "abcdef12", "1", "2"],
  representations = ["network", "display"] as const,
  line = (code: string, fields: readonly string[], format: (typeof representations)[number]) => {
    if (format === "network") {
      return [code, "2026-11-03T12:00:00+09:00", ...fields, "0123456789abcdef"].join("|");
    }
    return `[12:00:00.000] ${code} ${Number(code).toString(16).toUpperCase()}:${fields.join(":")}`;
  };

describe("typed actor extension logs", () => {
  it.each(cases)(
    "reads $kind from both source representations without redefining fields",
    ({ fields, kind, lineType }) => {
      const sources = examples.filter((example) => example.name === kind);
      expect(sources).toHaveLength(2);
      for (const source of sources) {
        const result = input.read(source.line);
        if (result.parsed.kind !== "event") {
          throw new Error("Missing actor observation");
        }
        expect(result.parsed.event).toMatchObject({
          ...fields,
          kind,
          lineType,
          messageType: lineType,
        });
        expect(logEvent.schema.parse(result.parsed.event)).toEqual(result.parsed.event);
        expect(Object.isFrozen(result.parsed.event)).toBe(true);
        expect(result.record?.raw).toBe(source.line);
      }
    },
  );

  it.each(representations)(
    "retains unknown words, sentinels and category parameters in %s form",
    (format) => {
      const moved = input.read(line("270", movement, format)),
        controlled = input.read(line("274", control, format));
      expect(moved.parsed).toMatchObject({
        event: { heading: -1.25, moveType: "0014", x: -10.5, y: 0, z: 25.125 },
        kind: "event",
      });
      expect(moved.record?.rawFields[4]).toBe("0002");
      expect(controlled.parsed).toMatchObject({
        event: {
          category: "FFFF",
          param1: "FFFFFFFF",
          param2: "0",
          param3: "00000000",
          param4: "abcdef12",
          param5: "1",
          param6: "2",
        },
        kind: "event",
      });
    },
  );

  it.each([
    { code: "270", fields: movement, index: 0, value: "400000001" },
    { code: "270", fields: movement, index: 1, value: "NaN" },
    { code: "270", fields: movement, index: 1, value: "Infinity" },
    { code: "270", fields: movement, index: 3, value: "001G" },
    { code: "270", fields: movement, index: 4, value: "" },
    { code: "270", fields: movement, index: 4, value: " 1.0" },
    { code: "270", fields: movement, index: 4, value: "1e3" },
    { code: "270", fields: movement, index: 4, value: "1.5bad" },
    { code: "270", fields: movement, index: 4, value: "9".repeat(400) },
    { code: "271", fields: movement, index: 6, value: "-Infinity" },
    { code: "274", fields: control, index: 1, value: "10000" },
    { code: "274", fields: control, index: 2, value: "100000000" },
    { code: "274", fields: control, index: 5, value: "-1" },
    { code: "274", fields: control, index: 7, value: "" },
    { code: "272", fields: ["40000001", "E0000000", "0000", "00"], index: 3, value: "100" },
  ])(
    "rejects malformed $code field $index = $value in either representation",
    ({ code, fields, index, value }) => {
      const malformed = [...fields];
      malformed[index] = value;
      for (const format of representations) {
        const result = input.read(line(code, malformed, format));
        expect(result.parsed).toEqual({ kind: "invalid" });
        expect(result.record?.lineType).toBe(code);
      }
    },
  );

  it("preserves actor movement observations", () => {
    const result = input.read(line("270", movement, "network"));
    if (result.parsed.kind !== "event" || result.parsed.event.kind !== "ActorMove") {
      throw new Error("Missing actor movement");
    }
    expect(result.parsed.event.x).toBe(-10.5);
    expect(result.parsed.event.moveType).toBe("0014");
  });

  it("rejects a malformed actor record atomically through the ordered session", () => {
    const initial = adapter.create(encounter, "actors"),
      valid = adapter.step(initial, {
        elapsedMs: 0,
        imported: false,
        kind: "log",
        line: line("270", movement, "network"),
        sequence: 1,
        sourceId: "actors",
      }).state,
      before = JSON.stringify(valid);
    expect(() =>
      adapter.step(valid, {
        elapsedMs: 1,
        imported: false,
        kind: "log",
        line: line("274", [...control.slice(0, -1), "G"], "network"),
        sequence: 2,
        sourceId: "actors",
      }),
    ).toThrow("Invalid supported ACT log line");
    expect(JSON.stringify(valid)).toBe(before);
    expect(valid.session.record?.kind).toBe("ActorMove");
    expect(valid.session.alerts).toEqual([]);
  });
});

it("uses complete combatant-memory position groups without refreshing from partial deltas", () => {
  const sourceId = "memory-positions",
    complete = ["Change", "40000001", "PosX", "0", "PosY", "-2", "PosZ", "3", "Heading", "-1.5"],
    inputs = [
      "[12:00:00.000] Territory 01:123:Example",
      line("261", complete, "network"),
      line("261", ["Change", "40000001", "PosX", "9"], "network"),
      line("261", [...complete, "PosX", "10"], "network"),
      line("261", ["Add", "40000001", "Name", "Replacement"], "network"),
      line("261", complete, "network"),
      line("261", ["Remove", "40000001"], "network"),
    ].map((rawLine, index) => ({
      elapsedMs: index,
      imported: false,
      kind: "log",
      line: rawLine,
      sequence: index + 1,
      sourceId,
    })),
    result = replay.runOrdered(encounter, sourceId, inputs),
    samples = result.frames.map((frame) =>
      world
        .queries(frame.state.session.world, frame.state.session.elapsedMs)
        .actorPosition("40000001", { maxAgeMs: 0 }),
    );
  expect(samples.map((sample) => sample.kind)).toEqual([
    "unobserved",
    "available",
    "stale",
    "stale",
    "invalidated",
    "available",
    "invalidated",
  ]);
  expect(samples[1]).toMatchObject({
    observation: { event: { heading: -1.5, kind: "CombatantMemory", x: 0, y: -2, z: 3 } },
  });
});

it("retains movement only in its territory and removes explicit actor departures", () => {
  const sourceId = "actors",
    stepLog = (state: ReturnType<typeof adapter.create>, rawLine: string, sequence: number) =>
      adapter.step(state, {
        elapsedMs: sequence,
        imported: false,
        kind: "log",
        line: rawLine,
        sequence,
        sourceId,
      }).state,
    initial = adapter.create(encounter, sourceId),
    move = line("270", movement, "network"),
    beforeZone = stepLog(initial, move, 1),
    entered = stepLog(beforeZone, "[12:00:00.000] Territory 01:123:Example", 2),
    observed = stepLog(entered, move, 3),
    removed = stepLog(observed, line("261", ["Remove", "40000001"], "network"), 4),
    resumed = stepLog(removed, move, 5),
    removedQuery = world.queries(removed.session.world, 4),
    position = observed.session.world.actorPositions?.get("40000001");
  expect(beforeZone.session.world.actorPositions).toBeUndefined();
  expect(position).toMatchObject({ elapsedMs: 3, event: { kind: "ActorMove", y: 0 }, sequence: 3 });
  expect(removedQuery.actorPosition("40000001", { maxAgeMs: 0 })).toEqual({
    elapsedMs: 4,
    kind: "invalidated",
    reason: "CombatantMemory",
    sequence: 4,
  });
  expect(removedQuery.actorPosition("40000002", { maxAgeMs: 0 })).toEqual({ kind: "unobserved" });
  expect(
    world.queries(resumed.session.world, 5).actorPosition("40000001", { maxAgeMs: 0 }),
  ).toMatchObject({
    kind: "available",
    observation: { sequence: 5 },
  });
  expect(observed.session.world.actorPositions?.get("40000001")).toBe(position);
});

it("exposes the same ordered position evidence to cast conditions and resolvers", () => {
  const sourceId = "actors",
    definition = {
      timeline: 'timeline 2 "Positions" { start "StartsUsing" id="ABCD";}',
      encounterLogRules: [
        {
          id: "position",
          on: { eventKind: "StartsUsing", match: { abilityId: "ABCD" } },
          scope: "encounter",
          alert: { messageKey: "position" },
          resolve: ({ event, world: queries }: RuleContext<"StartsUsing">) => ({
            availability: queries.actorPosition(event.sourceId, { maxAgeMs: 5 }).kind,
          }),
        },
        {
          id: "sameTimePosition",
          on: { eventKind: "StartsUsing", match: { abilityId: "ABCD" } },
          scope: "encounter",
          condition: ({ event, world: queries }: RuleContext<"StartsUsing">) =>
            queries.actorPosition(event.sourceId, { maxAgeMs: 0 }).kind === "available",
          alert: { messageKey: "sameTimePosition" },
        },
      ],
      zoneId: "123",
    },
    cast = line(
      "20",
      ["40000001", "Boss", "ABCD", "Attack", "E0000000", "", "1.50", "0", "0", "0", "0"],
      "network",
    ),
    logs = [
      { elapsedMs: 0, line: "[12:00:00.000] Territory 01:123:Example" },
      { elapsedMs: 2, line: cast },
      { elapsedMs: 2, line: line("270", movement, "network") },
      { elapsedMs: 2, line: cast },
      { elapsedMs: 7, line: cast },
      { elapsedMs: 8, line: cast },
    ].map(({ elapsedMs, line: rawLine }, index) => ({
      elapsedMs,
      imported: false,
      kind: "log",
      line: rawLine,
      sequence: index + 1,
      sourceId,
    })),
    { frames } = replay.runOrdered(definition, sourceId, logs);
  expect(frames.map(({ state }) => state.session.alerts[0]?.values?.availability)).toEqual([
    undefined,
    "unobserved",
    undefined,
    "available",
    "available",
    "stale",
  ]);
  expect(frames.map(({ state }) => state.session.alerts[1]?.messageKey)).toEqual([
    undefined,
    undefined,
    undefined,
    "sameTimePosition",
    undefined,
    undefined,
  ]);
});

it("seeds positions from complete combatant additions and invalidates a reused ID with blank coordinates", () => {
  const sourceId = "actors",
    actorId = "40000001",
    fields = [
      actorId,
      "Boss",
      "00",
      "01",
      "0000",
      "00",
      "",
      "0",
      "0",
      "1",
      "1",
      "0",
      "0",
      "0",
      "0",
    ],
    logs = [
      "[12:00:00.000] Territory 01:123:Example",
      line("03", [...fields, "0", "1", "2", "0"], "network"),
      line("270", movement, "network"),
      line("03", [...fields, "", "1", "2", "0"], "network"),
    ].map((rawLine, index) => ({
      elapsedMs: index,
      imported: false,
      kind: "log",
      line: rawLine,
      sequence: index + 1,
      sourceId,
    })),
    { frames } = replay.runOrdered(encounter, sourceId, logs),
    results = frames.map(({ state: { session } }) =>
      world.queries(session.world, session.elapsedMs).actorPosition(actorId, { maxAgeMs: 0 }),
    );
  expect(results).toMatchObject([
    { kind: "unobserved" },
    { kind: "available", observation: { event: { kind: "AddedCombatant", x: 0 } } },
    { kind: "available", observation: { event: { kind: "ActorMove" } } },
    { kind: "invalidated", reason: "AddedCombatant", sequence: 4 },
  ]);
});

it("checks a delayed cast alert against current world evidence before delivery", () => {
  const sourceId = "actors",
    common = {
      on: { eventKind: "StartsUsing", match: { abilityId: "ABCD" } },
      scope: "encounter",
      delayMs: 10,
    },
    definition = {
      timeline: 'timeline 2 "Guarded positions" { start "StartsUsing" id="ABCD";}',
      encounterLogRules: [
        {
          ...common,
          id: "throwingGuard",
          guard: () => {
            throw new Error("fixture guard failure");
          },
          alert: { messageKey: "throwingGuard" },
        },
        {
          ...common,
          id: "invalidGuard",
          guard: () => "invalid",
          alert: { messageKey: "invalidGuard" },
        },
        {
          ...common,
          id: "guardedPosition",
          guard: ({ event, world: queries }: RuleContext<"StartsUsing">) =>
            queries.actorPosition(event.sourceId, { maxAgeMs: 20 }).kind === "available",
          alert: { messageKey: "guardedPosition" },
        },
      ],
      zoneId: "123",
    },
    cast = line(
      "20",
      ["40000001", "Boss", "ABCD", "Attack", "E0000000", "", "1.50", "0", "0", "0", "0"],
      "network",
    ),
    initial = [
      { elapsedMs: 0, line: "[12:00:00.000] Territory 01:123:Example" },
      { elapsedMs: 1, line: line("270", movement, "network") },
      { elapsedMs: 2, line: cast },
    ].map(({ elapsedMs, line: rawLine }, index) => ({
      elapsedMs,
      imported: false,
      kind: "log",
      line: rawLine,
      sequence: index + 1,
      sourceId,
    })),
    tick = { elapsedMs: 12, kind: "tick", sequence: 4, sourceId },
    delivered = replay.runOrdered(definition, sourceId, [...initial, tick]).current.session,
    removed = replay.runOrdered(definition, sourceId, [
      ...initial,
      {
        ...tick,
        imported: false,
        kind: "log",
        line: line("261", ["Remove", "40000001"], "network"),
      },
      // Close the same instant after the removal so the delayed guard reads the invalidation.
      { ...tick, sequence: 5 },
    ]).current.session;
  expect(delivered.alerts).toMatchObject([{ messageKey: "guardedPosition" }]);
  expect(delivered.contentFailures).toEqual([
    { hook: "logRule", messageKey: "throwingGuard", reason: "exception" },
    { hook: "logRule", messageKey: "invalidGuard", reason: "invalidResult" },
  ]);
  expect(removed.alerts).toEqual([]);
  expect(removed.logRuleTasks).toEqual([]);
  expect(removed.sequence).toBe(5);
  expect(world.queries(removed.world, 12).actorPosition("40000001", { maxAgeMs: 20 }).kind).toBe(
    "invalidated",
  );
});

it("arms a one-shot cast watch with chat and consumes it on a matching memory record", () => {
  const sourceId = "cast-watch",
    definition = {
      zoneId: "123",
      timeline: `timeline 2 "Cast watch" {
    start "GameLog" code="0038" line="start"
    wipe "GameLog" code="0038" line="wipe"
}
`,
      initialState: () => ({ watching: false }),
      messageContract: { castSeen: ["actorId", "spellId"] },
      encounterLogRules: [
        {
          id: "arm",
          on: { eventKind: "gameLog", match: { code: "0038", text: "watch cast" } },
          scope: "encounter",
          updateState: () => ({ watching: true }),
        },
        {
          id: "cast",
          on: { eventKind: "CombatantMemory", match: { change: ["Add", "Change"] } },
          scope: "encounter",
          condition: ({ state: fight }: RuleContext<"CombatantMemory">) => fight?.watching === true,
          postRun: ({ event }: RuleContext<"CombatantMemory">) => {
            const fields = new Map(event.entries),
              spellId = fields.get("CastBuffID");
            if (fields.get("IsCasting1") === "1" && spellId !== undefined && spellId !== "") {
              return {
                state: { watching: false },
                alerts: [{ messageKey: "castSeen", values: { actorId: event.id, spellId } }],
              };
            }
            return undefined;
          },
        },
      ],
    },
    active = line("261", ["Change", "40000001", "IsCasting1", "1", "CastBuffID", "123"], "network"),
    incomplete = line("261", ["Change", "40000001", "IsCasting1", "1"], "network"),
    { frames } = replay.runOrdered(
      definition,
      sourceId,
      [
        "[12:00:00.000] Territory 01:123:Example",
        echo("start"),
        active,
        echo("watch cast"),
        incomplete,
        active,
        active,
        echo("watch cast"),
        echo("wipe"),
        echo("start"),
        active,
      ].map((rawLine, index) => ({
        elapsedMs: index,
        imported: false,
        kind: "log",
        line: rawLine,
        sequence: index + 1,
        sourceId,
      })),
    ),
    alerts = frames.flatMap(({ state }) => state.session.alerts);
  expect(alerts).toEqual([
    {
      scope: "encounter",
      dueMs: 5,
      instruction: undefined,
      messageKey: "castSeen",
      values: { actorId: "40000001", spellId: "123" },
    },
  ]);
});
