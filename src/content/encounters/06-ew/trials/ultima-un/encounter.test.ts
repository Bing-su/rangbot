import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "The Ultima Weapon" };
const marker = { id: "40000002", name: "" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };

function registered() {
  const registration = registry.find(({ id }) => id === "ew-trial-ultima-un");
  if (registration === undefined) {
    throw new Error("Ultima's Bane (Unreal) is missing from the content registry");
  }
  return registration;
}

function driver(job: number = jobIds.PLD) {
  const run = encounterDriver(registered(), "ultima-un");
  run.next(combatInput.zone(1, 0, "40B"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

function pull(run: ReturnType<typeof driver>) {
  run.log(50, "260 104:0:0:1:0");
  run.log(100, "260 104:0:1:0:1");
  return run;
}

function forecast(run: ReturnType<typeof driver>) {
  const document = run.session.structured?.frame.document;
  if (document === undefined) {
    throw new Error("Missing Ultima timeline");
  }
  const events = timelinePlan.byId(document);
  return run.upcoming().map(({ id, remainingMs }) => [events.get(id)?.name, remainingMs]);
}

async function expectWarningText(
  alert: ReturnType<typeof driver>["alerts"][number] | undefined,
  text: { en: string; ko: string },
) {
  const translator = await content.createI18n("en", registered().catalogs);
  for (const key of [alert?.messageKey, alert?.speechKey]) {
    expect(
      content.translate(translator, key ?? "", { language: "en", values: alert?.values }).text,
    ).toBe(text.en);
    expect(
      content.translate(translator, key ?? "", { language: "ko", values: alert?.values }).text,
    ).toBe(text.ko);
  }
}

it.each([
  { atMs: 56100, source: boss, vulcanInMs: 11900 },
  { atMs: 65099, source: boss, vulcanInMs: 11900 },
  { atMs: 65100, source: boss, vulcanInMs: 1900 },
  { atMs: 56100, source: { ...boss, name: "Other Boss" }, vulcanInMs: 10900 },
])("only uses the opening repeat in its source window ($atMs, $source.name)", (sample) => {
  const run = pull(driver());
  expect(forecast(run)).toContainEqual(["Vulcan Burst", 15100]);
  run.log(sample.atMs, combatInput.action("6EEE", sample.source));
  expect(forecast(run)).toContainEqual(["Vulcan Burst", sample.vulcanInMs]);
  expect(run.session.structured?.frame.timelineError).toBeUndefined();
});

it("warns before Vulcan Burst and Homing Lasers on the opening clock", async () => {
  const run = pull(driver());
  const i18n = await content.createI18n("en", registered().catalogs);
  for (const { leadAt, severity, text } of [
    { leadAt: 10200, severity: "info", text: "Melee knockback" },
    { leadAt: 22500, severity: "alert", text: "Spread--Homing Lasers" },
  ]) {
    expect(run.tick(leadAt - 1).alerts).toEqual([]);
    const { alerts } = run.tick(leadAt);
    expect(alerts).toMatchObject([{ severity, dueMs: leadAt }]);
    for (const key of [alerts[0]?.messageKey, alerts[0]?.speechKey]) {
      expect(content.translate(i18n, key ?? "", { language: "en" }).text).toBe(text);
    }
  }
});

it.each([
  { atMs: 157599, repeats: false },
  { atMs: 157600, repeats: true },
])("prefers the earlier Titan Tank Purge correction until its window closes ($atMs)", (sample) => {
  const run = pull(driver());
  const { structured } = run.log(61100, combatInput.cast("6F00", boss));
  const previous = structured?.frame.serial;
  run.log(sample.atMs, combatInput.action("6EF9", boss));
  expect(forecast(run)).toContainEqual(["Homing Lasers", 3400]);
  expect(run.session.structured?.frame.serial !== previous).toBe(sample.repeats);
});

function phaseThree(job: number = jobIds.PLD) {
  const run = pull(driver(job));
  // These HP transitions can happen early. Align each subsequent forecast to the observed cast.
  run.log(61100, combatInput.cast("6F00", boss));
  expect(forecast(run)).toContainEqual(["Radiant Plume", 1700]);
  run.log(170100, combatInput.cast("6F03", boss));
  expect(forecast(run)).toContainEqual(["Eruption x5", 2700]);
  return run;
}

it.each([
  { titan: false, atMs: 297399, enters: true },
  { titan: false, atMs: 297400, enters: false },
  { titan: true, atMs: 260099, enters: true },
  { titan: true, atMs: 260100, enters: false },
])(
  "bounds first Ifrit entry on the observed predecessor clock ($atMs)",
  ({ titan, atMs, enters }) => {
    const run = pull(driver());
    if (titan) {
      run.log(61100, combatInput.cast("6F00", boss));
    }
    run.log(atMs, combatInput.cast("6F03", boss));
    expect(forecast(run).some(([name, ms]) => name === "Eruption x5" && ms === 2700)).toBe(enters);
  },
);

it("moves from the phase-three Vent sidetrack onto the early Eruption clock", () => {
  const run = phaseThree();
  // 385.9 - 297.3 = 88.6s after the phase opening.
  run.log(258700, combatInput.action("6EEF", boss));
  expect(forecast(run)).toContainEqual(["Viscous Aetheroplasm", 3300]);
  expect(forecast(run)).toContainEqual(["Homing Lasers", 10600]);
  // 466.5 - 450 = 16.5s on the chosen Vent schedule.
  run.log(275200, combatInput.cast("6F03", boss));
  expect(forecast(run)).toContainEqual(["Eruption x5", 2700]);
  expect(forecast(run)).toContainEqual(["Tank Purge", 17300]);
});

it("keeps the phase-three choice uncommitted when both selectors are missing", () => {
  const run = phaseThree();
  const original = run.tick(258700).structured?.frame;
  expect(original?.phaseId).toBe("ifrit/opening");
  expect(forecast(run)).toEqual(
    expect.arrayContaining([
      ["Radiant Plume?", 2000],
      ["Viscous Aetheroplasm?", 3300],
      ["Homing Lasers?", 10600],
    ]),
  );
  expect(run.tick(265299).alerts).toEqual([]);
  expect(run.tick(265300).alerts).toMatchObject([{ messageKey: "homingLasers", dueMs: 265300 }]);
  const afterChoice = run.tick(273700).structured?.frame;
  expect(afterChoice?.phaseId).toBe("ifrit/opening");
  expect(afterChoice?.timelineError).toBeUndefined();
  // The unconditioned 466.5 exact cast is the next documented recovery if no side route was observed.
  run.log(339300, combatInput.cast("6F03", boss));
  expect(forecast(run)).toContainEqual(["Eruption x5", 2700]);
  expect(forecast(run)).toContainEqual(["Tank Purge", 17300]);
});

it("uses different clocks for the early Cyclone, bridge, and late Eruption", () => {
  const run = phaseThree();
  // 385.2 -> 547.3, followed by 580.4 -> 650.0 and 671.0 -> 797.3.
  run.log(258000, combatInput.cast("6F00", boss));
  expect(forecast(run)).toContainEqual(["Radiant Plume", 2700]);
  expect(forecast(run)).toContainEqual(["Crimson Cyclone", 5500]);
  run.log(291100, combatInput.action("6EEE", boss));
  expect(forecast(run)).toContainEqual(["Homing Lasers", 12000]);
  run.log(312100, combatInput.cast("6F03", boss));
  expect(forecast(run)).toContainEqual(["Eruption x5", 2700]);
  expect(forecast(run)).toContainEqual(["Tank Purge", 13300]);
});

it.each([
  { step: "bridge", cast: undefined, castAtMs: undefined, lasersAtMs: 319100 },
  { step: "late-cyclone", cast: "6F00", castAtMs: 311000, lasersAtMs: 345700 },
  { step: "late-eruption", cast: "6F03", castAtMs: 312100, lasersAtMs: 344600 },
])(
  "warns four seconds before Homing Lasers from $step and follows its observed route",
  (sample) => {
    const run = phaseThree();
    run.log(258000, combatInput.cast("6F00", boss));
    run.log(291100, combatInput.action("6EEE", boss));
    if (sample.cast !== undefined) {
      run.log(sample.castAtMs, combatInput.cast(sample.cast, boss));
    }
    expect(run.session.structured?.frame.phaseId).toBe("ifrit/" + sample.step);

    const cueAtMs = sample.lasersAtMs - 4000;
    run.tick(cueAtMs - 1);
    expect(forecast(run)).toContainEqual(["Homing Lasers?", 4001]);
    expect(run.tick(cueAtMs).alerts).toMatchObject([
      { messageKey: "homingLasers", dueMs: cueAtMs },
    ]);

    const selection = run.log(sample.lasersAtMs, combatInput.action("6EF0", boss));
    expect(selection.structured?.frame.phaseId).toBe("ifrit/late-lasers");
    expect(selection.alerts).toEqual([]);
    expect(forecast(run)).toEqual(
      expect.arrayContaining([
        ["Ceruleum Vent", 5300],
        ["Viscous Aetheroplasm", 8600],
      ]),
    );
    expect(run.tick(sample.lasersAtMs + 12000).alerts).toEqual([]);
  },
);

it("cancels the opening Homing Lasers preview when the observed Cyclone selects a new clock", () => {
  const run = phaseThree();
  run.log(258000, combatInput.cast("6F00", boss));
  expect(run.tick(265300).alerts).toEqual([]);
  const nextCueMs = 258000 + 24400 - 4000;
  expect(run.tick(nextCueMs).alerts).toMatchObject([
    { messageKey: "homingLasers", dueMs: nextCueMs },
  ]);
});

it("opens the final schedule on the first Aetheric Boom effect during a tracked pull", () => {
  const run = phaseThree();
  const boomAtMs = 350000;
  expect(run.log(boomAtMs - 3200, combatInput.cast("6EF6", boss)).alerts).toContainEqual(
    expect.objectContaining({ messageKey: "boomCardinals" }),
  );
  expect(run.session.structured?.frame.phaseId).toBe("ifrit/opening");

  run.log(boomAtMs, combatInput.action("6EF6", boss));
  expect(run.session.structured?.frame.phaseId).toBe("final/rotation");
  expect(forecast(run)).toEqual(
    expect.arrayContaining([
      ["Viscous Aetheroplasm", 11300],
      ["Homing Lasers", 15600],
    ]),
  );
  expect(run.tick(boomAtMs + 11600).alerts).toMatchObject([
    { messageKey: "homingLasers", severity: "alert" },
  ]);

  run.log(boomAtMs + 20000, combatInput.action("6EF6", boss));
  expect(forecast(run)[0]).toEqual(["Viscous Aetheroplasm", 3100]);

  // Tank Purge only corrects this clock. Its forecast remains when its cast is missed.
  run.tick(boomAtMs + 42700);
  expect(forecast(run)[0]).toEqual(["Tank Purge", 3200]);
});

it.each([
  { job: jobIds.PLD, proof: "6EF2", earlierPhase: false, en: "Tank Cleave", ko: "광역 탱버" },
  { job: jobIds.BLU, proof: "6EF6", earlierPhase: false, en: "Tank Cleave", ko: "광역 탱버" },
  {
    job: jobIds.WHM,
    proof: "6EF1",
    earlierPhase: true,
    en: "Avoid Tank Cleave",
    ko: "광역 탱버 피하기",
  },
])(
  "anchors on the final Tank Purge after evidence $proof (job $job) and announces a targetless cleave",
  async ({ job, proof, earlierPhase, en, ko }) => {
    const run = earlierPhase ? phaseThree(job) : driver(job);
    const atMs = earlierPhase ? 350000 : 1000;
    // Cold input and evidence of a missed opener recover at the next Tank Purge.
    run.log(atMs, combatInput.action(proof, boss));
    expect(forecast(run)).toEqual([]);
    run.log(atMs + 4000, combatInput.cast("6EF9", boss));
    expect(forecast(run)).toContainEqual(["Tank Purge", 3200]);
    expect(forecast(run)).toContainEqual(["Diffractive Laser", 9800]);
    const dueMs = atMs + 9800;
    const { alerts } = run.tick(dueMs);
    expect(alerts).toMatchObject([{ severity: "info", dueMs }]);
    await expectWarningText(alerts[0], { en, ko });
  },
);

it("forecasts the unique enrage 10.7 seconds after its observed cast", () => {
  const run = driver();
  run.log(1000, combatInput.cast("6EFB", boss));
  expect(forecast(run)).toContainEqual(["Ultima Enrage", 10700]);
});

it.each([
  { job: jobIds.PLD, stacks: "04", tankSwap: true },
  { job: jobIds.PLD, stacks: "03", tankSwap: false },
  { job: jobIds.WHM, stacks: "04", tankSwap: false },
])("pairs the Tank Purge and four-stack warnings ($job, $stacks)", ({ job, stacks, tankSwap }) => {
  const run = driver(job);
  expect(run.log(100, combatInput.cast("6EF9", { ...boss, name: "Other Boss" })).alerts).toEqual(
    [],
  );
  expect(run.log(200, combatInput.cast("6EF9", boss)).alerts).toMatchObject([
    { messageKey: "global.bigAoe", severity: "info", dueMs: 200 },
  ]);
  const { alerts } = run.log(300, combatInput.gain("171", boss, other, stacks));
  expect(alerts).toMatchObject(
    tankSwap ? [{ messageKey: "global.tankSwap", severity: "alert", dueMs: 300 }] : [],
  );
});

it.each([
  { label: "both target rows", first: true, atMs: 400, localSource: marker },
  { label: "opening row omitted", first: false, atMs: 100, localSource: marker },
  {
    label: "independent emitters",
    first: true,
    atMs: 400,
    localSource: { ...marker, id: "40000004" },
  },
  { label: "at the collection deadline", first: true, atMs: 600, localSource: marker },
])(
  "collects a local Aetheroplasm row within 500ms and consumes it before the next use ($label)",
  async ({ first, atMs, localSource }) => {
    const run = driver();
    const sequence = "00000123";
    if (first) {
      run.log(100, combatInput.action("6F07", marker, { target: other, actionSequence: sequence }));
    }
    const localRow = combatInput.action("6F07", localSource, {
      target: player,
      actionSequence: sequence,
      targetIndex: 1,
      targetCount: 2,
    });
    run.tick(Math.min(atMs, 599));
    run.log(atMs, localRow);
    run.tick(600);
    const local = run.alerts;
    expect(local).toMatchObject([{ severity: "info", dueMs: 600 }]);
    run.log(700, localRow);
    expect(run.tick(1200).alerts).toEqual([]);

    run.log(5099, localRow);
    run.log(5100, combatInput.action("6F07", { ...marker, id: "40000003" }, { target: other }));
    const avoidance = run.tick(5600).alerts;
    expect(avoidance).toMatchObject([{ severity: "info", dueMs: 5600 }]);
    await expectWarningText(local[0], {
      en: "Homing Aetheroplasm on YOU",
      ko: "에테르 폭뢰 대상자",
    });
    await expectWarningText(avoidance[0], {
      en: "Avoid Homing Aetheroplasm",
      ko: "에테르 폭뢰 피하기",
    });
    expect(run.failures).toEqual([]);
  },
);

it("keeps the nonpersonal warning when the target is absent or arrives after the collection", async () => {
  const run = driver();
  run.log(100, combatInput.action("6F07", marker, { target: { id: "E0000000", name: "" } }));
  const { alerts } = run.tick(600);
  expect(alerts).toMatchObject([{ severity: "info", dueMs: 600 }]);
  await expectWarningText(alerts[0], {
    en: "Check Homing Aetheroplasm target",
    ko: "에테르 폭뢰 대상 확인",
  });
  run.log(601, combatInput.action("6F07", marker, { target: player }));
  expect(run.tick(1101).alerts).toEqual([]);
});

it("clears the pending Aetheroplasm warning on a wipe", () => {
  const run = driver();
  run.log(100, combatInput.action("6F07", marker, { target: player }));
  run.log(200, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.tick(600).alerts).toEqual([]);
  run.log(1000, combatInput.action("6F07", marker, { target: other }));
  expect(run.tick(1500).alerts).toMatchObject([{ severity: "info", dueMs: 1500 }]);
});

it("announces the three Aetheric Boom patterns in observed cast order alongside knockback", async () => {
  const run = driver();
  expect(run.log(100, combatInput.cast("6EF6", { ...boss, name: "Other Boss" })).alerts).toEqual(
    [],
  );
  const directions = [
    { atMs: 1000, en: "Orbs: Cardinals", ko: "구슬: 십자" },
    { atMs: 30000, en: "Orbs: Cardinals (N/S first)", ko: "구슬: 십자(남/북 먼저)" },
    { atMs: 60000, en: "Orbs: Intercardinals", ko: "구슬: 사각형" },
  ].map(({ atMs, en, ko }) => {
    const { alerts } = run.log(atMs, combatInput.cast("6EF6", boss));
    expect(alerts).toMatchObject([
      { severity: "alarm", dueMs: atMs },
      { messageKey: "global.knockback", severity: "alert", dueMs: atMs },
    ]);
    expect(run.log(atMs + 5000, combatInput.action("6EF6", boss)).alerts).toEqual([]);
    return { alert: alerts[0], en, ko };
  });
  await Promise.all(
    directions.map(async ({ alert, en, ko }) => {
      await expectWarningText(alert, { en, ko });
    }),
  );
  expect(run.log(90000, combatInput.cast("6EF6", boss)).alerts).toMatchObject([
    { messageKey: "global.knockback", severity: "alert", dueMs: 90000 },
  ]);
  expect(run.failures).toEqual([]);
});

it("starts the Aetheric Boom count at the first received cast even when a previous cast was missed", async () => {
  const run = driver();
  expect(run.log(1000, combatInput.action("6EF6", boss)).alerts).toEqual([]);
  const observed = run.log(30000, combatInput.cast("6EF6", boss)).alerts;
  await expectWarningText(observed[0], { en: "Orbs: Cardinals", ko: "구슬: 십자" });

  run.log(40000, "Director 21:80000000:4000000F:00:00:00:00");
  const afterWipe = run.log(60000, combatInput.cast("6EF6", boss)).alerts;
  await expectWarningText(afterWipe[0], { en: "Orbs: Cardinals", ko: "구슬: 십자" });
  expect(run.failures).toEqual([]);
});
