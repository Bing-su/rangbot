import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-raid-r1s");
if (registration === undefined) {
  throw new Error("Missing R1S registration");
}

const { encounter } = registration;
const boss = { id: "40000001", name: "블랙 캣" };

function openingFrame() {
  const { current } = runEncounter(encounter, [combatInput.zone(1, 0, "4CA")]);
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
  const { current } = runEncounter(encounter, [
    combatInput.zone(1, 0, "4CA"),
    combatInput.log(2, 100, combatInput.cast("996C", boss)),
    combatInput.log(3, 200, "271 10F:40000001:0:00:00:105:105:0"),
    combatInput.tick(4, 300),
  ]);
  expect(current.alerts).toMatchObject([{ messageKey: "mouserReturn", durationMs: 11000 }]);
});

it("uses the tethering clone's observed half and only warns once per stored leap", () => {
  const north = "Tether 23:40000002:그림자 영혼:10000001:Player:0000:0000:0066:0000:0000:0000";
  const south = "Tether 23:40000003:그림자 영혼:10000001:Player:0000:0000:0066:0000:0000:0000";
  const { frames } = runEncounter(encounter, [
    combatInput.zone(1, 0, "4CA"),
    combatInput.log(2, 10, "271 10F:40000002:0:00:00:100:90:0"),
    combatInput.log(3, 20, "271 10F:40000003:0:00:00:100:110:0"),
    combatInput.log(4, 30, combatInput.cast("944D", boss)),
    combatInput.log(5, 40, north),
    combatInput.log(6, 50, combatInput.cast("982F", boss)),
    combatInput.log(7, 60, south),
    combatInput.log(8, 70, north),
    combatInput.log(9, 80, south),
    combatInput.log(10, 90, north),
  ]);
  const cloneAlerts = frames
    .flatMap(({ alerts }) => alerts)
    .filter(({ messageKey }) => messageKey.startsWith("clone"));
  expect(cloneAlerts).toMatchObject([
    { messageKey: "clonePawOutsideFirst", values: { direction: "E" } },
    { messageKey: "cloneCrossing", values: { direction: "E" } },
  ]);
});
