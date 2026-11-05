import protocol from "$project/tests/fixtures/protocol-log-examples.json";
import { blackHole } from "$project/tests/reference/black-hole";
import { grandCross } from "$project/tests/reference/grand-cross";
import { helloWorld } from "$project/tests/reference/hello-world";
import type { Rule } from "$project/tests/reference/mechanic-contract";
import { mechanicPilot } from "$project/tests/reference/mechanic-pilot";
import { pilotInput } from "$project/tests/reference/pilot-input";
import { type Observation, fixtures } from "$project/tests/reference/replay-fixtures";
import type { EncounterRegistration } from "$src/content/registration";
import { replay } from "$src/engine/replay";
import { expect, it, vi } from "vite-plus/test";

import blackHoleTimeline from "./black-hole.kdl?raw";
import grandCrossTimeline from "./grand-cross.kdl?raw";
import helloWorldTimeline from "./hello-world.kdl?raw";
import { registeredMechanics } from "./registered-mechanics";

vi.setConfig({ testTimeout: 5000 });

const sourceId = "mechanic-parity",
  actorIds = new Map<string, string>(),
  actor = (name: string | undefined, fallback = "boss") => {
    const key = name ?? fallback;
    let id = actorIds.get(key);
    if (id === undefined) {
      id = (0x40000001 + actorIds.size).toString(16).toUpperCase();
      actorIds.set(key, id);
    }
    return id;
  },
  log = (body: string) => `[12:00:00.000] ${body}`,
  ability = protocol.find(({ line, name }) => name === "Ability" && line.startsWith("21|")),
  numberedLine = ({ event }: Observation, lowercase: boolean) => {
    const hex = (value: string) => (lowercase ? value.toLowerCase() : value),
      source = hex(actor(event.sourceId)),
      target = hex(actor(event.targetId)),
      id = hex(event.id ?? ""),
      seconds = (event.durationMs ?? 0) / 1000;
    // oxlint-disable-next-line typescript/switch-exhaustiveness-check -- Only numbered families used in the three parity fixtures belong here.
    switch (event.kind) {
      case "Ability": {
        if (ability === undefined) {
          throw new Error("Missing ability fixture.");
        }
        return ability.line.replace("|40024FD1|", `|${source}|`).replace("|F67|", `|${id}|`);
      }
      case "StartsUsing": {
        return log(
          `StartsCasting 14:${source}:Boss:${id}:Cast:${target}:Target:${seconds}:0:0:0:0`,
        );
      }
      case "GainsEffect": {
        return log(
          `StatusAdd 1A:${id}:Effect:${seconds}:${source}:Boss:${target}:Target:${hex(event.count ?? "00")}:50000:50000`,
        );
      }
      case "ActorSetPos": {
        return log(`271 10F:${hex(actor(event.actorId))}:${event.heading ?? 0}:00:00:100:80:0`);
      }
      case "ActorControlExtra": {
        return log(`273 111:${hex(actor(event.actorId))}:${id}:${hex(event.param1 ?? "0")}:0:0:0`);
      }
      case "AddedCombatant": {
        return log(
          `AddCombatant 03:${hex(actor(event.actorId))}:${event.name ?? "Actor"}:00:01:0000:00::0:0:1:1:0:0:0:0:${event.x ?? ""}:${event.y ?? ""}:0:0`,
        );
      }
      case "SpawnNpcExtra": {
        return log(`272 110:${hex(actor(event.actorId))}:E0000000:${id}:01`);
      }
      case "Tether": {
        return log(`Tether 23:${source}:Hole:${target}:Target:0000:0000:${id}:00000000:0000:0000`);
      }
      default: {
        throw new Error(`Missing numbered fixture conversion for ${event.kind}.`);
      }
    }
  },
  // Add observed KDL execution anchors while retaining pre-anchor fixture evidence.
  withAnchor = (fixture: readonly Observation[], atMs: number, id: string) => [
    ...fixture.filter((entry) => entry.atMs < atMs),
    { atMs, event: { kind: "Ability" as const, id, sourceId: "boss" } },
    ...fixture.filter((entry) => entry.atMs >= atMs),
  ],
  mixedTetherFixture = fixtures.blackHole.flatMap((observation) => {
    const { atMs, event } = observation;
    if (event.kind !== "SpawnNpcExtra") {
      return [observation];
    }
    // The same actor can be reported by both log producers at one checkpoint.
    return [
      observation,
      { atMs, event: { kind: "Tether" as const, id: "0054", sourceId: event.actorId } },
    ];
  }),
  inputs = (fixture: readonly Observation[], lowercase: boolean) =>
    [
      { elapsedMs: 0, line: log("Territory 01:123:Example") },
      { elapsedMs: 0, line: log(`ChangePrimaryPlayer 02:${actor("P1")}:Player`) },
      ...fixture.map((observation) => ({
        elapsedMs: observation.atMs,
        line: observation.event.kind === "tick" ? undefined : numberedLine(observation, lowercase),
      })),
    ].map(({ elapsedMs, line }, sequence) =>
      line === undefined
        ? { elapsedMs, kind: "tick", sequence, sourceId }
        : { elapsedMs, imported: false, kind: "log", line, sequence, sourceId },
    ),
  compare = <Data>(
    registration: EncounterRegistration,
    module: { initial: Data; rules: readonly Rule<Data>[] },
    fixture: readonly Observation[],
    lowercase = false,
  ) => {
    const { frames, current } = replay.runOrdered(
      registration.encounter,
      sourceId,
      inputs(fixture, lowercase),
    );
    let legacy = mechanicPilot.create(module.initial, sourceId);
    const baseline = [];
    for (const frame of frames) {
      legacy = pilotInput.stepAccepted(legacy, module, pilotInput.prepare(frame));
      baseline.push(
        ...legacy.changes.map((change) =>
          change.kind === "retract"
            ? { id: change.id, kind: change.kind }
            : {
                id: change.id,
                kind: change.kind,
                dueMs: change.dueMs,
                messageKey: change.alert.messageKey,
                severity: change.alert.severity,
                values: change.alert.values ?? {},
                announce: change.sound,
              },
        ),
      );
    }
    const changes = frames.flatMap(({ state }) =>
      state.session.alertChanges.map((change) => {
        const parts: unknown = JSON.parse(change.id),
          id: unknown = Array.isArray(parts) ? parts.at(-1) : undefined;
        return change.kind === "retract"
          ? { id, kind: change.kind }
          : {
              id,
              kind: change.kind,
              dueMs: change.alert.dueMs,
              messageKey: change.alert.messageKey,
              severity: change.alert.severity,
              values: change.alert.values ?? {},
              announce: change.alert.speechKey !== undefined,
            };
      }),
    );
    return {
      actual: { changes, encounter: current.session.sharedState },
      expected: { changes: baseline, encounter: legacy.data },
    };
  };

it.each(["uppercase", "lowercase"])(
  "matches Hello World across the ordered fixture with %s IDs",
  (letterCase) => {
    const options = { language: "en", playerId: actor("P1") };
    const { actual, expected } = compare(
      registeredMechanics.top(options, "123", helloWorldTimeline),
      helloWorld.create(options),
      withAnchor(fixtures.helloWorld, 200, "7B55"),
      letterCase === "lowercase",
    );
    expect(actual).toEqual(expected);
    expect(actual.changes.length).toBeGreaterThan(1);
  },
);

it.each([
  { strategy: "dsa", display: "absolute", language: "en" },
  { strategy: "sda", display: "clock", language: "ko" },
  { strategy: "modified", display: "absolute", language: "ko" },
  { strategy: "none", display: "clock", language: "en" },
])(
  "matches Black Hole across all ten fixture rounds with $strategy",
  ({ strategy, display, language }) => {
    const options = {
      display,
      language,
      strategy,
      party: fixtures.party.map(({ id, role }) => ({ id: actor(id), role })),
      playerId: actor("D1"),
    };
    const { actual, expected } = compare(
      registeredMechanics.holes(options, "123", blackHoleTimeline),
      blackHole.create(options),
      withAnchor(mixedTetherFixture, 150, "BAFB"),
      language === "ko",
    );
    expect(actual).toEqual(expected);
    expect(actual.changes.length).toBeGreaterThan(1);
  },
);

it.each(["uppercase", "lowercase"])(
  "matches Grand Cross across the complete ordered fixture with %s IDs",
  (letterCase) => {
    const options = { language: "en", playerId: actor("P1") };
    const { actual, expected } = compare(
      registeredMechanics.cross(options, "123", grandCrossTimeline),
      grandCross.create(options),
      withAnchor(fixtures.grandCross, 11800, "BB14"),
      letterCase === "lowercase",
    );
    expect(actual).toEqual(expected);
    expect(actual.changes.length).toBeGreaterThan(1);
  },
);
