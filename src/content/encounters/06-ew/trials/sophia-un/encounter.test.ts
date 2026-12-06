import { combatInput } from "$project/tests/helpers/combat-input";
import { type Session, encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { alertPresentation } from "$src/engine/alert-presentation";
import { content } from "$src/engine/content";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { definitions } from "$src/resources/protocol/log-lines";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const sophia = { id: "40000001", name: "Sophia" };
const first = { id: "40000002", name: "The First Demiurge" };
const second = { id: "40000003", name: "The Second Demiurge" };
const third = { id: "40000004", name: "The Third Demiurge" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const cloneSpawns = [
  { id: "40000010", name: "Aion Teleos", x: -10, y: -9 },
  { id: "40000011", name: "Aion Teleos", x: 10, y: -9 },
  { id: "40000012", name: "Aion Teleos", x: -10, y: 9 },
  { id: "40000013", name: "Aion Teleos", x: 10, y: 9 },
] as const;
const actionFields = definitions.find(({ type }) => type === "21")?.fields;

function registered() {
  const registration = registry.find(({ id }) => id === "ew-trial-sophia-un");
  if (registration === undefined) {
    throw new Error("Missing Sophia Unreal");
  }
  return registration;
}

function driver(job: number = jobIds.DRG) {
  const run = encounterDriver(registered(), "sophia-un");
  run.next(combatInput.zone(1, 0, "461"));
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

function cloneRow(source: typeof sophia, x: number, y: number, removed = false) {
  const type = removed ? "RemoveCombatant 04" : "AddCombatant 03";
  return `${type}:${source.id}:${source.name}:00:64:0000:00::0:0:100:100:0:0:0:0:${x}:${y}:0:0`;
}

function tether(source: typeof sophia, id: string) {
  return `Tether 23:${source.id}:${source.name}:${sophia.id}:${sophia.name}:0000:0000:${id}:0000:0000:0000`;
}

function scale(offset: number) {
  return { name: "Sophia", id: (0x40001000 + offset).toString(16) };
}

function scaleSetup() {
  if (actionFields === undefined || !("x" in actionFields) || !("y" in actionFields)) {
    throw new Error("Missing Ability source position fields");
  }
  const fields = combatInput.action("7DA2", scale(3)).split("|");
  fields[actionFields.x] = "-55.0637";
  fields[actionFields.y] = "3.523648";
  return fields.join("|");
}

function eventNames(run: ReturnType<typeof driver>) {
  const document = run.session.structured?.frame.document;
  if (document === undefined) {
    throw new Error("Missing Sophia timeline");
  }
  const events = timelinePlan.byId(document);
  return run.upcoming().map(({ id, remainingMs }) => [events.get(id)?.name, remainingMs]);
}

function visibleAlerts(frame: Session) {
  return [...alertPresentation.apply([], frame.alertChanges).visible, ...frame.alerts];
}

async function warningTexts(frame: Session) {
  const translator = await content.createI18n("en", registered().catalogs);
  return visibleAlerts(frame).map(({ messageKey, values, severity, durationMs }) => ({
    text: content.translate(translator, messageKey, { language: "en", values }).text ?? "",
    severity,
    durationMs,
  }));
}

it.each([
  [combatInput.cast("7DAA", sophia), "global.awayFromFront", "alert"],
  [combatInput.cast("7DA6", sophia), "global.getUnder", "info"],
  [combatInput.cast("7DA8", sophia), "global.getOut", "alert"],
  [combatInput.cast("7DB0", second), "global.lookAwayFrom", "alert"],
  [combatInput.cast("7DBE", sophia, player), "global.tankBusterOnYou", "alert"],
  [combatInput.cast("7DBE", sophia, other), "global.tankSwap", "alarm"],
])("preserves the direct warning for %s", (line, messageKey, severity) => {
  expect(driver(jobIds.PLD).log(100, line).alerts).toMatchObject([
    { messageKey, severity, dueMs: 100 },
  ]);
});

it.each([
  [combatInput.cast("7DB2", third), "Get behind lancer"],
  [combatInput.cast("7D9F", first, player), "Infusion on YOU"],
  [combatInput.cast("7D9F", first, other), "Infusion on Other"],
])("preserves the rendered direct call for %s", async (line, text) => {
  const run = driver();
  expect(await warningTexts(run.log(100, line))).toMatchObject([{ text, severity: "info" }]);
});

it("keeps the opening leads and syncs the clone wave and intermission normally", () => {
  const run = driver();
  run.log(0, "260 104:0:1:0:1");
  expect(eventNames(run)).toContainEqual(["Thunder II", 12000]);
  expect(run.tick(17399).alerts).toEqual([]);
  expect(run.tick(17400).alerts).toMatchObject([
    { messageKey: "global.knockback", severity: "alert", dueMs: 17400 },
  ]);
  const clone = { id: "40000010", name: "Aion Teleos" };
  run.log(50000, cloneRow(clone, 10, -9));
  expect(eventNames(run)).toContainEqual(["Thunder II/III", 7600]);
  expect(eventNames(run)).toContainEqual(["Execute", 23800]);

  // The clone sync moved the pull clock six seconds earlier than wall time.
  // Cloudy Heavens at this time is still inside the source's before-only window.
  run.log(100000, combatInput.action("7DB8", sophia));
  expect(eventNames(run)).toContainEqual(["Horizontal Kenoma/Vertical Kenoma", 10300]);
});

it.each([false, true])(
  "anchors the unique Scales return with the opening observed: %s",
  (observed) => {
    const run = driver();
    if (observed) {
      run.log(0, "260 104:0:1:0:1");
      run.log(100000, combatInput.action("7DB8", sophia));
    }
    const returnAt = observed ? 190000 : 5000;
    run.log(returnAt, combatInput.action("7D9C", sophia, { targetIndex: 1, targetCount: 2 }));
    expect(eventNames(run)).toContainEqual(["The Scales Of Wisdom", 17500]);
    expect(eventNames(run)).toContainEqual(["Quasar (Snapshot)", 30800]);
    const bait = returnAt + 24800;
    expect(run.tick(bait - 1).alerts).toEqual([]);
    expect(run.tick(bait).alerts).toMatchObject([{ severity: "info", dueMs: bait }]);
  },
);

it.each([false, true])("keeps the upcoming rotation on the observed Execute clock: %s", (seen) => {
  const run = driver();
  run.log(5000, combatInput.action("7D9C", sophia));
  const executeAt = 5000 + (639000 - 250000);
  if (seen) {
    run.log(executeAt, combatInput.action("7DA4", sophia, { targetIndex: 1, targetCount: 2 }));
  } else {
    run.tick(executeAt);
  }
  expect(eventNames(run)).toContainEqual(["Cintamani x3", seen ? 8800 : 11900]);
  expect(run.failures).toEqual([]);
});

it("uses the clone tether order for Execute and clears quadrants after its resolved hit", async () => {
  const run = driver();
  const [northwest, northeast, southwest, southeast] = cloneSpawns;
  const execute = combatInput.cast("7DA4", sophia, undefined, { castTimeSeconds: 2.7 });
  const decisions = [
    {
      start: 1000,
      thunder: [northwest, northeast],
      aero: [southwest, southeast],
      expected: /Northwest.*Northeast|NW.*NE/i,
    },
    {
      start: 50000,
      thunder: [southwest, southeast],
      aero: [northwest, northeast],
      expected: /Southwest.*Southeast|SW.*SE/i,
    },
  ].map(({ start, thunder, aero, expected }) => {
    for (const [index, clone] of cloneSpawns.entries()) {
      run.log(start + index, cloneRow(clone, clone.x, clone.y));
    }
    expect(run.log(start + 100, combatInput.action("7D9D", sophia)).alerts).toMatchObject([
      { severity: "info" },
    ]);
    run.log(start + 1000, combatInput.cast("7DA5", northwest));
    for (const clone of thunder) {
      run.log(start + 1500, tether(clone, "002D"));
    }
    for (const clone of aero) {
      run.log(start + 3000, tether(clone, "002D"));
    }
    const warning = run.log(start + 7000, execute);
    run.log(start + 9700, combatInput.action("7DA4", sophia, { targetIndex: 1, targetCount: 2 }));
    for (const clone of cloneSpawns) {
      run.log(start + 10000, cloneRow(clone, clone.x, clone.y, true));
    }
    expect(run.log(start + 14699, combatInput.action("7D9D", sophia)).alerts).toMatchObject([
      { messageKey: "avoidHeadLaser" },
    ]);
    run.tick(start + 14700);
    expect(run.log(start + 14800, combatInput.action("7D9D", sophia)).alerts).toEqual([]);
    return { warning, expected };
  });
  await Promise.all(
    decisions.map(async ({ warning, expected }) => {
      const alerts = await warningTexts(warning);
      expect(alerts).toMatchObject([{ severity: "alert", durationMs: 2700 }]);
      expect(alerts[0]?.text).toMatch(expected);
    }),
  );
  expect(run.failures).toEqual([]);
});

it.each([
  { label: "complete wave", extraTethers: [cloneSpawns[3]], safe: "NW" },
  {
    label: "complete wave with unrelated tether",
    extraTethers: [cloneSpawns[3], other],
    safe: "NW",
  },
  { label: "omitted Aero", extraTethers: [], safe: undefined },
  { label: "duplicated Aero", extraTethers: [cloneSpawns[2]], safe: undefined },
  { label: "unrelated tether replacing Aero", extraTethers: [other], safe: undefined },
])(
  "requires four distinct clone tethers before naming the safe quadrant ($label)",
  ({ extraTethers, safe }) => {
    const run = driver();
    const [northwest, northeast, southwest] = cloneSpawns;
    for (const clone of cloneSpawns) {
      run.log(100, cloneRow(clone, clone.x, clone.y));
    }
    run.log(300, tether(northwest, "002D"));
    run.log(400, combatInput.cast("7DA5", northwest));
    for (const clone of [northeast, southwest, ...extraTethers]) {
      run.log(2000, tether(clone, "002D"));
    }
    const execute = run.log(5000, combatInput.cast("7DA4", sophia));
    const alerts =
      safe === undefined ? [] : [{ messageKey: "executeSingle", values: { first: safe } }];
    expect(visibleAlerts(execute)).toMatchObject(alerts);
    expect(
      execute.ruleTrace.filter(({ reason }) => reason === "insufficientEvidence"),
    ).toHaveLength(safe === undefined ? 1 : 0);
  },
);

it("recovers Quasar after the clones disappear without either Execute row", async () => {
  const run = driver();
  for (const clone of cloneSpawns) {
    run.log(100, cloneRow(clone, clone.x, clone.y));
  }
  run.log(200, scaleSetup());
  for (const clone of cloneSpawns) {
    run.log(20000, cloneRow(clone, clone.x, clone.y, true));
  }
  expect(run.log(45000, combatInput.action("7D9D", sophia)).alerts).toEqual([]);
  for (const offset of [4, 5, 0]) {
    run.log(46000, tether(scale(offset), "0011"));
  }
  expect(await warningTexts(run.tick(46500))).toMatchObject([{ text: "Go East (Soft Tilt)" }]);
});

it("announces the unequal Quasar split from tethers and an equal split from the blue cast", async () => {
  const run = driver();
  run.log(100, scaleSetup());
  for (const offset of [4, 5, 0]) {
    run.log(200, tether(scale(offset), "0011"));
  }
  expect(run.tick(699).alerts).toEqual([]);
  expect(await warningTexts(run.tick(700))).toMatchObject([
    { text: "Go East (Soft Tilt)", severity: "alert", durationMs: 12000 },
  ]);
  expect(visibleAlerts(run.log(800, combatInput.cast("7DA3", scale(0))))).toEqual([]);
  run.log(12000, combatInput.action("7DA3", scale(0)));

  run.log(20000, tether(scale(0), "0011"));
  run.log(20001, tether(scale(4), "0011"));
  expect(run.tick(20500).alerts).toEqual([]);
  expect(await warningTexts(run.log(21000, combatInput.cast("7DA3", scale(4))))).toMatchObject([
    { text: "Go West (Hard Tilt)", severity: "alert", durationMs: 10000 },
  ]);
  expect(run.failures).toEqual([]);
});

it.each([
  { label: "one-sided tether set", observedSetup: true, otherScale: 4 },
  { label: "setup unobserved", observedSetup: false, otherScale: 0 },
  { label: "tether outside the scale map", observedSetup: true, otherScale: 8 },
])("does not invent a Quasar direction or throw with $label", ({ observedSetup, otherScale }) => {
  const run = driver();
  if (observedSetup) {
    run.log(100, scaleSetup());
  }
  run.log(200, tether(scale(otherScale), "0011"));
  run.log(201, tether(scale(4), "0011"));
  const decision = run.tick(700);
  expect(visibleAlerts(decision)).toEqual([]);
  expect(decision.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
  expect(visibleAlerts(run.log(2100, combatInput.cast("7DA3", scale(4))))).toEqual([]);
  expect(run.failures).toEqual([]);
});

it("keeps collecting actual tether evidence after the 500ms decision", async () => {
  const run = driver();
  run.log(100, scaleSetup());
  run.log(200, tether(scale(0), "0011"));
  expect(visibleAlerts(run.tick(700))).toEqual([]);
  run.log(750, tether(scale(4), "0011"));
  expect(await warningTexts(run.log(800, combatInput.cast("7DA3", scale(4))))).toMatchObject([
    { text: "Go West (Hard Tilt)", durationMs: 10000 },
  ]);
});

it("replaces and voices the early Quasar warning when the blue cast disproves it", async () => {
  const run = driver();
  run.log(100, scaleSetup());
  for (const offset of [0, 1, 4]) {
    run.log(200, tether(scale(offset), "0011"));
  }
  const early = run.tick(700);
  expect(await warningTexts(early)).toMatchObject([{ text: "Go West (Soft Tilt)" }]);
  const unrelated = run.log(750, combatInput.cast("7DA3", scale(8)));
  expect(unrelated.alertChanges).toEqual([]);
  expect(unrelated.alerts).toEqual([]);

  const corrected = run.log(800, combatInput.cast("7DA3", scale(0)));
  expect(alertPresentation.apply(visibleAlerts(early), corrected.alertChanges).visible).toEqual([]);
  expect(corrected.alerts).toMatchObject([{ speechKey: "tiltCorrection" }]);
  expect(await warningTexts(corrected)).toMatchObject([{ text: "Correction, go East" }]);

  const korean = await content.createI18n("ko", registered().catalogs);
  expect(content.translate(korean, "tiltCorrection", { values: { side: "east" } }).text).toBe(
    "정정, 동쪽으로",
  );
  expect(visibleAlerts(run.log(900, combatInput.cast("7DA3", scale(0))))).toEqual([]);
});

it.each([
  { tethers: [4, 5, 6, 0], messages: [] },
  { tethers: [4, 5, 6, 7, 0, 1], messages: [{ messageKey: "tiltHard", values: { side: "east" } }] },
])(
  "distinguishes meteors from hard tilt at the same-time blue cast ($tethers)",
  ({ tethers, messages }) => {
    const run = driver();
    run.log(100, scaleSetup());
    for (const offset of tethers) {
      run.log(200, tether(scale(offset), "0011"));
    }
    const atCast = run.log(700, combatInput.cast("7DA3", scale(0)));
    const atDeadline = run.tick(700);
    expect([...visibleAlerts(atCast), ...visibleAlerts(atDeadline)]).toMatchObject(messages);
    expect([...atCast.ruleTrace, ...atDeadline.ruleTrace]).not.toContainEqual(
      expect.objectContaining({ reason: "insufficientEvidence" }),
    );
    expect(run.failures).toEqual([]);
  },
);
