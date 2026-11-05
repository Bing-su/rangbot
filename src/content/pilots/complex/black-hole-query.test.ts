import type { EncounterDefinition } from "$src/content/authoring";
import { compileEncounter } from "$src/content/compile-encounter";
import { alertPresentation } from "$src/engine/alert-presentation";
import type { PositionOutcome } from "$src/engine/input/position-query";
import { replay } from "$src/engine/replay";
import { expect, it, vi } from "vite-plus/test";

import { blackHole } from "./black-hole";

vi.setConfig({ testTimeout: 5000 });

type Fight = { direction: string };

const partyIds = Array.from({ length: 8 }, (_, index) => `10FF000${index + 1}`),
  options: Parameters<typeof blackHole.decide>[1] = {
    display: "absolute",
    language: "en",
    party: partyIds.map((id, index) => ({ id, role: index < 3 ? "dps" : "support" })),
    playerId: "10FF0001",
    strategy: "dsa",
  },
  direction = (query: PositionOutcome | undefined) => {
    const position =
      query?.kind === "positions"
        ? query.positions.find(({ actorId }) => actorId === options.playerId)
        : undefined;
    if (position === undefined) {
      return "unknown";
    }
    const decision = blackHole.decide(
      {
        ...blackHole.initial(),
        north: 0,
        tethers: [blackHole.cardinal(position.x, position.y)],
        lines: Object.fromEntries(
          partyIds.map((id, index) => [id, [1, 2, 3, 1, 2, 3, 1, 2][index] ?? 0]),
        ),
        accretion: { "10FF0007": true, "10FF0008": true },
      },
      options,
    );
    const result = "alerts" in decision ? decision.alerts[0]?.values.direction : undefined;
    return typeof result === "string" ? result : "unknown";
  },
  definition = {
    id: "black-hole-query",
    zoneId: "123",
    initialState: () => ({ direction: "unknown" }),
    triggers: [
      {
        id: "assign",
        eventKind: "gameLog",
        scope: "phase",
        match: { code: "0038", text: "assign" },
        request: () => ({ actorIds: partyIds, maxAgeMs: 100, timeoutMs: 1000 }),
        alert: { messageKey: "assignment", speechKey: "assignment", sound: "powerUp" },
        outputId: () => "assignment",
        resolve: ({ query }) => ({ direction: direction(query) }),
        postRun: ({ query, values }) => {
          if (query?.kind === "positions" && query.positions.some(({ x }) => x === 999)) {
            throw new Error("fixture continuation failure");
          }
          return { state: { direction: String(values?.direction ?? "unknown") } };
        },
      },
      {
        id: "clear",
        eventKind: "gameLog",
        scope: "phase",
        match: { code: "0038", text: "clear" },
        postRun: () => ({ retract: ["assignment"] }),
      },
    ],
  } satisfies EncounterDefinition<Fight>,
  sourceId = "black-hole-query",
  log = (sequence: number, line: string) => ({
    kind: "log",
    sourceId,
    sequence,
    elapsedMs: sequence,
    imported: false,
    line: `[12:00:00.000] ${line}`,
  }),
  echo = (sequence: number, line: string) => log(sequence, `ChatLog 00:0038::${line}`),
  reply = (sequence: number, requestId: string, x: number, y: number, ids = partyIds) => ({
    kind: "positionQueryResult",
    sourceId,
    sequence,
    elapsedMs: sequence,
    requestId,
    result: {
      kind: "positions",
      positions: ids.map((actorId) => ({ actorId, sampledAtMs: sequence, x, y })),
    },
  }),
  timeline = `timeline 1 "Black Hole query fixture" {
    start "GameLog" code="0038" line="start"
    phase "assignment" { enter "GameLog" code="0038" line="start"; }
    phase "next" { enter "GameLog" code="0038" line="next"; }
  }`,
  catalog = '[messages]\nassignment = "{{direction}}"',
  run = (events: readonly unknown[]) => {
    const { encounter } = compileEncounter(definition, timeline, { en: catalog, ko: catalog });
    return replay.runOrdered(encounter, sourceId, [
      log(0, "Territory 01:123:Example"),
      echo(1, "start"),
      ...events,
    ]);
  };

it("corrects an eight-player assignment without replaying audio and retracts it on owner closure", () => {
  const { frames } = run([
      echo(2, "assign"),
      reply(3, "2:0", 100, 90),
      echo(4, "assign"),
      reply(5, "4:0", 110, 100),
      echo(6, "assign"),
      reply(7, "6:0", 999, 100),
      echo(8, "assign"),
      echo(9, "next"),
      reply(10, "8:0", 100, 90),
    ]),
    first = alertPresentation.apply([], frames[3]?.state.session.alertChanges ?? []),
    correction = alertPresentation.apply(
      first.visible,
      frames[5]?.state.session.alertChanges ?? [],
    ),
    closure = alertPresentation.apply(
      correction.visible,
      frames[9]?.state.session.alertChanges ?? [],
    );
  expect(first.announce[0]).toMatchObject({ sound: "powerUp", speechKey: "assignment" });
  expect(first.visible[0]?.values).toEqual({ direction: "North" });
  expect(correction.visible[0]?.values).toEqual({ direction: "East" });
  expect(correction.visible[0]?.outputId).toBe(first.visible[0]?.outputId);
  expect(correction.announce).toEqual([]);
  expect(frames[7]?.state.session).toMatchObject({
    alertChanges: [],
    sharedState: { direction: "East" },
    contentFailures: [{ reason: "exception" }],
  });
  expect(closure.visible).toEqual([]);
  expect(frames[10]?.state.session).toMatchObject({
    alertChanges: [],
    sharedState: { direction: "East" },
  });
});

it.each([{ ids: partyIds.slice(0, 7) }, { ids: [...partyIds.slice(0, 7), "10FF0001"] }])(
  "publishes an explicit unknown for incomplete or contradictory coverage",
  ({ ids }) => {
    const { current } = run([echo(2, "assign"), reply(3, "2:0", 100, 90, ids)]);
    expect(current.session.alertChanges[0]).toMatchObject({
      kind: "upsert",
      alert: { values: { direction: "unknown" } },
    });
  },
);

it("remembers audio ownership after an explicit retraction", () => {
  const { frames } = run([
      echo(2, "assign"),
      reply(3, "2:0", 100, 90),
      echo(4, "clear"),
      echo(5, "assign"),
      reply(6, "5:0", 110, 100),
    ]),
    first = alertPresentation.apply([], frames[3]?.state.session.alertChanges ?? []),
    cleared = alertPresentation.apply(first.visible, frames[4]?.state.session.alertChanges ?? []),
    restored = alertPresentation.apply(
      cleared.visible,
      frames[6]?.state.session.alertChanges ?? [],
    );
  expect(cleared.visible).toEqual([]);
  expect(restored.visible[0]?.values).toEqual({ direction: "East" });
  expect(restored.visible[0]?.outputId).toBe(first.visible[0]?.outputId);
  expect(restored.announce).toEqual([]);
});
