import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { expect, it, vi } from "vite-plus/test";

import type { EncounterDefinition } from "./authoring";
import { compileEncounter } from "./compile-encounter";

vi.setConfig({ testTimeout: 5000 });

type SharedState = { actors: string[] };
const catalogs = { en: '[messages]\nwarning="Warning"', ko: '[messages]\nwarning="Warning"' },
  zone = { kind: "zoneSnapshot", elapsedMs: 0, sequence: 1, zoneId: "123" },
  cast = (sequence: number, elapsedMs: number, actor: string) => ({
    kind: "log",
    sequence,
    elapsedMs,
    line: `[12:00:00.000] StartsCasting 14:${actor}:Boss:ABCD:Attack:E0000000::1.5:0:0:0:0`,
  }),
  tick = (sequence: number, elapsedMs: number) => ({ kind: "tick", sequence, elapsedMs }),
  effect = (sequence: number, elapsedMs: number, seconds: number) => ({
    kind: "log",
    sequence,
    elapsedMs,
    line: `[12:00:00.000] StatusAdd 1A:102D:Effect:${seconds}.00:40000001:Boss:10FF0001:Player:00:50000:50000`,
  }),
  definition = {
    id: "observed-encounter",
    zoneId: "123",
    initialState: (): SharedState => ({ actors: [] }),
    triggers: [
      {
        id: "collect",
        scope: "encounter",
        eventKind: "StartsUsing",
        match: { abilityId: "ABCD" },
        updateState: ({ state, event }) => ({
          actors: [...state.actors, event.sourceId],
        }),
        delayMs: 1200,
        alert: { messageKey: "warning" },
      },
    ],
  } satisfies EncounterDefinition<SharedState>;

it.each([
  { zoneId: "004a8", expected: ["4A8"] },
  { zoneId: ["004a7", "4a8"] as const, expected: ["4A7", "4A8"] },
])("normalizes eligible regions from $zoneId", ({ zoneId, expected }) => {
  expect(compileEncounter({ ...definition, zoneId }, undefined, catalogs).zoneIds).toEqual(
    expected,
  );
});

it.each(["0", ["123", "0123"] as const])("rejects invalid eligible regions %j", (zoneId) => {
  expect(() => compileEncounter({ ...definition, zoneId }, undefined, catalogs)).toThrow(
    "Invalid input",
  );
});

it("rejects missing entries in eligible regions", () => {
  const zoneId = ["123"];
  zoneId.length = 2;
  expect(() => compileEncounter({ ...definition, zoneId }, undefined, catalogs)).toThrow(
    expect.objectContaining({ issues: [expect.objectContaining({ path: [1] })] }),
  );
});

it("rejects missing entries in timeline cue IDs", () => {
  const eventId: [string, ...string[]] = ["fight/main/hit"];
  eventId.length = 2;
  expect(() =>
    compileEncounter(
      {
        ...definition,
        triggers: [
          {
            id: "cue",
            on: { kind: "timelineCue", eventId },
            alert: { messageKey: "warning" },
          },
        ],
      },
      undefined,
      catalogs,
    ),
  ).toThrow(expect.objectContaining({ issues: [expect.objectContaining({ path: [1] })] }));
});

it("runs a field follow-up without combat, a prior add record or a timeline", () => {
  const registration = compileEncounter(definition, undefined, catalogs),
    { frames, session: current } = runEncounter(registration.encounter, [
      zone,
      cast(2, 100, "40000001"),
      tick(3, 1300),
    ]);
  expect(frames[0]?.mechanicOwner).toBeUndefined();
  expect(current.sharedState).toEqual({ actors: ["40000001"] });
  expect(current.alerts).toMatchObject([{ dueMs: 1300, messageKey: "warning" }]);
  expect(current.world.combat).toBeUndefined();
});

it("shares state across multiple bosses and preserves it when the actor changes", () => {
  const registration = compileEncounter(definition, undefined, catalogs),
    { session: current, alerts } = runEncounter(registration.encounter, [
      zone,
      cast(2, 100, "40000001"),
      cast(3, 200, "40000002"),
      tick(4, 1400),
    ]);
  expect(current.sharedState).toEqual({ actors: ["40000001", "40000002"] });
  expect(alerts).toHaveLength(2);
});

it("only resets on actor replacement when content opts into one persistent root", () => {
  const registration = compileEncounter(
      {
        ...definition,
        rootActor: (event) => (event.kind === "StartsUsing" ? event.sourceId : undefined),
      },
      undefined,
      catalogs,
    ),
    { session: current, alerts } = runEncounter(registration.encounter, [
      zone,
      cast(2, 100, "40000001"),
      cast(3, 200, "40000002"),
      tick(4, 1400),
    ]);
  expect(current.sharedState).toEqual({ actors: ["40000002"] });
  expect(alerts).toHaveLength(1);
});

it("preserves collection when the KDL clock starts later", () => {
  const registration = compileEncounter(
      definition,
      'timeline 2 "Late clock" { start "GameLog" code="0038" line="start";}',
      catalogs,
    ),
    { session: current } = runEncounter(registration.encounter, [
      zone,
      cast(2, 100, "40000001"),
      {
        kind: "log",
        sequence: 3,
        elapsedMs: 200,
        line: "[12:00:00.000] ChatLog 00:0038::start",
      },
      tick(4, 1300),
    ]);
  expect(current.sharedState).toEqual({ actors: ["40000001"] });
  expect(current.alerts).toHaveLength(1);
});

it("uses explicit reset signals without needing a KDL file", () => {
  const registration = compileEncounter(
      {
        ...definition,
        resetOn: [{ eventKind: "gameLog", match: { code: "0038", text: "reset" } }],
      },
      undefined,
      catalogs,
    ),
    { session: current } = runEncounter(registration.encounter, [
      zone,
      cast(2, 100, "40000001"),
      {
        kind: "log",
        sequence: 3,
        elapsedMs: 200,
        line: "[12:00:00.000] ChatLog 00:0038::reset",
      },
      tick(4, 1300),
    ]);
  expect(current.alerts).toEqual([]);
  expect(current.logRuleTasks).toEqual([]);
  expect(current.mechanicOwner).toBeUndefined();
});

it.each([
  { targetId: "10FF0001", alerts: 1 },
  { targetId: "40000001", alerts: 0 },
])(
  "treats death target $targetId as the defeated actor, independently of the attacker",
  ({ targetId, alerts }) => {
    const registration = compileEncounter(
        {
          ...definition,
          rootActor: (event) => (event.kind === "StartsUsing" ? event.sourceId : undefined),
        },
        undefined,
        catalogs,
      ),
      { session: current } = runEncounter(registration.encounter, [
        zone,
        cast(2, 100, "40000001"),
        {
          kind: "log",
          sequence: 3,
          elapsedMs: 200,
          line: `[12:00:00.000] Death 19:${targetId}:Target:40000001:Boss`,
        },
        tick(4, 1300),
      ]);
    expect(current.alerts).toHaveLength(alerts);
  },
);

it("keeps territory-owned delayed alarms across an encounter reset", () => {
  const registration = compileEncounter(
      {
        id: "territory-alarm",
        zoneId: "123",
        resetOn: [{ eventKind: "gameLog", match: { code: "0038", text: "reset" } }],
        triggers: [
          {
            id: "watch",
            scope: "territory",
            eventKind: "StartsUsing",
            match: { abilityId: "ABCD" },
            delayMs: 1200,
            alert: { messageKey: "warning" },
          },
        ],
      } satisfies EncounterDefinition,
      undefined,
      catalogs,
    ),
    { session: current } = runEncounter(registration.encounter, [
      zone,
      cast(2, 100, "40000001"),
      {
        kind: "log",
        sequence: 3,
        elapsedMs: 200,
        line: "[12:00:00.000] ChatLog 00:0038::reset",
      },
      tick(4, 1300),
    ]);
  expect(current.alerts).toMatchObject([{ messageKey: "warning" }]);
});

it("retains the suppression deadline of the accepted effect instead of a repeated shorter effect", () => {
  const registration = compileEncounter(
      {
        id: "duration-suppression",
        zoneId: ["123", "124"],
        triggers: [
          {
            id: "effect",
            scope: "encounter",
            eventKind: "GainsEffect",
            match: { effectId: "102D" },
            suppressMs: ({ event }) => event.durationMs,
            alert: { messageKey: "warning" },
          },
        ],
      } satisfies EncounterDefinition,
      undefined,
      catalogs,
    ),
    { alerts } = runEncounter(registration.encounter, [
      zone,
      effect(2, 1, 5),
      effect(3, 2000, 1),
      effect(4, 5001, 1),
    ]);
  expect(registration.zoneIds).toEqual(["123", "124"]);
  expect(alerts.map((alert) => alert.dueMs)).toEqual([1, 5001]);
});
