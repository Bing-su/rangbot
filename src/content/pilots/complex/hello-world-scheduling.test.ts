import type { EncounterDefinition, RuleContext } from "$src/content/authoring";
import { sameActor } from "$src/engine/actor-id";
import { replay } from "$src/engine/replay";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

type Rot = RuleContext<"GainsEffect">["event"];

const status = ({ effectId, sourceId, targetId }: Rot) => ({ effectId, sourceId, targetId }),
  definition = {
    id: "hello-world-scheduling",
    zoneId: "123",
    triggers: [
      {
        id: "spread",
        scope: "phase",
        eventKind: "GainsEffect",
        match: { effectId: ["D65", "DC6"] },
        alert: { messageKey: "spread" },
        condition: ({ event, world }: RuleContext<"GainsEffect">) =>
          sameActor(event.targetId, world.player.id) && event.durationMs >= 3000,
        instance: (event: Rot) => event.effectId,
        preRun: ({ localState }: RuleContext<"GainsEffect">) => ({
          count: Number(localState.count ?? 0) + 1,
        }),
        capture: ({ event, world }: RuleContext<"GainsEffect">) => {
          const sample = world.statusEffect(status(event));
          return {
            sequence: sample.kind === "active" ? sample.observation.applicationSequence : -1,
          };
        },
        delayMs: ({ event }: RuleContext<"GainsEffect">) => event.durationMs - 3000,
        guard: ({
          event,
          world,
          capture,
        }: RuleContext<"GainsEffect"> & { capture: { sequence?: number | string } }) =>
          typeof capture.sequence === "number" &&
          world.statusEffect(status(event), capture.sequence).kind === "active",
        task: {
          key: () => "spread",
          cancelOn: {
            on: { eventKind: "LosesEffect", match: { effectId: ["D65", "DC6"] } },
            matches: ({ event, original }) =>
              event.kind === "LosesEffect" &&
              original.kind === "GainsEffect" &&
              event.effectId === original.effectId &&
              event.sourceId === original.sourceId &&
              event.targetId === original.targetId,
          },
        },
        resolve: ({ event, localState }: RuleContext<"GainsEffect">) => ({
          effect: event.effectId,
          duration: event.durationMs,
          count: Number(localState.count),
        }),
      },
    ],
  } satisfies EncounterDefinition,
  sourceId = "hello-world-scheduling",
  log = (elapsedMs: number, line: string) => ({
    elapsedMs,
    kind: "log",
    line: `[12:00:00.000] ${line}`,
    imported: false,
  }),
  echo = (elapsedMs: number, line: string) => log(elapsedMs, `ChatLog 00:0038::${line}`),
  gain = (elapsedMs: number, effect: string, duration = 4) =>
    log(
      elapsedMs,
      `StatusAdd 1A:${effect}:Rot:${duration}.00:40000001:Boss:10FF0001:Player:00:50000:50000`,
    ),
  tick = (elapsedMs: number) => ({ kind: "tick", elapsedMs }),
  opening = [
    log(0, "Territory 01:123:Example"),
    log(0, "ChangePrimaryPlayer 02:10FF0001:Player"),
    echo(0, "start"),
  ],
  encounter = {
    zoneId: definition.zoneId,
    timeline: `timeline 1 "Hello World scheduling fixture" {
      start "GameLog" code="0038" line="start"
      wipe "GameLog" code="0038" line="wipe"
      phase "first" { enter "GameLog" code="0038" line="start"; }
      phase "second" { enter "GameLog" code="0038" line="second"; }
    }`,
    encounterLogRules: definition.triggers.map(({ eventKind, match, ...rule }) =>
      Object.assign({}, rule, {
        on: { eventKind, match },
      }),
    ),
  },
  run = (
    inputs: readonly (ReturnType<typeof log> | ReturnType<typeof tick>)[],
    selected: unknown = encounter,
  ) =>
    replay.runOrdered(
      selected,
      sourceId,
      [...opening, ...inputs].map((input, sequence) =>
        Object.assign({}, input, {
          sequence,
          sourceId,
        }),
      ),
    ),
  alerts = ({ frames }: ReturnType<typeof run>) =>
    frames.flatMap(({ state }) =>
      state.session.alerts.map(({ dueMs, values }) => ({ dueMs, values })),
    );

it("replaces repeated Rot work without replacing a different mechanic instance", () => {
  expect(
    alerts(
      run([
        gain(100, "D65"),
        gain(200, "DC6"),
        gain(300, "D65", 5),
        tick(1100),
        tick(1200),
        tick(2300),
      ]),
    ),
  ).toEqual([
    { dueMs: 1200, values: { count: 1, duration: 4000, effect: "DC6" } },
    { dueMs: 2300, values: { count: 2, duration: 5000, effect: "D65" } },
  ]);
});

it("admits a removal at the deadline before closing it and resets state between phases", () => {
  const result = run([
    gain(100, "D65"),
    log(1100, "StatusRemove 1E:D65:Rot:0.00:40000001:Boss:10FF0001:Player:00:50000:50000"),
    tick(1100),
    gain(1200, "D65"),
    echo(1300, "second"),
    gain(1400, "D65"),
    tick(2400),
    gain(2500, "DC6"),
    echo(3500, "wipe"),
    tick(3500),
  ]);
  expect(result.frames[4]?.state.session.logRuleTasks).toEqual([]);
  expect(result.current.session.logRuleTasks).toEqual([]);
  expect(alerts(result)).toEqual([
    { dueMs: 2400, values: { count: 1, duration: 4000, effect: "D65" } },
  ]);
});

it("rechecks the captured application and preserves an earlier deadline across phase closure", () => {
  expect(
    alerts(
      run([
        gain(100, "D65"),
        gain(200, "D65", 2), // A short replacement does not admit a warning but invalidates the old application.
        gain(300, "DC6"),
        echo(1400, "second"),
      ]),
    ),
  ).toEqual([{ dueMs: 1300, values: { count: 1, duration: 4000, effect: "DC6" } }]);
});

it("orders equal deadlines by rule declaration before invocation order", () => {
  const [spread] = encounter.encounterLogRules;
  if (spread === undefined) {
    throw new Error("Missing Rot rule");
  }
  const selected = {
    ...encounter,
    encounterLogRules: [
      { ...spread, id: "blue", on: { eventKind: "GainsEffect", match: { effectId: ["D65"] } } },
      { ...spread, id: "red", on: { eventKind: "GainsEffect", match: { effectId: ["DC6"] } } },
    ],
  };
  expect(
    alerts(run([gain(100, "DC6", 5), gain(1100, "D65"), tick(2100)], selected)).map(
      ({ values }) => values?.effect,
    ),
  ).toEqual(["D65", "DC6"]);
});

it("resumes with the triggering event and latest state of the same instance", () => {
  const [spread] = encounter.encounterLogRules;
  if (spread === undefined) {
    throw new Error("Missing Rot rule");
  }
  const selected = {
    ...encounter,
    encounterLogRules: [{ ...spread, instance: () => "paired", task: undefined }],
  };
  expect(alerts(run([gain(100, "D65"), gain(200, "DC6", 5), tick(1100)], selected))).toEqual([
    { dueMs: 1100, values: { count: 2, duration: 4000, effect: "D65" } },
  ]);
});
