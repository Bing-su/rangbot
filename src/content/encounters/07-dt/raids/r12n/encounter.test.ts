import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const entry = registry.find(({ id }) => id === "dt-raid-r12n");
if (entry === undefined) {
  throw new Error("Missing R12N");
}
const registration = entry;
const boss = { id: "40000001", name: "Lindwurm" };
const transition = "Director 21:80000000:80000027:10:02:330A:00";

function driver(language = "en") {
  const run = encounterDriver(registration, "r12n", language);
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "52E" });
  return run;
}

it.each([
  [93999, false],
  [94000, true],
  [252999, true],
  [253000, false],
  [253001, false],
  [261399, false],
  [261400, true],
  [348899, true],
  [348900, false],
  [348901, false],
] as const)("honors the source enrage window boundary at %d ms", (fightMs, enters) => {
  const run = driver();
  run.log(0, "260 104:1:0:1:1");
  run.log(1, "260 104:1:1:1:1");
  const frame = run.log(fightMs + 1, combatInput.cast("B492", boss)).structured?.frame;
  expect(frame?.phaseId).toBe(enters ? "p1/enrage" : "p1/opening");
  expect(run.failures).toEqual([]);
});

it.each([
  ["en", "Lindwurm", "Away from snakes, platform breaking"],
  ["ko", "린드블룸", "뱀에서 멀어지기, 바닥 부서짐"],
])(
  "retains Fission guidance after the phase-one checkpoint in %s",
  async (language, name, text) => {
    const run = driver(language);
    run.log(1000, combatInput.action("B7C6", { ...boss, name }));
    expect(run.upcoming().find((row) => row.id.endsWith("/feral-fission-1613"))?.remainingMs).toBe(
      13000,
    );
    const [alert] = run.log(2000, combatInput.action("B478", { ...boss, name })).alerts;
    expect(alert).toMatchObject({
      messageKey: "fission",
      speechKey: "fission",
      severity: "info",
      dueMs: 2000,
      durationMs: 6000,
    });
    const locale = await content.createI18n(language, registration.catalogs);
    expect(content.translate(locale, "fission").text).toBe(text);
    run.log(2100, "Director 21:80000000:4000000F:00:00:00:00");
    expect(run.upcoming()).toEqual([]);
  },
);

it.each([
  ["en", "Get Right/East =>"],
  ["ko", "오른쪽/동쪽 =>"],
])("retains delayed phase-two guidance after cold recovery in %s", async (language, text) => {
  const run = driver(language);
  run.log(1000, transition);
  expect(run.upcoming().find((row) => row.id.endsWith("/targetable-10202"))?.remainingMs).toBe(
    20200,
  );
  run.log(2000, "263 107:40000001:BBDF:90:100:0:0");
  expect(run.tick(10999).alerts).toEqual([]);
  expect(run.tick(11000).alerts).toMatchObject([
    { messageKey: "east", speechKey: "east", severity: "info", dueMs: 11000, durationMs: 6800 },
  ]);
  const locale = await content.createI18n(language, registration.catalogs);
  expect(content.translate(locale, "east").text).toBe(text);
  run.log(11100, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.upcoming()).toEqual([]);
  expect(run.failures).toEqual([]);
});

it.each([20000, 140000])("switches to the soft enrage on B492 at %d ms after recovery", (at) => {
  const run = driver();
  expect(run.log(1000, combatInput.action("B7C6", boss)).structured?.frame.phaseId).toBe(
    "p1/opening",
  );
  expect(run.log(at, combatInput.cast("B492", boss)).structured?.frame.phaseId).toBe("p1/enrage");
  const next = run.log(at + 63000, combatInput.cast("B492", boss)).structured?.frame;
  expect(next?.phaseId).toBe("p1/enrage");
  expect(next?.clocks.some(({ originMs }) => originMs === at + 63000)).toBe(true);
  expect(run.log(at + 64000, transition).structured?.frame.phaseId).toBe("p2/main");
});

it("repeats the normal sequence while B492 has not been seen", () => {
  const run = driver();
  run.log(1000, combatInput.action("B7C6", boss));
  expect(run.log(200500, combatInput.cast("B478", boss)).structured?.frame.phaseId).toBe(
    "p1/repeat",
  );
  expect(run.log(250000, combatInput.cast("B492", boss)).structured?.frame.phaseId).toBe(
    "p1/enrage",
  );
});

it("recovers into phase two only with the matching Director command and payload", () => {
  const run = driver();
  run.log(1000, "Director 21:80000000:80000026:10:02:330A:00");
  expect(run.session.structured?.frame.running).toBe(false);
  run.log(1500, "Director 21:80000000:80000027:15:02:330A:00");
  expect(run.session.structured?.frame.running).toBe(false);
  expect(run.log(2000, transition).structured?.frame.phaseId).toBe("p2/main");
  const second = run.log(62800, combatInput.action("BBD9", boss)).structured?.frame;
  expect(second?.loops[0]?.iteration).toBe(1);
  expect(second?.timelineError).toBeUndefined();
});

it("waits 300 ms to distinguish the burst blob patterns", () => {
  const run = driver();
  run.log(100, "273 111:40000010:019D:10:20:0:0");
  run.log(200, "273 111:40000011:019D:10:20:0:0");
  run.log(250, "273 111:40000012:019D:10:20:0:0");
  expect(run.tick(399).alerts).toEqual([]);
  expect(run.tick(400).alerts).toMatchObject([
    { messageKey: "moveAway", dueMs: 400, durationMs: 6600 },
  ]);
});

it("does not enter soft enrage in the gap between the two source windows", () => {
  const run = driver();
  run.log(1000, combatInput.action("B7C6", boss));
  // The recovered origin is -147300 ms; 109000 ms is fight time 256.3 seconds.
  expect(run.log(109000, combatInput.cast("B492", boss)).structured?.frame.phaseId).toBe(
    "p1/opening",
  );
});

it("uses both observed head positions and drops an incomplete pair", () => {
  const run = driver();
  run.log(100, "271 10F:40000010:0:00:00:80:100:0");
  run.log(200, "273 111:40000010:0197:11D3:0:0:0");
  expect(run.log(300, "273 111:40000011:0197:11D3:0:0:0").alerts).toEqual([]);
  run.log(400, "271 10F:40000011:0:00:00:120:100:0");
  run.log(500, "273 111:40000010:0197:11D3:0:0:0");
  expect(run.log(600, "273 111:40000011:0197:11D3:0:0:0").alerts).toMatchObject([
    { messageKey: "middle", dueMs: 600, durationMs: 7000 },
  ]);
});

it("waits for a different head after a repeated animation", () => {
  const run = driver();
  run.log(100, "271 10F:4000001A:0:00:00:80:100:0");
  run.log(110, "271 10F:4000001B:0:00:00:120:100:0");
  run.log(200, "273 111:4000001A:0197:11D3:0:0:0");
  expect(run.log(300, "273 111:4000001a:0197:11D3:0:0:0").alerts).toEqual([]);
  expect(run.log(400, "273 111:4000001B:0197:11D3:0:0:0").alerts).toMatchObject([
    { messageKey: "middle", dueMs: 400 },
  ]);
});

it("closes phase-one observations and pending warnings when phase two begins", () => {
  const run = driver();
  run.log(0, "260 104:1:0:1:1");
  run.log(1, "260 104:1:1:1:1");
  run.log(100, combatInput.action("B11B", boss));
  run.log(110, "271 10F:40000010:0:00:00:80:100:0");
  run.log(120, "271 10F:40000011:0:00:00:120:100:0");
  run.log(130, "273 111:40000010:0197:11D3:0:0:0");
  run.log(200, "273 111:40000010:019D:10:20:0:0");
  const samePhase = run.log(225, "Director 21:80000000:80000027:15:02:330A:00");
  expect(samePhase.structured?.frame.phaseId).toBe("p1/opening");
  expect(samePhase.sharedState).toMatchObject({ blobs: 1, firstHead: "40000010" });
  const phaseTwo = run.log(250, transition);
  expect(phaseTwo.structured?.frame.phaseId).toBe("p2/main");
  expect(phaseTwo.sharedState).toEqual({ blobs: 0, firstHead: null });
  expect(run.log(300, "273 111:40000011:0197:11D3:0:0:0").alerts).toEqual([]);
  expect(run.tick(500).alerts).toEqual([]);
  expect(run.tick(3100).alerts).toEqual([]);
  expect(run.failures).toEqual([]);
});

it("preserves a pending phase-two warning across a repeated phase transition packet", () => {
  const run = driver();
  run.log(250, transition);
  run.log(3200, "263 107:40000001:BBDF:90:100:0:0");
  run.log(3300, transition);
  expect(run.tick(12199).alerts).toEqual([]);
  expect(run.tick(12200).alerts).toMatchObject([
    { messageKey: "east", dueMs: 12200, durationMs: 6800, severity: "info" },
  ]);
  expect(run.failures).toEqual([]);
});

it.each([
  ["B11B", "NW"],
  ["B11C", "SE"],
])("keeps the normal %s Coil warning at three seconds", (id, dir) => {
  const run = driver();
  run.log(100, combatInput.action(id, boss));
  expect(run.tick(3099).alerts).toEqual([]);
  expect(run.tick(3100).alerts).toMatchObject([
    { messageKey: "coil", dueMs: 3100, durationMs: 6100, values: { dir } },
  ]);
});
