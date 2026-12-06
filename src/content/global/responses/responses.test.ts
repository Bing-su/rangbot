import type { EncounterDefinition } from "$src/content/authoring";
import { replay } from "$src/engine/replay";
import { world } from "$src/engine/world/world";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

import { callout, classifyTarget, responses } from "./index";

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

it("classifies actor identity separately from the target's display name", () => {
  const observed = world.observePlayer(world.empty, "10000001", { elapsedMs: 0, sequence: 1 });
  const queries = world.queries(observed, 0);
  expect(classifyTarget(context)).toEqual({ relation: "unknown", name: "Other Player" });
  expect(classifyTarget({ ...context, world: queries })).toEqual({
    relation: "other",
    name: "Other Player",
  });
  expect(
    classifyTarget({
      event: { ...context.event, targetId: "10000001", target: "" },
      world: queries,
    }),
  ).toEqual({ relation: "self", name: undefined });
  expect(
    classifyTarget({
      event: { ...context.event, targetId: "E0000000" },
      world: queries,
    }),
  ).toEqual({ relation: "unknown", name: "Other Player" });
});

it("uses the away-from response's explicit fallback for an unverified target", () => {
  const fallback = callout("global.spread", { severity: "info" });
  const response = responses.awayFrom(fallback);
  const observed = world.observePlayer(world.empty, "10000001", { elapsedMs: 0, sequence: 1 });
  const queries = world.queries(observed, 0);
  expect(response.evaluate(context).alerts).toEqual([fallback]);
  expect(response.evaluate({ ...context, world: queries }).alerts).toMatchObject([
    { messageKey: "global.awayFromPlayer", values: { player: "Other Player" }, severity: "alert" },
  ]);
  expect(
    response.evaluate({
      ...context,
      world: queries,
      event: { ...context.event, targetId: "10000001", target: "" },
    }).alerts,
  ).toMatchObject([{ messageKey: "global.awayFromGroup", severity: "alert" }]);
});

it("keeps the get-out warning when the player's interruption capability is unobserved", () => {
  const event = { source: "Enemy" };
  const response = responses.interruptOrOut();
  expect(response.evaluate({ ...context, event }).alerts).toMatchObject([
    { messageKey: "global.getOut", severity: "alert" },
  ]);
});

it.each([
  ["aoe", "global.aoe", "info"],
  ["bigAoe", "global.bigAoe", "info"],
  ["spread", "global.spread", "info"],
  ["moveAway", "global.moveAway", "info"],
  ["goLeft", "global.goLeft", "alert"],
  ["goRight", "global.goRight", "alert"],
  ["getBehind", "global.getBehind", "alert"],
  ["stopMoving", "global.stopMoving", "alarm"],
  ["stopEverything", "global.stopEverything", "alarm"],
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
  ["tankBuster", "global.tankBusterOnPlayer", "info"],
  ["stack", "global.stackOnPlayer", "alert"],
] as const)(
  "keeps the full observed target for %s when local identity is unknown",
  (name, messageKey, severity) => {
    const response = responses[name]();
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

it.each(["aoe", "stack"] as const)("selects distinct speech for %s", (name) => {
  const response = responses[name]({ speechKey: "speech" });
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

it.each([
  {
    label: "tank targeted",
    job: jobIds.PLD,
    targetId: "10000001",
    target: "Local Player",
    messageKey: "global.tankBusterOnYou",
    severity: "alert",
  },
  {
    label: "off tank",
    job: jobIds.PLD,
    targetId: "10000002",
    target: "Other Player",
    messageKey: "global.tankSwap",
    severity: "alarm",
  },
  {
    label: "healer with known recipient",
    job: jobIds.WHM,
    targetId: "10000002",
    target: "Other Player",
    messageKey: "global.tankBusterOnPlayer",
    severity: "alert",
    values: { player: "Other Player" },
  },
  {
    label: "unknown role",
    job: undefined,
    targetId: "10000002",
    target: "Other Player",
    messageKey: "global.tankBusterOnPlayer",
    severity: "alert",
    values: { player: "Other Player" },
  },
  {
    label: "sentinel with supplied name",
    job: jobIds.PLD,
    targetId: "E0000000",
    target: "Unknown Recipient",
    messageKey: "global.tankBuster",
    severity: "alert",
  },
  {
    label: "caster targeting itself",
    job: jobIds.PLD,
    targetId: "40000001",
    target: "Caster under a different name",
    messageKey: "global.tankBuster",
    severity: "alert",
  },
])(
  "selects the tank buster swap response for $label",
  ({ job, targetId, target, messageKey, severity, values }) => {
    const receipt = { elapsedMs: 0, sequence: 1 };
    const observed = world.observePlayer(world.empty, "10000001", receipt);
    const jobs =
      job === undefined ? observed : world.observeLocalJob(observed, job, receipt, "playerStats");
    const input = {
      ...context,
      world: world.queries(jobs, 0),
      event: { ...context.event, targetId, target },
    };
    const alerts = responses.tankBusterSwap().evaluate(input).alerts;
    expect(alerts).toMatchObject([
      {
        messageKey,
        speechKey: messageKey,
        severity,
        durationMs: 3000,
      },
    ]);
    expect(alerts?.[0]?.values).toEqual(values);
  },
);

it("names a confirmed buster recipient when the local identity is unavailable", () => {
  expect(responses.tankBusterSwap().evaluate(context).alerts?.[0]).toMatchObject({
    messageKey: "global.tankBusterOnPlayer",
    severity: "alert",
    values: { player: "Other Player" },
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

it.each([
  [19, "global.sharedTankBusterOnPlayer", "alert"],
  [24, "global.sharedTankBusterOnPlayer", "alert"],
  [25, "global.avoidTankCleave", "info"],
  [undefined, "global.sharedTankBusterOnPlayer", "info"],
] as const)(
  "distinguishes sharing and avoiding a tankbuster with local job %s",
  (job, messageKey, severity) => {
    const receipt = { elapsedMs: 0, sequence: 1 };
    const observed = world.observePlayer(world.empty, "10000001", receipt);
    const jobs =
      job === undefined ? observed : world.observeLocalJob(observed, job, receipt, "playerStats");
    const input = { ...context, world: world.queries(jobs, 0) };
    expect(responses.sharedTankBuster().evaluate(input).alerts?.[0]).toMatchObject({
      messageKey,
      severity,
    });
    expect(
      responses
        .sharedTankBuster({ severity: "alarm", speechKey: undefined })
        .evaluate({ ...input, event: { ...input.event, targetId: "10000001" } }).alerts?.[0],
    ).toMatchObject({
      messageKey: "global.sharedTankBusterOnYou",
      severity: "alarm",
      speechKey: undefined,
    });
  },
);

it.each([
  { targetId: "E0000000", target: "" },
  { targetId: "E0000000", target: "Name without an actor ID" },
  { targetId: "40000001", target: "Caster targeting itself" },
])("uses a generic shared buster for an unavailable named target %#", ({ targetId, target }) => {
  expect(
    responses
      .sharedTankBuster()
      .evaluate({ ...context, event: { ...context.event, targetId, target } }).alerts?.[0],
  ).toMatchObject({ messageKey: "global.sharedTankBuster", severity: "info" });
});

it("keeps a confirmed named shared buster target without local identity or role", () => {
  expect(responses.sharedTankBuster().evaluate(context).alerts?.[0]).toMatchObject({
    messageKey: "global.sharedTankBusterOnPlayer",
    severity: "info",
    values: { player: "Other Player" },
  });
});

it.each([
  {
    name: "Warrior with both capabilities",
    job: jobIds.WAR,
    stun: "global.stunTarget",
    interrupt: "global.interruptTarget",
    either: "global.interruptTarget",
  },
  {
    name: "Monk with only stun",
    job: jobIds.MNK,
    stun: "global.stunTarget",
    interrupt: undefined,
    either: "global.stunTarget",
  },
  {
    name: "Bard with only interrupt",
    job: jobIds.BRD,
    stun: undefined,
    interrupt: "global.interruptTarget",
    either: "global.interruptTarget",
  },
  {
    name: "White Mage with neither capability",
    job: jobIds.WHM,
    stun: undefined,
    interrupt: undefined,
    either: undefined,
  },
  {
    name: "unknown job",
    job: undefined,
    stun: undefined,
    interrupt: undefined,
    either: undefined,
  },
])("chooses applicable cast-control callouts for $name", ({ job, stun, interrupt, either }) => {
  const receipt = { elapsedMs: 0, sequence: 1 };
  const observed = world.observePlayer(world.empty, "10000001", receipt);
  const jobs =
    job === undefined ? observed : world.observeLocalJob(observed, job, receipt, "playerStats");
  const input = {
    ...context,
    event: { source: "Enemy" },
    world: world.queries(jobs, 0),
  };
  for (const [response, key] of [
    [responses.stun(), stun],
    [responses.interrupt(), interrupt],
    [responses.stunOrInterrupt(), either],
  ] as const) {
    expect(response.evaluate(input).alerts ?? []).toEqual(
      key === undefined
        ? []
        : [
            {
              messageKey: key,
              speechKey: key,
              severity: "alert",
              durationMs: 3000,
              values: { target: "Enemy" },
            },
          ],
    );
  }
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
