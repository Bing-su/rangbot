import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const ruminator = { id: "40000001", name: "Ruminator" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other Player" };

function hunt(mark: string, zone: string, logLanguage = "en") {
  const registration = registry.find(({ id }) => id === `ew-hunt-${mark}`);
  if (registration === undefined) {
    throw new Error(`Missing hunt: ${mark}`);
  }
  const run = encounterDriver(registration, `hunt-${mark}`, logLanguage);
  run.next(combatInput.zone(1, 0, zone));
  return { run, registration };
}

function combat(run: ReturnType<typeof hunt>["run"], at: number, active: boolean) {
  return run.log(at, active ? "260 104:0:1:0:1" : "260 104:0:0:0:1");
}

function trace(run: ReturnType<typeof hunt>["run"], offset = 0, omit?: number) {
  const observations = [
    [100, "68FA"],
    [200, "68FC"],
    [300, "68FD"],
    [400, "68FC"],
    [500, "68FD"],
  ] as const;
  for (const [at, ability] of observations) {
    if (at !== omit) {
      run.log(offset + at, combatInput.cast(ability, ruminator));
    }
  }
}

it("uses observed combat and both effect formats for Storsie’s aspect signals", () => {
  const { run } = hunt("storsie", "3BC", "ko");
  const storsie = { id: "40000001", name: "스토르시에" };
  expect(run.log(100, combatInput.action("6ADA", storsie)).alerts).toEqual([]);
  combat(run, 200, true);
  expect(run.log(300, combatInput.action("6ADA", storsie)).alerts).toMatchObject([
    { messageKey: "global.getBehind", dueMs: 300 },
  ]);
  const wind = combatInput.action("6ADB", storsie, { targetIndex: 1, targetCount: 3 });
  expect(run.log(400, wind).alerts).toMatchObject([{ messageKey: "global.getIn" }]);
  combat(run, 500, false);
  expect(run.log(600, combatInput.action("6ADC", storsie)).alerts).toEqual([]);
  expect(run.failures).toEqual([]);
});

it.each([
  ["6B7D", "missileOnYou", "missileOther", "missileUnknown"],
  ["6B7E", "ringOnYou", "ringOther", "ringUnknown"],
] as const)(
  "chooses Minerva's %s instructions only for an identified target",
  (ability, self, away, unknown) => {
    const { run } = hunt("minerva", "3BE");
    const minerva = { id: "40000001", name: "Minerva" };
    combat(run, 10, true);
    expect(run.log(20, combatInput.cast(ability, minerva, player)).alerts).toMatchObject([
      { messageKey: unknown, severity: "alert" },
    ]);
    run.log(30, `ChangePrimaryPlayer 02:${player.id}:${player.name}`);
    expect(run.log(40, combatInput.cast(ability, minerva, player)).alerts).toMatchObject([
      { messageKey: self, severity: "alarm" },
    ]);
    expect(run.log(50, combatInput.cast(ability, minerva, other)).alerts).toMatchObject([
      { messageKey: away, severity: "alert" },
    ]);
    expect(run.log(60, combatInput.cast(ability, minerva)).alerts).toMatchObject([
      { messageKey: unknown, severity: "alert" },
    ]);
    expect(
      run.log(70, combatInput.cast(ability, minerva, { ...other, name: "" })).alerts,
    ).toMatchObject([{ messageKey: away, severity: "alert" }]);
    expect(run.log(80, combatInput.cast(ability, minerva, minerva)).alerts).toMatchObject([
      { messageKey: unknown, severity: "alert" },
    ]);
    const zeroTarget = { id: "00000000", name: "" };
    expect(run.log(90, combatInput.cast(ability, minerva, zeroTarget)).alerts).toMatchObject([
      { messageKey: unknown, severity: "alert" },
    ]);
  },
);

it.each([
  ["68FE", ["out", "in", "out", "in"], ["6901", "6900", "6901"]],
  ["6923", ["in", "out", "in", "out"], ["6637", "6638", "6637"]],
] as const)(
  "warns after every nonfinal %s impact in arrival order on a complete Ruminator sequence",
  (opening, order, impacts) => {
    const { run } = hunt("ruminator", "3BF");
    trace(run);
    combat(run, 550, true);
    const [first, second, third, fourth] = order;
    expect(run.log(600, combatInput.cast(opening, ruminator)).alerts).toMatchObject([
      {
        messageKey: "sequence",
        severity: "info",
        durationMs: 5000,
        values: { first, second, third, fourth },
      },
      { messageKey: first === "in" ? "global.getIn" : "global.getOut", severity: "alert" },
    ]);
    const firstHit = combatInput.action(opening, ruminator, {
      actionSequence: "A1",
      targetIndex: 1,
      targetCount: 3,
    });
    expect(run.log(2000, firstHit).alerts).toMatchObject([
      { messageKey: second === "in" ? "global.getIn" : "global.getOut", severity: "info" },
    ]);
    const duplicate = combatInput.action(opening, ruminator, { actionSequence: "000000a1" });
    expect(run.log(3100, duplicate).alerts).toEqual([]);
    for (const [index, impact] of impacts.entries()) {
      run.log(3300 + index * 1300, combatInput.action(impact, ruminator));
    }
    expect(run.alerts.slice(2).map(({ messageKey, dueMs }) => [messageKey, dueMs])).toEqual([
      [second === "in" ? "global.getIn" : "global.getOut", 2000],
      [third === "in" ? "global.getIn" : "global.getOut", 3300],
      [fourth === "in" ? "global.getIn" : "global.getOut", 4600],
    ]);
    expect(run.failures).toEqual([]);
  },
);

it.each([100, 200, 300, 400, 500])(
  "withholds Ruminator's order when a trace cast at %s ms is omitted",
  (omit) => {
    const { run } = hunt("ruminator", "3BF");
    trace(run, 0, omit);
    combat(run, 550, true);
    expect(run.log(600, combatInput.cast("6923", ruminator)).alerts).toMatchObject([
      { messageKey: "global.dirUnknown" },
    ]);
    expect(run.log(2000, combatInput.action("6923", ruminator)).alerts).toEqual([]);
  },
);

it.each([
  ["68FE", "6901", "6900", "global.getIn"],
  ["6923", "6637", "6638", "global.getOut"],
] as const)(
  "recovers Ruminator's next dodge from %s when its cast is missing",
  (opening, repeatedHit, thirdHit, next) => {
    const { run } = hunt("ruminator", "3BF");
    trace(run);
    combat(run, 550, true);

    const first = combatInput.action(opening, ruminator, {
      actionSequence: "A1",
      targetIndex: 1,
      targetCount: 3,
    });
    expect(run.log(2000, first).alerts).toMatchObject([
      { messageKey: next, severity: "info", dueMs: 2000 },
    ]);
    const sibling = combatInput.action(opening, ruminator, { actionSequence: "000000a1" });
    expect(run.log(2100, sibling).alerts).toEqual([]);
    const third = next === "global.getIn" ? "global.getOut" : "global.getIn";
    expect(run.log(3300, combatInput.action(repeatedHit, ruminator)).alerts).toMatchObject([
      { messageKey: third, severity: "info", dueMs: 3300 },
    ]);
    expect(run.log(4600, combatInput.action(thirdHit, ruminator)).alerts).toMatchObject([
      { messageKey: next, severity: "info", dueMs: 4600 },
    ]);
    expect(run.log(5900, combatInput.action(repeatedHit, ruminator)).alerts).toEqual([]);
    expect(run.alerts).toHaveLength(3);
  },
);

it("withholds the next dodge when Ruminator's cast and a needed indicator are both missing", () => {
  const { run } = hunt("ruminator", "3BF");
  trace(run, 0, 400);
  combat(run, 550, true);
  expect(run.log(2000, combatInput.action("6923", ruminator)).alerts).toEqual([]);
});

it.each([200, 300, 400, 500])(
  "keeps Ruminator's independently corroborated Advance opening when the indicator at %s ms is omitted",
  (omit) => {
    const { run } = hunt("ruminator", "3BF");
    trace(run, 0, omit);
    combat(run, 550, true);
    const { alerts } = run.log(600, combatInput.cast("68FE", ruminator));
    expect(alerts.map(({ messageKey, speechKey }) => [messageKey, speechKey])).toEqual([
      ["global.getOut", "global.getOut"],
    ]);
    expect(run.log(2000, combatInput.action("68FE", ruminator)).alerts).toEqual([]);
  },
);

it("clears Ruminator's order when a hit contradicts the resolution type", () => {
  const { run } = hunt("ruminator", "3BF");
  trace(run);
  combat(run, 550, true);
  run.log(600, combatInput.cast("6923", ruminator));
  expect(run.log(3300, combatInput.action("6900", ruminator)).alerts).toEqual([]);
  expect(run.log(4600, combatInput.action("6638", ruminator)).alerts).toEqual([]);
  expect(run.log(6000, combatInput.cast("68FE", ruminator)).alerts).toMatchObject([
    { messageKey: "global.dirUnknown" },
  ]);
});

it("recovers from a skipped Ruminator hit when the next observed ID identifies a later step", () => {
  const { run } = hunt("ruminator", "3BF");
  trace(run);
  combat(run, 550, true);
  run.log(600, combatInput.cast("6923", ruminator));
  expect(run.log(2000, combatInput.action("6923", ruminator)).alerts).toMatchObject([
    { messageKey: "global.getOut" },
  ]);
  expect(run.log(4600, combatInput.action("6638", ruminator)).alerts).toMatchObject([
    { messageKey: "global.getOut" },
  ]);
  const finalHit = combatInput.action("6637", ruminator, {
    actionSequence: "A2",
    targetIndex: 2,
    targetCount: 3,
  });
  expect(run.log(6000, finalHit).alerts).toEqual([]);
  expect(
    run.log(6100, combatInput.action("6637", ruminator, { actionSequence: "000000a2" })).alerts,
  ).toEqual([]);
});

it("waits for a distinct Ruminator hit to resolve a repeated ID after a missing opening", () => {
  const { run } = hunt("ruminator", "3BF");
  trace(run);
  combat(run, 550, true);
  run.log(600, combatInput.cast("6923", ruminator));
  expect(run.log(3300, combatInput.action("6637", ruminator)).alerts).toEqual([]);
  expect(run.log(4600, combatInput.action("6638", ruminator)).alerts).toMatchObject([
    { messageKey: "global.getOut", severity: "info", dueMs: 4600 },
  ]);
  expect(run.log(6000, combatInput.action("6637", ruminator)).alerts).toEqual([]);
});

it.each([
  ["single-target", [undefined]],
  ["terminal first", [2]],
  ["all targets", [0, 1, 2]],
] as const)(
  "ignores delayed Ruminator rows during a fresh trace after an idle %s observation",
  (_label, firstRows) => {
    const { run } = hunt("ruminator", "3BF");
    const row = (targetIndex: number | undefined) =>
      combatInput.action(
        "6637",
        ruminator,
        targetIndex === undefined
          ? { actionSequence: "A1" }
          : { actionSequence: "000000a1", targetIndex, targetCount: 3 },
      );
    combat(run, 10, true);
    for (const [index, target] of firstRows.entries()) {
      run.log(20 + index, row(target));
    }
    for (let at = 30; at < 100; at += 1) {
      run.log(at, combatInput.action("6638", ruminator));
    }

    trace(run, 1000);
    run.log(1510, row(0));
    run.log(1520, row(1));
    expect(run.log(1600, combatInput.cast("68FE", ruminator)).alerts).toMatchObject([
      { messageKey: "sequence" },
      { messageKey: "global.getOut" },
    ]);
  },
);

it("starts a fresh Ruminator sequence after an abandoned one and ignores old sibling rows", () => {
  const { run } = hunt("ruminator", "3BF");
  trace(run);
  combat(run, 550, true);
  run.log(600, combatInput.cast("6923", ruminator));
  run.log(2000, combatInput.action("6923", ruminator, { actionSequence: "A1" }));
  combat(run, 2200, false);
  trace(run, 3000);
  const sibling = combatInput.action("6923", ruminator, {
    actionSequence: "000000a1",
    targetIndex: 2,
    targetCount: 3,
  });
  expect(run.log(3700, sibling).alerts).toEqual([]);
  combat(run, 3800, true);
  expect(run.log(3900, combatInput.cast("68FE", ruminator)).alerts).toMatchObject([
    { messageKey: "sequence" },
    { messageKey: "global.getOut" },
  ]);
  expect(run.log(5200, combatInput.action("68FE", ruminator)).alerts).toMatchObject([
    { messageKey: "global.getIn" },
  ]);
  expect(run.failures).toEqual([]);
});

it("does not transfer Ruminator’s observation to a replacement actor after a zone change", () => {
  const { run } = hunt("ruminator", "3BF");
  trace(run);
  combat(run, 550, true);
  const replacement = { ...ruminator, id: "40000002" };
  expect(run.log(600, combatInput.cast("68FE", replacement)).alerts).toMatchObject([
    { messageKey: "global.dirUnknown" },
  ]);
  trace(run, 1000);
  run.log(1600, "Territory 01:3BC:Labyrinthos");
  run.log(1700, "Territory 01:3BF:Mare Lamentorum");
  combat(run, 1800, true);
  expect(run.log(1900, combatInput.cast("68FE", ruminator)).alerts).toMatchObject([
    { messageKey: "global.dirUnknown" },
  ]);
});

it("consumes Ruminator impacts during combat exit and warns on the correct step after re-entry", () => {
  const { run } = hunt("ruminator", "3BF");
  trace(run);
  combat(run, 550, true);
  run.log(600, combatInput.cast("6923", ruminator));
  combat(run, 1500, false);
  expect(run.log(2000, combatInput.action("6923", ruminator)).alerts).toEqual([]);
  combat(run, 2300, true);
  expect(run.log(3300, combatInput.action("6637", ruminator)).alerts).toMatchObject([
    { messageKey: "global.getIn", severity: "info" },
  ]);
  expect(run.log(4600, combatInput.action("6638", ruminator)).alerts).toMatchObject([
    { messageKey: "global.getOut", severity: "info" },
  ]);
});

it("renders Ruminator’s four-step forecast in both languages and speaks only the first step", async () => {
  const { run, registration } = hunt("ruminator", "3BF");
  trace(run);
  combat(run, 550, true);
  const { alerts } = run.log(600, combatInput.cast("6923", ruminator));
  const [sequence, first] = alerts;
  const i18n = await content.createI18n("en", registration.catalogs);
  expect(sequence?.speechKey).toBeUndefined();
  expect(
    content.translate(i18n, "sequence", { language: "en", values: sequence?.values }).text,
  ).toBe("In => Out => In => Out");
  expect(
    content.translate(i18n, "sequence", { language: "ko", values: sequence?.values }).text,
  ).toBe("안으로 => 밖으로 => 안으로 => 밖으로");
  expect(first).toMatchObject({ speechKey: "global.getIn" });
});

it.each([
  ["hulder", "3BC", "훌드라", "69C1", "global.awayFromFront", "info"],
  ["hulder", "3BC", "훌드라", "69C3", "followCharge", "info"],
  ["hulder", "3BC", "훌드라", "69C4", "global.getUnder", "alert"],
  ["hulder", "3BC", "훌드라", "69C5", "global.aoe", "info"],
  ["hulder", "3BC", "훌드라", "69C6", "global.tankBusterOnPlayer", "info"],
  ["storsie", "3BC", "스토르시에", "6AE1", "global.tankBusterOnPlayer", "info"],
  ["aegeiros", "3BE", "아이게이로스", "6C3C", "outAndBehind", "alarm"],
  ["aegeiros", "3BE", "아이게이로스", "6C40", "getFront", "alert"],
  ["lunatender-queen", "3BF", "루나텐더 여왕", "6AE3", "global.lookAway", "info"],
  ["lunatender-queen", "3BF", "루나텐더 여왕", "6AE9", "lookTowards", "info"],
  ["lunatender-queen", "3BF", "루나텐더 여왕", "6AE4", "global.getUnder", "info"],
  ["lunatender-queen", "3BF", "루나텐더 여왕", "6AEB", "global.getUnder", "info"],
  ["lunatender-queen", "3BF", "루나텐더 여왕", "6AE5", "global.getOut", "alert"],
  ["lunatender-queen", "3BF", "루나텐더 여왕", "6AEA", "global.getOut", "alert"],
  ["lunatender-queen", "3BF", "루나텐더 여왕", "6AE6", "global.outOfMelee", "info"],
  ["mousse-princess", "3BF", "무스 공주", "6ABB", "global.tankBusterOnPlayer", "info"],
  ["mousse-princess", "3BF", "무스 공주", "6AB9", "global.outOfMelee", "info"],
  ["gurangatch", "3C1", "구랑가치", "6B65", "global.rightThenLeft", "alarm"],
  ["gurangatch", "3C1", "구랑가치", "6B66", "global.leftThenRight", "alarm"],
  ["gurangatch", "3C1", "구랑가치", "6B78", "global.aoe", "info"],
  ["petalodus", "3C1", "페탈로두스", "69BC", "global.getOut", "alert"],
  ["petalodus", "3C1", "페탈로두스", "69BD", "global.awayFromFront", "alert"],
  ["ophioneus", "3C1", "오피오네우스", "6AD4", "global.tankBusterOnPlayer", "info"],
  ["ophioneus", "3C1", "오피오네우스", "6AD6", "global.goLeft", "alert"],
  ["ophioneus", "3C1", "오피오네우스", "6AD7", "global.goRight", "alert"],
  ["ophioneus", "3C1", "오피오네우스", "6AD8", "global.getUnder", "info"],
  ["ophioneus", "3C1", "오피오네우스", "6AD9", "global.getOut", "alert"],
  ["ophioneus", "3C1", "오피오네우스", "6ACD", "followJump", "alert"],
  ["ophioneus", "3C1", "오피오네우스", "6ACE", "awayFromJump", "alert"],
  ["ruminator", "3BF", "되새기는 자", "6902", "global.aoe", "info"],
] as const)(
  "matches %s's localized %s %s cast %s",
  (mark, zone, name, ability, messageKey, severity) => {
    const { run } = hunt(mark, zone, "ko");
    const source = { id: "40000001", name };
    const cast = combatInput.cast(ability, source, other);
    expect(run.log(50, cast).alerts).toEqual([]);
    combat(run, 100, true);
    expect(
      run.log(150, combatInput.cast(ability, { ...source, name: "Other" }, other)).alerts,
    ).toEqual([]);
    expect(run.log(200, cast).alerts).toMatchObject([{ messageKey, severity, dueMs: 200 }]);
    expect(run.failures).toEqual([]);
  },
);

it.each([
  ["B18", "awayFromRight"],
  ["B1A", "awayFromBack"],
  ["B19", "awayFromLeft"],
  ["B8E", "awayFromFront"],
] as const)("displays Mousse Princess's %s flank for six seconds", (effect, messageKey) => {
  const { run } = hunt("mousse-princess", "3BF");
  combat(run, 20, true);
  const source = { id: "40000001", name: "Mousse Princess" };
  expect(run.log(100, combatInput.gain(effect, source, source)).alerts).toMatchObject([
    { messageKey, severity: "info", durationMs: 6000 },
  ]);
});

it.each([
  [jobIds.PLD, true],
  [jobIds.WHM, false],
] as const)("checks interrupt capability for Petalodus as job %s", (job, canInterrupt) => {
  const { run } = hunt("petalodus", "3C1");
  run.next({
    kind: "playerSnapshot",
    playerId: player.id,
    playerName: player.name,
    job,
    elapsedMs: 1,
  });
  combat(run, 20, true);
  const source = { id: "40000001", name: "Petalodus" };
  expect(run.log(100, combatInput.cast("69B7", source)).alerts).toMatchObject(
    canInterrupt ? [{ messageKey: "global.interruptTarget", values: { target: "Petalodus" } }] : [],
  );
});

it("gives role-independent Waterga instructions only when the target is known", () => {
  const { run } = hunt("petalodus", "3C1");
  const source = { id: "40000001", name: "Petalodus" };
  combat(run, 10, true);
  expect(run.log(20, combatInput.cast("69BB", source, player)).alerts).toMatchObject([
    { messageKey: "waterUnknown", severity: "alert" },
  ]);
  run.log(30, `ChangePrimaryPlayer 02:${player.id}:${player.name}`);
  expect(run.log(40, combatInput.cast("69BB", source, player)).alerts).toMatchObject([
    { messageKey: "waterOnYou", severity: "alarm" },
  ]);
  expect(run.log(50, combatInput.cast("69BB", source, other)).alerts).toMatchObject([
    { messageKey: "waterOther", severity: "alert" },
  ]);
  expect(
    run.log(60, combatInput.cast("69BB", source, { ...other, name: "" })).alerts,
  ).toMatchObject([{ messageKey: "waterOther", severity: "alert" }]);
  expect(
    run.log(70, combatInput.cast("69BB", source, { ...player, name: "" })).alerts,
  ).toMatchObject([{ messageKey: "waterOnYou", severity: "alarm" }]);
  expect(run.log(80, combatInput.cast("69BB", source, source)).alerts).toMatchObject([
    { messageKey: "waterUnknown", severity: "alert" },
  ]);
  expect(run.log(90, combatInput.cast("69BB", source)).alerts).toMatchObject([
    { messageKey: "waterUnknown", severity: "alert" },
  ]);
});
