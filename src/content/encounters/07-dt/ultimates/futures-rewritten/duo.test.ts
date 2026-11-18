import { combatInput } from "$project/tests/helpers/combat-input";
import { type Driver, encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-ultimate-futures-rewritten");
if (registration === undefined) {
  throw new Error("Missing Futures Rewritten");
}
const futures = registration;
const oracle = { id: "40000001", name: "Oracle of Darkness" };
const frost = { id: "40000002", name: "Usurper of Frost" };
const members = [
  { id: "10000001", name: "Tower Tank", job: 19 },
  { id: "10000002", name: "Tower Healer", job: 24 },
  { id: "10000003", name: "Tower Melee", job: 34 },
  { id: "10000004", name: "Tower Ranged", job: 23 },
  { id: "10000005", name: "Bait Tank", job: 21 },
  { id: "10000006", name: "Bait Healer", job: 28 },
  { id: "10000007", name: "Bait Melee", job: 20 },
  { id: "10000008", name: "Bait Ranged", job: 25 },
] as const;
type Member = (typeof members)[number];

function enter(me: Member = members[0], options: Record<string, string> = {}) {
  const run = encounterDriver(futures, "fru-duo", "en", options);
  run.next(combatInput.zone(1, 0, "4D6"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: me.id,
    playerName: me.name,
    job: me.job,
  });
  return run;
}

function observeParty(run: Driver) {
  run.next({
    kind: "overlayEvent",
    elapsedMs: 20,
    payload: JSON.stringify({
      type: "PartyChanged",
      partyInfo: {
        allianceFlags: 0,
        currentPartyFlags: 0,
        memberCount: 8,
        partyId: 0,
        partyId_2: 0,
        partyLeaderIndex: 0,
      },
      party: members.map((member) => ({
        ...member,
        worldId: 1,
        level: 100,
        inParty: true,
        contentId: 0,
        flags: 1,
        objectId: Number.parseInt(member.id, 16),
        territoryType: 1238,
        partyType: "Party",
      })),
    }),
  });
}

const tether = (id: string, a: { id: string; name: string }, b: { id: string; name: string }) =>
  `Tether 23:${a.id}:${a.name}:${b.id}:${b.name}:0000:0000:${id}:00000000:0000:0000`;
const chain = (first: Member, second: Member) => tether("006E", first, second);
const hourly = (id: string, x: number, y: number) =>
  `AddCombatant 03:${id}:Hourglass:00:64:0000:00::0:17837:1:1:0:0:0:0:${x}:${y}:0:0`;
const purple = (id: string) => tether("0085", { id, name: "Hourglass" }, oracle);
const gain = (id: string, target: Member, seconds = 30) =>
  combatInput.gain(id, oracle, target, "00", seconds);

it("recovers Darklit from its impact and keeps the original Akh Rhai, Spirit Taker and Wings offsets", () => {
  const run = enter();
  run.log(100, combatInput.action("9D6D", oracle));
  expect(run.upcoming()[0]).toMatchObject({
    id: "p4/fight/darklit-dragonsong-7149",
    remainingMs: 0,
  });
  run.log(200, gain("8E1", members[0]));
  expect(run.tick(4899).alerts).toEqual([]);
  expect(run.tick(4900).alerts).toMatchObject([{ messageKey: "moveAway", dueMs: 4900 }]);
  run.log(10000, combatInput.cast("9D60", oracle));
  run.log(10100, combatInput.cast("9D24", frost));
  expect(run.tick(10500).alerts).toMatchObject([{ messageKey: "global.spread", durationMs: 2000 }]);
  expect(run.tick(11100).alerts).toMatchObject([
    { messageKey: "darklitWingStacks", values: { dir: "W" }, dueMs: 11100 },
  ]);
});

it("waits for four distinct edges and names the tower partner in the box or hourglass route", async () => {
  const run = enter();
  observeParty(run);
  run.log(100, combatInput.cast("9D36", frost));
  const [tank, healer, melee, ranged] = members;
  run.log(200, chain(tank, healer));
  run.log(210, chain(healer, melee));
  run.log(220, chain(melee, ranged));
  expect(run.log(230, chain(healer, tank)).alerts).toEqual([]);
  const [alert] = run.log(240, chain(ranged, tank)).alerts;
  expect(alert).toMatchObject({
    messageKey: "darklitTowerSwap",
    durationMs: 9000,
    dueMs: 240,
    values: { partner: "Tower Ranged" },
  });
  const ko = await content.createI18n("ko", futures.catalogs);
  expect(content.translate(ko, "darklitTowerSwap", { values: alert?.values ?? {} })).toMatchObject({
    text: "탑 (Tower Ranged와 교대)",
  });
});

it("recognizes the bowtie as no swap and preserves generic guidance for the basic strategy", () => {
  const [tank, healer, melee, ranged] = members;
  const runs = [enter(), enter(tank, { "dt-ultimate-futures-rewritten.darklit": "none" })];
  const results = runs.map((run) => {
    observeParty(run);
    run.log(100, combatInput.cast("9D36", frost));
    run.log(200, chain(tank, melee));
    run.log(210, chain(melee, healer));
    run.log(220, chain(healer, ranged));
    return run.log(230, chain(ranged, tank)).alerts;
  });
  expect(results).toMatchObject([
    [{ messageKey: "darklitTowerNoSwap", severity: "info" }],
    [{ messageKey: "darklitTower", severity: "alert" }],
  ]);
});

it("pairs the DPS baiters and warns about their stack swap exactly two seconds later", () => {
  const run = enter(members[6]);
  observeParty(run);
  run.log(100, combatInput.cast("9D36", frost));
  const [tank, healer, melee, ranged] = members;
  run.log(150, gain("99D", melee));
  run.log(160, gain("99D", members[6]));
  run.log(200, chain(tank, melee));
  run.log(210, chain(melee, healer));
  run.log(220, chain(healer, ranged));
  expect(run.log(230, chain(ranged, tank)).alerts).toMatchObject([
    { messageKey: "darklitBaitPartner", values: { partner: "Bait Ranged" } },
  ]);
  expect(run.tick(2229).alerts).toEqual([]);
  expect(run.tick(2230).alerts).toMatchObject([
    { messageKey: "darklitStackYouSwap", values: { swapRole: "support" }, durationMs: 7000 },
  ]);
});

it("retains positive tower evidence with no roster and leaves a bait assignment unresolved", () => {
  const [tank, healer, melee, ranged] = members;
  const results = [enter(), enter(members[6])].map((run) => {
    run.log(100, combatInput.cast("9D36", frost));
    run.log(200, chain(tank, melee));
    run.log(210, chain(melee, healer));
    run.log(220, chain(healer, ranged));
    return run.log(230, chain(ranged, tank)).alerts;
  });
  expect(results).toEqual([
    expect.arrayContaining([expect.objectContaining({ messageKey: "darklitTower" })]),
    [],
  ]);
});

it("recovers Crystallize Time, combines blue and ice, and uses the northern purple hourglass", async () => {
  const run = enter();
  run.log(100, combatInput.action("9D6A", oracle));
  expect(run.upcoming()[0]).toMatchObject({ id: "p4/fight/crystallize-time-7763", remainingMs: 0 });
  run.log(200, gain("99E", members[0]));
  run.log(250, gain("CC0", members[0]));
  run.log(300, hourly("40000011", 85, 115));
  expect(run.log(350, purple("40000011")).alerts).toEqual([]);
  expect(run.log(360, purple("40000012")).alerts).toEqual([]);
  expect(run.log(370, hourly("40000012", 115, 85)).alerts).toMatchObject([
    { messageKey: "ctBlueStart", durationMs: 9000, values: { direction: "SW", movement: "stack" } },
  ]);
  const [alert] = run.tick(600).alerts;
  expect(alert).toMatchObject({ messageKey: "ctDebuff", values: { role: "blueIce" } });
  const en = await content.createI18n("en", futures.catalogs);
  expect(content.translate(en, "ctDebuff", { values: alert?.values ?? {} })).toMatchObject({
    text: "Blue Ice on YOU",
  });
  run.log(1500, combatInput.action("9D55", oracle));
  expect(run.tick(3500).alerts).toMatchObject([
    { messageKey: "ctCleanseSpot", durationMs: 8000, values: { direction: "SW" } },
  ]);
});

it.each([
  { partner: members[0], key: "ctRedIceStart", values: { direction: "E", followup: "north" } },
  { partner: members[3], key: "ctRedIceBoth", values: { stack: "SW" } },
])("uses role evidence for red ice with $partner.name", ({ partner, key, values }) => {
  const local = members[2];
  const run = enter(local);
  observeParty(run);
  run.log(100, combatInput.action("9D6A", oracle));
  run.log(200, gain("CBF", local));
  run.log(220, gain("99E", local));
  run.log(230, gain("99E", partner));
  run.log(240, gain("CBF", partner));
  expect(run.tick(600).alerts).toMatchObject([
    { messageKey: "ctDebuffPartner", values: { role: "redIce", partner: partner.name } },
  ]);
  run.log(700, hourly("40000012", 115, 85));
  expect(run.log(750, purple("40000012")).alerts).toMatchObject([{ messageKey: key, values }]);
});

it("reads two distinct Tidal Light origins and warns eight seconds before Return", () => {
  const run = enter();
  run.log(100, combatInput.action("9D6A", oracle));
  run.log(200, gain("1070", members[0], 15));
  const tidal = (x: number, y: number) =>
    combatInput.cast("9D3B", oracle).replace(":1.50:0:0:0:0", `:1.50:${x}:${y}:0:0`);
  run.log(300, tidal(100, 85));
  run.log(310, tidal(100, 85));
  run.log(320, tidal(115, 100));
  expect(run.tick(7199).alerts).toEqual([]);
  expect(run.tick(7200).alerts).toMatchObject([
    { messageKey: "ctRewindDirection", values: { direction: "NE" }, countdownMs: 8000 },
  ]);
  expect(run.log(15200, gain("994", members[0])).alerts).toMatchObject([
    { messageKey: "ctSpreadAvoidCrystal" },
  ]);
});

it("keeps generic cleanse guidance when the strategy is off and cancels pending advice on exit", () => {
  const run = enter(members[0], { "dt-ultimate-futures-rewritten.ct": "none" });
  run.log(100, combatInput.action("9D6A", oracle));
  run.log(200, gain("99D", members[0]));
  run.log(700, hourly("40000012", 115, 85));
  expect(run.log(750, purple("40000012")).alerts).toEqual([]);
  run.log(1000, combatInput.action("9D55", oracle));
  expect(run.tick(3000).alerts).toMatchObject([{ messageKey: "ctCleanse" }]);
  run.log(3500, gain("1070", members[0], 15));
  run.log(4000, combatInput.action("9D28", frost));
  expect(run.tick(10500).alerts).toEqual([]);
});

it("keeps the Rewind deadline when a single Tidal Light origin cannot establish the intersection", () => {
  const run = enter();
  run.log(100, combatInput.action("9D6A", oracle));
  run.log(200, gain("1070", members[0], 15));
  run.log(300, combatInput.cast("9D3B", oracle).replace(":1.50:0:0:0:0", ":1.50:100:85:0:0"));
  expect(run.tick(7200).alerts).toMatchObject([
    { messageKey: "ctRewind", dueMs: 7200, countdownMs: 8000 },
  ]);
});
