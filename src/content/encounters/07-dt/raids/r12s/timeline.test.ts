import recorded from "$project/tests/fixtures/fflogs/r12s-p2-observations.json";
import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { advance } from "$project/tests/helpers/timeline-replay";
import { registry } from "$src/content/registry";
import { session } from "$src/engine/session/session";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineInspection } from "$src/engine/timeline/timeline-inspection";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { replayTimelineRecording } from "$src/engine/timeline/timeline-recording";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 10000 });
const registration = registry.find((entry) => entry.id === "dt-raid-r12s");
if (registration === undefined) {
  throw new Error("Missing R12S registration");
}
const timeline = session.create(registration.encounter).encounter.timeline;
if (timeline === undefined) {
  throw new Error("Missing R12S timeline");
}
const document = timelineDocument.read(timeline);
const definitions = new Map(timelinePlan.definitions(document).map((event) => [event.id, event]));
type Frame = ReturnType<typeof timelineRuntime.create>;

const phaseTwoDirector = { command: "80000027", data0: "15", data1: "02", data2: "330A" };
const started = () =>
  advance(timelineRuntime.create(document), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });

it("recovers from an omitted observed P2 cast start and ignores duplicate entry packets", () => {
  const observations = recorded.recording.observations.filter(
    (row) => !(row.type === "StartsUsing" && row.fields.id === "B528"),
  );
  const result = replayTimelineRecording(document, {
    ...recorded.recording,
    observations: [
      { at_ms: 0, type: "ActorControl", fields: phaseTwoDirector },
      ...observations.flatMap((row) => [row, { ...row }]),
    ],
  });
  expect(result.frame.phaseId).toBe("p2/main");
  expect(result.phases.map((phase) => phase.phaseId)).toEqual(["p2/start", "p2/main"]);
  expect(result.events.length).toBeGreaterThan(0);
  expect(new Set(result.events.map((event) => event.eventId)).size).toBe(result.events.length);
  expect(result.diagnostics).toEqual([]);
});
const variants = [
  { key: "scourge-left", ability: "B4CB", deadlines: [21800, 21800, 47900], alternate: 27700 },
  { key: "scourge-right", ability: "B4CD", deadlines: [21800, 21800, 46300], alternate: 26100 },
  { key: "raptor-left", ability: "B4CE", deadlines: [21800, 21800, 46300], alternate: 26100 },
  { key: "raptor-right", ability: "B4CC", deadlines: [21800, 21800, 46300], alternate: 26100 },
] as const;
type Variant = (typeof variants)[number];
const paths: (readonly [Variant, Variant, Variant])[] = [];
for (const first of variants) {
  for (const second of variants) {
    for (const third of variants) {
      paths.push([first, second, third]);
    }
  }
}

it("keeps the reviewed timeline source locations and phases", () => {
  expect(timelineInspection.inspect(timeline).rows.every((row) => row.authored.line > 0)).toBe(
    true,
  );
  expect(document.phases).toHaveLength(22);
});

it.each(paths)(
  "keeps three independent paths %j / %j / %j on logical clocks",
  (first, second, third) => {
    let frame = started();
    let selectAt = 342600;
    for (const [round, variant] of [first, second, third].entries()) {
      frame = advance(frame, selectAt, "Ability", { id: variant.ability, source: "Lindwurm" });
      const owner = round === 0 ? "opening" : `slaughtershed-${round + 1}`;
      expect(frame.phaseId).toBe(`p1/${owner}/dodge-${round + 1}/${variant.key}`);
      expect(frame.diagnostics).toEqual([]);
      const deadline = variant.deadlines[round];
      if (deadline === undefined) {
        throw new Error("Missing pinned deadline fixture");
      }
      frame = advance(frame, selectAt + deadline);
      expect(frame.phaseId).toBe(round === 2 ? "p1/enrage-cast" : `p1/slaughtershed-${round + 2}`);
      expect(frame.diagnostics).toEqual([]);
      selectAt = frame.atMs + 7100;
    }
    frame = advance(frame, frame.atMs + 9000);
    expect(frame.phaseId).toBe("p1/enrage-impact");
    expect(
      frame.cues.filter(
        (cue) => definitions.get(cue.eventId)?.name === "Refreshing Overkill (Enrage)?",
      ),
    ).toHaveLength(1);
  },
);

it.each(variants)("lets observed common casts preempt the %s timed fallback", (variant) => {
  const selected = advance(started(), 342600, "Ability", {
    id: variant.ability,
    source: "Lindwurm",
  });
  const next = advance(selected, 363700, "StartsUsing", { id: "B4C3", source: "Lindwurm" });
  expect(next.phaseId).toBe("p1/slaughtershed-2");
  const castbar = timelineRuntime
    .upcoming(next, 1000)
    .find((row) => definitions.get(row.eventId)?.name === "Slaughtershed 2 (castbar)");
  expect(castbar?.remainingMs).toBe(3000);
  expect(next.diagnostics).toEqual([]);
});

it("normalizes the second left Scourge fallback to 21.8 seconds while accepting an earlier cast", () => {
  const common = advance(started(), 364400);
  const left = advance(common, 371500, "Ability", { id: "B4CB", source: "Lindwurm" });
  expect(advance(left, 393200).phaseId).toBe("p1/slaughtershed-2/dodge-2/scourge-left");
  expect(advance(left, 393300).phaseId).toBe("p1/slaughtershed-3");
  expect(advance(left, 393250, "StartsUsing", { id: "B4C3", source: "Lindwurm" }).phaseId).toBe(
    "p1/slaughtershed-3",
  );
});

const castbar = (frame: Frame) =>
  timelineRuntime
    .upcoming(frame, 1000)
    .find((row) => definitions.get(row.eventId)?.name === "Slaughtershed 2 (castbar)");

it("previews the common cast before a forcejump and corrects once for its late observation", () => {
  const selected = advance(started(), 342600, "Ability", { id: "B4CB", source: "Lindwurm" });
  expect(castbar(selected)?.remainingMs).toBe(24800);
  const timed = advance(selected, 364400),
    late = advance(timed, 365400, "StartsUsing", { id: "B4C3", source: "Lindwurm" });
  expect(late.phaseId).toBe("p1/slaughtershed-2");
  expect(castbar(late)?.remainingMs).toBe(3000);
  expect(
    castbar(advance(late, 365600, "StartsUsing", { id: "B4C3", source: "Lindwurm" }))?.remainingMs,
  ).toBe(2800);
});

it("keeps real alternatives separate from cues when discriminators are absent", () => {
  const second = advance(started(), 364400);
  const third = advance(second, 393300);
  const end = advance(third, 450000);
  expect(second.phaseId).toBe("p1/slaughtershed-2");
  expect(third.phaseId).toBe("p1/slaughtershed-3");
  expect(end.phaseId).toBe(third.phaseId);
  const projection = timelineRuntime.project(third, { horizonMs: 60_000, maxRows: 100 });
  expect(projection.alternatives).toHaveLength(4);
  expect(
    projection.alternatives.every((option) =>
      option.rows.some((row) => definitions.get(row.eventId)?.name.includes("Enrage") === true),
    ),
  ).toBe(true);
  expect(
    end.cues.every(
      (cue) =>
        !cue.eventId.includes("/preview/") &&
        !cue.eventId.includes("/dodge-3/scourge-") &&
        !cue.eventId.includes("/dodge-3/raptor-"),
    ),
  ).toBe(true);
  expect(end.diagnostics).toEqual([]);
});

it.each([
  [364400, "B4D5", 14100],
  [364400, "B49F", 14500],
  [393300, "B49F", 14500],
] as const)("keeps the nominal recovery anchor at %d for %s", (originMs, id, offsetMs) => {
  const parent = advance(started(), originMs);
  const corrected = advance(parent, originMs + offsetMs + 200, "Ability", {
    id,
    source: "Lindwurm",
  });
  expect(corrected.phaseId).toBe(parent.phaseId);
  const alternatives = timelineRuntime.project(corrected, {
    horizonMs: 60_000,
    maxRows: 100,
  }).alternatives;
  expect(alternatives[0]?.atMs).toBe(originMs + 7100 + 200);
  expect(corrected.diagnostics).toEqual([]);
});

it.each(variants)("selects the alternate enrage from the third %s path", (variant) => {
  const baseline = advance(advance(started(), 364400), 393300);
  const selected = advance(baseline, 400400, "Ability", {
    id: variant.ability,
    source: "Lindwurm",
  });
  const alternate = advance(selected, 400400 + variant.alternate, "StartsUsing", {
    id: "B2C7",
    source: "Lindwurm",
  });
  expect(alternate.phaseId).toBe("p1/enrage-alt");
  const enrage = advance(alternate, alternate.atMs + 101200);
  expect(enrage.phaseId).toBe("p1/enrage-cast");
  expect(enrage.diagnostics).toEqual([]);
});

it.each([
  "Director 21:80034E6C:80000027:15:02:330A:00",
  "AddCombatant 03:400000AB:Lindschrat:00:64:0000:00::14380:19200:1:1:0:0:0:0:100:100:0:0",
  "03|2026-11-09T00:00:00.000Z|400000AB|Lindschrat|00|64|00000000|00||14380|19200|1|1|0|0|0|0|100|100|0|0|0123456789ABCDEF",
])("enters P2 from an observed P1 pull through production input %s", (line) => {
  const { session: current } = runEncounter(registration.encounter, [
    combatInput.zone(1, 0, "52F"),
    combatInput.log(2, 0, "260 104:0:0:1:1"),
    combatInput.log(3, 0, "260 104:0:1:0:1"),
    combatInput.log(4, 0, line),
    combatInput.tick(5, 15200),
  ]);
  expect(current.structured?.frame.phaseId).toBe("p2/main");
  expect(current.structured?.frame.atMs).toBe(15200);
  expect(current.structured?.frame.diagnostics).toEqual([]);
  expect(current.contentFailures).toEqual([]);
});

it.each([
  "Director 21:80034E6C:80000027:10:02:330A:00",
  "Director 21:80034E6C:80000027:15:03:330A:00",
  "Director 21:80034E6C:80000027:15:02:FFFF:00",
  "AddCombatant 03:400000AB:Lindschrat:00:64:0000:00::123:19200:1:1:0:0:0:0:100:100:0:0",
  "AddCombatant 03:400000AB:Lindschrat:00:64:000000CD:00::14380:19200:1:1:0:0:0:0:100:100:0:0",
])("ignores a non-transition packet during P1: %s", (line) => {
  const { session: current } = runEncounter(registration.encounter, [
    combatInput.zone(1, 0, "52F"),
    combatInput.log(2, 0, "260 104:0:0:1:1"),
    combatInput.log(3, 0, "260 104:0:1:0:1"),
    combatInput.log(4, 100, line),
  ]);
  expect(current.structured?.frame.phaseId).toBe("p1/opening");
  expect(current.structured?.frame.diagnostics).toEqual([]);
  expect(current.contentFailures).toEqual([]);
});

it.each([
  { kind: "ActorControl", fields: phaseTwoDirector },
  {
    kind: "AddedCombatant",
    fields: {
      name: "Lindschrat",
      npcNameId: "14380",
      job: "00",
      level: "64",
      ownerId: "0000",
      worldId: "00",
    },
  },
])("accepts the source P2 markers from every P1 phase without restarting P2: %j", (marker) => {
  const sources = document.phases.filter((phase) => phase.id.startsWith("p1/"));
  expect(sources.length).toBeGreaterThan(0);
  for (const phase of sources) {
    // Add a test-only entry to exercise each source with a real owned phase clock.
    const fixture = {
      ...document,
      phases: document.phases.map((candidate) =>
        candidate.id === phase.id
          ? {
              ...candidate,
              enter: [
                ...candidate.enter,
                {
                  beforeMs: 2500,
                  kind: "Ability",
                  atMs: undefined,
                  from: "p1/opening",
                  resumeAtMs: undefined,
                  fields: { id: { kind: "literal" as const, values: ["TEST_ENTRY"] } },
                },
              ],
            }
          : candidate,
      ),
    };
    const baseline = advance(timelineRuntime.create(fixture), 0, "InCombat", {
      inGameCombat: "1",
      isGameEntering: "1",
    });
    const active = advance(baseline, 100, "Ability", { id: "TEST_ENTRY" });
    expect(active.phaseId).toBe(phase.id);
    const entered = advance(active, 1000, marker.kind, marker.fields);
    expect(entered.phaseId).toBe("p2/start");
    const running = advance(entered, 20000);
    const repeated = advance(running, 21000, marker.kind, marker.fields);
    expect(repeated.phaseId).toBe("p2/main");
    expect(repeated.clocks).toEqual(running.clocks);
    expect(repeated.diagnostics).toEqual([]);
  }
});

it.each(["StartsUsing", "Ability"])(
  "recovers a missing P2 transition at %s and ignores later repeated anchors",
  (kind) => {
    const phase = kind === "StartsUsing" ? "p2/opening-cast" : "p2/main";
    const recovered = advance(started(), 1000, kind, { id: "B528", source: "Lindwurm" });
    expect(recovered.phaseId).toBe(phase);
    const running = advance(recovered, 20000);
    const repeated = advance(running, 21000, "InCombat", {
      inGameCombat: "1",
      isGameEntering: "1",
    });
    const late = advance(repeated, 22000, kind, { id: "B528", source: "Lindwurm" });
    expect(late.phaseId).toBe("p2/main");
    expect(late.diagnostics.filter((entry) => entry.kind === "ambiguous")).toEqual([]);
  },
);

it("finishes P2 predictions without a virtual fifty-minute wait and clears them on wipe", () => {
  const transition = advance(timelineRuntime.create(document), 0, "ActorControl", phaseTwoDirector);
  const start = advance(transition, 15200, "Ability", {
    id: "B528",
    source: "Lindwurm",
  });
  const end = advance(start, 551800);
  expect(end.cues.map((cue) => definitions.get(cue.eventId)?.name)).toContain(
    "Arcadian Hell (Boss Enrage)",
  );
  expect(end.diagnostics).toEqual([]);
  const wiped = advance(end, 552200, "ActorControl", { command: "4000000F" });
  expect(timelineRuntime.upcoming(wiped, 1000)).toEqual([]);
  expect(wiped.phaseId).toBeUndefined();
});
