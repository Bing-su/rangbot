import type { EncounterDefinition } from "$src/content/authoring";
import { replay } from "$src/engine/replay";
import { world } from "$src/engine/world/world";
import { expect, it, vi } from "vite-plus/test";

import { responses } from "./index";

vi.setConfig({ testTimeout: 5000 });

const context = {
  context: { logLanguage: "unknown", options: {} },
  event: { sourceId: "40000001", targetId: "10000002", target: "Other Player" },
  state: undefined,
  localState: {},
  capture: {},
  world: world.queries(world.empty, 0),
  nowMs: 0,
};

it.each([
  ["aoe", "global.aoe", "info"],
  ["knockback", "global.knockback", "alert"],
  ["leftThenRight", "global.leftThenRight", "alert"],
  ["rightThenLeft", "global.rightThenLeft", "alert"],
] as const)(
  "defines %s with source default and explicit presentation",
  (name, messageKey, severity) => {
    expect(responses[name]().evaluate(context)).toEqual({
      alerts: [{ messageKey, speechKey: messageKey, severity, durationMs: 3000 }],
    });
    expect(responses[name]({ severity: "alarm", durationMs: 9500 }).evaluate(context)).toEqual({
      alerts: [{ messageKey, speechKey: messageKey, severity: "alarm", durationMs: 9500 }],
    });
  },
);

it.each([
  [
    "tankBuster",
    "global.tankBusterOnPlayer",
    "info",
    ["global.tankBuster", "global.tankBusterOnYou", "global.tankBusterOnPlayer"],
  ],
  [
    "stack",
    "global.stackOnPlayer",
    "alert",
    ["global.stackMarker", "global.stackOnYou", "global.stackOnPlayer"],
  ],
] as const)(
  "keeps the full observed target for %s when local identity is unknown",
  (name, messageKey, severity, outputMessages) => {
    const response = responses[name]();
    expect(response.outputMessages).toEqual(outputMessages);
    expect(response.evaluate(context)).toEqual({
      alerts: [
        {
          messageKey,
          speechKey: messageKey,
          severity,
          durationMs: 3000,
          values: { player: "Other Player" },
        },
      ],
    });
  },
);

it.each(["aoe", "knockback", "leftThenRight", "rightThenLeft", "tankBuster", "stack"] as const)(
  "can leave %s presentation to the host without requesting speech",
  (name) => {
    const alert = responses[name]({
      severity: undefined,
      durationMs: undefined,
      speechKey: undefined,
    }).evaluate(context).alerts?.[0];
    expect(alert?.severity).toBeUndefined();
    expect(alert?.durationMs).toBeUndefined();
    expect(alert?.speechKey).toBeUndefined();
  },
);

it.each(["aoe", "stack"] as const)("declares a distinct speech dependency for %s", (name) => {
  const response = responses[name]({ speechKey: "speech" });
  expect(response.outputMessages).toContain("speech");
  expect(response.evaluate(context).alerts?.[0]).toMatchObject({ speechKey: "speech" });
});

it.each(["tankBuster", "stack"] as const)(
  "uses actor IDs for the %s self branch and applies overrides afterwards",
  (name) => {
    const { current } = replay.run({ zoneId: "123" }, [
        {
          kind: "log",
          sequence: 1,
          elapsedMs: 0,
          line: "[12:00:00.000] ChangePrimaryPlayer 02:10ff0001:Local Name",
        },
      ]),
      messageKey = name === "tankBuster" ? "global.tankBusterOnYou" : "global.stackOnYou";
    expect(
      responses[name]({ severity: "alarm", durationMs: 4500 }).evaluate({
        ...context,
        world: world.queries(current.world, 0),
        event: { ...context.event, targetId: "10FF0001", target: "Different Display Name" },
      }),
    ).toEqual({
      alerts: [{ messageKey, speechKey: messageKey, severity: "alarm", durationMs: 4500 }],
    });
  },
);

it.each(["AB", "000000ab"])("recognizes self targeting across ID spelling %s", (targetId) => {
  const observed = world.observePlayer(world.empty, "ab", { elapsedMs: 0, sequence: 1 });
  expect(
    responses.stack().evaluate({
      ...context,
      world: world.queries(observed, 0),
      event: { ...context.event, targetId },
    }).alerts?.[0]?.messageKey,
  ).toBe("global.stackOnYou");
});

it.each([
  { targetId: "10000002", target: "" },
  { targetId: "40000001", target: "Boss" },
])("keeps no-target defaults when role evidence is missing: %j", (target) => {
  const input = { ...context, event: { ...context.event, ...target } };
  expect(responses.tankBuster().evaluate(input)).toEqual({
    alerts: [
      {
        messageKey: "global.tankBuster",
        speechKey: "global.tankBuster",
        severity: "info",
        durationMs: 3000,
      },
    ],
  });
  expect(responses.stack().evaluate(input)).toEqual({
    alerts: [
      {
        messageKey: "global.stackMarker",
        speechKey: "global.stackMarker",
        severity: "alert",
        durationMs: 3000,
      },
    ],
  });
});

it("accepts target-bearing event families without coupling responses to StartsUsing", () => {
  const definition = {
    id: "structural-events",
    zoneId: "123",
    triggers: [
      { id: "cast", eventKind: "StartsUsing", response: responses.tankBuster() },
      { id: "effect", eventKind: "GainsEffect", response: responses.stack() },
      { id: "action", eventKind: "Ability", response: responses.stack() },
    ],
  } satisfies EncounterDefinition;
  expect(definition.triggers).toHaveLength(3);
});

// Prevent targeted responses from being attached to events that cannot supply target evidence.
export const rejectMissingTargets = (): EncounterDefinition<
  { count: number },
  { movement: "ActorSetPos" }
> => ({
  id: "missing-targets",
  zoneId: "123",
  initialState: () => ({ count: 0 }),
  triggers: [
    // @ts-expect-error Intent: movement observations have no target to classify.
    { id: "movement", eventKind: "ActorSetPos", response: responses.stack() },
    {
      id: "group",
      eventGroup: "movement",
      events: {
        // @ts-expect-error Intent: group handlers obey the same event-evidence contract.
        ActorSetPos: { response: responses.tankBuster() },
      },
    },
  ],
});
