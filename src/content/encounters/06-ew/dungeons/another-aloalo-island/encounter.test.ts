import { combatInput } from "$project/tests/helpers/combat-input";
import { type Driver, encounterDriver } from "$project/tests/helpers/encounter-driver";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { encounter as savageEncounter } from "$src/content/encounters/06-ew/dungeons/another-aloalo-island-savage/encounter";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";

vi.setConfig({ testTimeout: 5000 });

const directory = "./encounters/06-ew/dungeons/another-aloalo-island";
const normal = encounter(loadEncounterAssets(directory));
const savage = savageEncounter(loadEncounterAssets(directory + "-savage"));
const ketuduke = { id: "40000001", name: "Ketuduke" };
const lala = { id: "40000002", name: "Lala" };
const statice = { id: "40000003", name: "Statice" };
const self = { id: "10000001", name: "Player" };
const healer = { id: "10000002", name: "Healer" };
const melee = { id: "10000003", name: "Melee" };
const ranged = { id: "10000004", name: "Ranged" };

function createRun(hard: boolean) {
  const run = encounterDriver(hard ? savage : normal, "another-aloalo-test");
  run.next(combatInput.zone(1, 0, hard ? "49C" : "49B"));
  run.log(0, `ChangePrimaryPlayer 02:${self.id}:${self.name}`);
  run.log(1, "260 104:0:0:1:0");
  return run;
}

function marker(actor: { id: string; name: string }, id: string) {
  return `TargetIcon 1B:${actor.id}:${actor.name}:0000:0000:${id}:0000:0000:0000`;
}

function issuedPreviews(changes: Driver["changes"]) {
  return changes.flatMap((change) => (change.kind === "upsert" ? [change.alert] : []));
}

it.each([
  { hard: false, cast: "8ACC", wrongMode: "8AE7", hit: "8ABC", first: "out", second: "in" },
  { hard: false, cast: "8ACE", wrongMode: "8AE9", hit: "8ABC", first: "in", second: "out" },
  { hard: true, cast: "8AE7", wrongMode: "8ACC", hit: "8AE0", first: "out", second: "in" },
  { hard: true, cast: "8AE9", wrongMode: "8ACE", hit: "8AE0", first: "in", second: "out" },
])(
  "calls Twintides $cast and its follow-up in difficulty $hard",
  ({ hard, cast, wrongMode, hit, first, second }) => {
    const run = createRun(hard);
    expect(run.log(1000, combatInput.cast(wrongMode, ketuduke)).alerts).toEqual([]);
    expect(run.log(2000, combatInput.cast(cast, ketuduke)).alerts).toMatchObject([
      { messageKey: "twintides", dueMs: 2000, values: { first, second } },
    ]);
    expect(run.log(6000, combatInput.action(hit, ketuduke)).alerts).toMatchObject([
      { messageKey: "twintidesFollowup", dueMs: 6000, values: { range: second } },
    ]);
  },
);

it.each([
  { hard: false, followup: "8ABA" },
  { hard: true, followup: "8ADF" },
])(
  "uses the fourth Bubble Net status and the next round's first effect in difficulty $hard",
  ({ hard, followup }) => {
    const run = createRun(hard);
    run.log(1000, combatInput.gain("ECC", ketuduke, self));
    run.log(1010, combatInput.gain("ECC", ketuduke, healer));
    run.log(1020, combatInput.gain("E9F", ketuduke, melee));
    expect(run.log(1030, combatInput.gain("E9F", ketuduke, ranged)).alerts).toMatchObject([
      { messageKey: "bubbleWith", values: { buff: "fetters", player: "Healer" }, dueMs: 1030 },
    ]);
    expect(run.tick(1520).alerts).toEqual([]);
    expect(run.log(3000, combatInput.cast("8AB8", ketuduke)).alerts).toMatchObject([
      {
        messageKey: "bubbleNetMechPartner",
        values: { buff: "fetters", grouping: "spread", player: "Healer" },
      },
    ]);
    expect(run.log(13000, combatInput.cast("8AB8", ketuduke)).alerts).toMatchObject([
      { messageKey: "global.spreadThenStack" },
    ]);
    expect(
      run.log(20000, combatInput.action(followup, ketuduke, { targetIndex: 1, targetCount: 4 }))
        .alerts,
    ).toMatchObject([{ messageKey: "global.stackMarker" }]);
  },
);

it.each([
  { hard: false, turns: "8889", blight: "888C", laser: "8CDE" },
  { hard: true, turns: "8BE0", blight: "8BE3", laser: "8CE0" },
])(
  "separates Lala's boss and personal rotation evidence in difficulty $hard",
  ({ hard, turns, blight, laser }) => {
    const run = createRun(hard);
    run.log(2000, marker(lala, "01E4"));
    run.log(2500, combatInput.action(turns, lala, { targetIndex: 1, targetCount: 2 }));
    run.log(3000, combatInput.gain("E8E", lala, self));
    run.log(3100, combatInput.gain("ECE", lala, self));
    run.log(3200, marker(self, "01ED"));
    expect(run.log(5000, combatInput.cast(blight, lala)).alerts).toMatchObject([
      { messageKey: "direction.left" },
    ]);
    expect(run.log(6000, combatInput.cast(blight, lala)).alerts).toEqual([]);
    expect(run.log(7000, combatInput.cast(laser, lala)).alerts).toMatchObject([
      { messageKey: "faceLala.right" },
    ]);
    expect(run.log(8000, combatInput.cast(laser, lala)).alerts).toEqual([]);
  },
);

it.each([false, true])("uses padded counts for Lala's Planar Tactics in difficulty %s", (hard) => {
  const run = createRun(hard);
  const plan = [
    [self, "02"],
    [healer, "01"],
    [melee, "02"],
    [ranged, "03"],
  ] as const;
  expect(run.log(999, combatInput.gain("E8C", lala, self, "1A")).alerts).toEqual([]);
  for (const [index, [target, count]] of plan.entries()) {
    expect(run.log(1000 + index, combatInput.gain("E8C", lala, target, count)).alerts).toEqual([]);
  }
  expect(run.log(1004, combatInput.gain("E8B", lala, healer)).alerts).toEqual([]);
  expect(run.log(1005, combatInput.gain("E8B", lala, melee)).alerts).toMatchObject([
    { messageKey: "planarSmallTwo", speechKey: "planarSmallTwo", dueMs: 1005, durationMs: 7000 },
  ]);
});

it.each([false, true])("uses padded counts for Lala's Spatial Tactics in difficulty %s", (hard) => {
  const run = createRun(hard);
  expect(run.log(1000, combatInput.gain("E8D", lala, self, "1A")).alerts).toEqual([]);
  expect(run.log(1001, combatInput.gain("E8D", lala, healer, "01")).alerts).toEqual([]);
  expect(run.log(1002, combatInput.gain("E8D", lala, self, "02")).alerts).toMatchObject([
    { messageKey: "spatial.2", speechKey: "spatial.2", dueMs: 1002 },
  ]);
  expect(run.log(1003, combatInput.gain("E8D", lala, self, "04")).alerts).toEqual([]);
});

it.each([false, true])(
  "does not carry a prior Bubble Net assignment into an incomplete round in difficulty %s",
  (hard) => {
    const run = createRun(hard);
    run.log(20000, combatInput.cast("8AA8", ketuduke));
    run.log(27000, combatInput.cast("8AAD", ketuduke));
    run.log(27100, combatInput.gain("E9F", ketuduke, self));
    run.log(27110, combatInput.gain("E9F", ketuduke, healer));
    run.log(27120, combatInput.gain("ECC", ketuduke, melee));
    run.log(27130, combatInput.gain("ECC", ketuduke, ranged));
    expect(run.log(34000, combatInput.cast("8AB8", ketuduke)).alerts).toMatchObject([
      {
        messageKey: "bubbleNetMechPartner",
        values: { buff: "bubble", grouping: "spread", player: "Healer" },
      },
      { messageKey: "bubbleAnything" },
    ]);
    for (const at of [67000, 106600, 136700, 192000]) {
      run.log(at, combatInput.cast("8AB4", ketuduke));
    }
    run.log(239700, combatInput.cast("8AA8", ketuduke));
    run.log(246700, combatInput.cast("8AAD", ketuduke));
    run.log(246810, combatInput.gain("ECC", ketuduke, healer));
    run.log(246820, combatInput.gain("E9F", ketuduke, melee));
    run.log(246830, combatInput.gain("E9F", ketuduke, ranged));
    expect(run.log(253700, combatInput.cast("8AB4", ketuduke)).alerts).toEqual([]);
  },
);

it.each([
  { hard: false, reload: "894A", balloon: "894D", pop: "894E", trigger: "894B" },
  { hard: true, reload: "8967", balloon: "8927", pop: "896B", trigger: "8968" },
])(
  "consumes a reload chamber once through Balloon and Pop in difficulty $hard",
  ({ hard, reload, balloon, pop, trigger }) => {
    const run = createRun(hard);
    run.log(1000, combatInput.cast(reload, statice));
    expect(
      issuedPreviews(
        run.log(
          1100,
          combatInput.action("8926", statice, {
            actionSequence: "002B",
            targetIndex: 1,
            targetCount: 2,
          }),
        ).alertChanges,
      ),
    ).toMatchObject([{ messageKey: "global.stackThenSpread", severity: "alert", dueMs: 1100 }]);
    expect(
      run.log(1101, combatInput.action("8926", statice, { actionSequence: "2B" })).alertChanges,
    ).toEqual([]);
    run.log(1200, combatInput.action("8925", statice));
    expect(
      issuedPreviews(run.log(1300, combatInput.action("8926", statice)).alertChanges),
    ).toMatchObject([
      { messageKey: "safeLater", severity: "info", dueMs: 1300, values: { number: 2 } },
    ]);
    for (const at of [1400, 1500, 1600, 1700]) {
      run.log(at, combatInput.action("8925", statice));
    }
    expect(run.log(1800, combatInput.action("8925", statice)).alertChanges).toEqual([]);
    expect(run.log(3000, combatInput.cast(balloon, statice)).alerts).toMatchObject([
      { messageKey: "safeSoon", values: { number: 2 } },
    ]);
    expect(run.log(3500, combatInput.cast(trigger, statice)).alerts).toEqual([]);
    expect(run.log(4000, combatInput.cast(pop, statice)).alerts).toMatchObject([
      { messageKey: "knockbackToNumber", values: { number: 2 } },
    ]);
  },
);

it("delivers the stateful Radiance cue four seconds early and clears on wipe", () => {
  const run = createRun(false);
  run.log(1000, "SystemLogMessage 29:00:7DC:00:1147:00");
  run.log(5000, combatInput.gain("E8F", lala, self));
  expect(run.tick(43899).alerts).toEqual([]);
  expect(run.tick(43900).alerts).toMatchObject([{ messageKey: "radiance.back", dueMs: 43900 }]);
  run.log(44000, "SystemLogMessage 29:00:7DE:0000:00:00");
  expect(run.tick(51100).alerts).toEqual([]);
});

it("calls the first load and middle dud immediately and confirms both later assignments", () => {
  const run = createRun(false);
  run.log(1000, combatInput.cast("894A", statice));
  expect(
    issuedPreviews(run.log(2000, combatInput.action("8925", statice)).alertChanges),
  ).toMatchObject([
    {
      messageKey: "global.spreadThenStack",
      speechKey: "global.spreadThenStack",
      severity: "alert",
      dueMs: 2000,
    },
  ]);
  run.log(3300, combatInput.action("8925", statice));
  run.log(4600, combatInput.action("8925", statice));
  expect(
    issuedPreviews(run.log(5900, combatInput.action("8926", statice)).alertChanges),
  ).toMatchObject([
    {
      messageKey: "safeLater",
      speechKey: "safeLater",
      severity: "info",
      dueMs: 5900,
      values: { number: 3 },
    },
  ]);
  for (const atMs of [7200, 8500, 9800]) {
    expect(run.log(atMs, combatInput.action("8925", statice)).alertChanges).toEqual([]);
  }
  expect(run.log(11100, combatInput.action("8926", statice)).alertChanges).toEqual([]);
  const reload = run.log(12000, combatInput.action("894A", statice));
  expect(reload.alertChanges).toEqual([]);
  expect(reload.alerts).toEqual([]);
  expect(run.log(23000, combatInput.cast("8D1A", statice)).alerts).toMatchObject([
    { messageKey: "global.spread" },
  ]);
  expect(run.log(33000, combatInput.cast("894B", statice)).alerts).toMatchObject([
    { messageKey: "number", values: { number: 3 } },
  ]);
  expect(run.log(45000, combatInput.cast("8959", statice)).alerts).toMatchObject([
    { messageKey: "global.stackMarker" },
  ]);
});

it.each([
  {
    name: "a missing first load",
    omitted: 0,
    last: "8925",
    preview: "global.spreadThenStack",
    chamber: 1,
  },
  {
    name: "a missing second load",
    omitted: 1,
    last: "8925",
    preview: "global.stackThenSpread",
    chamber: 1,
  },
  {
    name: "a missing eighth load",
    omitted: 7,
    last: "8925",
    preview: "global.stackThenSpread",
    chamber: 2,
  },
  {
    name: "a contradictory eighth load",
    omitted: null,
    last: "8926",
    preview: "global.stackThenSpread",
    chamber: 2,
  },
])(
  "withdraws the previews at reload resolution with $name",
  ({ omitted, last, preview, chamber }) => {
    const run = createRun(false);
    run.log(1000, combatInput.cast("894A", statice));
    const bullets = ["8926", "8925", "8926", "8925", "8925", "8925", "8925", last];
    for (const [index, id] of bullets.entries()) {
      if (index !== omitted) {
        run.log(1200 + index * 100, combatInput.action(id, statice));
      }
    }
    expect(issuedPreviews(run.changes)).toMatchObject([
      { messageKey: preview },
      { messageKey: "safeLater", values: { number: chamber } },
    ]);
    const previewIds = run.changes.filter((change) => change.kind === "upsert").map(({ id }) => id);
    const reloadEnd = combatInput.action("894A", statice);
    expect(run.log(2000, reloadEnd)).toMatchObject({
      alertChanges: previewIds.map((id) => ({ id, kind: "retract" })),
      alerts: [{ messageKey: "checkReload" }],
    });
    expect(run.log(2001, reloadEnd).alerts).toEqual([]);
    expect(run.log(3000, combatInput.cast("8D1A", statice)).alerts).toEqual([]);
    expect(run.log(4000, combatInput.cast("894D", statice)).alerts).toEqual([]);
    expect(run.log(5000, combatInput.cast("894E", statice)).alerts).toMatchObject([
      { messageKey: "global.knockback" },
    ]);
    expect(run.log(6000, combatInput.cast("894B", statice)).alerts).toEqual([]);
    run.log(10000, combatInput.cast("894A", statice));
    expect(
      issuedPreviews(run.log(10200, combatInput.action("8925", statice)).alertChanges),
    ).toMatchObject([
      { messageKey: "global.spreadThenStack", speechKey: "global.spreadThenStack" },
    ]);
  },
);

it("voices the neutral Savage reload check in both content languages", async () => {
  const run = createRun(true);
  run.log(1000, combatInput.cast("8967", statice));
  run.log(1200, combatInput.action("8925", statice));
  const resolution = run.log(
    2300,
    combatInput.action("8967", statice, { targetIndex: 1, targetCount: 2 }),
  );
  expect(resolution.alerts).toMatchObject([
    { messageKey: "checkReload", speechKey: "checkReload" },
  ]);
  const locale = await content.createI18n("en", savage.catalogs);
  expect(content.translate(locale, "checkReload", { language: "en" })).toMatchObject({
    text: "Check stack/spread order and safe chamber",
  });
  expect(content.translate(locale, "checkReload", { language: "ko" })).toMatchObject({
    text: "쉐어·산개 순서와 안전한 탄창 확인",
  });
});

it("requires a complete Dart group before classifying the local player as unmarked", () => {
  const run = createRun(false);
  run.log(1000, combatInput.gain("E9E", statice, healer));
  run.log(1050, combatInput.gain("E9E", statice, melee));
  expect(run.tick(1550).alerts).toEqual([]);
  run.log(2000, combatInput.gain("E9E", statice, healer));
  run.log(2050, combatInput.gain("E9E", statice, melee));
  expect(run.log(2100, combatInput.gain("E9E", statice, ranged)).alerts).toMatchObject([
    { messageKey: "noDartOnYou" },
  ]);
  run.log(3000, combatInput.gain("E9E", statice, self));
  expect(run.tick(3500).alerts).toMatchObject([{ messageKey: "dartOnYou" }]);
});

it.each([
  { hard: false, spread: "8ABA", stack: "8AB7", angrySeas: "8AC1" },
  { hard: true, spread: "8ADF", stack: "8ADE", angrySeas: "8AE1" },
])(
  "keeps Ketuduke's later Hydro rounds aligned after missing primary buffs in difficulty $hard",
  ({ hard, spread, stack, angrySeas }) => {
    function replay(omitOpeningCast: boolean, omitFifthBuff: boolean) {
      const run = createRun(hard);
      run.log(1000, "SystemLogMessage 29:00:7DC:00:1146:00");
      const primary = (at: number, id: string, observeCast = true) => {
        const cast = observeCast
          ? run.log(at - 5000, combatInput.cast(id, ketuduke, undefined, { castTimeSeconds: 5 }))
          : undefined;
        const sequence = (at + 1).toString(16);
        run.log(at, combatInput.action(id, ketuduke, { actionSequence: sequence }));
        run.log(
          at + 1,
          combatInput.action(id, ketuduke, {
            actionSequence: sequence,
            targetIndex: 1,
            targetCount: 2,
          }),
        );
        return cast?.alerts;
      };
      const observeSixthRound = () => {
        run.log(212600, combatInput.action(spread, ketuduke));
        run.log(213200, combatInput.action(stack, ketuduke));
        run.log(217800, combatInput.action(spread, ketuduke));
        run.log(249700, combatInput.cast("8AAD", ketuduke, undefined, { castTimeSeconds: 5 }));
        run.log(254700, combatInput.action("8AAD", ketuduke));
        run.log(254710, combatInput.gain("E9F", ketuduke, self));
        run.tick(255210);
        const sixth = primary(261700, "8AB8");
        const afterSixth = run.log(286000, combatInput.action(spread, ketuduke)).alerts;
        return { sixth, afterSixth };
      };
      primary(42000, "8AB8", !omitOpeningCast);
      run.log(66100, combatInput.action(spread, ketuduke));
      primary(75000, "8AB4");
      run.log(78100, combatInput.action("8C6D", ketuduke));
      run.log(97300, combatInput.action(stack, ketuduke));
      run.log(103500, combatInput.action(spread, ketuduke));
      primary(114600, "8AB4");
      run.log(135000, combatInput.action(stack, ketuduke));
      primary(144700, "8AB8");
      run.log(178000, combatInput.action(spread, ketuduke));
      if (!omitFifthBuff) {
        primary(200400, "8AB8");
      }
      run.log(203400, combatInput.action("8AB5", ketuduke));
      const angry = run.log(206400, combatInput.cast(angrySeas, ketuduke)).alerts;
      return {
        angry,
        earlier: run.alerts.find(({ dueMs }) => dueMs === 195400),
        ...observeSixthRound(),
      };
    }
    const later = {
      angry: [{ messageKey: "angrySeas", values: { group: "spread" } }],
      sixth: [
        { messageKey: "bubbleNetMech", values: { buff: "bubble", grouping: "spread" } },
        { messageKey: "bubbleAnything" },
      ],
      afterSixth: [],
    };
    const earlier = { messageKey: "global.spreadThenStack" };
    expect(replay(false, false)).toMatchObject({ ...later, earlier });
    expect(replay(true, false)).toMatchObject({ ...later, earlier });
    expect(replay(false, true)).toMatchObject({ ...later, earlier: undefined });
  },
);
