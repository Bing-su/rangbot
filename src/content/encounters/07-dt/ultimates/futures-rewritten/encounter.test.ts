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
const fatebreaker = { id: "40000001", name: "Fatebreaker" };
const shiva = { id: "40000002", name: "Usurper of Frost" };
const image = { id: "40000003", name: "Oracle's Reflection" };
const light = { id: "40000004", name: "Holy Light" };
const pandora = { id: "40000005", name: "Pandora" };
const local = { id: "10000001", name: "Player" };
const tank = { id: "10000002", name: "Tank" };

function enter(job = 24, strategy = "aacc") {
  const run = encounterDriver(futures, "fru", "en", {
    "dt-ultimate-futures-rewritten.sinboundRotate": strategy,
  });
  run.next(combatInput.zone(1, 0, "4D6"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: local.id,
    playerName: local.name,
    job,
  });
  return run;
}

const conceal = (actorId: string) => `273 111:${actorId}:003F:4:0:0:0`;
const placement = (actorId: string, heading: number) =>
  `271 10F:${actorId}:${heading}:00:00:100:100:0`;
const tether = (id: string, target: { id: string; name: string }) =>
  `Tether 23:${fatebreaker.id}:${fatebreaker.name}:${target.id}:${target.name}:0000:0000:${id}:00000000:0000:0000`;
const marker = (id: string, targetId: string, name: string) =>
  `TargetIcon 1B:${targetId}:${name}:0000:0000:${id}:0000:0000:0000`;
const icicle = (id: string, y: number) => `263 107:${id}:9D06:100:${y}:0:0`;

it("preserves the original display shorthand for an English composite timeline label", async () => {
  const en = await content.createI18n("en", futures.catalogs);
  expect(content.translateTimeline(en, "The Path of Darkness + The Path of Light")).toMatchObject({
    text: "(exa-lines)",
  });
});

it("uses observed HP-gate signals for phase clocks and keeps the Junction warning five seconds after Ice Veil", () => {
  const run = enter();
  run.log(100, "260 104:0:0:1:1");
  run.log(200, "260 104:1:1:1:1");
  expect(run.session.structured?.frame.phaseId).toBe("p1/fight");
  run.log(165000, "257 101:800375A9:00020001:17:F3:0000");
  expect(run.session.structured?.frame.phaseId).toBe("p2/fight");
  run.log(355000, combatInput.action("9D21", shiva));
  expect(run.session.structured?.frame.phaseId).toBe("intermission/fight");
  run.log(420000, "Death 19:40000006:Ice Veil:10000001:Player");
  expect(run.session.structured?.frame.phaseId).toBe("p3/fight");
  expect(run.tick(424999).alerts).toEqual([]);
  expect(run.tick(425000).alerts).toMatchObject([{ messageKey: "global.bigAoe", dueMs: 425000 }]);
  run.log(610000, combatInput.cast("9D36", shiva));
  expect(run.session.structured?.frame.phaseId).toBe("p4/fight");
});

it("recovers the intermission from the first crystal hit without Swelling Frost", () => {
  const run = enter();
  run.log(100, "260 104:0:0:1:1");
  run.log(200, "260 104:1:1:1:1");
  run.log(200200, "257 101:800375A9:00020001:17:F3:0000");
  expect(run.session.structured?.frame.phaseId).toBe("p2/fight");

  const crystal = { id: "40000006", name: "Crystal of Darkness" };
  const recovered = run.log(424600, combatInput.action("9D42", crystal));
  expect(recovered.structured?.frame.phaseId).toBe("intermission/fight");
  expect(run.upcoming().find(({ id }) => id.endsWith("/hiemal-storm-4254"))?.remainingMs).toBe(
    1000,
  );
  run.log(429800, combatInput.action("9D42", crystal));
  expect(run.upcoming().find(({ id }) => id.endsWith("/hiemal-storm-4318"))?.remainingMs).toBe(
    2200,
  );
});

it("ignores the reused cutscene signal early and enters Pandora through the cutscene", () => {
  const run = enter();
  run.log(1000, combatInput.cast("9D36", shiva));
  const directive = "273 111:40000001:0197:1E43:0:0:0";
  run.log(101000, directive);
  expect(run.session.structured?.frame.phaseId).toBe("p4/fight");
  run.log(143000, directive);
  expect(run.session.structured?.frame.phaseId).toBe("cutscene/fight");
  run.log(215000, combatInput.cast("9D72", pandora));
  expect(run.session.structured?.frame.phaseId).toBe("p5/fight");
  expect(run.upcoming()[0]).toMatchObject({
    id: "p5/fight/fulgent-blade-10408",
    remainingMs: 6000,
  });
});

it("uses the unique Pandora's Box checkpoint when earlier transition evidence was missed", () => {
  const run = enter();
  run.log(1000, combatInput.cast("9D72", pandora));
  expect(run.session.structured?.frame.phaseId).toBeUndefined();
  run.log(2000, combatInput.action("9D86", pandora));
  expect(run.session.structured?.frame.phaseId).toBe("p5/fight");
  expect(run.upcoming()[0]).toMatchObject({ id: "p5/fight/pandora-s-box-11417", remainingMs: 0 });
  expect(run.upcoming()[1]).toMatchObject({
    id: "p5/fight/fulgent-blade-11538",
    remainingMs: 12100,
  });
});

it("recovers a missed Fulgent Blade cast from its hit only after the cutscene", () => {
  const run = enter();
  run.log(1000, combatInput.cast("9D36", shiva));
  run.log(130000, combatInput.action("9D72", pandora));
  expect(run.session.structured?.frame.phaseId).toBe("p4/fight");
  run.log(150000, combatInput.action("9D28", shiva));
  expect(run.session.structured?.frame.phaseId).toBe("cutscene/fight");
  run.log(222000, combatInput.action("9D72", pandora));
  expect(run.upcoming()[0]).toMatchObject({ id: "p5/fight/fulgent-blade-10408", remainingMs: 0 });
});

it("resolves Conceal from three distinct placed axes and renders both content locales", async () => {
  const run = enter();
  run.log(100, placement("40000011", Math.PI));
  run.log(110, placement("40000012", Math.PI / 2));
  run.log(120, placement("40000013", (3 * Math.PI) / 4));
  run.log(200, combatInput.cast("9CDB", fatebreaker));
  run.log(300, conceal("40000011"));
  expect(run.log(320, conceal("40000011")).alerts).toEqual([]);
  expect(run.log(330, conceal("40000012")).alerts).toEqual([]);
  const [alert] = run.log(340, conceal("40000013")).alerts;
  expect(alert).toMatchObject({ messageKey: "concealSafe", dueMs: 340, durationMs: 8000 });
  const en = await content.createI18n("en", futures.catalogs);
  const ko = await content.createI18n("ko", futures.catalogs);
  const values = alert?.values ?? {};
  expect(content.translate(en, "concealSafe", { values })).toMatchObject({
    text: "SE / NW => Spread",
  });
  expect(content.translate(ko, "concealSafe", { values })).toMatchObject({
    text: "남동 / 북서 => 산개",
  });
});

it("counts distinct Fall of Faith tethers only after Burnished Glory", async () => {
  const run = enter();
  expect(run.log(100, tether("00F9", local)).alerts).toEqual([]);
  run.log(200, combatInput.cast("9CEA", fatebreaker));
  expect(run.log(300, tether("00F9", local)).alerts).toMatchObject([
    { messageKey: "faithOnYou", values: { number: 1 } },
  ]);
  expect(run.log(350, tether("00F9", local)).alerts).toEqual([]);
  run.log(400, tether("011F", tank));
  run.log(500, tether("00F9", tank));
  const [last] = run.log(600, tether("011F", { id: "10000004", name: "Fourth" })).alerts;
  expect(last).toMatchObject({ messageKey: "faithOrder", durationMs: 12200, dueMs: 600 });
  const ko = await content.createI18n("ko", futures.catalogs);
  expect(content.translate(ko, "faithOrder", { values: last?.values ?? {} })).toMatchObject({
    text: "불 => 번개 => 불 => 번개",
  });
});

it("checks the first Slap target's actual cleanse status before the second cast", async () => {
  const run = enter();
  run.log(100, combatInput.cast("9CFF", shiva, tank));
  expect(run.session.structured?.frame.phaseId).toBe("p2/fight");
  run.log(200, combatInput.gain("1042", shiva, tank));
  const [alert] = run.log(300, combatInput.cast("9D00", shiva, tank)).alerts;
  expect(alert).toMatchObject({ messageKey: "slapCleanse", severity: "alert" });
  run.log(
    400,
    `StatusRemove 1E:1042:Effect:0.00:${shiva.id}:${shiva.name}:${tank.id}:${tank.name}:00:50000:50000`,
  );
  expect(run.log(500, combatInput.cast("9D00", shiva, tank)).alerts).toMatchObject([
    { messageKey: "global.tankBusterOnPlayer", severity: "alert" },
  ]);
  const ko = await content.createI18n("ko", futures.catalogs);
  expect(content.translate(ko, "slapCleanse", { values: alert?.values ?? {} })).toMatchObject({
    text: '"Tank" 탱버 (에스나?)',
  });
});

it("retains one ordered opposite icicle pair and four distinct Frigid Stone targets", () => {
  const run = enter();
  run.log(100, combatInput.cast("9D05", shiva));
  run.log(200, combatInput.cast("9D0B", image));
  run.log(300, icicle("40000021", 115));
  run.log(310, icicle("40000021", 115));
  run.log(320, icicle("40000022", 85));
  run.log(400, marker("0159", local.id, local.name));
  run.log(410, marker("0159", local.id, local.name));
  run.log(420, marker("0159", "10000003", "Third"));
  run.log(430, marker("0159", "10000004", "Fourth"));
  expect(run.log(440, marker("0159", "10000005", "Fifth")).alerts).toMatchObject([
    {
      messageKey: "frigidStone",
      values: { kick: "getIn", side: "intercards", assignment: "dropPuddle" },
    },
  ]);
  expect(run.log(500, combatInput.action("9D07", image)).alerts).toMatchObject([
    { messageKey: "heavenlyStrike", durationMs: 3500, values: { first: "N", second: "S" } },
  ]);
});

it.each([
  { strategy: "aacc", warning: "global.counterclockwise" },
  { strategy: "addposonly", warning: "sinboundAddClockwise" },
])("uses the $strategy strategy one second after the local knockback", ({ strategy, warning }) => {
  const run = enter(24, strategy);
  const holy = combatInput.cast("9D10", image).replace(":1.50:0:0:0:0", ":1.50:115:100:0:0");
  run.log(100, holy);
  const knockback = combatInput.action("9D0F", image).split("|");
  knockback[6] = local.id;
  knockback[7] = local.name;
  knockback[30] = "100";
  knockback[31] = "85";
  run.log(200, knockback.join("|"));
  expect(run.tick(1199).alerts).toEqual([]);
  expect(run.tick(1200).alerts).toMatchObject([{ messageKey: warning, durationMs: 5000 }]);
});

it("distinguishes the two Banish contexts and reads Lightsteeped at the original deadlines", () => {
  const run = enter();
  run.log(100, combatInput.cast("9CF3", shiva));
  expect(run.log(200, combatInput.cast("9D1D", shiva)).alerts).toMatchObject([
    { messageKey: "global.spread", dueMs: 200, severity: "info" },
  ]);
  run.log(400, combatInput.cast("9D14", shiva));
  run.log(500, combatInput.gain("8D1", shiva, local, "02"));
  expect(run.log(700, combatInput.action("9D1B", light)).alerts).toMatchObject([
    { messageKey: "middleTowerSoak", dueMs: 700 },
  ]);
  expect(run.log(800, combatInput.cast("9D1C", shiva)).alerts).toEqual([]);
  expect(run.tick(1299).alerts).toEqual([]);
  expect(run.tick(1300).alerts).toMatchObject([
    { messageKey: "afterMiddleTower", dueMs: 1300, values: { movement: "stackWithPartner" } },
  ]);
});
