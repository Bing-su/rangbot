import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { session } from "$src/engine/session/session";
import { expect, expectTypeOf, it, vi } from "vite-plus/test";

import type { EncounterDefinition, EncounterTrigger } from "./authoring";
import { compileEncounter } from "./compile-encounter";

vi.setConfig({ testTimeout: 5000 });

function acceptedDriver(triggerId: string | readonly string[] = "start") {
  const definition = {
    id: "accepted-cancellation",
    zoneId: "123",
    initialState: () => ({ starts: 0 }),
    triggers: [
      {
        id: "delayed",
        eventKind: "gameLog",
        match: { code: "0038", text: ["work", "start"] },
        delayMs: 100,
        task: { cancelOn: { triggerId } },
        alert: { messageKey: "warning" },
      },
      {
        id: "query",
        eventKind: "gameLog",
        match: { code: "0038", text: "query" },
        task: { cancelOn: { triggerId } },
        request: () => ({ actorIds: ["40000001"], maxAgeMs: 1000, timeoutMs: 5000 }),
        alert: { messageKey: "warning" },
      },
      {
        id: "start",
        eventGroup: "start",
        events: {
          ActionEffect: {
            match: { abilityId: "1234" },
            updateState: ({ state }) => ({ starts: state.starts + 1 }),
          },
          gameLog: {
            match: { code: "0038", text: ["start", "ignored", "invalid"] },
            condition: ({ event }) => event.text !== "ignored",
            suppressMs: 1000,
            updateState: ({ state, event }) => {
              if (event.text === "invalid") {
                throw new Error("Invalid start");
              }
              return { starts: state.starts + 1 };
            },
          },
        },
      },
    ],
  } satisfies EncounterDefinition<{ starts: number }, { start: "gameLog" | "ActionEffect" }>;
  const run = encounterDriver(
    compileEncounter(definition, undefined, {
      en: '[messages]\nwarning="Warning"',
      ko: '[messages]\nwarning="경고"',
    }),
    "accepted-cancellation",
  );
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "123" });
  return run;
}

it.each([
  { startAt: 0, cancelled: true },
  { startAt: 1000, cancelled: false },
])("cancels only after an accepted start: $cancelled", ({ startAt, cancelled }) => {
  const run = acceptedDriver(["start"]);
  run.log(startAt, "ChatLog 00:0038::start");
  run.log(1100, "ChatLog 00:0038::work");
  run.log(1150, "ChatLog 00:0038::start");
  expect(run.tick(1200).alerts).toHaveLength(cancelled ? 0 : 1);
  // The task admitted by the same start record belongs to the new invocation.
  expect(run.tick(1250).alerts).toMatchObject([{ messageKey: "warning", dueMs: 1250 }]);
  expect(run.session.logRuleTasks).toEqual([]);
  expect(run.failures).toEqual([]);
});

it.each(["ignored", "invalid"])("keeps pending work after a rejected %s start", (text) => {
  const run = acceptedDriver();
  run.log(100, "ChatLog 00:0038::work");
  run.log(150, `ChatLog 00:0038::${text}`);
  expect(run.tick(200).alerts).toMatchObject([{ messageKey: "warning", dueMs: 200 }]);
  expect(run.session.sharedState).toEqual({ starts: 0 });
  expect(run.failures).toHaveLength(text === "invalid" ? 1 : 0);
});

it("cancels an outstanding query and ignores its late reply", () => {
  const run = acceptedDriver();
  const request = run.request(run.log(100, "ChatLog 00:0038::query"));
  run.log(100, "ChatLog 00:0038::work");
  run.log(200, "ChatLog 00:0038::start");
  expect(run.session.logRuleTasks).toHaveLength(1);
  expect(run.session.ruleTrace).toContainEqual(
    expect.objectContaining({ ruleId: "query", stage: "cancel", reason: "trigger" }),
  );
  run.reply(250, request, {
    kind: "positions",
    positions: [{ actorId: "40000001", sampledAtMs: 240, x: 100, y: 100 }],
  });
  expect(run.alerts).toEqual([]);
  expect(run.tick(300).alerts).toMatchObject([{ messageKey: "warning", dueMs: 300 }]);
  expect(run.failures).toEqual([]);
});

it("rejects unknown cancellation triggers at session creation", () => {
  expect(() => acceptedDriver("missing")).toThrow("Unknown cancellation trigger missing");
});

it.each([
  { oncePerRound: true },
  { oncePerRound: true, key: () => "cue", policy: "keepPending" },
] as const)("rejects an incompatible round task at authoring and session entry", (task) => {
  expectTypeOf(task).not.toExtend<NonNullable<EncounterTrigger["task"]>>();
  expect(() =>
    session.create({
      zoneId: "123",
      mechanicRounds: [{ groupId: "collection", startOn: ["start"] }],
      encounterLogRules: [
        { id: "start", on: { eventKind: "StartsUsing", match: { abilityId: "1234" } } },
        {
          id: "collect",
          groupId: "collection",
          on: { eventKind: "StartsUsing", match: { abilityId: "1235" } },
          task,
        },
      ],
    }),
  ).toThrow("Invalid input");
});

it("uses the authored group ID for expanded ActionEffect handlers", () => {
  const run = acceptedDriver();
  run.request(run.log(100, "ChatLog 00:0038::query"));
  run.log(200, combatInput.action("1234", { id: "40000001", name: "Boss" }));
  expect(run.session.logRuleTasks).toEqual([]);
  expect(run.session.sharedState).toEqual({ starts: 1 });
  expect(run.session.ruleTrace).toContainEqual(
    expect.objectContaining({ ruleId: "query", stage: "cancel", reason: "trigger" }),
  );
  expect(run.failures).toEqual([]);
});

type Cancellation = NonNullable<EncounterTrigger["task"]>["cancelOn"];

const cancellationKey = () => "warning";

function compileCancellation(cancelOn?: Cancellation) {
  return compileEncounter(
    {
      id: "cancellation",
      zoneId: "123",
      triggers: [
        {
          id: "delayed",
          eventKind: "StartsUsing",
          match: { abilityId: "1234" },
          delayMs: 100,
          task:
            cancelOn === undefined ? { key: cancellationKey } : { key: cancellationKey, cancelOn },
          alert: { messageKey: "warning" },
        },
      ],
    },
    undefined,
    {
      en: '[names]\nBoss="Boss"\n[messages]\nwarning="Warning"',
      ko: '[names]\nBoss="보스"\n[messages]\nwarning="경고"',
    },
  );
}

it.each([
  { match: null },
  { match: false },
  { match: 42 },
  { match: [] },
  { match: { source: ["Boss", 123] } },
])("rejects a malformed cancellation filter before name translation: $match", ({ match }) => {
  const on = { eventKind: "StartsUsing" } as const;
  // Inject raw input without giving the authored type an invalid field.
  Object.assign(on, { match });
  expect(() => compileCancellation({ on, matches: () => true })).toThrow(
    /Invalid (input|log match)/,
  );
});

it("distinguishes omitting the cancellation from omitting its event filter", () => {
  const boss = { id: "40000001", name: "Boss" };
  const run = encounterDriver(compileCancellation(), "no-cancellation");
  run.next(combatInput.zone(1, 0, "123"));
  run.log(10, combatInput.cast("1234", boss));
  run.log(20, combatInput.cast("5678", boss));
  expect(run.tick(110).alerts).toMatchObject([{ messageKey: "warning", dueMs: 110 }]);

  const byKind = encounterDriver(
    compileCancellation({ on: { eventKind: "StartsUsing" }, matches: () => true }),
    "unfiltered-cancellation",
  );
  byKind.next(combatInput.zone(1, 0, "123"));
  byKind.log(10, combatInput.cast("1234", boss));
  byKind.log(20, combatInput.action("5678", boss));
  expect(byKind.session.logRuleTasks).toHaveLength(1);
  byKind.log(30, combatInput.cast("5678", boss));
  expect(byKind.session.ruleTrace).toMatchObject([{ stage: "cancel", reason: "event" }]);
  expect(byKind.tick(110).alerts).toEqual([]);
});

it.each(["Boss", "보스"])(
  "translates cancellation names and cancels at the deadline: %s",
  (name) => {
    const registration = compileCancellation({
      on: { eventKind: "StartsUsing", match: { abilityId: "5678", source: "Boss" } },
      matches: () => true,
    });
    const run = encounterDriver(registration, "cancellation");
    run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "123" });
    run.log(10, combatInput.cast("1234", { id: "40000001", name }));
    run.log(20, combatInput.cast("5678", { id: "40000002", name: "Other" }));
    expect(run.session.logRuleTasks).toHaveLength(1);
    run.log(110, combatInput.cast("5678", { id: "40000001", name }));
    expect(run.session.logRuleTasks).toEqual([]);
    expect(run.session.ruleTrace).toMatchObject([{ stage: "cancel", reason: "event" }]);
    run.tick(200);
    expect(run.alerts).toEqual([]);
    expect(run.failures).toEqual([]);
  },
  5000,
);
