import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Pandæmonium" };
const me = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };

function registration() {
  const entry = registry.find(({ id }) => id === "ew-raid-p10s");
  if (entry === undefined) {
    throw new Error("Missing P10S registration");
  }
  return entry;
}

function pull() {
  const run = encounterDriver(registration(), "p10s");
  run.next({ kind: "zoneSnapshot", zoneId: "47E", elapsedMs: 0 });
  run.log(1, `ChangePrimaryPlayer 02:${me.id}:${me.name}`);
  return run;
}

function marker(id: string, target = me) {
  return `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
}

it("sets the Bonds deadline independently for each round and consumes the follow-up once", () => {
  const run = pull();
  run.log(114800, combatInput.cast("82A1", boss));
  run.log(125800, combatInput.gain("DDE", boss, me, "00", 20));
  expect(run.log(125810, combatInput.gain("DDF", boss, other, "00", 23)).alerts).toMatchObject([
    { messageKey: "spreadThenPartnersPreview", severity: "info", durationMs: 7000 },
  ]);
  expect(run.tick(132799).alerts).toEqual([]);
  expect(run.tick(132800).alerts).toMatchObject([
    { messageKey: "spreadThenPartners", severity: "alert", durationMs: 10000 },
  ]);
  expect(
    run.log(145800, combatInput.action("82A2", boss, { targetIndex: 2, targetCount: 8 })).alerts,
  ).toMatchObject([{ messageKey: "partners", severity: "info" }]);
  expect(run.log(148800, combatInput.action("82A3", boss)).alerts).toEqual([]);

  run.log(177000, combatInput.cast("82A1", boss));
  run.log(203900, combatInput.gain("DDE", boss, me, "00", 23));
  run.log(203900, combatInput.gain("DDF", boss, other, "00", 20));
  expect(run.tick(218899).alerts).toEqual([]);
  expect(run.tick(218900).alerts).toMatchObject([
    { messageKey: "partnersThenSpread", durationMs: 3000 },
  ]);
  expect(run.log(223900, combatInput.action("82A3", boss)).alerts).toMatchObject([
    { messageKey: "global.spread", severity: "info" },
  ]);
});

it("skips a resolved follow-up if the first Bonds impact row is absent", () => {
  const run = pull();
  run.log(114800, combatInput.cast("82A1", boss));
  run.log(125800, combatInput.gain("DDE", boss, me, "00", 20));
  run.log(125800, combatInput.gain("E70", boss, other, "00", 23));
  expect(run.log(125800, combatInput.gain("E70", boss, me, "00", 23)).alerts).toMatchObject([
    { messageKey: "spreadThenRoleStackPreview", values: { player1: other.name, player2: me.name } },
  ]);
  expect(run.tick(132800).alerts).toMatchObject([{ messageKey: "spreadThenRoleStack" }]);
  expect(run.log(148800, combatInput.action("87AE", boss)).alerts).toEqual([]);
});

it.each([
  {
    spreadSeconds: 20,
    stackSeconds: 23,
    first: "spreadThenRoleStackGeneric",
    impact: "82A2",
    followup: "roleStackGeneric",
  },
  {
    spreadSeconds: 23,
    stackSeconds: 20,
    first: "roleStackThenSpreadGeneric",
    impact: "87AE",
    followup: "global.spread",
  },
])("keeps the $first order without one role stack recipient", (sample) => {
  const run = pull();
  run.log(114800, combatInput.cast("82A1", boss));
  run.log(125800, combatInput.gain("DDE", boss, me, "00", sample.spreadSeconds));
  expect(
    run.log(125800, combatInput.gain("E70", boss, other, "00", sample.stackSeconds)).alerts,
  ).toEqual([]);
  expect(run.tick(132799).alerts).toEqual([]);
  expect(run.tick(132800).alerts).toMatchObject([{ messageKey: sample.first }]);
  expect(
    run.log(145800, combatInput.action(sample.impact, boss, { targetIndex: 2, targetCount: 8 }))
      .alerts,
  ).toMatchObject([{ messageKey: sample.followup, severity: "info" }]);
  expect(run.failures).toEqual([]);
});

it.each([
  ["spreadThenRoleStackGeneric", "Spread => Role Stack", "산개 => 직업군별 쉐어"],
  ["roleStackThenSpreadGeneric", "Role Stack => Spread", "직업군별 쉐어 => 산개"],
  ["roleStackGeneric", "Role Stack", "직업군별 쉐어"],
])("renders %s without target names in both languages", async (key, en, ko) => {
  const i18n = await content.createI18n("en", registration().catalogs);
  expect(content.translate(i18n, key, { language: "en" }).text).toBe(en);
  expect(content.translate(i18n, key, { language: "ko" }).text).toBe(ko);
});

it("checks the personal web assignment at the delayed stack deadline and clears it next cast", () => {
  const run = pull();
  run.log(20000, marker("01F3", other));
  run.log(27500, combatInput.cast("8297", boss));
  expect(run.log(28700, marker("01CC", other)).alerts).toEqual([]);
  expect(run.log(28900, marker("01CE", me)).alerts).toMatchObject([{ messageKey: "overlapWebs" }]);
  expect(run.tick(29200).alerts).toEqual([]);
  run.log(330000, combatInput.cast("8297", boss));
  expect(run.log(332000, marker("01CC", other)).alerts).toEqual([]);
  expect(run.tick(332499).alerts).toEqual([]);
  expect(run.tick(332500).alerts).toMatchObject([{ messageKey: "stack", severity: "info" }]);
});
