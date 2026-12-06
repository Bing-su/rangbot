import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const boss = { id: "40000001", name: "Phoinix" };
const sunbird = { id: "40000002", name: "Sunbird" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };

function entry() {
  const registration = registry.find(({ id }) => id === "ew-raid-p3s");
  if (registration === undefined) {
    throw new Error("Missing P3S registration");
  }
  return registration;
}

function enter() {
  const run = encounterDriver(entry(), "p3s");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "3EF" });
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: jobIds.DRG,
  });
  run.log(0, "260 104:0:0:1:0");
  return run;
}

function marker(id: string, target: typeof player) {
  return `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
}

function tether(id: string, source: typeof player, target: typeof player) {
  return `Tether 23:${source.id}:${source.name}:${target.id}:${target.name}:0000:0000:${id}:0:0:0`;
}

const addNorthBird =
  "AddCombatant 03:40000002:Sunbird:00:64:0000:00::0:13635:1:1:0:0:0:0:100:90:0:0";

async function warningText(
  alerts: ReturnType<typeof enter>["alerts"],
  language: "en" | "ko" = "en",
) {
  const translator = await content.createI18n(language, entry().catalogs);
  return alerts.map(({ messageKey, values, severity, dueMs }) => ({
    text: content.translate(translator, messageKey, { values }).text,
    severity,
    dueMs,
  }));
}

it.each([
  {
    chain: false,
    tetherId: "0039",
    text: "South (away from bird)",
    korean: "남쪽 (새와 멀리 떨어지기)",
  },
  {
    chain: true,
    tetherId: "0001",
    text: "North (away from Other)",
    korean: "북쪽 (Other에게서 멀리 떨어지기)",
  },
])(
  "uses the Sunbird's opposite side for a direct tether and its side for a chain ($tetherId)",
  async ({ chain, tetherId, text, korean }) => {
    const run = enter();
    run.log(225000, combatInput.action("66D6", boss));
    run.log(226100, addNorthBird);
    if (chain) {
      run.log(240000, tether(tetherId, sunbird, other));
    }
    const source = chain ? other : sunbird;
    const { alerts } = run.log(240001, tether(tetherId, source, player));
    const detail = { severity: "alert", dueMs: 240001 };
    expect(await warningText(alerts)).toEqual([{ text, ...detail }]);
    expect(await warningText(alerts, "ko")).toEqual([{ text: korean, ...detail }]);
    expect(run.log(240400, tether(tetherId, source, player)).alerts).toEqual([]);
  },
);

it("declines a chain with a missing parent and still accepts a later complete chain", async () => {
  const run = enter();
  run.log(225000, combatInput.action("66D6", boss));
  run.log(226100, addNorthBird);
  expect(run.log(240000, tether("0001", other, player)).alerts).toEqual([]);
  run.log(240010, tether("0039", sunbird, other));
  const { alerts } = run.log(240020, tether("0039", other, player));
  expect(await warningText(alerts)).toEqual([
    { text: "North (away from Other)", severity: "alert", dueMs: 240020 },
  ]);
  expect(run.failures).toEqual([]);
});

it("closes the old Sunbird chain when only the Dead Rebirth effect is seen", () => {
  const run = enter();
  run.log(225000, combatInput.action("66D6", boss));
  run.log(226100, addNorthBird);
  run.log(240000, tether("0039", sunbird, other));
  run.log(300000, combatInput.action("66E4", boss, { targetCount: 8, targetIndex: 1 }));
  expect(run.log(406000, tether("0001", other, player)).alerts).toEqual([]);
});

it("learns the marker offset from another player and reverses Fledgling Flight on a party Death's Toll", async () => {
  const run = enter();
  run.log(58800, combatInput.action("66B9", boss));
  expect(run.log(65000, marker("00CF", other)).alerts).toEqual([]);
  expect(await warningText(run.log(65002, marker("00D1", player)).alerts)).toEqual([
    { text: "3", severity: "alert", dueMs: 65002 },
  ]);
  run.log(290000, combatInput.cast("66E4", boss, undefined, { castTimeSeconds: 10 }));
  run.log(547600, combatInput.action("66AA", boss));
  expect(await warningText(run.log(548200, marker("00EB", player)).alerts)).toEqual([
    { text: "East", severity: "alert", dueMs: 548200 },
  ]);
  run.log(762500, combatInput.gain("ACA", boss, other, "01", 32.4));
  run.log(768700, combatInput.action("66AA", boss));
  expect(await warningText(run.log(769300, marker("00EB", player)).alerts)).toEqual([
    { text: "West", severity: "alert", dueMs: 769300 },
  ]);
  expect(run.tick(778000).alerts).toEqual([]);
});

it.each([
  [290000, combatInput.cast("66E4", boss, undefined, { castTimeSeconds: 10 })],
  [300000, combatInput.action("66E4", boss, { targetCount: 8, targetIndex: 1 })],
] as const)(
  "does not use a late marker as the Bright Fire baseline after Dead Rebirth at %i",
  (atMs, row) => {
    const run = enter();
    run.log(atMs, row);
    expect(run.log(330000, marker("006B", player)).alerts).toEqual([]);
    expect(run.log(397000, marker("007A", player)).alerts).toEqual([]);
  },
);

it.each([
  { count: "01", text: "Out + Cardinals", korean: "바깥 + 십자" },
  { count: "02", text: "Intercards + Out", korean: "대각선 + 바깥" },
  { count: "04", text: "Middle", korean: "중앙" },
])(
  "announces Death's Toll $count once, 15.5 seconds after the local status",
  async ({ count, text, korean }) => {
    const run = enter();
    run.log(762500, combatInput.gain("ACA", boss, other, "01", 32.4));
    run.log(762510, combatInput.gain("ACA", boss, player, count, 32.4));
    run.log(762520, combatInput.gain("ACA", boss, player, count, 32.4));
    expect(run.tick(778009).alerts).toEqual([]);
    const { alerts } = run.tick(778010);
    const detail = { severity: "info", dueMs: 778010 };
    expect(await warningText(alerts)).toEqual([{ text, ...detail }]);
    expect(await warningText(alerts, "ko")).toEqual([{ text: korean, ...detail }]);
    expect(run.tick(778020).alerts).toEqual([]);
  },
);

it("calls each plume effect once across interleaved target rows", () => {
  const run = enter();
  const first = combatInput.action("66BE", boss, { actionSequence: "A0000001" });
  const second = combatInput.action("66C6", boss, {
    actionSequence: "A0000002",
    targetIndex: 2,
    targetCount: 3,
  });
  const duplicate = combatInput.action("66BE", boss, {
    actionSequence: "A0000001",
    targetIndex: 1,
    targetCount: 3,
  });
  expect(run.log(34000, first).alerts).toMatchObject([
    { messageKey: "global.getOut", severity: "alert" },
  ]);
  expect(run.log(34001, second).alerts).toMatchObject([
    { messageKey: "global.getOut", severity: "alarm" },
  ]);
  expect(run.log(34002, duplicate).alerts).toEqual([]);
});
