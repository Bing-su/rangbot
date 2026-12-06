import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "40000001", name: "Zurvan" };
const wile = { id: "40000002", name: "Execrated Wile" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const another = { id: "10000003", name: "Another" };

function registered() {
  const registration = registry.find(({ id }) => id === "ew-trial-zurvan-un");
  if (registration === undefined) {
    throw new Error("Missing Zurvan Unreal");
  }
  return registration;
}

function driver(job: number = jobIds.DRG) {
  const run = encounterDriver(registered(), "zurvan-un");
  run.next(combatInput.zone(1, 0, "485"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  run.log(0, "260 104:0:0:1:0");
  return run;
}

function marker(id: string, target: typeof player) {
  return `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
}

it("only warns once per Ice and Fire execution even when target batches interleave", () => {
  const run = driver();
  expect(
    run.log(1000, combatInput.action("8561", boss, { actionSequence: "A1" })).alerts,
  ).toMatchObject([{ messageKey: "outsideHitbox" }]);
  expect(
    run.log(2000, combatInput.action("8561", boss, { actionSequence: "A2" })).alerts,
  ).toMatchObject([{ messageKey: "outsideHitbox" }]);
  const trailing = combatInput.action("8561", boss, {
    actionSequence: "0000a1",
    targetIndex: 1,
    targetCount: 2,
  });
  expect(run.log(2001, trailing).alerts).toEqual([]);
});

function tether(id: string, source: typeof player, target: typeof player) {
  return `Tether 23:${source.id}:${source.name}:${target.id}:${target.name}:0000:0000:${id}:0:0:0`;
}

function forecast(run: ReturnType<typeof driver>) {
  const document = run.session.structured?.frame.document;
  if (document === undefined) {
    throw new Error("Missing Zurvan timeline");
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
  ["Biting Halberd", combatInput.cast("8562", boss), "global.getBehind", "alert"],
  ["Tail End", combatInput.cast("8563", boss), "global.getOut", "alert"],
  ["Ciclicle", combatInput.cast("8564", boss), "global.getIn", "alert"],
  ["Meracydian Fear", combatInput.cast("856F", wile), "global.lookAwayFrom", "alert"],
  [
    "Tyrfing on the player",
    combatInput.cast("8576", boss, player),
    "global.tankCleaveOnYou",
    "info",
  ],
  ["Flaming Halberd on the player", marker("002C", player), "global.spread", "info"],
])("preserves the %s warning", (_label, line, messageKey, severity) => {
  expect(driver().log(100, line).alerts).toMatchObject([{ messageKey, severity, dueMs: 100 }]);
});

it("warns for Metal Cutter four seconds early and keeps both source suppression periods", () => {
  const run = driver(jobIds.PLD);
  run.log(100, "260 104:0:1:0:1");
  expect(forecast(run)[0]).toEqual(["Metal Cutter", 6400]);
  expect([run.tick(2499).alerts, run.tick(2500).alerts]).toMatchObject([
    [],
    [{ severity: "info", dueMs: 2500, values: { cue: "tankCleave" } }],
  ]);
  expect(run.tick(6600).alerts).toEqual([]);
  expect(run.tick(18000).alerts).toMatchObject([{ severity: "info", dueMs: 18000 }]);

  run.log(40700, combatInput.action("8559", boss));
  expect(run.tick(57800).alerts).toMatchObject([{ severity: "info", dueMs: 57800 }]);
  run.log(61800, combatInput.action("8579", boss));
  expect(run.tick(62900).alerts).toEqual([]);
  expect(run.tick(76100).alerts).toMatchObject([{ severity: "info", dueMs: 76100 }]);
  expect([run.tick(81200).alerts, run.tick(91400).alerts]).toEqual([[], []]);
});

it("restarts the post-drop clock on each observed Metal Cutter repeat", () => {
  const run = driver();
  run.log(100, "260 104:0:1:0:1");
  run.log(40700, combatInput.action("8559", boss));
  run.log(61800, combatInput.action("8579", boss));
  run.log(108600, combatInput.action("8579", boss));
  expect(forecast(run)).toContainEqual(["Metal Cutter", 5100]);
  expect(forecast(run)).toContainEqual(["Wave Cannon (avoid)", 22400]);
  run.log(137100, combatInput.action("8579", boss));
  expect(forecast(run)).toContainEqual(["Wave Cannon (avoid)", 22400]);
});

it.each([
  { elapsedMs: 113099, repeats: false },
  { elapsedMs: 113100, repeats: true },
  { elapsedMs: 139800, repeats: true },
])(
  "keeps the earlier Soar sync until its window ends ($elapsedMs ms)",
  ({ elapsedMs, repeats }) => {
    const run = driver();
    run.log(100, "260 104:0:1:0:1");
    run.log(100000, combatInput.action("855A", boss));
    expect(forecast(run)).toContainEqual(["Metal Cutter", 6100]);
    run.log(121300, combatInput.action("857E", boss));
    expect(forecast(run)).toContainEqual(["Flaming Halberd", 9100]);

    if (elapsedMs === 139800) {
      run.log(183100, combatInput.action("857E", boss));
    }
    const soaringAt = 100000 + elapsedMs;
    run.log(soaringAt, combatInput.action("857E", boss));
    expect(forecast(run)).toContainEqual(["Demonic Dive", 14200]);
    run.tick(soaringAt + 21000);
    expect(forecast(run)[0]).toEqual(repeats ? ["Metal Cutter", 4400] : ["The Demon's Claw", 7400]);
    expect(run.failures).toEqual([]);
  },
);

it("follows the second Eidos, Biting Halberd repeat, adds, and final reentry", () => {
  const run = driver();
  run.log(100, "260 104:0:1:0:1");
  run.log(100000, combatInput.action("855A", boss));
  run.log(160000, combatInput.action("8560", boss));
  expect(forecast(run)).toContainEqual(["Ice and Fire", 3100]);
  run.log(163100, combatInput.action("8561", boss));
  run.log(225100, combatInput.action("8562", boss));
  expect(forecast(run)).toContainEqual(["Southern Cross (snapshot)", 6100]);

  run.log(235000, combatInput.action("8567", boss));
  // The source has no add-phase timer. Its far-off Eidos forecast is corrected by the next sync.
  expect(forecast(run)[0]).toEqual(["Eidos", 490300]);
  run.log(270000, combatInput.action("8568", boss));
  expect(forecast(run)).toContainEqual(["Ahura Mazda", 9700]);
  run.log(279700, combatInput.action("8569", boss));
  expect(forecast(run)).toContainEqual(["--targetable--", 18200]);
  expect(forecast(run)).toContainEqual(["Infinite Fire/Infinite Ice", 24400]);

  run.log(600000, combatInput.cast("8592", boss));
  expect(forecast(run)).toContainEqual(["Flame Halberd Enrage", 9100]);
});

it("recovers a cold final clock from Ahura Mazda while a recurring Tyrfing leaves it waiting", () => {
  const run = driver();
  run.log(100, combatInput.action("8576", boss));
  expect(forecast(run)).toEqual([]);
  run.log(200, combatInput.action("8569", boss, { targetIndex: 1, targetCount: 8 }));
  expect(forecast(run)).toContainEqual(["--targetable--", 18200]);
  expect(forecast(run)).toContainEqual(["Infinite Fire/Infinite Ice", 24400]);
});

it.each([
  { target: player, severity: "alarm", en: "Wave Cannon on YOU", ko: "파동포 대상자" },
  {
    target: other,
    severity: "alert",
    en: "Away from Other -- Wave Cannon",
    ko: "Other 피하기 -- 파동포",
  },
])("distinguishes Wave Cannon's own and other targeting ($target.name)", async (sample) => {
  const { alerts } = driver().log(100, marker("000E", sample.target));
  expect(alerts).toMatchObject([{ severity: sample.severity, dueMs: 100 }]);
  await expectWarningText(alerts[0], sample);
});

it("stacks on the last Demon's Claw target unless the player is stunned in the stack", () => {
  const run = driver();
  run.log(100, combatInput.cast("857A", boss, other));
  expect(run.log(7200, combatInput.cast("857B", boss, boss)).alerts).toMatchObject([
    { messageKey: "global.stackOnPlayer", values: { player: other.name }, severity: "alert" },
  ]);
  run.log(10000, combatInput.action("857B", boss));

  run.log(56800, combatInput.cast("857A", boss, player));
  expect(run.log(63900, combatInput.cast("857B", boss, boss)).alerts).toEqual([]);
  run.log(67000, combatInput.action("857B", boss, { targetIndex: 1, targetCount: 8 }));
  expect(run.log(125700, combatInput.cast("857B", boss, boss)).alerts).toMatchObject([
    { messageKey: "global.stackMarker", severity: "alert" },
  ]);
});

it.each([
  { seen: "cast", atMs: 7200, input: combatInput.cast("857B", boss, boss) },
  {
    seen: "impact",
    atMs: 10000,
    input: combatInput.action("857B", boss, { targetIndex: 1, targetCount: 8 }),
  },
])("clears the Wave Cannon target when only its $seen is observed", ({ atMs, input }) => {
  const run = driver();
  run.log(100, combatInput.cast("857A", boss, player));
  expect(run.log(atMs, input).alerts).toEqual([]);
  expect(run.log(63900, combatInput.cast("857B", boss, boss)).alerts).toMatchObject([
    { messageKey: "global.stackMarker", severity: "alert" },
  ]);
});

it.each([
  { observedImpact: true, flameAtMs: 600 },
  { observedImpact: false, flameAtMs: 1100 },
])(
  "uses Cool Flame only for its Demonic Dive (impact observed: $observedImpact)",
  ({ observedImpact, flameAtMs }) => {
    const run = driver();
    run.log(100, marker("003E", other));
    run.log(flameAtMs, marker("0017", player));
    expect(run.tick(1100).alerts).toEqual([]);
    run.log(2000, combatInput.action("855E", boss));
    if (observedImpact) {
      run.log(2900, combatInput.action("855F", boss));
    }

    run.log(61900, marker("003E", player));
    run.log(62400, marker("0017", other));
    expect(run.tick(62899).alerts).toEqual([]);
    expect(run.tick(62900).alerts).toMatchObject([
      { messageKey: "global.stackOnYou", severity: "alert", dueMs: 62900 },
    ]);
  },
);

it("keeps the Cool Flame veto for duplicate Demonic Dive marker rows", () => {
  const run = driver();
  run.log(100, marker("0017", player));
  run.log(200, marker("003E", other));
  run.log(400, marker("003E", other));
  expect(run.tick(1200).alerts).toEqual([]);
  expect(run.tick(1400).alerts).toEqual([]);
});

it("rebuilds Broken Seal assignments after each resolution and delays the color cue two seconds", async () => {
  const run = driver();
  const linkedFire = run.log(100, tether("0005", other, player)).alerts;
  expect(linkedFire).toMatchObject([{ severity: "alert", dueMs: 100 }]);
  await expectWarningText(linkedFire[0], { en: "Tethered with Other", ko: "선 연결 Other" });
  run.log(200, combatInput.gain("477", boss, player, "00", 60));
  expect(run.tick(2199).alerts).toEqual([]);
  const fire = run.tick(2200).alerts;
  expect(fire).toMatchObject([{ severity: "info", dueMs: 2200 }]);
  await expectWarningText(fire[0], { en: "Fire on you", ko: "불" });
  const firstSeal = run.log(41000, combatInput.cast("857D", boss)).alerts;
  expect(firstSeal).toMatchObject([{ severity: "alert" }]);
  await expectWarningText(firstSeal[0], { en: "Fire towers with Other", ko: "불 기둥 +Other" });
  run.log(45100, combatInput.action("857D", boss, { targetIndex: 2, targetCount: 8 }));

  const linkedIce = run.log(66900, tether("0008", player, another)).alerts;
  await expectWarningText(linkedIce[0], { en: "Tethered with Another", ko: "선 연결 Another" });
  run.log(67000, combatInput.gain("478", boss, player, "00", 60));
  const ice = run.tick(69000).alerts;
  await expectWarningText(ice[0], { en: "Ice on you", ko: "얼음" });
  const secondSeal = run.log(108900, combatInput.cast("857D", boss)).alerts;
  await expectWarningText(secondSeal[0], {
    en: "Ice towers with Another",
    ko: "얼음 기둥 +Another",
  });
});

it.each([
  {
    seen: "cast",
    atMs: 41000,
    input: combatInput.cast("857D", boss),
    alerts: [{ messageKey: "sealFire", values: { buddy: other.name }, severity: "alert" }],
  },
  {
    seen: "impact",
    atMs: 45100,
    input: combatInput.action("857D", boss, { targetIndex: 2, targetCount: 8 }),
    alerts: [],
  },
])("clears a Broken Seal assignment when only its $seen is observed", ({ atMs, input, alerts }) => {
  const run = driver();
  run.log(100, tether("0005", other, player));
  run.log(200, combatInput.gain("477", boss, player, "00", 60));
  run.tick(2200);
  expect(run.log(atMs, input).alerts).toMatchObject(alerts);

  run.log(67000, combatInput.gain("478", boss, player, "00", 60));
  run.tick(69000);
  expect(run.log(108900, combatInput.cast("857D", boss)).alerts).toMatchObject([
    { messageKey: "checkSeal", severity: "alert" },
  ]);
});
