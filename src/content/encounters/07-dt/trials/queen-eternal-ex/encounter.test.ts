import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-trial-queen-eternal-ex");
if (registration === undefined) {
  throw new Error("Missing Sphene's Burden");
}
const entry = registration;
const boss = { id: "40000001", name: "Queen Eternal" };
const player = { id: "10000001", name: "Player" };
const partner = { id: "10000002", name: "Partner" };
const lasers = [
  { id: "40000010", name: "Laser", x: 100, y: 90 },
  { id: "40000011", name: "Laser", x: 110, y: 100 },
  { id: "40000012", name: "Laser", x: 100, y: 110 },
  { id: "40000013", name: "Laser", x: 90, y: 100 },
] as const;
const icePillar = { id: "40000020", name: "Ice Pillar" };
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

function driver(language = "en") {
  const run = encounterDriver(entry, "queen-eternal-ex", language);
  run.next(combatInput.zone(1, 0, "4DB"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: jobIds.PLD,
  });
  return run;
}

function tether(id: string, source: typeof player, target: typeof player) {
  return `Tether 23:${source.id}:${source.name}:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
}

function position(id: string, x: number, y: number) {
  return `271 10F:${id}:0:00:00:${x}:${y}:0`;
}

function laserReply(at: number) {
  return {
    kind: "positions" as const,
    positions: lasers.map(({ id, x, y }) => ({
      actorId: id,
      bnpcId: 18043,
      x,
      y,
      sampledAtMs: at,
    })),
  };
}

function laserTethers(run: ReturnType<typeof driver>) {
  const sources = [
    player,
    partner,
    ...Array.from({ length: 6 }, (_, index) => ({
      id: "1000001" + index,
      name: "Member " + (index + 3),
    })),
  ];
  for (const [index, source] of sources.entries()) {
    const laser = lasers[Math.floor(index / 2)];
    if (laser === undefined) {
      throw new Error("Missing laser assignment fixture");
    }
    const id = index % 2 === 0 ? "010E" : "010F";
    run.log(300 + index * 10, tether(id, source, laser));
  }
  return run.session;
}

it("transfers the timeline to P2 on its unique action and stops forecasting P1 enrage", () => {
  const run = driver();
  run.log(100, "260 104:0:0:1:0");
  expect(run.log(200, "260 104:0:1:0:1").structured?.frame.phaseId).toBe("queen/elemental");
  expect(run.log(472000, combatInput.action("A04B", boss)).structured?.frame.phaseId).toBe(
    "queen/preservation",
  );
  expect(run.upcoming().find(({ id }) => id.endsWith("/targetable-10248"))?.remainingMs).toBe(
    24800,
  );
  expect(run.upcoming().some(({ id }) => id.includes("enrage-4871"))).toBe(false);
});

it.each([
  ["A01A", "queen/elemental", "/laws-of-earth-1682", 9100],
  ["A04D", "queen/preservation", "/targetable-10248", 15000],
])("recovers from %s without replaying crossed events", (id, phase, suffix, remainingMs) => {
  const run = driver("ko");
  const hit = combatInput.action(id, { ...boss, name: "이터널 퀸" }).replace(/^21\|/, "22|");
  expect(run.log(1000, hit).structured?.frame.phaseId).toBe(phase);
  expect(run.upcoming().find(({ id: eventId }) => eventId.endsWith(suffix))?.remainingMs).toBe(
    remainingMs,
  );
});

it.each([
  { replyAt: 200, dueMs: 370 },
  { replyAt: 500, dueMs: 500 },
])(
  "resolves the laser partner when both tethers and discovery are available at $dueMs",
  async ({ replyAt, dueMs }) => {
    const run = driver();
    run.log(100, combatInput.cast("A013", boss));
    const request = run.request();
    expect(request).toMatchObject({ bnpcId: 18043, timeoutMs: 1200 });
    const replyBeforeTethers = replyAt < 300;
    const early = replyBeforeTethers ? run.reply(replyAt, request, laserReply(replyAt)) : undefined;
    expect(early?.alerts ?? []).toEqual([]);
    const linked = laserTethers(run);
    expect(linked.alerts).toHaveLength(replyBeforeTethers ? 1 : 0);
    if (!replyBeforeTethers) {
      run.reply(replyAt, request, laserReply(replyAt));
    }
    const alert = run.session.alerts[0];
    expect(alert).toMatchObject({
      messageKey: "laserAssignment",
      dueMs,
      severity: "info",
      values: { laser: "north", side: "west", partner: "Partner" },
    });
    const [english, korean] = await Promise.all([
      content.createI18n("en", entry.catalogs),
      content.createI18n("ko", entry.catalogs),
    ]);
    const options = { values: alert?.values };
    expect(content.translate(english, "laserAssignment", options)).toMatchObject({
      text: "N laser, W side, w/ Partner",
    });
    expect(content.translate(korean, "laserAssignment", options)).toMatchObject({
      text: "북 레이저, 서쪽, 파트너: Partner",
    });
  },
);

it("uses log positions for all four lasers while discovery is pending and avoids a second call", () => {
  const run = driver();
  run.log(100, combatInput.cast("A013", boss));
  for (const [index, { id, x, y }] of lasers.entries()) {
    run.log(200 + index, position(id, x, y));
  }
  run.log(250, tether("010E", player, lasers[0]));
  run.log(260, tether("010E", player, lasers[0]));
  expect(laserTethers(run).alerts).toMatchObject([
    { messageKey: "laserAssignment", dueMs: 370, values: { partner: "Partner" } },
  ]);
  expect(run.reply(500, run.request(), laserReply(500)).alerts).toEqual([]);
});

it("leaves the laser direction unresolved when discovery is unavailable", () => {
  const run = driver();
  run.log(100, combatInput.cast("A013", boss));
  expect(laserTethers(run).alerts).toEqual([]);
  expect(run.reply(500, run.request(), { kind: "unavailable" }).alerts).toMatchObject([
    { messageKey: "laserUnknown", dueMs: 500 },
  ]);
});

it("discards the previous scan when a new Coronation begins", () => {
  const run = driver();
  const cast = combatInput.cast("A013", boss);
  const previous = run.request(run.log(100, cast));
  const current = run.request(run.log(200, cast));
  expect(run.reply(250, previous, laserReply(250)).alerts).toEqual([]);
  expect(laserTethers(run).alerts).toEqual([]);
  expect(run.reply(500, current, laserReply(500)).alerts).toMatchObject([
    { messageKey: "laserAssignment", dueMs: 500 },
  ]);
});

it("uses a recent ice pillar position without querying and ignores other players' tethers", () => {
  const run = driver();
  run.log(100, position(icePillar.id, 95, 100));
  expect(run.log(200, tether("0039", icePillar, partner)).alerts).toEqual([]);
  const outcome = run.log(300, tether("0039", icePillar, player));
  expect(outcome.positionRequests).toEqual([]);
  expect(outcome.alerts).toMatchObject([{ messageKey: "iceTetherEast", dueMs: 300 }]);
});

it("queries the tethered ice pillar and calls the opposite side on reply", () => {
  const run = driver();
  run.log(100, tether("0039", icePillar, player));
  const request = run.request();
  expect(request).toMatchObject({ actorIds: [icePillar.id], timeoutMs: 750 });
  const result = run.reply(300, request, {
    kind: "positions",
    positions: [{ actorId: icePillar.id, x: 105, y: 100, sampledAtMs: 280 }],
  });
  expect(result.alerts).toMatchObject([{ messageKey: "iceTetherWest", dueMs: 300 }]);
});

it("falls back after an ice pillar query times out and cancels a pending query on wipe", () => {
  const run = driver();
  run.log(100, tether("0039", icePillar, player));
  expect(run.tick(849).alerts).toEqual([]);
  expect(run.tick(850).alerts).toMatchObject([{ messageKey: "iceTetherUnknown", dueMs: 850 }]);
  run.log(1000, tether("0039", icePillar, player));
  run.log(1100, wipe);
  expect(run.tick(1800).alerts).toEqual([]);
});

it("keeps the wind advice at 500 ms and uses a debuff received during that delay", async () => {
  const run = driver();
  run.log(100, combatInput.cast("A019", boss));
  expect(run.log(200, combatInput.cast("A01E", boss)).alerts).toEqual([]);
  run.log(400, combatInput.gain("105E", boss, player));
  expect(run.tick(699).alerts).toEqual([]);
  const alert = run.tick(700).alerts[0];
  expect(alert).toMatchObject({
    messageKey: "windForce",
    dueMs: 700,
    durationMs: 13300,
    values: { sequence: "rightLeft", knockback: "right" },
  });
  const i18n = await content.createI18n("ko", entry.catalogs);
  expect(content.translate(i18n, "windForce", { values: alert?.values })).toMatchObject({
    text: "선 끊기 => 오른쪽 => 왼쪽 => 오른쪽 넉백",
  });
});

it.each([
  {
    target: player,
    key: "flareThenDorito",
    en: "Flare Marker Spread => Dorito Stack",
    ko: "플레어 징 산개 => 징끼리 모이기",
  },
  {
    target: partner,
    key: "stackThenDorito",
    en: "Stack => Dorito Stack",
    ko: "쉐어 => 징끼리 모이기",
  },
])("keeps $key one second after the Authority assignment", async ({ target, key, en, ko }) => {
  const run = driver();
  run.log(100, combatInput.cast("A041", boss));
  run.log(200, combatInput.gain("105A", boss, target));
  expect(run.tick(1199).alerts).toEqual([]);
  expect(run.tick(1200).alerts).toMatchObject([{ messageKey: key, dueMs: 1200 }]);
  const locale = await content.createI18n("en", entry.catalogs);
  expect(content.translate(locale, key, { language: "en" }).text).toBe(en);
  expect(content.translate(locale, key, { language: "ko" }).text).toBe(ko);
});

it("preserves the two Radical Shift platform candidates and correctly selects the rotation", () => {
  const run = driver();
  run.log(100, "257 101:00000000:00020001:09:00:0000");
  run.log(200, "257 101:00000000:00200010:0B:00:0000");
  expect(run.log(300, "257 101:00000000:08000400:0C:00:0000").alerts).toMatchObject([
    { messageKey: "platformThenSpread", dueMs: 300, values: { platform: "wind" } },
  ]);
  expect(run.log(400, "257 101:00000000:01000080:0C:00:0000").alerts).toMatchObject([
    { messageKey: "platformThenSpread", dueMs: 400, values: { platform: "ice" } },
  ]);
});
