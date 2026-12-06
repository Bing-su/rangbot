import { combatInput } from "$project/tests/helpers/combat-input";
import { type Driver, encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const silkie = { id: "40000001", name: "Silkie" };
const shadowcaster = { id: "40000081", name: "Shadowcaster Zeless Gah" };
const player = { id: "10000001", name: "Player" };
const brand = { id: "40000084", name: "Infern Brand" };
const puffs = [
  { id: "40000010", name: "Silken Puff", x: -335, y: -160, effect: "CE9" },
  { id: "40000011", name: "Silken Puff", x: -340, y: -150, effect: "CEA" },
  { id: "40000012", name: "Silken Puff", x: -330, y: -150, effect: "CE9" },
] as const;

const difficulties = [
  { suffix: "", zone: "433", freshPuff: "7766", right: "7751", mirages: ["765A", "7659"] },
  { suffix: "-savage", zone: "434", freshPuff: "7789", right: "7774", mirages: ["779C", "779B"] },
] as const;
type Difficulty = (typeof difficulties)[number];

function runTest({ suffix, zone }: Difficulty) {
  const registration = registry.find(
    ({ id }) => id === "ew-dungeon-another-sildihn-subterrane" + suffix,
  );
  if (registration === undefined) {
    throw new Error("Missing Another Sil'dihn Subterrane");
  }
  const run = encounterDriver(registration, "criterion-test");
  run.next(combatInput.zone(1, 0, zone));
  run.log(0, "260 104:0:0:1:0");
  return run;
}

it.each(difficulties)(
  "uses the unaffected puff in the first stack path for $zone",
  (difficulty) => {
    const run = runTest(difficulty);
    run.log(1000, combatInput.cast(difficulty.freshPuff, silkie));
    for (const [i, puff] of puffs.entries()) {
      const at = 1010 + i * 10;
      run.log(
        at,
        `AddCombatant 03:${puff.id}:${puff.name}:00:64:0000:00::0:1:1:1:0:0:0:0:${puff.x}:${puff.y}:0:0`,
      );
      run.log(at + 1, combatInput.gain(puff.effect, silkie, puff));
    }
    run.log(2000, combatInput.cast(difficulty.right, silkie));
    run.tick(10999);
    expect(run.alerts.some(({ messageKey }) => messageKey === "puffStack")).toBe(false);
    run.tick(11000);
    expect(run.alerts).toContainEqual(
      expect.objectContaining({
        messageKey: "puffStack",
        values: { first: "SE", second: "N" },
        dueMs: 11000,
        durationMs: 8000,
      }),
    );
    expect(run.failures).toEqual([]);
  },
);

it("uses the source's generic stack call when the unaffected puff is missing", () => {
  const difficulty = difficulties[0];
  const run = runTest(difficulty);
  run.log(1000, combatInput.cast(difficulty.freshPuff, silkie));
  run.log(2000, combatInput.cast(difficulty.right, silkie));
  run.tick(11000);
  expect(run.alerts).toContainEqual(
    expect.objectContaining({ messageKey: "puffStackFallback", dueMs: 11000 }),
  );
});

it.each(difficulties)("pairs two mirage rushes in $zone", (difficulty) => {
  const run = runTest(difficulty);
  const [first, second] = difficulty.mirages;
  const mirage = "Gladiator of Mirage";
  run.log(
    1000,
    `StartsCasting 14:40000020:${mirage}:${first}:Rush of Might:E0000000::10.20:-20:-278:0:0`,
  );
  expect(run.alerts).toEqual([]);
  run.log(
    1200,
    `StartsCasting 14:40000021:${mirage}:${second}:Rush of Might:E0000000::10.20:-40:-278:0:0`,
  );
  expect(run.alerts).toContainEqual(expect.objectContaining({ messageKey: "rushLeft3Right2" }));
  expect(run.failures).toEqual([]);
});

it("waits through vulnerability before calling the alternate brand color", () => {
  const run = runTest(difficulties[0]);
  run.log(1, `ChangePrimaryPlayer 02:${player.id}:${player.name}`);
  for (const at of [100, 1000]) {
    run.log(at, combatInput.cast("7491", shadowcaster));
  }
  for (const [index, id] of ["40000090", "40000091", "40000092"].entries()) {
    run.log(
      1010 + index * 10,
      `AddCombatant 03:${id}:Arcane Font:00:64:0000:00::0:1:1:1:0:0:0:0:300:-100:0:0`,
    );
  }
  run.log(1050, combatInput.gain("CC5", shadowcaster, player, "00", 40));
  run.tick(1250);
  const loss = (count: string) =>
    `StatusRemove 1E:95D:Effect:0.00:${shadowcaster.id}:${shadowcaster.name}:${brand.id}:${brand.name}:${count}:50000:50000`;
  run.log(2200, loss("1C6"));
  expect(run.alerts).toContainEqual(
    expect.objectContaining({ messageKey: "cutBlue", dueMs: 2200, values: { num: 2 } }),
  );
  run.log(2300, combatInput.action("74B7", brand, { target: player }));
  run.log(9100, loss("1C2"));
  run.tick(10259);
  expect(run.alerts.some(({ messageKey }) => messageKey === "cutOrange")).toBe(false);
  run.tick(10260);
  expect(run.alerts).toContainEqual(
    expect.objectContaining({ messageKey: "cutOrange", dueMs: 10260, values: { num: 2 } }),
  );
  expect(run.failures).toEqual([]);
});

const visageDifficulties = [
  { difficulty: difficulties[0], hateful: "766E", accursed: "768D", gold: "766F", silver: "7670" },
  { difficulty: difficulties[1], hateful: "77B0", accursed: "77BE", gold: "77B1", silver: "77B2" },
];

function visageBeams(
  run: Driver,
  atMs: number,
  gold: string,
  silver: string,
  omitWestBeam = false,
) {
  const faces = [
    { x: -35, y: -276, heading: Math.PI / 2 },
    { x: -35, y: -256, heading: -Math.PI / 2 },
    { x: -50, y: -271, heading: 0 },
    { x: -30, y: -271, heading: 0 },
  ];
  for (const [index, { x, y, heading }] of faces.entries()) {
    const source = `400000${10 + index}:Hateful Visage`;
    const cast = (ability: string) =>
      `StartsCasting 14:${source}:${ability}:Flame:E0000000::4.00:${x}:${y}:0:${heading}`;
    const at = atMs + index * 10;
    run.log(at, cast(gold));
    run.log(at + 1, cast(index === 0 && omitWestBeam ? gold : silver));
  }
  return run.tick(atMs + 300);
}

it.each(visageDifficulties)(
  "requires all four pairs of Visage beams in $difficulty.zone",
  ({ difficulty, hateful, gold, silver }) => {
    function replay(omitWestBeam: boolean) {
      const gladiator = { id: "40000001", name: "Gladiator of Sil'dih" };
      const run = runTest(difficulty);
      run.log(1, `ChangePrimaryPlayer 02:${player.id}:${player.name}`);
      run.log(136600, combatInput.cast(hateful, gladiator));
      return visageBeams(run, 146700, gold, silver, omitWestBeam).alerts;
    }
    expect(replay(false)).toMatchObject([
      { messageKey: "neitherFate", values: { loc: "insideSW" } },
    ]);
    expect(replay(true)).toMatchObject([{ messageKey: "neitherFate", values: { loc: "unknown" } }]);
  },
);

it.each(visageDifficulties)(
  "requires a complete individual Fate assignment even with all eight beams in $difficulty.zone",
  ({ difficulty, accursed, gold, silver }) => {
    function replay(effects: readonly (readonly [string, string])[], omitCast = false) {
      const gladiator = { id: "40000001", name: "Gladiator of Sil'dih" };
      const run = runTest(difficulty);
      run.log(1, `ChangePrimaryPlayer 02:${player.id}:${player.name}`);
      run.log(1000, "SystemLogMessage 29:00:7DC:00:1088:00");
      if (!omitCast) {
        run.log(167600, combatInput.cast(accursed, gladiator, undefined, { castTimeSeconds: 5 }));
      }
      run.log(172600, combatInput.action(accursed, gladiator));
      for (const [index, [id, count]] of effects.entries()) {
        run.log(172610 + index, combatInput.gain(id, gladiator, player, count));
      }
      return visageBeams(run, 182700, gold, silver);
    }
    expect(
      replay([
        ["CDF", "01"],
        ["CE0", "01"],
      ]).alerts,
    ).toMatchObject([{ messageKey: "bothFates", values: { loc: "insideNE" } }]);
    expect(replay([["CDF", "02"]]).alerts).toMatchObject([
      { messageKey: "gildedFate", values: { loc: "outsideWNW" } },
    ]);
    const missing = [
      replay([["CDF", "01"]]),
      replay([["CE0", "01"]]),
      replay([]),
      replay([], true),
    ];
    for (const frame of missing) {
      expect(frame.alerts).toEqual([]);
      expect(frame.ruleTrace).toContainEqual(
        expect.objectContaining({ reason: "insufficientEvidence" }),
      );
    }
  },
);
