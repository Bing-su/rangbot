import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-raid-r5s");
if (entry === undefined) {
  throw new Error("Missing R5S");
}
const registration = entry;
const boss = { id: "40000001", name: "Dancing Green" };
const frog = { id: "40000002", name: "Frogtourage" };
const player = { id: "10FF0001", name: "Player" };
const other = { id: "10FF0002", name: "Other" };

function driver() {
  const run = encounterDriver(registration, "r5s");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4E9" });
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 24,
  });
  return run;
}
const cast = (id: string) => combatInput.cast(id, boss);
const deepCutMarker = (id: string) => `TargetIcon 1B:${id}:Player:0000:0000:01D7:0000:0000:0000`;

it("uses actor identity for paired Deep Cuts and clears a half-pair on wipe", () => {
  const run = driver();
  expect(run.log(100, deepCutMarker(other.id)).alerts).toEqual([]);
  expect(run.log(200, deepCutMarker(player.id)).alerts).toMatchObject([
    { messageKey: "global.tankCleaveOnYou", severity: "info", dueMs: 200 },
  ]);
  run.log(300, deepCutMarker(player.id));
  run.log(400, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.log(500, deepCutMarker(other.id)).alerts).toEqual([]);
  expect(run.log(600, deepCutMarker("10FF0003")).alerts).toMatchObject([
    { messageKey: "global.avoidTankCleave", severity: "info", dueMs: 600 },
  ]);
});

it.each([
  { language: "en", name: "Dancing Green", text: "Unknown" },
  { language: "ko", name: "댄싱 그린", text: "알 수 없음" },
])(
  "recovers Encore forecasts without inventing missing dance directions in $language",
  async ({ language, name, text }) => {
    const run = driver();
    const source = { ...boss, name };
    run.log(1000, combatInput.action("A370", source));
    expect(
      run.upcoming().find((row) => row.id.endsWith("/get-down-out-protean-1-3826"))?.remainingMs,
    ).toBe(300);
    expect(run.log(2000, combatInput.cast("A390", source)).alerts).toMatchObject([
      {
        messageKey: "unknown",
        speechKey: "unknown",
        severity: "info",
        durationMs: 18000,
        dueMs: 2000,
      },
    ]);
    const locale = await content.createI18n(language, registration.catalogs);
    expect(content.translate(locale, "unknown").text).toBe(text);
    run.log(3000, "Director 21:80000000:4000000F:00:00:00:00");
    expect(run.upcoming()).toEqual([]);
    expect(run.failures).toEqual([]);
  },
);

it.each([
  { language: "en", name: "Dancing Green", text: "N" },
  { language: "ko", name: "댄싱 그린", text: "북" },
])(
  "recovers Pose forecasts and subsequent Hustle guidance in $language",
  async ({ language, name, text }) => {
    const run = driver();
    run.log(1000, combatInput.action("A770", { ...boss, name }));
    expect(run.upcoming().find((row) => row.id.endsWith("/middle-4424"))?.remainingMs).toBe(14200);
    const right = combatInput.cast("A775", frog).slice(0, -1) + Math.PI / 2;
    const left = combatInput.cast("A776", frog).slice(0, -1) + -Math.PI / 2;
    expect(run.log(2000, right).alerts).toEqual([]);
    expect(run.log(2100, left).alerts).toMatchObject([
      {
        messageKey: "direction",
        speechKey: "direction",
        severity: "info",
        durationMs: 3000,
        dueMs: 2100,
        values: { dir: "N" },
      },
    ]);
    const locale = await content.createI18n(language, registration.catalogs);
    expect(content.translate(locale, "direction", { values: { dir: "N" } }).text).toBe(text);
    run.log(3000, "Director 21:80000000:4000000F:00:00:00:00");
    expect(run.upcoming()).toEqual([]);
    expect(run.log(4000, right).alerts).toMatchObject([{ messageKey: "unknown" }]);
    expect(run.failures).toEqual([]);
  },
);

it("consumes the stored side on the next Twist and renders its localized instruction", async () => {
  const run = driver();
  expect(run.log(100, cast("A781")).alerts).toMatchObject([{ messageKey: "stored.lightParty" }]);
  const [alert] = run.log(200, cast("A735")).alerts;
  expect(alert).toMatchObject({
    messageKey: "twist.lightParty",
    durationMs: 10000,
    dueMs: 200,
    values: { direction: "E", hits: 3 },
  });
  if (alert === undefined) {
    throw new Error("Missing Twist call");
  }
  const locale = await content.createI18n("ko", registration.catalogs);
  expect(content.translate(locale, alert.messageKey, { values: alert.values })).toMatchObject({
    text: "동 시작 (3번 공격) => 힐러 그룹",
  });
  expect(run.log(300, cast("A4DF")).alerts).toMatchObject([{ messageKey: "twist.unknown" }]);
});

it("uses the original cleanse and bait warning times in both Disco sections", () => {
  const run = driver();
  run.log(100, cast("A756"));
  expect(run.log(200, combatInput.gain("116D", boss, player, "00", 23.5)).alerts).toMatchObject([
    { messageKey: "shortBurn", durationMs: 7000 },
  ]);
  expect(run.tick(18699).alerts).toEqual([]);
  expect(run.tick(18700).alerts).toMatchObject([{ messageKey: "cleanse", countdownMs: 5000 }]);
  run.log(30000, cast("A756"));
  expect(run.log(30100, combatInput.gain("116D", boss, player, "00", 9)).alerts).toMatchObject([
    { messageKey: "cleanse", durationMs: 9000 },
  ]);
  expect(run.tick(41099).alerts).toEqual([]);
  expect(run.tick(41100).alerts).toMatchObject([{ messageKey: "bait", durationMs: 8000 }]);
});

it.each([
  { seconds: 23.5, early: "shortBurn", earlyDuration: 7000, late: "cleanse", delay: 18500 },
  { seconds: 31.5, early: "longBurn", earlyDuration: 7000, late: "cleanse", delay: 26500 },
  { seconds: 9, early: "cleanse", earlyDuration: 9000, late: "bait", delay: 11000 },
  { seconds: 19, early: "bait", earlyDuration: 9000, late: "cleanse", delay: 11000 },
])(
  "recovers $seconds-second Burn advice without Disco history",
  ({ seconds, early, earlyDuration, late, delay }) => {
    const run = driver();
    expect(run.log(100, combatInput.gain("116D", boss, other, "00", seconds)).alerts).toEqual([]);
    expect(
      run.log(200, combatInput.gain("116D", boss, player, "00", seconds)).alerts,
    ).toMatchObject([{ messageKey: early, dueMs: 200, durationMs: earlyDuration }]);
    expect(run.tick(200 + delay - 1).alerts).toEqual([]);
    expect(run.tick(200 + delay).alerts).toMatchObject([{ messageKey: late, dueMs: 200 + delay }]);
    expect(run.tick(40000).alerts).toEqual([]);
  },
);

it.each([
  { language: "en", early: "Bait Frog", late: "Cleanse in spotlight" },
  { language: "ko", early: "개구리 유도", late: "스포트라이트에 서기" },
])(
  "renders recovered second Disco advice in $language after its first observed cast",
  async ({ language, early, late }) => {
    const run = driver();
    run.log(100, cast("A756"));
    const first = run.log(200, combatInput.gain("116D", boss, player, "00", 19)).alerts[0];
    const second = run.tick(11200).alerts[0];
    if (first === undefined || second === undefined) {
      throw new Error("Missing recovered Burn advice");
    }
    const locale = await content.createI18n(language, registration.catalogs);
    expect(content.translate(locale, first.messageKey)).toMatchObject({ text: early });
    expect(content.translate(locale, second.messageKey)).toMatchObject({ text: late });
  },
);

it("keeps the Wavelength groups independent and reminds five seconds before expiry", () => {
  const run = driver();
  run.log(100, combatInput.gain("116E", boss, other, "00", 40.5));
  run.log(200, combatInput.gain("116F", boss, other, "00", 45.5));
  expect(run.log(300, combatInput.gain("116E", boss, player, "00", 25.5)).alerts).toMatchObject([
    { messageKey: "mergeOrder.first", durationMs: 25500 },
  ]);
  expect(run.log(400, combatInput.gain("116F", boss, player, "00", 30.5)).alerts).toMatchObject([
    { messageKey: "mergeOrder.second", durationMs: 30500 },
  ]);
  expect(run.tick(20799).alerts).toEqual([]);
  expect(run.tick(20800).alerts).toMatchObject([{ messageKey: "merge", dueMs: 20800 }]);
});

it.each([
  { effect: "116F", seconds: 45.5, order: "fourth" },
  { effect: "116F", seconds: 43, order: "fourth" },
  { effect: "116F", seconds: 30.5, order: "second" },
  { effect: "116F", seconds: 28, order: "second" },
  { effect: "116F", seconds: 20.5, order: "first" },
  { effect: "116F", seconds: 18, order: "first" },
  { effect: "116F", seconds: 25.5, order: "third" },
  { effect: "116F", seconds: 23, order: "third" },
  { effect: "116E", seconds: 40.5, order: "third" },
  { effect: "116E", seconds: 38, order: "third" },
  { effect: "116E", seconds: 30.5, order: "fourth" },
  { effect: "116E", seconds: 28, order: "fourth" },
  { effect: "116E", seconds: 25.5, order: "unknown" },
  { effect: "116E", seconds: 23, order: "unknown" },
])(
  "recovers $effect at $seconds seconds as $order without a prefix",
  ({ effect, seconds, order }) => {
    const run = driver();
    expect(
      run.log(100, combatInput.gain(effect, boss, player, "00", seconds)).alerts,
    ).toMatchObject([
      { messageKey: `mergeOrder.${order}`, durationMs: seconds * 1000, dueMs: 100 },
    ]);
    const dueMs = 100 + seconds * 1000 - 5000;
    expect(run.tick(dueMs - 1).alerts).toEqual([]);
    expect(run.tick(dueMs).alerts).toMatchObject([{ messageKey: "merge", dueMs }]);
  },
);

it.each([
  { long: 40.5, short: 25.5, last: 30.5 },
  { long: 38, short: 23, last: 28 },
])("uses observed Alpha order for the equal $short-second durations", ({ long, short, last }) => {
  const run = driver();
  run.log(100, combatInput.gain("116E", boss, other, "00", long));
  expect(run.log(200, combatInput.gain("116E", boss, player, "00", short)).alerts).toMatchObject([
    { messageKey: "mergeOrder.first" },
  ]);
  expect(run.log(300, combatInput.gain("116E", boss, player, "00", short)).alerts).toMatchObject([
    { messageKey: "mergeOrder.second" },
  ]);
  expect(run.log(400, combatInput.gain("116E", boss, player, "00", last)).alerts).toMatchObject([
    { messageKey: "mergeOrder.fourth" },
  ]);
  expect(run.log(500, combatInput.gain("116E", boss, player, "00", short)).alerts).toMatchObject([
    { messageKey: "mergeOrder.unknown" },
  ]);
});

it("does not retain Alpha order or a reminder across a wipe", () => {
  const run = driver();
  run.log(100, combatInput.gain("116E", boss, player, "00", 40.5));
  run.log(200, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.log(300, combatInput.gain("116E", boss, player, "00", 23)).alerts).toMatchObject([
    { messageKey: "mergeOrder.unknown" },
  ]);
  expect(run.tick(18300).alerts).toMatchObject([{ messageKey: "merge" }]);
  expect(run.tick(35600).alerts).toEqual([]);
});

it.each([
  ["A76A", 23000],
  ["A390", 18000],
] as const)("preserves eight directions for %s and consumes them", (abilityId, durationMs) => {
  const run = driver();
  const ids = ["A70C", "A70A", "A70D", "A70B", "A70B", "A70D", "A70A", "A70C"];
  for (const [index, id] of ids.entries()) {
    run.log(100 + index, combatInput.cast(id, frog));
  }
  expect(run.log(200, cast(abilityId)).alerts).toMatchObject([
    {
      messageKey: "dance",
      durationMs,
      values: {
        d1: "W",
        d2: "N",
        d3: "E",
        d4: "S",
        d5: "S",
        d6: "E",
        d7: "N",
        d8: "W",
      },
    },
  ]);
  expect(run.log(300, cast("A76A")).alerts).toMatchObject([
    { messageKey: "unknown", durationMs: 23000 },
  ]);
});

it.each(["cast", "action", "pull", "pull and cast"])(
  "resolves all Hustle waves after observing %s",
  (observation) => {
    const run = driver();
    if (observation.startsWith("pull")) {
      run.log(0, "260 104:1:0:1:1");
      run.log(1, "260 104:1:1:1:1");
    }
    run.log(335000, cast("A778"));
    run.log(335200, combatInput.action("A778", boss));
    run.log(345100, combatInput.action("A778", boss));
    if (observation !== "pull") {
      run.log(428200, observation === "action" ? combatInput.action("A770", boss) : cast("A770"));
    }
    const right = combatInput.cast("A775", frog).slice(0, -1) + Math.PI / 2;
    const left = combatInput.cast("A776", frog).slice(0, -1) + -Math.PI / 2;
    const waves = [
      { atMs: 450000, casts: [right, left] },
      { atMs: 454000, casts: [right, left] },
      { atMs: 458000, casts: [cast("A724")] },
      { atMs: 500000, casts: [right, cast("A725"), left] },
    ];
    const alerts = waves.map(({ atMs, casts }, index) => {
      if (index === 3) {
        run.log(479400, combatInput.action("A778", boss));
        run.log(495200, combatInput.action("A778", boss));
      }
      return casts.flatMap((line, castIndex) => run.log(atMs + castIndex, line).alerts);
    });
    expect(alerts.map((wave) => wave.map(({ values }) => values?.dir))).toEqual([
      ["N"],
      ["N"],
      ["W"],
      ["NNE"],
    ]);
  },
);

it.each([
  [0, 1, 2],
  [0, 2, 1],
  [1, 0, 2],
  [1, 2, 0],
  [2, 0, 1],
  [2, 1, 0],
] as const)("recovers the final Hustle for arrival order %s,%s,%s", (first, second, third) => {
  const run = driver();
  const casts = [
    combatInput.cast("A775", frog).slice(0, -1) + Math.PI / 2,
    cast("A725"),
    combatInput.cast("A776", frog).slice(0, -1) + -Math.PI / 2,
  ] as const;
  run.log(90, combatInput.action("A770", boss));
  run.log(100, combatInput.action("A778", boss));
  expect(run.log(200, casts[first]).alerts).toEqual([]);
  run.log(210, cast("A778"));
  run.log(220, combatInput.action("A770", boss));
  expect(run.log(300, casts[second]).alerts).toEqual([]);
  run.log(310, combatInput.action("A778", boss));
  expect(run.log(400, casts[third]).alerts).toMatchObject([
    { messageKey: "direction", dueMs: 400, values: { dir: "NNE" } },
  ]);
  run.log(500, combatInput.action("A778", boss));
  expect(casts.flatMap((line, index) => run.log(600 + index, line).alerts)).toEqual([]);
});

it("discards an incomplete earlier Hustle when Back-up Dance proves the final wave", () => {
  const run = driver();
  run.log(100, combatInput.action("A770", boss));
  expect(run.upcoming().find((row) => row.id.endsWith("/frogtourage-4475"))?.remainingMs).toBe(
    19300,
  );
  const right = combatInput.cast("A775", frog).slice(0, -1) + Math.PI / 2;
  const left = combatInput.cast("A776", frog).slice(0, -1) + -Math.PI / 2;
  expect(run.log(200, right).alerts).toEqual([]);
  run.log(300, cast("A778"));
  expect(run.log(400, right).alerts).toEqual([]);
  expect(run.log(500, left).alerts).toEqual([]);
  expect(run.log(600, cast("A725")).alerts).toMatchObject([
    { messageKey: "direction", values: { dir: "NNE" } },
  ]);
});

it.each([
  { language: "en", text: "Unknown" },
  { language: "ko", text: "알 수 없음" },
])(
  "keeps cut-start Hustle unknown in $language and clears progress on wipe",
  async ({ language, text }) => {
    const run = driver();
    run.log(50, combatInput.action("A778", boss));
    const alert = run.log(100, cast("A725")).alerts[0];
    if (alert === undefined) {
      throw new Error("Missing unknown Hustle warning");
    }
    const locale = await content.createI18n(language, registration.catalogs);
    expect(content.translate(locale, alert.messageKey)).toMatchObject({ text });
    expect(run.log(200, combatInput.cast("A775", frog)).alerts).toEqual([]);
    run.log(300, combatInput.action("A778", boss));
    run.log(400, "Director 21:80000000:4000000F:00:00:00:00");
    expect(run.log(500, cast("A725")).alerts).toMatchObject([{ messageKey: "unknown" }]);
  },
);
