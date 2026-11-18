import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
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
const player = { id: "10000001", name: "Player" };
const partner = { id: "10000002", name: "Partner" };
const otherPlayers = Array.from({ length: 6 }, (_, i) => ({
  id: "1000000" + (i + 3),
  name: "Member" + (i + 3),
}));
const setting = (name: string) => "dt-ultimate-futures-rewritten." + name;

function enter(options: Record<string, string> = {}, job = 34) {
  const run = encounterDriver(futures, "fru-oracle", "en", options);
  run.next(combatInput.zone(1, 0, "4D6"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

const hourglass = (id: string, x: number, y: number) =>
  `AddCombatant 03:${id}:Hourglass:00:64:0000:00::0:17832:1:1:0:0:0:0:${x}:${y}:0:0`;
const yellow = (id: string) =>
  `Tether 23:${id}:Hourglass:${oracle.id}:${oracle.name}:0000:0000:0086:00000000:0000:0000`;
const apocActor = (id: string, x: number, y: number, heading: number) =>
  `261 105:Add:${id}:BNpcID:1EB0FF:PosX:${x}:PosY:${y}:Heading:${heading}`;

const gain = (effect: string, target: { id: string; name: string }, seconds: number) =>
  combatInput.gain(effect, oracle, target, "00", seconds);

function targetedAction(id: string, x: number) {
  const fields = combatInput.action(id, oracle).split("|");
  fields[6] = player.id;
  fields[7] = player.name;
  fields[30] = String(x);
  fields[31] = "100";
  return fields.join("|");
}

it("recovers Hell's Judgment if the crystal transition was missed", () => {
  const run = enter();
  run.log(100, combatInput.action("9D49", oracle));
  expect(run.session.structured?.frame.phaseId).toBe("p3/fight");
  expect(run.upcoming()[0]).toMatchObject({
    id: "p3/fight/hell-s-judgment-5183",
    remainingMs: 0,
  });
  run.log(200, combatInput.cast("9D4A", oracle));
  expect(run.tick(4199).alerts).toEqual([]);
  expect(run.tick(4200).alerts).toMatchObject([{ messageKey: "global.bigAoe", dueMs: 4200 }]);
});

it("keeps all six Relativity offsets and takes a unique Y from out-of-order evidence", async () => {
  const run = enter();
  run.log(100, combatInput.action("9D49", oracle));
  run.log(450, gain("997", player, 11));
  run.log(500, gain("9A0", player, 42));
  run.log(525, gain("9A0", player, 42));
  run.log(900, yellow("40000011"));
  run.log(920, hourglass("40000011", 85, 85));
  run.log(930, yellow("40000011"));
  run.log(950, hourglass("40000012", 115, 85));
  run.log(975, yellow("40000012"));
  run.log(1000, hourglass("40000013", 100, 115));
  run.log(1050, yellow("40000013"));
  expect(run.tick(4499).alerts).toEqual([]);
  const first = run.tick(4500).alerts[0];
  expect(first).toMatchObject({
    messageKey: "relativityAssignedPair",
    values: { first: "SE", second: "SW", action: "fire" },
    durationMs: 7000,
  });
  const [rewind, secondStack, bait, thirdStack, avoid] = [11500, 16500, 21500, 26500, 31500].map(
    (at) => run.tick(at).alerts[0],
  );
  expect([rewind, secondStack, bait, thirdStack, avoid]).toMatchObject([
    {
      messageKey: "relativityQualifiedPair",
      dueMs: 11500,
      values: { action: "rewind", qualifier: "outside" },
    },
    { messageKey: "relativityMiddle", dueMs: 16500, values: { action: "stack" } },
    { messageKey: "relativityAssignedPair", dueMs: 21500, values: { action: "bait" } },
    { messageKey: "relativityMiddle", dueMs: 26500, values: { action: "stack" } },
    { messageKey: "relativityMiddle", dueMs: 31500, values: { action: "avoid" } },
  ]);
  const ko = await content.createI18n("ko", futures.catalogs);
  expect(
    content.translate(ko, "relativityAssignedPair", { values: first?.values ?? {} }),
  ).toMatchObject({
    text: "불 - 산개 (남동 또는 남서)",
  });
});

it("names a role-matched Relativity partner after eight distinct applications", () => {
  const run = enter();
  run.log(100, combatInput.action("9D49", oracle));
  run.log(200, "AddCombatant 03:10000002:Partner:22:64:0000:00::0:0:1:1:0:0:0:0:100:100:0:0");
  run.log(300, gain("997", player, 11));
  run.log(310, gain("997", player, 11));
  run.log(320, gain("997", partner, 11));
  const frames = otherPlayers.map((other, index) => run.log(330 + index, gain("997", other, 21)));
  expect(frames.slice(0, -1).flatMap(({ alerts }) => alerts)).toEqual([]);
  expect(frames.at(-1)?.alerts).toMatchObject([
    { messageKey: "relativityDebuffPartner", values: { other: "Partner" } },
  ]);
});

it("keeps the non-directional strategy and cancels unneeded Return advice on mechanic exit", () => {
  const run = enter({ [setting("ultimateRel")]: "none" });
  run.log(100, combatInput.action("9D49", oracle));
  run.log(400, gain("997", player, 11));
  run.log(500, gain("9A0", player, 42));
  expect(run.tick(4500).alerts).toMatchObject([
    { messageKey: "relativityActionOnly", values: { action: "fire" } },
  ]);
  run.log(5500, gain("994", player, 10));
  expect(run.tick(11499).alerts).toEqual([]);
  expect(run.tick(11500).alerts).toMatchObject([
    { messageKey: "relativityActionOnly", dueMs: 11500 },
    { messageKey: "lookAway", dueMs: 11500, countdownMs: 4000 },
  ]);
  run.log(12000, combatInput.cast("9D4D", oracle));
  expect(run.tick(16500).alerts).toEqual([]);
  run.log(17000, combatInput.action("9D49", oracle));
  run.log(18000, gain("9A0", player, 42));
  expect(run.tick(22000).alerts).toEqual([]);
});

it.each([
  { apoc: "dpsNE-CW", key: "apocSafeSide", values: { safe: "SE", toward: "E" } },
  {
    apoc: "none",
    key: "apocSafeBoth",
    values: { first: "SE", second: "NW", towardFirst: "E", towardSecond: "W" },
  },
])("shows the Apocalypse preview and paired lean direction for $apoc", ({ apoc, key, values }) => {
  const run = enter({ [setting("apoc")]: apoc });
  run.log(100, combatInput.cast("9D4D", oracle));
  run.log(200, apocActor("40000021", 100, 100, Math.PI));
  run.log(210, apocActor("40000022", 110, 100, Math.PI / 4));
  expect(run.tick(1099).alerts).toEqual([]);
  const preview = run.tick(1100).alerts[0];
  expect(preview).toMatchObject({
    messageKey: "apocPreview",
    durationMs: 8200,
    values: { first: "SE", second: "NW" },
  });
  expect(preview?.speechKey).toBeUndefined();
  expect(run.tick(9399).alerts).toEqual([]);
  expect(run.tick(9400).alerts).toMatchObject([{ messageKey: key, durationMs: 11000, values }]);
});

it("uses a fresh local position to detect swapping sides at only the first Water stack", () => {
  const run = enter({}, 19);
  run.log(100, combatInput.cast("9D4D", oracle));
  const request = run.request(run.log(200, gain("99D", player, 10)));
  run.reply(250, request, {
    kind: "positions",
    positions: [{ actorId: player.id, sampledAtMs: 225, x: 110, y: 100 }],
  });
  expect(run.tick(6200).alerts).toMatchObject([
    { messageKey: "apocStackThenSpread", durationMs: 3500 },
  ]);
  expect(run.tick(10000).alerts).toMatchObject([{ messageKey: "global.spread", durationMs: 2000 }]);
  run.log(10200, targetedAction("9D4F", 90));
  run.log(15000, targetedAction("9D4F", 110));
  run.log(16000, combatInput.action("9D52", oracle));
  expect(run.tick(17000).alerts).toMatchObject([{ messageKey: "apocStacksSwapped" }]);
  expect(run.log(18000, combatInput.action("9CF5", oracle)).alerts).toMatchObject([
    { messageKey: "apocKnockbackSwapped", durationMs: 7000 },
  ]);
});

it.each([
  { roster: true, expected: ["apocWater"] },
  { roster: false, expected: [] },
])("uses a complete membership list to infer No Debuff ($roster)", ({ roster, expected }) => {
  const run = enter();
  if (roster) {
    run.log(
      20,
      `PartyList 0B:8:${[player, partner, ...otherPlayers].map(({ id }) => id).join(":")}`,
    );
  }
  run.log(100, combatInput.cast("9D4D", oracle));
  for (const [i, other] of otherPlayers.entries()) {
    run.log(200 + i, gain("99D", other, i < 2 ? 10 : 29));
  }
  expect(run.alerts.map(({ messageKey }) => messageKey)).toEqual(expected);
});

it("cancels an Apocalypse query and queued position warnings when Materialization arrives", () => {
  const run = enter();
  run.log(100, combatInput.cast("9D4D", oracle));
  const request = run.request(run.log(200, gain("99D", player, 10)));
  run.log(275, apocActor("40000021", 100, 100, Math.PI));
  run.log(280, apocActor("40000022", 110, 100, Math.PI / 4));
  run.log(300, combatInput.cast("9D36", frost));
  expect(
    run.reply(400, request, {
      kind: "positions",
      positions: [{ actorId: player.id, sampledAtMs: 350, x: 110, y: 100 }],
    }).alerts,
  ).toEqual([]);
  expect(run.tick(15000).alerts).toEqual([]);
});
