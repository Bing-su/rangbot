import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-ultimate-dancing-mad");
if (registration === undefined) {
  throw new Error("Missing Dancing Mad");
}
const dancingMad = registration;
const kefka = { id: "40000001", name: "Kefka" };
const image = { id: "40000002", name: "Graven Image" };
const chaos = { id: "40000003", name: "Chaos" };
const exdeath = { id: "40000004", name: "Exdeath" };
const neoExdeath = { id: "40000005", name: "Neo Exdeath" };
const player = { id: "10000001", name: "Player" };
const director = (data0: string) => `Director 21:80000000:80000027:${data0}:00:00:00`;
const mark = (id: string, target = player) =>
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
const tether = `Tether 23:${image.id}:${image.name}:${player.id}:${player.name}:0000:0000:002D:00000000:0000:0000`;
const truthTell = (boss: typeof player, count: string) =>
  combatInput.gain("808", kefka, boss, count, 9999);

function enter(options: Record<string, string> = {}, job = 19) {
  const run = encounterDriver(dancingMad, "dmu", "en", options);
  run.next(combatInput.zone(1, 0, "553"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

it.each([
  { code: "05", offset: 0 },
  { code: "0D", offset: 200 },
  { code: "06", offset: 9400 },
  { code: "0E", offset: 9500 },
])("recovers the phase-two dialogue routes from $code", ({ code, offset }) => {
  const run = enter();
  run.log(1000, director(code));
  expect(run.session.structured?.frame.phaseId).toBe("p2/fight");
  expect(run.upcoming().find(({ id }) => id.includes("ultimate-embrace-3201"))).toMatchObject({
    remainingMs: 22700 - offset,
  });
});

it("takes the distinct phase-two enrage cast instead of the nominal success jump", () => {
  const run = enter();
  run.log(1000, director("05"));
  run.log(183700, combatInput.cast("BAE1", kefka));
  expect(run.session.structured?.frame.phaseId).toBe("p2/enrage");
  expect(run.upcoming()[0]).toMatchObject({
    id: "p2/enrage/light-of-judgment-enrage-110050",
    remainingMs: 5000,
  });
  run.tick(192000);
  expect(run.session.structured?.frame.phaseId).toBe("p2/enrage");
});

it.each([
  { route: "early cast", id: "C3F7", kind: "cast", at: 160000, remainingMs: 3000 },
  { route: "hit at the nominal boundary", id: "C3F7", kind: "action", at: 189800, remainingMs: 0 },
])("selects Aero III Assault from the $route", ({ id, kind, at, remainingMs }) => {
  const run = enter();
  run.log(1000, director("05"));
  run.log(at, kind === "cast" ? combatInput.cast(id, kefka) : combatInput.action(id, kefka));
  expect(run.session.structured?.frame.phaseId).toBe("p3/interlude");
  expect(run.upcoming()[0]).toMatchObject({
    id: "p3/interlude/aero-iii-assault-6000",
    remainingMs,
  });
});

it("keeps the source's timed phase-two jump if neither decisive cast is observed", () => {
  const run = enter();
  run.log(1000, director("05"));
  run.tick(185000);
  expect(run.upcoming()).toEqual(
    expect.arrayContaining([
      expect.objectContaining({ id: "p2/fight/aero-iii-assault-4862", remainingMs: 4800 }),
      expect.objectContaining({ id: "p3/interlude/aero-iii-assault-6000", remainingMs: 7800 }),
    ]),
  );
  run.tick(189799);
  expect(run.session.structured?.frame.phaseId).toBe("p2/fight");
  run.tick(189800);
  expect(run.session.structured?.frame.phaseId).toBe("p3/interlude");
  expect(run.upcoming()[0]).toMatchObject({ remainingMs: 3000 });
});

it.each([
  { spell: "C61F", boss: "Chaos", step: "chaos-enrage", clock: 10000, castAt: 150000, size: 1 },
  { spell: "C61E", boss: "Exdeath", step: "exdeath-enrage", clock: 10000, castAt: 150000, size: 1 },
  { spell: "C259", boss: "Chaos", step: "both-enrage", clock: 5000, castAt: 309600, size: 2 },
])(
  "selects $step and admits the observed phase-four transition",
  ({ spell, boss, step, clock, castAt, size }) => {
    const run = enter();
    run.log(1000, director("14"));
    run.log(castAt, combatInput.cast(spell, { id: "40000003", name: boss }));
    expect(run.session.structured?.frame.phaseId).toBe("p3/" + step);
    expect(run.upcoming().map(({ remainingMs }) => remainingMs)).toEqual(
      Array.from({ length: size }, () => clock),
    );
    run.log(castAt + 3000, director("2E"));
    expect(run.session.structured?.frame.phaseId).toBe("p4/fight");
  },
);

it("corrects the phase-three clock with the black-hole spawn tether", () => {
  const run = enter();
  run.log(1000, director("14"));
  const remaining = () =>
    run.upcoming().find(({ id }) => id === "p3/fight/1-tether-7913")?.remainingMs;
  run.log(157000, "272 110:400000AB:400000CD:0055:01");
  expect(remaining()).toBe(2100);
  run.log(158000, "272 110:400000AB:400000CD:0054:01");
  expect(remaining()).toBe(0);
});

it.each([
  {
    ability: "BD66",
    castTime: "5.00",
    messageKey: "whiteHoleHeal",
    durationMs: 3000,
    event: "white-hole-8844",
  },
  {
    ability: "BB11",
    castTime: "4.00",
    messageKey: "knockDownKeepMoving",
    durationMs: 4000,
    event: "blizzard-iii-9270",
  },
])(
  "recovers from the Exdeath cast $ability without an earlier phase anchor",
  ({ ability, castTime, messageKey, durationMs, event }) => {
    const run = enter();
    const cast = combatInput.cast(ability, exdeath).replace(":1.50:", `:${castTime}:`);
    const frame = run.log(2000, cast);
    expect(frame.alerts).toMatchObject([{ dueMs: 2000, messageKey, durationMs }]);
    expect(frame.structured?.frame.phaseId).toBe("p3/fight");
    expect(run.upcoming()).toContainEqual(
      expect.objectContaining({ id: `p3/fight/${event}`, remainingMs: Number(castTime) * 1000 }),
    );
  },
);

it("keeps early centre moves in phase four and enters phase five from the correct centre move", () => {
  const run = enter();
  run.log(1000, director("2E"));
  run.log(16400, combatInput.action("C3FD", kefka));
  expect(run.session.structured?.frame.phaseId).toBe("p4/fight");
  run.log(18200, truthTell(neoExdeath, "462"));
  run.log(23300, truthTell(chaos, "45F"));
  run.log(27200, combatInput.gain("15A8", neoExdeath, player, "00", 76));
  run.log(32200, combatInput.gain("15AB", chaos, player, "00", 56));
  expect(run.log(91000, combatInput.cast("C24A", kefka)).alerts).toMatchObject([
    { messageKey: "crossUpsurgePlan", values: { action: "spread" }, durationMs: 7000 },
  ]);
  run.log(128600, combatInput.action("C3FD", kefka));
  expect(run.session.structured?.frame.phaseId).toBe("p5/fight");
  expect(run.upcoming()[0]).toMatchObject({
    id: "p5/fight/ultima-upsurge-13620",
    remainingMs: 6400,
  });
  expect(run.log(130040, combatInput.cast("C24A", kefka)).alerts).toMatchObject([
    { dueMs: 130040, messageKey: "global.bigAoe", durationMs: 3000 },
  ]);
});

it("corrects the Fell Forces clock from a DPS hit alone", () => {
  const run = enter();
  const fellForces = () => run.upcoming().find(({ id }) => id === "p5/fight/fell-forces-2-14094");
  run.log(1000, director("22"));
  run.tick(39999);
  expect(fellForces()?.remainingMs).toBe(4301);
  run.log(40000, combatInput.action("C655", kefka));
  expect(fellForces()?.remainingMs).toBe(3200);
});

it("uses the shared Kefka enrage clock from both phases", () => {
  const outcomes = [
    { code: "00", at: 198000 },
    { code: "2E", at: 126500 },
  ].map(({ code, at }) => {
    const run = enter();
    run.log(1000, director(code));
    run.log(at, combatInput.cast("BABB", kefka));
    return { phase: run.session.structured?.frame.phaseId, first: run.upcoming()[0] };
  });
  expect(outcomes).toMatchObject([
    { phase: "enrage/kefka", first: { remainingMs: 5000 } },
    { phase: "enrage/kefka", first: { remainingMs: 5000 } },
  ]);
});

it("retains the original 100 ms delay and uses a statue placement received after the tether", () => {
  const run = enter();
  run.log(100, combatInput.cast("BCF2", kefka));
  run.log(200, tether);
  run.log(250, `271 10F:${image.id}:0:00:00:100:56:18.5`);
  expect(run.tick(299).alerts).toEqual([]);
  expect(run.tick(300).alerts).toMatchObject([
    { messageKey: "global.knockback", dueMs: 300, severity: "info", durationMs: 7000 },
  ]);
});

it("inverts the fire mark for a feint and stops reusing used Mystery Magic tells", async () => {
  const run = enter();
  run.log(100, mark("02A1"));
  run.log(110, mark("02A4"));
  run.log(120, mark("007F"));
  const [alert] = run.log(200, combatInput.cast("BA94", kefka)).alerts;
  expect(alert).toMatchObject({
    messageKey: "magicIceFire",
    values: { fire: "stack", ice: "avoid" },
  });
  const ko = await content.createI18n("ko", dancingMad.catalogs);
  expect(content.translate(ko, "magicIceFire", { values: alert?.values ?? {} })).toMatchObject({
    text: "쉐어 + 예고 피하기",
  });
  run.tick(400);
  expect(run.log(500, combatInput.cast("BA94", kefka)).alerts).toEqual([]);
});

it("removes a lost Double-trouble Trap before the original 3.9-second warning", () => {
  const run = enter();
  run.log(100, combatInput.gain("13D6", kefka, player, "00", 5));
  const other = { id: "10000002", name: "Other" };
  run.log(110, combatInput.gain("13D6", kefka, other, "00", 5));
  run.log(
    200,
    `StatusRemove 1E:13D6:Effect:0.00:${kefka.id}:${kefka.name}:${other.id}:${other.name}:00:50000:50000`,
  );
  expect(run.tick(1199).alerts).toEqual([]);
  expect(run.tick(1200).alerts).toMatchObject([
    { messageKey: "trapSelf", durationMs: 3900, severity: "alert", dueMs: 1200 },
  ]);
});

it("counts unique Wave Cannon targets at the original deadline", () => {
  const run = enter();
  const raw = combatInput.action("BAA8", image).split("|");
  const hit = (id: string) => {
    const fields = [...raw];
    fields[6] = id;
    fields[7] = "Cannon Target";
    return fields.join("|");
  };
  run.log(200, hit("10000002"));
  run.log(210, hit("10000002"));
  run.log(220, hit("10000003"));
  run.log(230, hit("10000004"));
  run.log(240, hit("10000005"));
  expect(run.tick(299).alerts).toEqual([]);
  expect(run.tick(300).alerts).toMatchObject([{ messageKey: "global.getTowers", dueMs: 300 }]);
});

it("keeps a general tower call when Wave Cannon targets are missing", () => {
  const run = enter();
  run.log(200, combatInput.action("BAA8", image));
  expect(run.tick(300).alerts).toMatchObject([{ messageKey: "waveCannonCheckTowers" }]);
});

it.each([
  {
    strategy: "none",
    key: "portentPair",
    en: "Down => Right Portent",
    ko: "아래 => 오른쪽 화살표",
  },
  { strategy: "clockwise", key: "portentPlan", en: "NE => Move W", ko: "북동 => 서 방향으로 이동" },
  {
    strategy: "filipino",
    key: "portentPlanInside",
    en: "SE Inside => Move S",
    ko: "남동 안쪽 => 남 방향으로 이동",
  },
])(
  "orders the two Tele-Portent effects with the $strategy strategy",
  async ({ strategy, key, en, ko }) => {
    const run = enter({ "dt-ultimate-dancing-mad.teleportent": strategy });
    expect(run.log(100, combatInput.gain("130E", kefka, player, "00", 10)).alerts).toEqual([]);
    const [alert] = run.log(110, combatInput.gain("13D8", kefka, player, "00", 7)).alerts;
    expect(alert).toMatchObject({ messageKey: key, durationMs: 7000, dueMs: 110 });
    await Promise.all(
      (
        [
          ["en", en],
          ["ko", ko],
        ] as const
      ).map(async ([language, expected]) => {
        const i18n = await content.createI18n(language, dancingMad.catalogs);
        expect(content.translate(i18n, key, { values: alert?.values ?? {} })).toMatchObject({
          text: expected,
        });
      }),
    );
    expect(run.log(120, combatInput.gain("13D8", kefka, player, "00", 7)).alerts).toEqual([]);
    const remove = (id: string) =>
      `StatusRemove 1E:${id}:Effect:0.00:${kefka.id}:${kefka.name}:${player.id}:${player.name}:00:50000:50000`;
    expect(run.log(7110, remove("13D8")).alerts).toMatchObject([
      { messageKey: "portentMoveAway", durationMs: 3000, dueMs: 7110 },
    ]);
    expect(run.log(10100, remove("130E")).alerts).toEqual([]);
  },
);

it("recovers the ice-only tether plan when the Graven Image cast was missed", async () => {
  const run = enter();
  run.log(100, mark("02A3"));
  run.log(200, tether);
  run.log(250, `271 10F:${image.id}:0:00:00:126:41.5:7`);
  const [alert] = run.log(400, combatInput.cast("BA95", kefka)).alerts;
  expect(alert).toMatchObject({
    messageKey: "magicIcePuddlesMove",
    values: { ice: "inCone", movement: "spread" },
  });
  const ko = await content.createI18n("ko", dancingMad.catalogs);
  expect(
    content.translate(ko, "magicIcePuddlesMove", { values: alert?.values ?? {} }),
  ).toMatchObject({
    text: "부채꼴 안으로 + 장판 유도 => 산개",
  });
  expect(run.tick(2199).alerts).toEqual([]);
  expect(run.tick(2200).alerts).toMatchObject([
    { messageKey: "imagePuddleSpread", severity: "info", durationMs: 6000, dueMs: 2200 },
  ]);
});

it("keeps both third-image tether warnings at their source deadlines", () => {
  const run = enter();
  for (const time of [100, 200, 300]) {
    run.log(time, combatInput.cast("BCF2", kefka));
  }
  run.log(400, tether);
  run.log(450, `271 10F:${image.id}:0:00:00:107:0:0`);
  expect(run.tick(499).alerts).toEqual([]);
  expect(run.tick(500).alerts).toMatchObject([
    { messageKey: "imageSleepTether", severity: "info", durationMs: 5500, dueMs: 500 },
  ]);
  expect(run.tick(5999).alerts).toEqual([]);
  expect(run.tick(6000).alerts).toMatchObject([
    { messageKey: "imageSleepTether", severity: "alert", durationMs: 4000, dueMs: 6000 },
  ]);
});

const towerAnimation = (id: string) => `273 111:${id}:019D:40:80:0:0`;

it("only infers tower order in the early Wave Cannon window", () => {
  const run = enter();
  expect(run.log(100, towerAnimation("40000009")).alerts).toEqual([]);
  run.log(35100, combatInput.action("BAA9", image));
  expect(run.log(37500, towerAnimation("40000010")).alerts).toMatchObject([
    { messageKey: "waveCannonSpread" },
  ]);
  expect(run.log(95100, towerAnimation("4000000E")).alerts).toMatchObject([
    { messageKey: "imageTowerEast" },
  ]);
  expect(run.log(110000, towerAnimation("4000000B")).alerts).toMatchObject([
    { messageKey: "imageTowerWest" },
  ]);
});

it("recognizes a blue tower without Pulse Wave and warns only once", () => {
  const run = enter();
  run.log(37500, "261 105:Add:40000008:BNpcID:1EBFBB");
  expect(run.log(37510, towerAnimation("40000008")).alerts).toMatchObject([
    { messageKey: "waveCannonSpread", dueMs: 37510 },
  ]);
  expect(run.log(37520, towerAnimation("40000008")).alerts).toEqual([]);
});

it("recovers a late gaze from its raw actor type and includes it in Mystery Magic", async () => {
  const run = enter();
  run.log(176100, "261 105:Add:40000008:BNpcID:1EBFBE");
  expect(run.log(176400, towerAnimation("40000008")).alerts).toMatchObject([
    { messageKey: "imageGazeLater.away", severity: "info", durationMs: 4700 },
  ]);
  run.log(177100, mark("02A2"));
  run.log(177200, mark("02A5"));
  run.log(177300, mark("007F"));
  const [alert] = run.log(181000, combatInput.cast("BA94", kefka)).alerts;
  expect(alert).toMatchObject({
    messageKey: "magicFireThunderGaze",
    values: { fire: "spread", thunder: "inLine", gaze: "away" },
  });
  const en = await content.createI18n("en", dancingMad.catalogs);
  expect(
    content.translate(en, "magicFireThunderGaze", { values: alert?.values ?? {} }),
  ).toMatchObject({
    text: "Spread + In Line + Look Away from Statue",
  });
});

it("uses the first three Trine spawns and the separate center facing for Wings", async () => {
  const run = enter();
  run.log(1000, director("05"));
  run.log(155900, combatInput.action("BADF", kefka));
  run.log(156300, "261 105:Add:40000004:BNpcID:1EBFB3:PosX:88.45:PosY:90");
  run.log(156350, "261 105:Add:40000005:BNpcID:1EBFB2:PosX:97.11:PosY:115");
  const [preview] = run.log(
    156400,
    "261 105:Add:40000006:BNpcID:1EBFB2:PosX:102.89:PosY:85",
  ).alerts;
  const positions = { firstDir: "N", secondDir: "S", thirdDir: "NW" };
  expect(preview).toMatchObject({
    messageKey: "trinesLater",
    durationMs: 12000,
    dueMs: 156400,
    values: positions,
  });
  run.log(160400, "261 105:Add:40000007:BNpcID:1EBFB2:PosX:100:PosY:100");
  const [wings] = run.log(168800, combatInput.cast("C487", kefka)).alerts;
  expect(wings).toMatchObject({
    messageKey: "wingsWithTrines",
    values: { ...positions, wings: "east" },
  });
  const ko = await content.createI18n("ko", dancingMad.catalogs);
  expect(content.translate(ko, "wingsWithTrines", { values: wings?.values ?? {} })).toMatchObject({
    text: "북/남/북서 + 가까이/멀리 있기 + 동쪽 트라인",
  });
});

it("does not present later Trines as the first pattern after mid-fight entry", () => {
  const run = enter();
  run.log(1000, director("05"));
  run.log(160000, "261 105:Add:40000004:BNpcID:1EBFB2:PosX:85.57:PosY:105");
  run.log(160100, "261 105:Add:40000005:BNpcID:1EBFB2:PosX:114.43:PosY:95");
  expect(run.log(160200, "261 105:Add:40000006:BNpcID:1EBFB3:PosX:100:PosY:100").alerts).toEqual(
    [],
  );
  expect(run.log(168800, combatInput.cast("C487", kefka)).alerts).toMatchObject([
    { messageKey: "wings.west" },
  ]);
});

const pathParty = Array.from({ length: 8 }, (_, index) => ({
  id: (0x10000001 + index).toString(16).toUpperCase(),
  name: index === 0 ? player.name : `Party ${index + 1}`,
}));

function pathImpacts(run: ReturnType<typeof enter>, impacts: readonly number[]) {
  for (const at of impacts) {
    run.log(at, combatInput.action("BABE", kefka));
  }
}

it("gathers the first party marks before giving the original 100 ms tower warning", async () => {
  const run = enter();
  run.log(1000, combatInput.action("BABC", kefka));
  run.log(11900, mark("02CD"));
  run.log(11970, mark("02CB", { id: "10000002", name: "Partner" }));
  expect(run.tick(11999).alerts).toEqual([]);
  const [alert] = run.tick(12000).alerts;
  expect(alert).toMatchObject({
    messageKey: "firstPathPartners",
    values: { marker: "cone", players: "Partner" },
    severity: "info",
    durationMs: 9000,
    dueMs: 12000,
  });
  const ko = await content.createI18n("ko", dancingMad.catalogs);
  expect(content.translate(ko, "firstPathPartners", { values: alert?.values ?? {} })).toMatchObject(
    { text: "1: 나에게 부채꼴 + Partner에게 쉐어" },
  );
});

it("continues the Path of Light sequence across a missed and a duplicated tower impact", () => {
  const run = enter();
  run.log(1000, combatInput.action("BABC", kefka));
  for (const [index, target] of pathParty.entries()) {
    run.log(10000 + index, mark("02CD", target));
  }
  // The opening marks and first tower resolution give evidence of the missed impact.
  run.log(14800, combatInput.action("BAC1", kefka));
  run.log(14900, mark("02CC"));
  expect(run.tick(15000).alerts).toMatchObject([
    { messageKey: "pathEvenMarker", values: { round: 2, marker: "spread" }, dueMs: 15000 },
  ]);
  run.log(23530, combatInput.action("BAD2", kefka));
  run.log(24210, combatInput.action("BABE", kefka));
  run.log(24280, combatInput.action("BABE", kefka));
  run.log(
    24400,
    `StatusRemove 1E:13DB:Spell's Trouble:0.00:${kefka.id}:${kefka.name}:${player.id}:${player.name}:00:50000:50000`,
  );
  run.log(24500, mark("02CB", { id: "10000002", name: "Partner" }));
  expect(run.tick(25229).alerts).toEqual([]);
  expect(run.tick(25230).alerts).toMatchObject([
    { messageKey: "pathBaitMarker", values: { time: "future", marker: "unmarked" }, dueMs: 25230 },
  ]);
  expect(run.log(29800, combatInput.cast("BADC", kefka)).alerts).toMatchObject([
    { messageKey: "pathOddMarker", values: { round: 3, marker: "unmarked" } },
  ]);
});

it.each([12099, 16301])(
  "counts a first Path of Light impact at %i ms before the next mark",
  (at) => {
    const run = enter();
    run.log(1000, combatInput.action("BABC", kefka));
    const firstMarkAt = at - 1000;
    run.log(firstMarkAt, mark("02CD"));
    expect(run.tick(firstMarkAt + 100).alerts).toMatchObject([
      { messageKey: "pathOddMarker", values: { round: 1, marker: "cone" } },
    ]);
    run.log(at, combatInput.action("BABE", kefka));
    run.log(at + 500, mark("02CC"));
    expect(run.tick(at + 600).alerts).toMatchObject([
      { messageKey: "pathEvenMarker", values: { round: 2, marker: "spread" } },
    ]);
  },
);

it.each([
  { job: 24, key: "pathThirdStackSide" },
  { job: 19, key: "pathOddStacks" },
])(
  "uses the generic third-tower stack priority allowed by job $job and observed marks",
  ({ job, key }) => {
    const run = enter({}, job);
    run.log(1000, combatInput.action("BABC", kefka));
    run.log(14200, combatInput.action("BABE", kefka));
    run.log(24210, combatInput.action("BABE", kefka));
    run.log(24500, mark("02CB"));
    run.log(24510, mark("02CB", { id: "10000002", name: "Partner" }));
    expect(run.log(29800, combatInput.cast("BADC", kefka)).alerts).toMatchObject([
      { messageKey: key },
    ]);
  },
);

it("previews tower eight even without a new mark and distinguishes the final Future followup", () => {
  const run = enter();
  run.log(1000, combatInput.action("BABC", kefka));
  pathImpacts(run, [14200, 24100, 35100, 45100, 56200, 66200, 77100]);
  run.log(78100, combatInput.action("BAC1", kefka));
  expect(run.tick(78200).alerts).toMatchObject([
    { messageKey: "pathEvenBait", values: { round: 8 }, dueMs: 78200 },
  ]);
  run.log(86500, combatInput.action("BAD2", kefka));
  run.log(87200, combatInput.action("BABE", kefka));
  expect(run.tick(88199).alerts).toEqual([]);
  expect(run.tick(88200).alerts).toMatchObject([{ messageKey: "pathFinal.future", dueMs: 88200 }]);
  expect(run.log(93200, combatInput.cast("BADC", kefka)).alerts).toMatchObject([
    { messageKey: "global.getBehind" },
  ]);
});

it("keeps a personal mark and generic bait guidance when joining after the Forsaken anchor", () => {
  const run = enter();
  run.log(1000, combatInput.action("BABE", kefka));
  run.log(1200, mark("02CC"));
  expect(run.tick(1300).alerts).toMatchObject([
    { messageKey: "pathPersonalMarker", values: { marker: "spread" } },
  ]);
  run.log(3000, combatInput.action("BAD3", kefka));
  expect(run.tick(4700).alerts).toMatchObject([{ messageKey: "pathPrepareBait" }]);
  expect(run.log(8500, combatInput.cast("BADD", kefka)).alerts).toEqual([]);
});

function openPathStrategy(strategy: string, group: "A" | "B", job = 24) {
  const run = enter({ "dt-ultimate-dancing-mad.forsaken": strategy }, job);
  run.log(1000, combatInput.action("BABC", kefka));
  for (const [index, target] of pathParty.entries()) {
    run.log(10000 + index, mark("02CD", target));
  }
  pathImpacts(run, [14200]);
  const secondGroup = group === "A" ? pathParty.slice(0, 4) : pathParty.slice(4);
  for (const [index, target] of secondGroup.entries()) {
    run.log(14800 + index, mark(index < 2 ? "02CD" : "02CC", target));
  }
  return run;
}

it.each([
  { strategy: "kroxy-rinon", group: "A", soak: [2, 3, 8] },
  { strategy: "kroxy-rinon", group: "B", soak: [4, 5, 6, 7] },
  { strategy: "abba", group: "A", soak: [4, 5, 8] },
  { strategy: "abba", group: "B", soak: [2, 3, 6, 7] },
  { strategy: "bowtie", group: "A", soak: [2, 3, 4] },
  { strategy: "bowtie", group: "B", soak: [5, 6, 7, 8] },
] as const)(
  "follows the $strategy tower and bait orders for group $group",
  ({ strategy, group, soak }) => {
    const run = openPathStrategy(strategy, group);
    const alerts = [run.tick(14900).alerts[0]];
    const pairs = [
      [24100, 29800, 35100, 36200],
      [45100, 50900, 56200, 57400],
      [66200, 71900, 77100],
    ] as const;
    for (const [evenImpact, followup, oddImpact, evenAt] of pairs) {
      pathImpacts(run, [evenImpact]);
      alerts.push(run.log(followup, combatInput.cast("BADC", kefka)).alerts[0]);
      pathImpacts(run, [oddImpact]);
      if (evenAt !== undefined) {
        run.log(evenAt, mark("02CD"));
        alerts.push(run.tick(evenAt + 100).alerts[0]);
      }
    }
    run.log(78100, combatInput.action("BAC1", kefka));
    alerts.push(run.tick(78200).alerts[0]);
    const assignedTowers = alerts.flatMap((alert, index) =>
      alert?.messageKey === "strategyTower" ||
      alert?.messageKey === "strategyPartner" ||
      alert?.values?.move === "spreadLeft" ||
      alert?.values?.move === "spreadRight"
        ? [index + 2]
        : [],
    );
    expect(assignedTowers).toEqual(soak);
    expect(alerts.map((alert) => alert?.values?.round)).toEqual([2, 3, 4, 5, 6, 7, 8]);
  },
);

it("names the observed same-mark Bowtie partner at the original preview deadline", async () => {
  const run = openPathStrategy("bowtie", "A");
  expect(run.tick(14899).alerts).toEqual([]);
  const [alert] = run.tick(14900).alerts;
  expect(alert).toMatchObject({
    messageKey: "strategyPartner",
    values: { round: 2, marker: "cone", side: "left", player: "Party 2" },
    severity: "info",
    durationMs: 9000,
  });
  const translations = await Promise.all(
    (["en", "ko"] as const).map(async (language) => {
      const i18n = await content.createI18n(language, dancingMad.catalogs);
      return content.translate(i18n, "strategyPartner", { values: alert?.values ?? {} });
    }),
  );
  expect(translations).toMatchObject([
    { text: "2: Left Tower + Bait Cone from Party 2 + Out of Hitbox" },
    { text: "2: 왼쪽 탑 + Party 2의 부채꼴 유도 + 히트박스 밖으로" },
  ]);
});

it.each([
  {
    strategy: "kroxy-rinon",
    key: "strategyBaitTower",
    values: { time: "future", marker: "cone", side: "left" },
  },
  { strategy: "abba", key: "strategyBaitMovement", values: { time: "future", move: "leftStack" } },
])(
  "carries the $strategy followup through the 1.7-second Future bait warning",
  ({ strategy, key, values }) => {
    const run = openPathStrategy(strategy, "A", 19);
    run.log(23530, combatInput.action("BAD2", kefka));
    run.log(24210, combatInput.action("BABE", kefka));
    expect(run.tick(25229).alerts).toEqual([]);
    expect(run.tick(25230).alerts).toMatchObject([{ messageKey: key, dueMs: 25230, values }]);
  },
);

it.each([
  { strategy: "bowtie", job: 19, casts: true },
  { strategy: "bowtie", job: 24, casts: false },
  { strategy: "kroxy-rinon", job: 19, casts: false },
])(
  "limits the cast-end tank LB warning to Bowtie tanks ($strategy, job $job)",
  ({ strategy, job, casts }) => {
    const run = openPathStrategy(strategy, "B", job);
    pathImpacts(run, [24100, 35100, 45100, 56200]);
    run.log(65200, combatInput.cast("BAD2", kefka));
    pathImpacts(run, [66200]);
    expect(run.tick(68600).alerts).toEqual([]);
    pathImpacts(run, [77100]);
    run.log(80300, combatInput.cast("BAD3", kefka).replace(":1.50:", ":6.40:"));
    expect(run.tick(83699).alerts).toEqual([]);
    expect(run.tick(83700).alerts).toMatchObject(
      casts ? [{ messageKey: "tankLimitBreak", severity: "alarm", dueMs: 83700 }] : [],
    );
  },
);

it("keeps general tower guidance when the chosen strategy's group is unresolved", () => {
  const run = enter({ "dt-ultimate-dancing-mad.forsaken": "abba" });
  run.log(1000, combatInput.action("BABC", kefka));
  pathImpacts(run, [14200]);
  run.log(14800, mark("02CC"));
  expect(run.tick(14900).alerts).toMatchObject([
    { messageKey: "pathEvenMarker", values: { round: 2, marker: "spread" } },
  ]);
});

it("asks a confirmed soaker to check their assignment when the new mark is missing", () => {
  const run = openPathStrategy("bowtie", "A");
  pathImpacts(run, [24100, 35100]);
  run.log(
    36100,
    `StatusRemove 1E:13DB:Spell's Trouble:0.00:${kefka.id}:${kefka.name}:${player.id}:${player.name}:00:50000:50000`,
  );
  run.log(36200, mark("02CD", { id: "10000002", name: "Party 2" }));
  expect(run.tick(36300).alerts).toMatchObject([
    { messageKey: "strategyMovement", values: { round: 4, move: "checkTower" } },
  ]);
});

const otherElementPlayer = { id: "10000002", name: "Partner" };
const removeWind = (id: string) =>
  `StatusRemove 1E:${id}:Wind:0.00:${chaos.id}:${chaos.name}:${player.id}:${player.name}:00:50000:50000`;

function openBowels(strategy: string, job = 19, early: "fire" | "water" = "fire") {
  const run = enter({ "dt-ultimate-dancing-mad.boa": strategy }, job);
  run.log(1000, director("14"));
  run.log(1200, combatInput.gain("1062", chaos, player, "00", 9999));
  run.log(1400, combatInput.cast("BAF2", chaos));
  run.log(1480, "261 105:Add:4000000A:BNpcID:1EC03C:PosX:85:PosY:85");
  run.log(1490, "261 105:Add:4000000B:BNpcID:1EC03A:PosX:115:PosY:85");
  run.log(1500, "261 105:Add:4000000C:BNpcID:1EC03B:PosX:85:PosY:115");
  run.log(1510, combatInput.gain("642", chaos, player, "00", 68));
  run.log(1515, combatInput.gain("640", chaos, player, "00", early === "fire" ? 19 : 46));
  run.log(
    1520,
    combatInput.gain("641", chaos, otherElementPlayer, "00", early === "water" ? 19 : 46),
  );
  return run;
}

it("moves the SG3K Exdeath tank to the long crystal and then calls their own short bait", async () => {
  const run = openBowels("sg3k");
  expect(run.tick(1610).alerts).toMatchObject([
    {
      messageKey: "boaShortElementWind",
      values: { short: "fire", element: "fire", wind: "head" },
      durationMs: 14900,
      dueMs: 1610,
    },
  ]);
  expect(run.tick(4479).alerts).toEqual([]);
  const [preview] = run.tick(4480).alerts;
  expect(preview).toMatchObject({
    messageKey: "boaTankExdeath",
    durationMs: 16000,
    dueMs: 4480,
    values: { long: "water", longDir: "SW", action: "bait", dir: "NE", side: "in" },
  });
  const ko = await content.createI18n("ko", dancingMad.catalogs);
  expect(content.translate(ko, "boaTankExdeath", { values: preview?.values ?? {} })).toMatchObject({
    text: "엑스데스를 물 남서 방향으로 이동 => 불 북동 안쪽 유도",
  });
  expect(run.tick(16514).alerts).toEqual([]);
  expect(run.tick(16515).alerts).toMatchObject([
    {
      messageKey: "boaResolve",
      severity: "alert",
      dueMs: 16515,
      values: { action: "bait", next: "middle", element: "fire" },
    },
  ]);
});

it("gives ranged LB3 baits for both crystals and follows the role-specific wind route", async () => {
  const run = openBowels("lb3", 23, "water");
  run.tick(1610);
  expect(run.tick(4480).alerts).toMatchObject([
    {
      messageKey: "boaCrystalPlan",
      values: { action: "bait", element: "water", dir: "SW", side: "out" },
    },
  ]);
  const [first] = run.tick(16520).alerts;
  expect(first).toMatchObject({
    messageKey: "boaResolve",
    severity: "alert",
    dueMs: 16520,
    values: { action: "bait", element: "water", next: "bait", nextElement: "fire", nextDir: "NE" },
  });
  const en = await content.createI18n("en", dancingMad.catalogs);
  expect(content.translate(en, "boaResolve", { values: first?.values ?? {} })).toMatchObject({
    text: "Bait Water SW Out => Bait Fire NE Out",
  });
  expect(run.log(20520, combatInput.action("BAF6", chaos)).alerts).toMatchObject([
    {
      messageKey: "boaLongWindLater",
      durationMs: 27000,
      values: { long: "fire", longDir: "NE", windDir: "NW" },
    },
  ]);
  run.log(42000, combatInput.action("BAFF", chaos));
  run.tick(43515);
  expect(run.log(47515, combatInput.action("BAF3", chaos)).alerts).toMatchObject([
    { messageKey: "boaKnockbackLater", values: { dir: "NE" } },
  ]);
});

it("uses the observed water DPS and facing for the SG3K short-water route", async () => {
  const run = openBowels("sg3k", 22, "water");
  run.log(1521, "AddCombatant 03:10000002:Partner:17:64:0000:00::0:0:1:1:0:0:0:0:100:100:0:0");
  run.tick(4480);
  const [alert] = run.tick(16520).alerts;
  expect(alert).toMatchObject({
    messageKey: "boaResolve",
    severity: "info",
    values: {
      action: "middleNear",
      waterPlayer: "Partner",
      next: "knockbackFacing",
      nextDir: "NE",
      facingDir: "SW",
      facing: "head",
    },
  });
  const en = await content.createI18n("en", dancingMad.catalogs);
  expect(content.translate(en, "boaResolve", { values: alert?.values ?? {} })).toMatchObject({
    text: "Get Middle Near Partner => Knockback to NE · Face Away from SW",
  });
});

it("keeps the generic party debuff calls when the crystal strategy is disabled", () => {
  const run = openBowels("none");
  run.tick(1610);
  expect(run.tick(4480).alerts).toMatchObject([
    { messageKey: "boaCrystals", values: { shortDir: "NE", longDir: "SW", windDir: "NW" } },
  ]);
  expect(run.tick(16515).alerts).toMatchObject([
    {
      messageKey: "boaGenericResolution",
      values: { element: "fire", targets: "you" },
      severity: "alert",
    },
  ]);
  expect(run.tick(43520).alerts).toMatchObject([
    {
      messageKey: "boaGenericResolution",
      values: { element: "water", players: "Partner" },
      severity: "info",
    },
  ]);
});

it("clears only the matching wind and warns an LB3 tank two seconds before Vacuum Wave ends", () => {
  const run = openBowels("lb3");
  run.log(69000, removeWind("643"));
  const cast = combatInput.cast("BB13", exdeath).replace(":1.50:", ":7.70:");
  expect(run.log(70000, cast).alerts).toMatchObject([
    {
      messageKey: "boaVacuumWave",
      durationMs: 8500,
      values: { vacuumFacing: "head", dir: "SE" },
    },
  ]);
  expect(run.tick(75699).alerts).toEqual([]);
  expect(run.tick(75700).alerts).toMatchObject([
    { messageKey: "tankLimitBreak", severity: "alarm", dueMs: 75700 },
  ]);
  run.log(78000, removeWind("642"));
  expect(run.log(80000, cast).alerts).toMatchObject([
    { messageKey: "boaVacuumWave", values: { vacuumFacing: "none", dir: "SE" } },
  ]);
});

it("shows the observed wind but leaves short element unidentified without its evidence", () => {
  const run = enter();
  run.log(1000, combatInput.cast("BAF2", chaos));
  run.log(1100, combatInput.gain("643", chaos, player, "00", 68));
  expect(run.tick(1200).alerts).toMatchObject([
    { messageKey: "boaPersonalWind", dueMs: 1200, values: { wind: "tail" } },
  ]);
});

it("keeps the SG3K preview general when elemental packets may be missing", () => {
  const run = enter();
  run.log(1000, combatInput.cast("BAF2", chaos));
  run.log(1100, "261 105:Add:4000000A:BNpcID:1EC03C:PosX:85:PosY:85");
  run.log(1200, combatInput.gain("640", chaos, otherElementPlayer, "00", 19));
  expect(run.tick(4100).alerts).toMatchObject([{ messageKey: "boaCrystals" }]);
  expect(run.tick(16200).alerts).toMatchObject([
    {
      messageKey: "boaGenericResolution",
      values: { targets: "others", players: "Partner" },
    },
  ]);
});

it("uses the first personal Thunder III hit to announce the swap once", () => {
  const run = enter();
  expect(run.log(1000, combatInput.cast("BB09", exdeath)).alerts).toMatchObject([
    { messageKey: "thunderCleaveSwap", severity: "alert" },
  ]);
  const target = combatInput.action("BB09", exdeath).split("|");
  target[6] = "E0000000";
  target[7] = "";
  expect(run.log(2400, target.join("|")).alerts).toEqual([]);
  target[6] = player.id;
  target[7] = player.name;
  expect(run.log(2500, target.join("|")).alerts).toMatchObject([
    { messageKey: "thunderSwapAway", severity: "alert" },
  ]);
  target[6] = otherElementPlayer.id;
  target[7] = otherElementPlayer.name;
  expect(run.log(5500, target.join("|")).alerts).toEqual([]);
});

const blasterPacket = (heading: number) =>
  `264 108:40000020:BAE3:00000664:0::::${heading}:E0000000`;

it.each([
  { id: "clockwise", heading: (-3 * Math.PI) / 4, dir: "ENE", ko: "2번째: 동북동" },
  { id: "counterclockwise", heading: (3 * Math.PI) / 4, dir: "WNW", ko: "2번째: 서북서" },
])(
  "derives the $id player route from the first two blaster packets",
  async ({ id, heading, dir, ko }) => {
    const run = enter();
    run.log(86000, combatInput.cast("BB00", chaos));
    expect(run.log(86900, blasterPacket(Math.PI)).alerts).toEqual([]);
    expect(run.log(87000, blasterPacket(Math.PI)).alerts).toEqual([]);
    expect(run.log(88900, blasterPacket(heading)).alerts).toMatchObject([
      {
        messageKey: `ultimaBlaster.${id}`,
        durationMs: 10000,
        dueMs: 88900,
        values: { first: "N" },
      },
    ]);
    const [route] = run.log(96900, mark("0151")).alerts;
    expect(route).toMatchObject({
      messageKey: "ultimaBlasterNumberDirection",
      durationMs: 12000,
      values: { number: 2, dir },
    });
    const catalog = await content.createI18n("ko", dancingMad.catalogs);
    expect(
      content.translate(catalog, "ultimaBlasterNumberDirection", { values: route?.values ?? {} }),
    ).toMatchObject({ text: ko });
  },
);

it("keeps the opening route when both blaster pulses arrive outside their nominal windows", () => {
  const run = enter();
  run.log(86000, combatInput.cast("BB00", chaos));
  run.log(88100, blasterPacket(Math.PI));
  expect(run.log(90100, blasterPacket((-3 * Math.PI) / 4)).alerts).toMatchObject([
    { messageKey: "ultimaBlaster.clockwise", values: { first: "N" } },
  ]);
  expect(run.log(96900, mark("0151")).alerts).toMatchObject([
    { messageKey: "ultimaBlasterNumberDirection", values: { number: 2, dir: "ENE" } },
  ]);
});

it("uses only the personal number when only one blaster pulse was observed", () => {
  const run = enter();
  run.log(86000, combatInput.cast("BB00", chaos));
  run.log(88900, blasterPacket((-3 * Math.PI) / 4));
  expect(run.log(96900, mark("01B8")).alerts).toMatchObject([
    { messageKey: "ultimaBlasterNumber", values: { number: 8 } },
  ]);
});

it("keeps the blaster direction unresolved after a skipped heading", () => {
  const run = enter();
  run.log(86000, combatInput.cast("BB00", chaos));
  run.log(86900, blasterPacket(Math.PI));
  run.log(90900, blasterPacket(-Math.PI / 2));
  expect(run.log(96900, mark("01B8")).alerts).toMatchObject([
    { messageKey: "ultimaBlasterNumber", values: { number: 8 } },
  ]);
});

it("recovers the personal number after a mid-fight join on a blaster packet", () => {
  const run = enter();
  run.log(500, blasterPacket(Math.PI));
  expect(run.log(510, mark("0152")).alerts).toMatchObject([
    { messageKey: "ultimaBlasterNumber", values: { number: 3 } },
  ]);
});

it("keeps the jump bait preview ten seconds after Implosion resolves", () => {
  const run = enter();
  run.log(1000, director("14"));
  run.log(2000, combatInput.action("BAFD", chaos));
  expect(run.tick(11999).alerts).toEqual([]);
  expect(run.tick(12000).alerts).toMatchObject([
    { messageKey: "umbraBaitJump", severity: "info", dueMs: 12000 },
  ]);
});

const removeAccretion = (target: typeof player) =>
  `StatusRemove 1E:644:Accretion:0.00:${chaos.id}:${chaos.name}:${target.id}:${target.name}:00:50000:50000`;

function openAccretion(strategy: string, job = 24) {
  const run = enter({ "dt-ultimate-dancing-mad.accretion": strategy }, job);
  run.log(1000, director("14"));
  run.log(1010, "AddCombatant 03:10000002:Partner:17:64:0000:00::0:0:1:1:0:0:0:0:100:100:0:0");
  run.log(2000, combatInput.gain("BBD", kefka, player));
  run.log(2020, combatInput.gain("644", chaos, otherElementPlayer, "00", 14));
  run.log(2050, combatInput.gain("644", chaos, player, "00", 14));
  run.log(2090, combatInput.gain("BBC", kefka, otherElementPlayer));
  return run;
}

it.each([
  {
    strategy: "role",
    first: "Player",
    second: "Partner",
    self: "first",
    text: "2: 혼돈의 진흙 나 => Partner",
  },
  {
    strategy: "line",
    first: "Partner",
    second: "Player",
    self: "second",
    text: "2: 혼돈의 진흙 Partner => 나",
  },
])(
  "collects the $strategy healing order at the original 200 ms deadline",
  async ({ strategy, first, second, self, text }) => {
    const run = openAccretion(strategy);
    expect(run.tick(2199).alerts).toEqual([]);
    const [alert] = run.tick(2200).alerts;
    expect(alert).toMatchObject({
      messageKey: "accretionHealingOrder",
      durationMs: 5000,
      dueMs: 2200,
      values: { number: 2, first, second, self },
    });
    const ko = await content.createI18n("ko", dancingMad.catalogs);
    expect(
      content.translate(ko, "accretionHealingOrder", { values: alert?.values ?? {} }),
    ).toMatchObject({ text });
    const en = await content.createI18n("en", dancingMad.catalogs);
    expect(
      content.translate(en, "accretionHealingOrder", { values: alert?.values ?? {} }),
    ).toMatchObject({
      text: self === "first" ? "2: Accretion on YOU => Partner" : "2: Accretion on Partner => YOU",
    });
  },
);

it("waits for Earth Resistance Down to expire and heals the remaining observed target", () => {
  const run = openAccretion("role");
  run.tick(2200);
  run.log(4600, combatInput.gain("D2C", chaos, otherElementPlayer, "00", 1.96));
  run.log(4650, removeAccretion(player));
  run.log(4660, removeAccretion({ id: "10000003", name: "Unrelated" }));
  expect(run.tick(6559).alerts).toEqual([]);
  expect(run.tick(6560).alerts).toMatchObject([
    {
      messageKey: "accretionHealTarget",
      severity: "alert",
      dueMs: 6560,
      values: { player: "Partner" },
    },
  ]);
});

it("drops the pending Accretion heal when both targets are already clear", () => {
  const run = openAccretion("line");
  run.tick(2200);
  run.log(4600, combatInput.gain("D2C", chaos, player, "00", 1.96));
  run.log(4650, removeAccretion(player));
  run.log(4660, removeAccretion(otherElementPlayer));
  expect(run.tick(6560).alerts).toEqual([]);
});

const holeActors = ["4000000A", "4000000B", "4000000C"] as const;
const spawnTether = (actor: string) => `272 110:${actor}:${player.id}:0054:01`;
const holeTether = (actor: string) =>
  `Tether 23:${actor}:Black Hole:${player.id}:${player.name}:0000:0000:0054:00000000:0000:0000`;
const pulse = combatInput.action("BAFC", { id: holeActors[0], name: "Black Hole" });

function openBlackHoles(strategy = "none", direction = "true", job = 19) {
  const run = enter(
    {
      "dt-ultimate-dancing-mad.blackHole": strategy,
      "dt-ultimate-dancing-mad.blackHoleTether": direction,
    },
    job,
  );
  run.log(1000, combatInput.action("BAE5", kefka));
  run.log(1100, "261 105:Add:4000000A:BNpcID:4C38:PosX:100:PosY:83");
  run.log(1110, "261 105:Add:4000000B:BNpcID:4C38:PosX:117:PosY:100");
  run.log(
    1120,
    "AddCombatant 03:4000000C:Black Hole:00:64:0000:00::0:19512:1:1:0:0:0:0:100:117:0:0",
  );
  return run;
}

function spawnLayout(run: ReturnType<typeof enter>, at: number, count: number) {
  for (const [index, actor] of holeActors.slice(0, count).entries()) {
    run.log(at + index, spawnTether(actor));
  }
  return run.tick(at + 100).alerts;
}

it.each([60960, 63001])(
  "follows all ten Nothingness rounds when the third pulse is at %i ms",
  (thirdPulse) => {
    const run = openBlackHoles();
    const observed = [
      [1, 23000, 1, 30440],
      [2, 35300, 2, 37490],
      [3, 54800, 3, thirdPulse],
      [4, null, 0, 66000],
      [5, null, 0, 71100],
      [6, 88500, 3, 95200],
      [7, null, 0, 100300],
      [8, null, 0, 105480],
      [9, 123500, 2, 129000],
      [10, 132500, 1, 136000],
    ] as const;
    for (const [, at, count, impact] of observed) {
      if (at !== null) {
        spawnLayout(run, at, count);
      }
      run.log(impact, pulse);
      run.log(impact + 20, pulse);
    }
    expect(run.alerts.map(({ messageKey, values }) => [messageKey, values?.round])).toEqual([
      ["blackHoleOne", 1],
      ["blackHoleTwo", 2],
      ["blackHoleThree", 3],
      ["blackHolePulse", 4],
      ["blackHolePulse", 5],
      ["blackHoleThree", 6],
      ["blackHolePulse", 7],
      ["blackHolePulse", 8],
      ["blackHoleTwo", 9],
      ["blackHoleOne", 10],
      ["blackHoleBaitPuddles", undefined],
    ]);
  },
);

it("combines duplicate spawn and network observations and recovers after a lost Nothingness hit", () => {
  const run = openBlackHoles();
  run.log(23200, combatInput.action("BAFB", exdeath));
  run.log(30440, pulse);
  run.log(35300, spawnTether(holeActors[0]));
  expect(run.log(35310, holeTether(holeActors[0])).alerts).toEqual([]);
  expect(run.log(35330, holeTether(holeActors[1])).alerts).toMatchObject([
    { messageKey: "blackHoleTwo", dueMs: 35330, values: { round: 2, dir1: "N", dir2: "E" } },
  ]);
  expect(run.tick(35400).alerts).toEqual([]);
  run.log(53300, combatInput.action("BAE9", kefka));
  expect(spawnLayout(run, 54800, 3)).toMatchObject([
    {
      messageKey: "blackHoleThree",
      dueMs: 54900,
      values: { round: 3, dir1: "N", dir2: "E", dir3: "S" },
    },
  ]);
  expect(run.log(60960, pulse).alerts).toMatchObject([
    { messageKey: "blackHolePulse", values: { round: 4 } },
  ]);
});

it("keeps a late opening tether in round one until Nothingness is observed", () => {
  const run = openBlackHoles();
  expect(spawnLayout(run, 32000, 1)).toMatchObject([
    { messageKey: "blackHoleOne", values: { round: 1 } },
  ]);
  run.log(32500, pulse);
  expect(spawnLayout(run, 35300, 2)).toMatchObject([
    { messageKey: "blackHoleTwo", values: { round: 2 } },
  ]);
});

it("recovers the first tether layout from Black Hole when Max is missing", () => {
  const run = enter();
  run.log(23000, combatInput.action("BAFB", exdeath));
  run.log(23100, spawnTether(holeActors[0]));
  run.log(23150, "261 105:Add:4000000A:BNpcID:4C38:PosX:100:PosY:83");
  expect(run.tick(23200).alerts).toMatchObject([
    { messageKey: "blackHoleOne", values: { round: 1, dir1: "N" } },
  ]);
});

it.each([
  { strategy: "dsa", swapIndex: 1, job: 23 },
  { strategy: "sda", swapIndex: 2, job: 24 },
])("keeps the $strategy handoff in its role slot", ({ strategy, swapIndex, job }) => {
  const run = openBlackHoles(strategy, "clock", job);
  run.log(2000, combatInput.gain("BBD", kefka, player));
  run.log(2030, combatInput.gain("644", chaos, otherElementPlayer));
  run.log(2050, combatInput.gain("644", chaos, { id: "10000003", name: "Other" }));
  run.log(30440, pulse);
  run.log(37490, pulse);
  expect(spawnLayout(run, 54800, 3)).toMatchObject([
    {
      messageKey: "blackHole.prepareClock",
      severity: "info",
      values: { round: 3, slot: swapIndex },
    },
  ]);
  expect(run.log(60960, pulse).alerts).toMatchObject([
    { messageKey: "blackHole.takeClock", severity: "alert", values: { round: 4, slot: swapIndex } },
  ]);
  expect(run.log(66000, pulse).alerts).toMatchObject([
    { messageKey: "blackHole.keep", severity: "info", values: { round: 5 } },
  ]);
});

it("orders the modified double tether clockwise from the observed Kefka side", async () => {
  const run = openBlackHoles("modified", "true");
  run.log(2000, combatInput.gain("BBE", kefka, player));
  for (const at of [30440, 37490, 60960, 66000, 71100, 95200, 100300, 105480]) {
    run.log(at, pulse);
  }
  run.log(116950, `271 10F:${kefka.id}:${Math.PI / 2}:00:00:100:100:0`);
  run.log(117000, `273 111:${kefka.id}:0197:1E44:0:0:0`);
  expect(run.tick(117100).alerts).toMatchObject([
    { messageKey: "whiteHoleHealKefka", durationMs: 9100, values: { dir: "W" } },
  ]);
  const [assignment] = spawnLayout(run, 123500, 2);
  expect(assignment).toMatchObject({
    messageKey: "blackHole.takeBothDirections",
    severity: "alert",
    values: { round: 9, dir1: "N", dir2: "E" },
  });
  const ko = await content.createI18n("ko", dancingMad.catalogs);
  expect(
    content.translate(ko, "blackHole.takeBothDirections", { values: assignment?.values ?? {} }),
  ).toMatchObject({ text: "9: 북/동 선 가져오기" });
});

it("keeps the White Hole heal timing without using a replacement Kefka's heading", () => {
  const run = openBlackHoles();
  run.log(80000, combatInput.action("C4BA", kefka));
  for (const at of [95200, 100300, 105480]) {
    run.log(at, pulse);
  }
  run.log(117000, `273 111:${kefka.id}:0197:1E44:0:0:0`);
  run.log(117010, `261 105:Remove:${kefka.id}`);
  run.log(117020, `261 105:Add:${kefka.id}`);
  run.log(117030, combatInput.cast("BAE5", kefka));
  run.log(117040, `271 10F:${kefka.id}:${Math.PI / 2}:00:00:100:100:0`);
  expect(run.tick(117099).alerts).toEqual([]);
  expect(run.tick(117100).alerts).toMatchObject([
    { messageKey: "whiteHoleHeal", dueMs: 117100, durationMs: 9100 },
  ]);
});

it("recovers the final tether pair at the White Hole cast with no preceding pulses", () => {
  const run = openBlackHoles();
  expect(run.log(116000, combatInput.cast("BD66", exdeath)).alerts).toMatchObject([
    { messageKey: "whiteHoleHeal" },
  ]);
  expect(spawnLayout(run, 123500, 2)).toMatchObject([
    { messageKey: "blackHoleTwo", values: { round: 9 } },
  ]);
});

it.each([
  { strategy: "dsa", job: 23, key: "blackHole.takeClock" },
  { strategy: "sda", job: 19, key: "blackHole.takeClock" },
  { strategy: "modified", job: 23, key: "blackHole.prepareBoth" },
])("assigns the opening single tether or next pair for $strategy", ({ strategy, job, key }) => {
  const run = openBlackHoles(strategy, "clock", job);
  run.log(2000, combatInput.gain("BBC", kefka, player));
  run.log(2030, combatInput.gain("644", chaos, otherElementPlayer));
  run.log(2050, combatInput.gain("644", chaos, { id: "10000003", name: "Other" }));
  expect(spawnLayout(run, 23000, 1)).toMatchObject([{ messageKey: key, values: { round: 1 } }]);
});

it("retains the second Accretion player's assignment after the healing debuff clears", () => {
  const run = openBlackHoles("dsa", "clock", 24);
  run.log(2000, combatInput.gain("BBD", kefka, player));
  run.log(2050, combatInput.gain("644", chaos, player));
  run.log(2100, removeAccretion(player));
  run.log(80000, combatInput.action("C4BA", kefka));
  expect(spawnLayout(run, 88500, 3)).toMatchObject([
    { messageKey: "blackHole.takeClock", values: { round: 6, slot: 3 } },
  ]);
  expect(run.log(95200, pulse).alerts).toMatchObject([
    { messageKey: "blackHole.keep", values: { round: 7 } },
  ]);
  expect(run.log(100300, pulse).alerts).toMatchObject([
    { messageKey: "blackHole.keep", values: { round: 8 } },
  ]);
});

it.each([
  {
    job: 19,
    preview: "stack",
    exchange: "knockDownStackThenTowers",
    second: "knockDownStackMiddle",
  },
  { job: 23, preview: "towers", exchange: "knockDownTowersThenStack", second: "global.getTowers" },
])(
  "keeps the Knock Down and Blizzard warnings in order for job $job",
  ({ job, preview, exchange, second }) => {
    const run = enter({}, job);
    run.log(1000, director("14"));
    run.log(1010, "AddCombatant 03:10000002:Partner:18:64:0000:00::0:0:1:1:0:0:0:0:100:100:0:0");
    run.log(3000, combatInput.cast("BB0D", exdeath));
    expect(run.log(5000, mark("00A1", otherElementPlayer)).alerts).toMatchObject([
      { messageKey: "knockDownPuddle", durationMs: 2600, values: { followup: preview } },
    ]);
    expect(run.log(6000, combatInput.cast("BB0D", kefka)).alerts).toMatchObject([
      { messageKey: exchange, durationMs: 2800 },
    ]);
    run.log(8500, combatInput.action("BB02", chaos));
    expect(run.log(9500, mark("00A1", otherElementPlayer)).alerts).toMatchObject([
      { messageKey: second },
    ]);
    expect(run.log(11000, combatInput.cast("BB11", exdeath)).alerts).toMatchObject(
      job === 19 ? [] : [{ messageKey: "knockDownKeepMoving", durationMs: 1500 }],
    );
    expect(run.log(12000, combatInput.action("BB03", chaos)).alerts).toMatchObject(
      job === 19 ? [{ messageKey: "knockDownKeepMoving", durationMs: 3200 }] : [],
    );
  },
);

function openGrandCross() {
  const run = enter();
  run.log(1000, combatInput.action("C2DC", kefka));
  return run;
}

it("retains the assigned first and third tells across duplicate packets and original warning delays", async () => {
  const run = openGrandCross();
  run.log(5900, truthTell(neoExdeath, "462"));
  run.log(6008, combatInput.cast("BB14", neoExdeath).replace(":1.50:", ":8.70:"));
  expect(run.tick(9707).alerts).toEqual([]);
  expect(run.tick(9708).alerts).toMatchObject([{ messageKey: "global.aoe", dueMs: 9708 }]);
  run.log(11000, truthTell(chaos, "0460"));
  run.log(11103, combatInput.cast("BB20", kefka));
  run.log(11200, truthTell(chaos, "460"));
  expect(run.tick(12103).alerts).toMatchObject([
    {
      messageKey: "crossChaosOrder",
      values: { element: "puddles", timing: "short" },
      dueMs: 12103,
    },
  ]);
  run.log(14994, combatInput.gain("15A8", neoExdeath, player, "00", 51));
  expect(run.tick(15093).alerts).toEqual([]);
  const [first] = run.tick(15094).alerts;
  expect(first).toMatchObject({
    messageKey: "crossEarlyPersonal",
    values: { action: "spread", timing: "short" },
  });
  const ko = await content.createI18n("ko", dancingMad.catalogs);
  expect(
    content.translate(ko, "crossEarlyPersonal", { values: first?.values ?? {} }),
  ).toMatchObject({ text: "전체 공격 + 첫 번째 산개" });
  run.log(20840, truthTell(neoExdeath, "461"));
  run.log(29907, combatInput.gain("15A9", neoExdeath, player, "00", 61));
  expect(run.tick(30007).alerts).toMatchObject([
    { messageKey: "crossEarlyPersonal", values: { action: "spread", timing: "long" } },
  ]);
});

it("recovers a later tell from its corresponding duration when the phase opener is absent", () => {
  const run = enter();
  run.log(1000, truthTell(neoExdeath, "461"));
  run.log(10000, combatInput.gain("15A8", neoExdeath, player, "00", 36));
  expect(run.tick(10100).alerts).toMatchObject([
    { messageKey: "crossEarlyPersonal", values: { action: "stack", timing: "short" } },
  ]);
});

it.each([
  { ability: "C392", status: "566", side: "right", color: "blue" },
  { ability: "C393", status: "1C6", side: "left", color: "blue" },
  { ability: "C3A1", status: "1C6", side: "left", color: "purple" },
  { ability: "C3A2", status: "566", side: "left", color: "blue" },
])(
  "chooses the Flood color from $ability with status $status",
  ({ ability, status, side, color }) => {
    const run = openGrandCross();
    const wound = status === "566" && ability === "C392" ? "1318" : "1317";
    run.log(46261, combatInput.gain(wound, neoExdeath, player));
    run.log(46280, combatInput.gain(status, neoExdeath, player));
    expect(run.tick(46361).alerts).toMatchObject([{ messageKey: "crossWound", dueMs: 46361 }]);
    expect(run.log(51982, combatInput.cast(ability, neoExdeath)).alerts).toMatchObject([
      { messageKey: "crossFlood", values: { color, side } },
    ]);
  },
);

it("carries a known personal stack and bomb from the Flood preview into the safe-move cue", () => {
  const run = openGrandCross();
  run.log(5900, truthTell(neoExdeath, "461"));
  run.log(14990, combatInput.gain("15A8", neoExdeath, player, "00", 51));
  run.log(15000, combatInput.gain("15AA", neoExdeath, player, "00", 51));
  run.log(46261, combatInput.gain("1317", neoExdeath, player));
  run.log(46262, combatInput.gain("1558", neoExdeath, player));
  run.tick(46362);
  expect(run.log(51982, combatInput.cast("C3A2", neoExdeath)).alerts).toMatchObject([
    {
      messageKey: "crossFloodBomb",
      values: { color: "blue", side: "left", action: "stack", bomb: "move" },
    },
  ]);
  expect(run.log(57474, combatInput.action("C394", neoExdeath)).alerts).toMatchObject([
    { messageKey: "crossPersonalBomb", values: { action: "stack", bomb: "move" } },
  ]);
  expect(run.log(57480, combatInput.action("C395", neoExdeath)).alerts).toEqual([]);
  expect(run.tick(62999).alerts).toEqual([]);
  expect(run.tick(63000).alerts).toMatchObject([
    { messageKey: "crossKeepMoving", durationMs: 3000, dueMs: 63000 },
  ]);
});

it("retains both Shriek deadlines and lists only the observed targets", async () => {
  const run = openGrandCross();
  run.log(5900, truthTell(neoExdeath, "462"));
  run.log(15000, combatInput.gain("15A7", neoExdeath, player, "00", 60));
  run.log(15005, combatInput.gain("15A7", neoExdeath, otherElementPlayer, "00", 60));
  run.tick(15100);
  expect(run.tick(66099).alerts).toEqual([]);
  expect(run.tick(66100).alerts).toMatchObject([
    { messageKey: "crossShriekLater", severity: "info", dueMs: 66100 },
  ]);
  expect(run.tick(71999).alerts).toEqual([]);
  const [alert] = run.tick(72000).alerts;
  expect(alert).toMatchObject({
    messageKey: "crossShriek",
    durationMs: 3000,
    dueMs: 72000,
    values: { gaze: "away", targets: "withYou", players: "Partner" },
  });
  const en = await content.createI18n("en", dancingMad.catalogs);
  expect(content.translate(en, "crossShriek", { values: alert?.values ?? {} })).toMatchObject({
    text: "Look Away From YOU and Partner",
  });
});

it.each([
  { truth: "460", upsurge: "global.bigAoe", time: 81850, duration: 9100 },
  { truth: "45F", upsurge: "crossUpsurgePlan", time: 86550, duration: 4400 },
])(
  "retains the long-debuff expiry and duration for Entropy tell $truth",
  ({ truth, upsurge, time, duration }) => {
    const run = openGrandCross();
    run.log(5900, truthTell(neoExdeath, "462"));
    run.log(11000, truthTell(chaos, truth));
    run.log(14994, combatInput.gain("15A8", neoExdeath, player, "00", 76));
    run.log(21850, combatInput.gain("15AB", chaos, player, "00", 60));
    expect(run.log(79167, combatInput.cast("C24A", kefka)).alerts).toMatchObject([
      { messageKey: upsurge },
    ]);
    expect(run.tick(time - 1).alerts).toEqual([]);
    expect(run.tick(time).alerts).toMatchObject([
      {
        messageKey: "crossPersonalAction",
        severity: "alert",
        dueMs: time,
        durationMs: duration,
        values: { action: "spread" },
      },
    ]);
  },
);

it("uses the corresponding Chaos signal for the Shriek-expiry preparation and fake spray reminder", () => {
  const run = openGrandCross();
  run.log(11000, truthTell(chaos, "45F"));
  run.log(15000, combatInput.gain("15A7", neoExdeath, otherElementPlayer, "00", 60));
  run.log(21850, combatInput.gain("15AB", chaos, player, "00", 60));
  run.log(25900, truthTell(chaos, "45F"));
  run.log(29900, combatInput.gain("15A7", neoExdeath, otherElementPlayer, "00", 69));
  run.log(35580, combatInput.gain("15AC", chaos, player, "00", 69));
  expect(run.tick(75000).alerts).toMatchObject([
    { messageKey: "crossStackDonuts", durationMs: 6900, dueMs: 75000 },
  ]);
  expect(run.tick(98900).alerts).toMatchObject([
    { messageKey: "global.baitPuddles", durationMs: 6900, dueMs: 98900 },
  ]);
  expect(run.tick(104579).alerts).toEqual([]);
  expect(run.tick(104580).alerts).toMatchObject([{ messageKey: "crossMoveAway", dueMs: 104580 }]);
});

function chargedGrandCross() {
  const run = enter();
  run.log(62000, combatInput.cast("BAA4", kefka));
  run.log(67500, combatInput.gain("5CD", kefka, kefka));
  run.log(67520, mark("02A6"));
  run.log(67540, combatInput.cast("C5DE", kefka));
  run.tick(67600);
  run.log(85900, mark("02A3"));
  run.log(85920, combatInput.gain("5CC", kefka, kefka));
  run.log(85940, combatInput.cast("BA95", kefka));
  run.tick(86020);
  run.log(90000, mark("02A4"));
  run.log(
    92000,
    `StatusRemove 1E:5CA:Mana Charged:0.00:${kefka.id}:${kefka.name}:${kefka.id}:${kefka.name}:00:50000:50000`,
  );
  return run;
}

const releaseCast = combatInput.cast("BAA5", kefka).replace(":1.50:", ":6.70:");

it("compares fresh Release tells with the separately stored Ice and Thunder hints", () => {
  const run = chargedGrandCross();
  run.log(97000, mark("02A5"));
  run.log(97010, mark("02A3"));
  run.log(98000, releaseCast);
  expect(run.tick(104999).alerts).toEqual([]);
  expect(run.tick(105000).alerts).toMatchObject([
    { messageKey: "magicLineOnly", severity: "info", dueMs: 105000 },
  ]);
});

it("leaves old charge tells out of Mana Release and keeps a newly confirmed single element", () => {
  const run = chargedGrandCross();
  run.log(98000, releaseCast);
  expect(run.tick(105000).alerts).toEqual([]);
  run.log(107000, mark("02A6"));
  run.log(108000, releaseCast);
  expect(run.tick(115000).alerts).toMatchObject([
    { messageKey: "crossAvoidThunder", severity: "info", dueMs: 115000 },
  ]);
});

it("combines the confirmed Mana Release route with real Dynamic Fluid", async () => {
  const run = openGrandCross();
  run.log(25900, truthTell(chaos, "460"));
  run.log(35580, combatInput.gain("15AC", chaos, player, "00", 69));
  run.log(62000, combatInput.cast("BAA4", kefka));
  run.log(67520, mark("02A6"));
  run.log(67530, combatInput.gain("5CD", kefka, kefka));
  run.log(85900, mark("02A3"));
  run.log(85920, combatInput.gain("5CC", kefka, kefka));
  run.log(97000, mark("02A6"));
  run.log(97010, mark("02A4"));
  run.log(98000, releaseCast);
  const [alert] = run.tick(105000).alerts;
  expect(alert).toMatchObject({
    messageKey: "crossReleaseDonut",
    values: { tell: "magicConeOnly" },
    dueMs: 105000,
  });
  const ko = await content.createI18n("ko", dancingMad.catalogs);
  expect(content.translate(ko, "crossReleaseDonut", { values: alert?.values ?? {} })).toMatchObject(
    { text: "부채꼴만 + 도넛 안으로" },
  );
});

it("routes Ultima Upsurge around the two phase-four centre moves", () => {
  const run = openGrandCross();
  run.log(4100, combatInput.action("C3FD", kefka));
  expect(run.log(79000, combatInput.cast("C24A", kefka)).alerts).toMatchObject([
    { messageKey: "global.bigAoe", durationMs: 5000 },
  ]);
  run.log(116300, combatInput.action("C3FD", kefka));
  expect(run.log(118000, combatInput.cast("C24A", kefka)).alerts).toMatchObject([
    { messageKey: "global.bigAoe", durationMs: 3000 },
  ]);
});

it.each([
  { entry: "the final dialogue", line: director("22") },
  { entry: "Ultima Repeater", line: combatInput.cast("BB40", kefka) },
])("recovers the final Ultima Upsurge warning from $entry", ({ line }) => {
  const run = enter();
  run.log(1000, line);
  expect(run.log(2000, combatInput.cast("C24A", kefka)).alerts).toMatchObject([
    { messageKey: "global.bigAoe", durationMs: 3000 },
  ]);
});
