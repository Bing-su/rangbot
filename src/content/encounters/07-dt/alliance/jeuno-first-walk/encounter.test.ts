import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-alliance-jeuno-first-walk");
if (registration === undefined) {
  throw new Error("Missing Jeuno registration");
}
const { encounter } = registration;
const shadow = { id: "40000001", name: "Shadow Lord" };
const prishe = { id: "40000002", name: "Prishe Of The Distant Chains" };
const zone = combatInput.zone(1, 0, "4E0");
const player = combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player");

it.each([
  ["9F4F", "9F4E", "courtWithKeep"],
  ["9F4E", "9F4F", "courtWithBattlements"],
])(
  "consumes the Court combination before the next %s to %s combination",
  (first, next, expected) => {
    const { frames } = runEncounter(encounter, [
      zone,
      combatInput.log(2, 100, combatInput.cast("9F4C", shadow)),
      combatInput.log(3, 100, combatInput.cast(first, shadow)),
      combatInput.tick(4, 300),
      combatInput.log(5, 295400, combatInput.cast("9F4C", shadow)),
      combatInput.log(6, 295400, combatInput.cast(next, shadow)),
      combatInput.tick(7, 295600),
      combatInput.log(8, 300000, combatInput.cast("9F4D", shadow)),
      combatInput.tick(9, 300200),
    ]);
    expect(frames[6]?.alerts).toMatchObject([
      { messageKey: `shadow-lord-burning-court.${expected}` },
    ]);
    expect(frames[8]?.alerts).toMatchObject([
      { messageKey: "shadow-lord-burning-moat.getInCircles" },
    ]);
  },
);

it.each([
  [undefined, 0, "arena", 208000, [217400, 218100, 226300]],
  ["9FE7", 226300, "banishga", 153000, [162500, 163200, 171400]],
  ["9FF2", 218100, "banish-storm", 103000, [113200, 113800, 122000]],
  ["9FFA", 217400, "banishga-iv", 111000, [120400, 121100, 129300]],
] as const)(
  "forecasts three possible casts after Prishe's %s block without selecting one",
  (ability, origin, step, elapsed, expected) => {
    const inputs = [zone, combatInput.log(2, 0, "SystemLogMessage 29:80000001:7DC:0:141E:F")];
    if (ability !== undefined) {
      inputs.push(combatInput.log(3, origin, combatInput.cast(ability, prishe)));
    }
    const run = runEncounter(encounter, inputs);
    const current = run.tick(origin + elapsed);
    const frame = current.structured?.frame;
    if (frame === undefined) {
      throw new Error("Missing Jeuno timeline");
    }
    const projection = timelineRuntime.project(frame, { horizonMs: 60000, maxRows: 100 });
    expect(frame.phaseId).toBe(`prishe/${step}`);
    expect(
      projection.alternatives.map(({ optionId, rows }) => [optionId, rows[0]?.remainingMs]),
    ).toEqual([
      [`prishe/${step}/next/banishga`, expected[2] - elapsed],
      [`prishe/${step}/next/banish-storm`, expected[1] - elapsed],
      [`prishe/${step}/next/banishga-iv`, expected[0] - elapsed],
    ]);
    for (const [target, id, index, duration, firstEvent] of [
      ["banishga-iv", "9FFA", 0, 4700, "banishga-iv-130000"],
      ["banish-storm", "9FF2", 1, 3000, "banish-storm-120000"],
      ["banishga", "9FE7", 2, 4700, "banishga-110000"],
    ] as const) {
      const chosen = timelineRuntime.step(frame, {
        kind: "advance",
        atMs: origin + expected[index],
        signals: [{ kind: "StartsUsing", fields: { id, source: prishe.name } }],
      });
      expect(chosen.phaseId).toBe(`prishe/${step}/next/${target}`);
      expect(
        timelineRuntime.project(chosen, { horizonMs: 60000, maxRows: 100 }).alternatives,
      ).toEqual([]);
      expect(chosen.cues.map(({ eventId }) => eventId)).toEqual([
        `prishe/${step}/next/${target}/cast`,
      ]);
      const continued = timelineRuntime.step(chosen, {
        kind: "advance",
        atMs: origin + expected[index] + duration,
        signals: [],
      });
      expect(continued.phaseId).toBe(`prishe/${target}`);
      expect(continued.cues.map(({ eventId }) => eventId)).toEqual([
        `prishe/${target}/${firstEvent}`,
      ]);
    }
  },
);

it.each([
  ["141E", "prishe"],
  ["141F", "fafnir"],
  ["1420", "ark-angels"],
  ["1418", "shadow-lord"],
])(
  "recovers %s from the seal at fifteen seconds without resetting on duplicate seals",
  (place, phase) => {
    const { frames, session: current } = runEncounter(encounter, [
      zone,
      combatInput.log(2, 20000, `SystemLogMessage 29:80000001:7DD:0:${place}:0`),
      combatInput.log(3, 20100, `SystemLogMessage 29:80000001:7DD:0:${place}:0`),
    ]);
    expect(current.structured?.frame.phaseId).toBe(`${phase}/arena`);
    expect(current.structured?.frame.clocks.map(({ originMs }) => originMs)).toContain(5000);
    expect(current.structured?.frame.clocks).toEqual(frames[1]?.structured?.frame.clocks);
  },
);

it("waits for Prishe's charge cue and cancels the delayed warning on unseal", () => {
  const opening = [
    zone,
    combatInput.log(2, 10, "SystemLogMessage 29:80000001:7DC:0:141E:F"),
    combatInput.log(3, 100, combatInput.cast("9FE8", prishe)),
    combatInput.tick(4, 4099),
  ];
  expect(runEncounter(encounter, opening).session.alerts).toEqual([]);
  expect(
    runEncounter(encounter, [...opening, combatInput.tick(5, 4100)]).session.alerts,
  ).toMatchObject([{ messageKey: "prishe-knuckle-sandwich.smallCircle", durationMs: 7700 }]);
  const { session: current } = runEncounter(encounter, [
    ...opening,
    combatInput.log(5, 4100, "SystemLogMessage 29:80000001:7DE:0:141E:0"),
    combatInput.tick(6, 6100),
  ]);
  expect(current.alerts).toEqual([]);
  expect(current.structured?.frame.running).toBe(false);
});

it("uses the Rage marker for its own cleave and clears it after the call", () => {
  const { frames } = runEncounter(encounter, [
    zone,
    player,
    combatInput.log(3, 10, "TargetIcon 1B:10000001:Player:0000:0000:01D7:0000:0000:0000"),
    combatInput.log(4, 20, combatInput.cast("9F67", shadow)),
    combatInput.tick(5, 520),
    combatInput.log(6, 1000, combatInput.cast("9F67", shadow)),
    combatInput.tick(7, 1500),
  ]);
  expect(frames.flatMap(({ alerts }) => alerts).map(({ messageKey }) => messageKey)).toEqual([
    "global.tankCleaveOnYou",
    "shadow-lord-unbridled-rage-call.avoidCleave",
  ]);
});

it("collects simultaneous burning casts before calling the safe area and clears consumed flags", () => {
  const { frames } = runEncounter(encounter, [
    zone,
    combatInput.log(2, 10, combatInput.cast("9F4D", shadow)),
    combatInput.log(3, 100, combatInput.cast("9F4E", shadow)),
    combatInput.tick(4, 210),
    combatInput.log(5, 1500, combatInput.cast("9F4D", shadow)),
    combatInput.tick(6, 1700),
  ]);
  expect(frames.flatMap(({ alerts }) => alerts).map(({ messageKey }) => messageKey)).toEqual([
    "shadow-lord-burning-moat.moatWithKeep",
    "shadow-lord-burning-moat.getInCircles",
  ]);
});

it("resets the repeated knockback state between arena attempts", () => {
  const { frames } = runEncounter(encounter, [
    zone,
    combatInput.log(2, 10, "SystemLogMessage 29:80000001:7DC:0:1418:F"),
    combatInput.log(3, 100, combatInput.cast("9F50", shadow)),
    combatInput.log(4, 200, combatInput.cast("9F50", shadow)),
    combatInput.log(5, 300, "SystemLogMessage 29:80000001:7DE:0:1418:0"),
    combatInput.log(6, 400, "SystemLogMessage 29:80000001:7DC:0:1418:F"),
    combatInput.log(7, 500, combatInput.cast("9F50", shadow)),
  ]);
  expect(frames.flatMap(({ alerts }) => alerts).map(({ messageKey }) => messageKey)).toEqual([
    "shadow-lord-dark-nebula.lineSingleKnockback",
    "shadow-lord-dark-nebula.lineMultiKnockback",
    "shadow-lord-dark-nebula.lineSingleKnockback",
  ]);
});

it.each(["A23C", "9F51", "A0B9", "A177"])(
  "recovers repeated Nebula from %s without observing its first cast",
  async (ability) => {
    const i18n = await content.createI18n("en", registration.catalogs);
    for (const [language, name, text] of [
      ["en", "Shadow Lord", "4x knockback from lines"],
      ["ko", "어둠의 왕", "4연속 선에서 넉백"],
    ] as const) {
      const source = { ...shadow, name };
      const run = runEncounter(encounter, [zone], "jeuno", { logLanguage: language });
      expect(run.log(100, combatInput.action(ability, source)).alerts).toEqual([]);
      const current = run.log(200, combatInput.cast("9F50", source));
      expect(current.alerts).toMatchObject([
        {
          messageKey: "shadow-lord-dark-nebula.lineMultiKnockback",
          dueMs: 200,
          durationMs: 3000,
          severity: "alert",
        },
      ]);
      expect(content.translate(i18n, current.alerts[0]?.messageKey ?? "", { language }).text).toBe(
        text,
      );
      run.log(300, "Director 21:80000001:4000000F:4E0:00:00:00");
      expect(run.log(400, combatInput.cast("9F50", source)).alerts).toMatchObject([
        { messageKey: "shadow-lord-dark-nebula.lineSingleKnockback" },
      ]);
      expect(run.failures).toEqual([]);
    }
  },
);

it("does not infer Shadow Lord progress from another actor's action", () => {
  const run = runEncounter(encounter, [zone]);
  run.log(100, combatInput.action("A0B9", prishe));
  expect(run.log(200, combatInput.cast("9F50", shadow)).alerts).toMatchObject([
    { messageKey: "shadow-lord-dark-nebula.lineSingleKnockback" },
  ]);
});

it.each([
  [String(Math.PI), "N"],
  ["0", "S"],
  [String(-Math.PI / 2), "W"],
])("uses Fafnir's action heading %s rather than his earlier cast heading", (heading, direction) => {
  const fafnir = { id: "40000003", name: "Fafnir The Forgotten" };
  const action = combatInput.action("9F6E", fafnir).split("|");
  action[43] = heading;
  const { session: current } = runEncounter(encounter, [
    zone,
    combatInput.log(2, 10, combatInput.cast("9F6E", fafnir)),
    combatInput.log(3, 20, action.join("|")),
    combatInput.log(4, 30, combatInput.cast("A09C", fafnir)),
  ]);
  expect(current.alerts).toMatchObject([
    {
      messageKey: "fafnir-touchdown.outAtDirection",
      values: { safeDir: direction },
    },
  ]);
});

it("discards an older Fafnir direction when the next action has no heading", () => {
  const fafnir = { id: "40000003", name: "Fafnir The Forgotten" };
  const action = combatInput.action("9F6E", fafnir).split("|");
  const first = [...action];
  first[43] = "0";
  action[43] = "";
  const { session: current } = runEncounter(encounter, [
    zone,
    combatInput.log(2, 10, first.join("|")),
    combatInput.log(3, 20, action.join("|")),
    combatInput.log(4, 30, combatInput.cast("A09C", fafnir)),
  ]);
  expect(current.alerts).toMatchObject([{ messageKey: "global.getOut" }]);
});
