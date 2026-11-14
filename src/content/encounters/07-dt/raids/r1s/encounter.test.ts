import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver, runEncounter } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-raid-r1s");
if (registration === undefined) {
  throw new Error("Missing R1S registration");
}

const { encounter } = registration;
const entry = registration;
const boss = { id: "40000001", name: "블랙 캣" };

it.each([
  ["945D", "partnerStacks", "Partner Stacks", "파트너 쉐어"],
  ["945F", "global.healerGroups", "Healer Groups", "힐러 그룹"],
])(
  "keeps immediate and 24.4-second %s reminders and cancels them on wipe",
  async (id, key, english, korean) => {
    const run = encounterDriver(entry, "r1s-reminder");
    run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4CA" });
    expect(run.log(100, combatInput.cast(id, boss)).alerts).toMatchObject([
      { messageKey: key, speechKey: key, dueMs: 100, severity: "info", durationMs: 3000 },
    ]);
    expect(run.tick(24499).alerts).toEqual([]);
    expect(run.tick(24500).alerts).toMatchObject([
      { messageKey: key, speechKey: key, dueMs: 24500, severity: "info", durationMs: 3000 },
    ]);
    const locale = await content.createI18n("en", entry.catalogs);
    expect(content.translate(locale, key, { language: "en" }).text).toBe(english);
    expect(content.translate(locale, key, { language: "ko" }).text).toBe(korean);
    run.log(25000, combatInput.cast(id, boss));
    run.log(25100, "Director 21:80000000:4000000F:00:00:00:00");
    expect(run.tick(49400).alerts).toEqual([]);
    expect(run.failures).toEqual([]);
  },
);

it("keeps cut-start branch clocks unknown while direct warnings remain available", () => {
  const run = encounterDriver(entry, "r1s-cut-start");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4CA" });
  run.log(100, "260 104:1:1:1:1");
  run.log(200, combatInput.action("9463", { id: "40000002", name: "Soulshade" }));
  run.log(300, combatInput.action("87A2", { id: "40000001", name: "Black Cat" }));
  expect(run.upcoming()).toEqual([]);
  expect(run.log(400, combatInput.cast("9494", boss)).alerts).toMatchObject([
    { messageKey: "global.bigAoe", dueMs: 400, severity: "info" },
  ]);
});

it("identifies Pawprint by actor ID and clears it on wipe", () => {
  const run = encounterDriver(entry, "r1s-pawprint");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4CA" });
  run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
  run.log(100, "TargetIcon 1B:10000002:Player:0000:0000:021A:0000:0000:0000");
  const copy = { id: "40000002", name: "Copy Cat" };
  expect(run.log(200, combatInput.cast("9446", copy)).alerts).toMatchObject([
    { messageKey: "launchOther", dueMs: 200, values: { player: "Player" } },
  ]);
  run.log(300, "TargetIcon 1B:10000001:Player:0000:0000:021A:0000:0000:0000");
  expect(run.log(400, combatInput.cast("9448", copy)).alerts).toMatchObject([
    { messageKey: "stunSelf", dueMs: 400 },
  ]);
  run.log(500, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.log(600, combatInput.cast("9446", copy)).alerts).toEqual([]);
});

function openingFrame() {
  const { session: current } = runEncounter(encounter, [combatInput.zone(1, 0, "4CA")]);
  const frame = current.structured?.frame;
  if (frame === undefined) {
    throw new Error("Missing R1S timeline");
  }
  return timelineRuntime.step(frame, {
    kind: "advance",
    atMs: 0,
    signals: [{ kind: "InCombat", fields: { inGameCombat: "1", isGameEntering: "1" } }],
  });
}

it.each([
  ["cleaves-first", 318_600, "87A2", "Black Cat", 51_100],
  ["baits-first", 311_600, "9463", "Soulshade", 58_000],
] as const)("joins the second Mouser exactly once from %s", (step, atMs, id, source, duration) => {
  const selected = timelineRuntime.step(openingFrame(), {
    kind: "advance",
    atMs,
    signals: [{ kind: "Ability", fields: { id, source } }],
  });
  expect(selected.phaseId).toBe(`fight/${step}`);
  const joined = timelineRuntime.step(selected, {
    kind: "advance",
    atMs: atMs + duration,
    signals: [{ kind: "Ability", fields: { id: "9494", source: "Black Cat" } }],
  });
  expect(joined.phaseId).toBe("fight/second-mouser");
  const cueIds = joined.cues.map(({ eventId }) => eventId);
  expect(cueIds.filter((eventId) => eventId.includes("/bloody-scratch-"))).toEqual([
    "fight/second-mouser/bloody-scratch-5000",
  ]);
  expect(
    cueIds
      .filter((eventId) => !eventId.startsWith("fight/second-mouser/"))
      .every((eventId) => eventId.startsWith(`fight/${step}/`)),
  ).toBe(true);
});

it("takes the source's default cleave route when the branch observations are missing", () => {
  const frame = timelineRuntime.step(openingFrame(), {
    kind: "advance",
    atMs: 318_600,
    signals: [],
  });
  expect(frame.phaseId).toBe("fight/cleaves-first");
});

it("uses the position received during Mouser's delay", () => {
  const { session: current } = runEncounter(encounter, [
    combatInput.zone(1, 0, "4CA"),
    combatInput.log(2, 100, combatInput.cast("996C", boss)),
    combatInput.log(3, 200, "271 10F:40000001:0:00:00:105:105:0"),
    combatInput.tick(4, 300),
  ]);
  expect(current.alerts).toMatchObject([{ messageKey: "mouserReturn", durationMs: 11000 }]);
});

it.each([1000, 100000])("uses the stored Mouser teleport despite later movement at %d ms", (at) => {
  const run = encounterDriver(entry, "r1s-placement");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4CA" });
  run.log(100, "271 10F:40000001:0:00:00:95:105:0");
  run.log(at - 50, "261 105:Change:40000001:PosX:105:PosY:105:PosZ:0");
  run.log(at, combatInput.cast("996C", boss));
  expect(run.tick(at + 199).alerts).toEqual([]);
  expect(run.tick(at + 200).alerts).toMatchObject([
    { messageKey: "mouserStay", dueMs: at + 200, durationMs: 11000 },
  ]);
});

it("remembers old clone teleports despite movement and only warns once per stored leap", () => {
  const north = "Tether 23:40000002:그림자 영혼:10000001:Player:0000:0000:0066:0000:0000:0000";
  const south = "Tether 23:40000003:그림자 영혼:10000001:Player:0000:0000:0066:0000:0000:0000";
  const { frames } = runEncounter(encounter, [
    combatInput.zone(1, 0, "4CA"),
    combatInput.log(2, 10, "271 10F:40000002:0:00:00:100:90:0"),
    combatInput.log(3, 20, "271 10F:40000003:0:00:00:100:110:0"),
    combatInput.log(4, 100025, "261 105:Change:40000002:PosX:100:PosY:110:PosZ:0"),
    combatInput.log(5, 100030, combatInput.cast("944D", boss)),
    combatInput.log(6, 100040, north),
    combatInput.log(7, 100050, combatInput.cast("982F", boss)),
    combatInput.log(8, 100060, south),
    combatInput.log(9, 100070, north),
    combatInput.log(10, 100080, south),
    combatInput.log(11, 100090, north),
  ]);
  const cloneAlerts = frames
    .flatMap(({ alerts }) => alerts)
    .filter(({ messageKey }) => messageKey.startsWith("clone"));
  expect(cloneAlerts).toMatchObject([
    { messageKey: "clonePawOutsideFirst", values: { direction: "E" } },
    { messageKey: "cloneCrossing", values: { direction: "E" } },
  ]);
});

it.each([
  "261 105:Remove:40000001",
  "261 105:Add:40000001:Name:Black Cat",
  "RemoveCombatant 04:40000001:Black Cat:0:64:0000:0::0:0:1:1:0:0:0:0:95:105:0:0",
  "AddCombatant 03:40000001:Black Cat:0:64:0000:0::0:0:1:1:0:0:0:0:105:105:0:0",
])("drops placement and pending Mouser work on actor lifecycle: %s", (lifecycle) => {
  const run = encounterDriver(entry, "r1s-lifetime");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4CA" });
  run.log(100, "271 10F:40000001:0:00:00:95:105:0");
  run.log(200, combatInput.cast("996C", boss));
  run.log(250, lifecycle);
  expect(run.session.sharedState?.placements).toEqual({});
  run.log(260, "271 10F:40000001:0:00:00:105:105:0");
  expect(run.tick(400).alerts).toEqual([]);
  expect(run.failures).toEqual([]);
});

it("does not substitute current coordinates for an unobserved or wiped teleport", () => {
  const run = encounterDriver(entry, "r1s-missing-placement");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4CA" });
  run.log(100, "261 105:Change:40000001:PosX:95:PosY:105:PosZ:0");
  run.log(200, combatInput.cast("996C", boss));
  expect(run.tick(400).alerts).toEqual([]);
  run.log(500, "271 10F:40000001:0:00:00:95:105:0");
  run.log(600, "Director 21:80000000:4000000F:00:00:00:00");
  run.log(700, combatInput.cast("996C", boss));
  expect(run.tick(900).alerts).toEqual([]);
  expect(run.session.sharedState?.placements).toEqual({});
});
