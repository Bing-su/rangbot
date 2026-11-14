import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { session } from "$src/engine/session/session";
import { timelineDisplay } from "$src/engine/timeline/timeline-display";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 10000 });
const raids = [
  {
    id: "dt-raid-r11n",
    ability: "B3DA",
    source: "The Tyrant",
    phase: "fight/main",
    offsetMs: 236800,
  },
  {
    id: "dt-raid-r10n",
    ability: "B5A1",
    source: "Red Hot",
    phase: "fight/main",
    offsetMs: 156800,
  },
  {
    id: "dt-raid-r4n",
    ability: "92AD",
    source: "Wicked Thunder",
    phase: "fight/main",
    offsetMs: 101400,
  },
  {
    id: "dt-raid-r3s",
    ability: "9427",
    source: "Brute Bomber",
    phase: "fight/main",
    offsetMs: 370800,
  },
  {
    id: "dt-raid-r3n",
    ability: "93BE",
    source: "Brute Bomber",
    phase: "fight/main",
    offsetMs: 165700,
  },
  {
    id: "dt-raid-r9s",
    ability: "B3A0",
    source: "Vamp Fatale",
    phase: "fight/ending",
    offsetMs: 9000,
  },
  { id: "dt-raid-r10s", ability: "B381", source: "Red Hot", phase: "fight/main", offsetMs: 244800 },
  {
    id: "dt-raid-r11s",
    ability: "B434",
    source: "The Tyrant",
    phase: "fight/charybdistopia-onward",
    offsetMs: 118200,
  },
  {
    id: "dt-raid-r12s",
    ability: "B505",
    source: "Lindwurm",
    sources: ["Lindwurm", "Lindschrat"],
    phase: "p2/main",
    offsetMs: 168100,
  },
  {
    id: "dt-raid-r2n",
    ability: "917A",
    source: "Honey B. Lovely",
    phase: "fight/main",
    offsetMs: 88100,
  },
  {
    id: "dt-raid-r2s",
    ability: "9C25",
    source: "Honey B. Lovely",
    phase: "fight/main",
    offsetMs: 247600,
  },
].map((raid) => {
  const registration = registry.find((entry) => entry.id === raid.id);
  if (registration === undefined) {
    throw new Error(`Missing ${raid.id}`);
  }
  const encounter = session.create(registration.encounter).encounter;
  if (encounter.timeline === undefined) {
    throw new Error(`Missing timeline ${raid.id}`);
  }
  return Object.assign({}, raid, {
    encounter,
    document: timelineDocument.read(encounter.timeline),
  });
});

it.each(raids)("waits, recovers and resets through the ordered input adapter for $id", (raid) => {
  const sourceId = "late-connection";
  const inputs = [
    combatInput.zone(1, 0, raid.encounter.zoneId),
    combatInput.log(2, 0, "260 104:0:1:1:1"),
    combatInput.tick(3, 10000),
  ];
  const run = runEncounter(raid.encounter, inputs, sourceId);
  expect(session.display(run.session)).toEqual([{ kind: "waiting", id: "awaiting-sync" }]);
  expect(run.session.alerts).toEqual([]);
  const hit = combatInput.action(raid.ability, { id: "40000001", name: raid.source });
  const recovered = run.log(11000, hit).structured?.frame;
  expect(recovered?.phaseId).toBe(raid.phase);
  expect(recovered?.awaitingSync).toBe(false);
  expect(recovered?.clocks.some((clock) => clock.originMs === 11000 - raid.offsetMs)).toBe(true);
  expect(run.log(11001, hit).structured?.frame).toMatchObject({
    serial: recovered?.serial,
    generation: recovered?.generation,
  });
  run.next({
    kind: "sourceLost",
    elapsedMs: 12000,
  });
  expect(session.display(run.session)).toEqual([]);
  expect(run.session.structured?.frame.running).toBe(false);
});

it.each(raids)(
  "starts a known pull and rejects an unavailable-state transition for $id",
  (raid) => {
    const zone = combatInput.zone(1, 0, raid.encounter.zoneId);
    const idle = combatInput.log(2, 0, "260 104:0:0:1:1");
    const combat = combatInput.log(4, 100, "260 104:0:1:0:1");
    const started = runEncounter(raid.encounter, [zone, idle, { ...combat, sequence: 3 }]).session;
    expect(started.structured?.frame.running).toBe(true);
    expect(started.structured?.frame.awaitingSync).toBe(false);
    const unavailable = { kind: "combatStateUnavailable", sequence: 3, elapsedMs: 50 };
    const unknown = runEncounter(raid.encounter, [zone, idle, unavailable, combat]).session;
    expect(unknown.structured?.frame.running).toBe(false);
    expect(unknown.structured?.frame.awaitingSync).toBe(true);
  },
);

it.each(raids)(
  "recovers every authored ability anchor without replaying past cues for $id",
  (raid) => {
    let checked = 0;
    for (const phase of raid.document.phases) {
      for (const entry of phase.enter) {
        if (entry.resumeAtMs === undefined || entry.fields.id?.kind !== "literal") {
          continue;
        }
        const fields = Object.fromEntries(
          Object.entries(entry.fields).map(([key, value]) => {
            if (key !== "source") {
              return [key, value.values[0]];
            }
            const source = (raid.sources ?? [raid.source]).find((name) =>
              value.kind === "literal"
                ? value.values.includes(name)
                : value.values.some((pattern) =>
                    new RegExp(pattern, value.ignoreCase === true ? "i" : "").test(name),
                  ),
            );
            expect(
              source,
              `Missing source fixture for ${raid.id} ${entry.fields.id?.values[0]}`,
            ).toBeDefined();
            return [key, source];
          }),
        );
        const syncs = [
          ...phase.syncs.map((sync) => sync.signal),
          ...phase.events.flatMap((event) => event.syncs),
        ];
        expect(
          entry.resumeAtMs === 0 ||
            syncs.some(
              (sync) =>
                sync.kind === entry.kind &&
                sync.atMs === entry.resumeAtMs &&
                sync.fields.id?.values.includes(fields.id ?? "") === true,
            ),
        ).toBe(true);
        const initial = timelineRuntime.create(
          raid.document,
          timelinePlan
            .definitions(raid.document)
            .filter((event) => !event.shared && !event.selected && event.atMs >= 1000)
            .map((event) => ({
              id: event.id,
              beforeMs: 1000,
              on: { kind: "timelineCue", eventId: event.id },
            })),
        );
        const frame = timelineRuntime.step(initial, {
          kind: "advance",
          atMs: 10000,
          signals: [{ kind: entry.kind, fields }],
        });
        expect(frame.phaseId).toBe(phase.id);
        expect(frame.timelineError).toBeUndefined();
        expect(frame.cues.every((cue) => cue.atMs >= 10000)).toBe(true);
        const repeated = timelineRuntime.step(frame, {
          kind: "advance",
          atMs: 10001,
          signals: [{ kind: entry.kind, fields }],
        });
        expect(repeated.serial).toBe(frame.serial);
        expect(repeated.generation).toBe(frame.generation);
        expect(repeated.cues).toEqual([]);
        expect(timelineDisplay(frame).some((row) => row.kind === "event")).toBe(true);
        checked += 1;
      }
    }
    expect(checked).toBeGreaterThan(0);
  },
);

it.each(["B528", "B4D7", "B4D8", "B509", "BBE2"])(
  "does not use repeated R12S ability %s to start a timeline",
  (id) => {
    const raid = raids.find((entry) => entry.id === "dt-raid-r12s");
    if (raid === undefined) {
      throw new Error("Missing R12S");
    }
    const result = runEncounter(raid.encounter, [
      combatInput.zone(1, 0, raid.encounter.zoneId),
      combatInput.log(2, 0, "260 104:0:1:1:1"),
      combatInput.log(3, 1000, combatInput.cast(id, { id: "40000001", name: "Lindwurm" })),
      combatInput.log(4, 5000, combatInput.action(id, { id: "40000001", name: "Lindwurm" })),
    ]);
    expect(result.session.structured?.frame.awaitingSync).toBe(true);
    expect(result.session.structured?.frame.phaseId).toBeUndefined();
  },
);
