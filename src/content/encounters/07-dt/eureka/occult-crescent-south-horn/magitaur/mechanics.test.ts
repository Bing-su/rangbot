import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-eureka-occult-crescent-south-horn");
if (registration === undefined) {
  throw new Error("Missing South Horn");
}
const southHorn = registration;
const magitaur = { id: "40000001", name: "Magitaur" };
const lance = { id: "40000002", name: "Luminous Lance" };
const local = { id: "10000009", name: "Player" };
const other = { id: "10000001", name: "Other" };

const dagger = (id: string, y: number) => `263 107:${id}:A261:672:${y}:0:0`;
const mark = (marker: string, id: string, name: string) =>
  `TargetIcon 1B:${id}:${name}:0000:0000:${marker}:0000:0000:0000`;
const localHit = (abilityId: string) => {
  const fields = combatInput.action(abilityId, magitaur).split("|");
  fields[6] = local.id;
  fields[7] = local.name;
  return fields.join("|");
};

function enter(strategy = "none", job = 19) {
  const run = encounterDriver(southHorn, "magitaur-mechanics", "en", {
    "dt-eureka-occult-crescent-south-horn.magitaurDaggers": strategy,
  });
  run.next(combatInput.zone(1, 0, "4E4"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: local.id,
    playerName: local.name,
    job,
  });
  return run;
}

it("identifies both dagger shapes, ignores unrecognized coordinates and uses separate flipped-Y speech", async () => {
  const run = enter();
  expect(run.log(100, dagger("40000300", -675)).alerts).toEqual([]);
  const [alert] = run.log(110, dagger("40000301", -689.963)).alerts;
  expect(alert).toMatchObject({ messageKey: "daggersFlipped", speechKey: "daggersFlippedSpeech" });
  expect(run.log(120, dagger("40000302", -642.11)).alerts).toEqual([]);
  expect(run.log(2000, dagger("40000303", -705.435)).alerts).toMatchObject([
    { messageKey: "daggersY", dueMs: 2000 },
  ]);
  const ko = await content.createI18n("ko", southHorn.catalogs);
  const en = await content.createI18n("en", southHorn.catalogs);
  expect(content.translate(ko, "daggersFlipped")).toMatchObject({ text: "⅄ 단검" });
  expect(content.translate(en, "daggersFlippedSpeech")).toMatchObject({
    text: "Flipped Y Daggers",
  });
});

it.each([
  { y: -642.11, key: "daggersStartLetters" },
  { y: -658.071, key: "daggersStartNumbers" },
])("calls '$key' with the BAP strategy", ({ y, key }) => {
  const run = enter("bap");
  expect(run.log(100, dagger("40000300", y)).alerts).toMatchObject([{ messageKey: key }]);
});

it.each([
  { job: 19, key: "magitaurFuryTank" },
  { job: 24, key: "magitaurFuryParty" },
  { job: 0, key: "magitaurFury" },
])("selects '$key' for Forked Fury with job $job", ({ job, key }) => {
  const run = enter("none", job);
  expect(run.log(100, combatInput.cast("A265", magitaur)).alerts).toMatchObject([
    { messageKey: key },
  ]);
});

it("warns for canister color at receipt and raidwide and staff at the original delays", () => {
  const run = enter();
  const canisters = combatInput.cast("A25B", magitaur).replace(":1.50:", ":18.70:");
  expect(run.log(1000, canisters).alerts).toMatchObject([{ messageKey: "magitaurBlueCanisters" }]);
  expect(run.tick(14699).alerts).toEqual([]);
  expect(run.tick(14700).alerts).toMatchObject([{ messageKey: "global.aoe", dueMs: 14700 }]);
  run.log(20000, combatInput.action("A25E", magitaur));
  run.log(20100, combatInput.action("A25E", magitaur));
  expect(run.tick(28499).alerts).toEqual([]);
  expect(run.tick(28500).alerts).toMatchObject([
    { messageKey: "magitaurStaffLineStack", dueMs: 28500 },
  ]);
  expect(run.tick(28600).alerts).toEqual([]);
});

it("recovers Rune Axe and keeps its two overlapping personal assignments independent", () => {
  const run = enter();
  run.log(1000, combatInput.action("A24F", magitaur));
  expect(run.session.structured?.frame.phaseId).toBe("magitaur/staff-end");
  expect(run.log(2000, combatInput.gain("10F0", magitaur, local, "00", 13)).alerts).toMatchObject([
    { messageKey: "runeFirstSmall", severity: "info" },
  ]);
  expect(run.log(2200, combatInput.gain("10F1", magitaur, local, "00", 21)).alerts).toMatchObject([
    { messageKey: "runeBigLater" },
  ]);
  expect(run.log(11100, combatInput.action("A251", magitaur)).alerts).toMatchObject([
    { messageKey: "runeStayThenIn", dueMs: 11100 },
  ]);
  run.log(14800, mark("023D", local.id, local.name));
  expect(run.log(15200, localHit("A250")).alerts).toMatchObject([{ messageKey: "runeInThenWall" }]);
  expect(run.log(15700, combatInput.cast("A24B", magitaur)).alerts).toEqual([]);
  expect(run.log(16400, combatInput.action("A24D", magitaur)).alerts).toMatchObject([
    { messageKey: "runeBigWall", dueMs: 16400 },
  ]);
  expect([
    ...run.log(16500, combatInput.action("A24E", magitaur)).alerts,
    ...run.log(22900, localHit("A250")).alerts,
  ]).toEqual([]);
});

it("collects distinct Rune Axe marks while tolerating an out-of-order second volley", async () => {
  const run = enter();
  run.log(1000, combatInput.action("A24F", magitaur));
  expect(run.log(3100, mark("023D", other.id, other.name)).alerts).toMatchObject([
    { messageKey: "runeFirstBigTarget", values: { player: "Other" } },
  ]);
  expect(run.log(7000, mark("0159", other.id, other.name)).alerts).toEqual([]);
  expect(run.log(7010, mark("0159", other.id, other.name)).alerts).toEqual([]);
  run.log(7020, mark("0159", "10000002", "First"));
  expect(run.log(7030, mark("0159", "10000003", "Second")).alerts).toMatchObject([
    {
      messageKey: "runeFirstSmallTargets",
      values: { first: "Other", second: "First", third: "Second" },
    },
  ]);
  run.log(11100, combatInput.action("A251", magitaur));
  run.log(14900, mark("0159", "10000002", "First"));
  run.log(14910, mark("0159", "10000003", "Second"));
  expect(run.log(14920, mark("023D", other.id, other.name)).alerts).toMatchObject([
    {
      messageKey: "runeSecondTargets",
      values: { first: "Other", second: "First", third: "Second" },
    },
  ]);
  const [alert] = run.log(16600, combatInput.action("A24E", magitaur)).alerts;
  expect(alert).toMatchObject({ messageKey: "runeAvoidSmallTargets" });
  const ko = await content.createI18n("ko", southHorn.catalogs);
  expect(
    content.translate(ko, "runeAvoidSmallTargets", { values: alert?.values ?? {} }),
  ).toMatchObject({
    text: "네모 칸 안에서 First, Second 피하기",
  });
});

it("warns at the Lanceblow cast if the Rune Axe preview was missed", () => {
  const run = enter();
  run.log(1000, combatInput.action("A24F", magitaur));
  expect(run.log(15700, combatInput.cast("A24B", magitaur)).alerts).toMatchObject([
    { messageKey: "magitaurIn", dueMs: 15700 },
  ]);
});

it("omits unobserved second rune assignments from the personal dodge warning", () => {
  const run = enter();
  run.log(1000, combatInput.action("A24F", magitaur));
  run.log(15200, combatInput.action("A250", magitaur));
  expect(run.log(15250, localHit("A250")).alerts).toMatchObject([{ messageKey: "magitaurIn" }]);
  expect(run.log(15300, localHit("A250")).alerts).toEqual([]);
});

it.each([
  [0, false],
  [1100, true],
])(
  "announces the observed Lancelight sequence with an offset of %i ms and Holy IV first: %s",
  (offset, holyIvFirst) => {
    const run = enter();
    run.log(1000, combatInput.action("A255", magitaur));
    const warnings = new Map([
      [1, "lanceNortheastOff"],
      [4, "lanceNortheastOn"],
      [5, "lanceSouthOff"],
      [8, "lanceSouthOn"],
      [9, "lanceNorthwestOff"],
      [12, "magitaurOut"],
    ]);
    for (let number = 1; number <= 12; number += 1) {
      const at = 15100 + (number - 1) * 2000 + offset;
      const warning = warnings.get(number);
      const holyIv = number === 3 || number === 7 || number === 11;
      if (holyIv && holyIvFirst) {
        run.log(at, combatInput.action("A257", magitaur));
      }
      expect(run.log(at, combatInput.action("A256", lance)).alerts).toMatchObject(
        warning === undefined ? [] : [{ messageKey: warning, dueMs: at }],
      );
      if (holyIv && !holyIvFirst) {
        run.log(at, combatInput.action("A257", magitaur));
      }
    }
  },
);

it("counts Lancelight without the Holy Lance impact and clears its count on arena unseal", () => {
  const run = enter();
  expect(run.log(15100, combatInput.action("A256", lance)).alerts).toMatchObject([
    { messageKey: "lanceNortheastOff", dueMs: 15100 },
  ]);
  run.log(23000, "SystemLogMessage 29:00:7DE:00:00:00");
  expect(run.log(40000, combatInput.action("A256", lance)).alerts).toMatchObject([
    { messageKey: "lanceNortheastOff", dueMs: 40000 },
  ]);
});

it("recovers Holy Lance and uses Holy IV to rejoin after missed Lancelight observations", () => {
  const run = enter();
  run.log(1000, combatInput.action("A255", magitaur));
  expect(run.session.structured?.frame.phaseId).toBe("magitaur/staff-end");
  expect(run.log(2000, combatInput.gain("10F2", magitaur, local, "00", 25)).alerts).toMatchObject([
    { messageKey: "lanceStackMedium", durationMs: 25000 },
  ]);
  expect(run.log(2050, combatInput.gain("10F2", magitaur, local, "00", 25)).alerts).toEqual([]);
  expect(run.log(15100, combatInput.action("A256", lance)).alerts).toMatchObject([
    { messageKey: "lanceNortheastOff", dueMs: 15100 },
  ]);
  expect(run.log(15200, combatInput.action("A256", lance)).alerts).toEqual([]);
  run.log(19100, combatInput.action("A257", magitaur));
  run.log(19100, combatInput.action("A256", lance));
  expect(run.log(21100, combatInput.action("A256", lance)).alerts).toMatchObject([
    { messageKey: "lanceNortheastOn", dueMs: 21100 },
  ]);
  expect(run.log(23100, combatInput.action("A256", lance)).alerts).toMatchObject([
    { messageKey: "lanceSouthOff", dueMs: 23100 },
  ]);
  run.log(27100, combatInput.action("A257", magitaur));
  run.log(27100, combatInput.action("A256", lance));
  run.log(29100, combatInput.action("A256", lance));
  run.log(31100, combatInput.action("A256", lance));
  run.log(35100, combatInput.action("A257", magitaur));
  run.log(35100, combatInput.action("A256", lance));
  expect(run.log(37100, combatInput.action("A256", lance)).alerts).toMatchObject([
    { messageKey: "magitaurOut", dueMs: 37100 },
  ]);
});
