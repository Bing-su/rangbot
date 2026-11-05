import protocolExamples from "$project/tests/fixtures/protocol-log-examples.json";
import { blackHole } from "$project/tests/reference/black-hole";
import { grandCross } from "$project/tests/reference/grand-cross";
import { helloWorld } from "$project/tests/reference/hello-world";
import { mechanicPilot as pilot } from "$project/tests/reference/mechanic-pilot";
import type { Frame } from "$project/tests/reference/mechanic-pilot";
import { pilotInput } from "$project/tests/reference/pilot-input";
import { fixtures } from "$project/tests/reference/replay-fixtures";
import type { Observation } from "$project/tests/reference/replay-fixtures";
import { authoringTypes } from "$src/engine/authoring/authoring-types";
import { content } from "$src/engine/content";
import { logInput } from "$src/engine/log/log-input";
import { describe, expect, it, vi } from "vite-plus/test";

import blackHoleKdl from "./black-hole.kdl?raw";
import english from "./en.toml?raw";
import grandCrossKdl from "./grand-cross.kdl?raw";
import helloWorldKdl from "./hello-world.kdl?raw";
import korean from "./ko.toml?raw";
import { messages } from "./messages";
// oxlint-disable-next-line import/default -- Vite's raw loader supplies the default string for this type-only module.
import generated from "./messages.generated.ts?raw";

vi.setConfig({ testTimeout: 5000 });

const { run } = pilot,
  final = <Data>(frames: readonly Frame<Data>[]): Frame<Data> => {
    const frame = frames.at(-1);
    if (frame === undefined) {
      throw new Error("Missing replay frame");
    }
    return frame;
  },
  top = () => helloWorld.create({ language: "en", playerId: "P1" }),
  cross = () => grandCross.create({ language: "en", playerId: "P1" }),
  holes = (playerId = "D1", strategy = "dsa", display = "absolute", language = "en") =>
    blackHole.create({ display, language, party: fixtures.party, playerId, strategy }),
  gain = (atMs: number, id: string, targetId = "P1", durationMs = 10_000): Observation => ({
    atMs,
    event: { durationMs, id, kind: "GainsEffect", targetId },
  }),
  tick = (atMs: number): Observation => ({ atMs, event: { kind: "tick" } });

it.each([false, true])(
  "requires the observed tether application at the reminder deadline (%s)",
  (removed) => {
    const sourceId = "tether-lifetime",
      initial = pilotInput.create(
        { zoneId: "123" },
        sourceId,
        helloWorld.create({ language: "en" }),
      ),
      log = (previous: typeof initial, line: string, elapsedMs: number, sequence: number) =>
        pilotInput.step(previous, {
          elapsedMs,
          imported: false,
          kind: "log",
          line,
          sequence,
          sourceId,
        }),
      entered = log(initial, "[12:00:00.000] Territory 01:123:Example", 0, 1),
      player = log(entered, "[12:00:00.000] ChangePrimaryPlayer 02:10000001:Player", 1, 2),
      gained = log(
        player,
        "[12:00:00.000] StatusAdd 1A:D71:Tether:10.00:40000001:Boss:10000001:Player:00:50000:60000",
        2,
        3,
      ),
      boundary = removed
        ? log(
            gained,
            "[12:00:00.000] StatusRemove 1E:D71:Tether:0.00:40000001:Boss:10000001:Player:00:50000:60000",
            1252,
            4,
          )
        : gained,
      delivered = pilotInput.step(boundary, {
        elapsedMs: 1252,
        kind: "tick",
        sequence: removed ? 5 : 4,
        sourceId,
      });
    expect(gained.pilot.tasks).toHaveLength(1);
    expect(delivered.pilot.alerts["hello-world/tether-tower"]?.messageKey).toBe(
      removed ? undefined : "unknown",
    );
  },
);

it("feeds parsed ACT observations into the Hello World pilot without renumbering", () => {
  const playerId = "10000001",
    sourceId = "act-fixture",
    module = helloWorld.create({ language: "en", playerId });
  let state = pilotInput.create({ zoneId: "123" }, sourceId, module);
  const lines = [
    "[12:00:00.000] StatusAdd 1A:d65:Rot:5.00:40000001:Boss:10000001:Player:00:50000:60000",
    "[12:00:00.000] ChatLog 00:0038::unmapped observation",
    "[12:00:00.000] StatusRemove 1E:D65:Rot:0.00:40000001:Boss:10000001:Player:00:50000:60000",
  ];
  const frames = lines.map((line, index) => {
    state = pilotInput.step(state, {
      elapsedMs: index,
      imported: false,
      kind: "log",
      line,
      sequence: index + 5,
      sourceId,
    });
    return state.pilot;
  });
  expect(frames.map((item) => item.data.rot[playerId])).toEqual(["blue", "blue", undefined]);
  expect(state.pilot).toMatchObject({ halted: false, sequence: 7 });
  const gap = pilotInput.step(state, { elapsedMs: 4, kind: "tick", sequence: 9, sourceId });
  expect(gap).toMatchObject({
    input: { session: { inputKind: "sourceLost" } },
    pilot: { halted: true },
  });
  const reentered = pilotInput.step(gap, {
    elapsedMs: 5,
    imported: false,
    kind: "log",
    line: "[12:00:00.000] Territory 01:123:Example",
    sequence: 10,
    sourceId,
  });
  expect(reentered.pilot).toMatchObject({ data: { rot: {} }, halted: false });
});

it("feeds parsed positions into Black Hole without filling blank coordinates", () => {
  const sourceId = "act-fixture",
    module = holes(),
    lines = [
      "[12:00:00.000] 271 10F:40000001:0:00:00:100:80:0",
      "[12:00:00.000] AddCombatant 03:40000002:Black Hole:00:01:0000:00::0:0:1:1:0:0:0:0:100:80:0:0",
      "[12:00:00.000] AddCombatant 03:40000003:Black Hole:00:01:0000:00::0:0:1:1:0:0:0:0::80:0:0",
    ];
  let frame = pilot.create(module.initial, sourceId);
  for (const [index, line] of lines.entries()) {
    const { parsed } = logInput.read(line);
    if (parsed.kind !== "event") {
      throw new Error("Invalid ACT fixture");
    }
    frame = pilot.stepLog(frame, module, {
      atMs: index,
      event: parsed.event,
      sequence: index + 1,
      sourceId,
    });
  }
  expect(frame.data.headings).toEqual({ "40000001": 0 });
  expect(frame.data.actors).toEqual({ "40000002": 0 });
  expect(frame.halted).toBe(false);
});

it("runs the Hello World label from a session KDL cue", () => {
  const sourceId = "act-fixture",
    ability = protocolExamples.find(
      ({ name, line }) => name === "Ability" && line.startsWith("21|"),
    );
  if (ability === undefined) {
    throw new Error("Missing ACT ability fixture");
  }
  const initial = pilotInput.create({ timeline: helloWorldKdl, zoneId: "123" }, sourceId, top()),
    entered = pilotInput.step(initial, {
      elapsedMs: 0,
      imported: false,
      kind: "log",
      line: "[12:00:00.000] Territory 01:123:Example",
      sequence: 1,
      sourceId,
    }),
    started = pilotInput.step(entered, {
      elapsedMs: 1,
      imported: false,
      kind: "log",
      line: ability.line.replace("|F67|", "|7B55|"),
      sequence: 2,
      sourceId,
    });
  expect(started.pilot.alerts["hello-world/timeline"]?.messageKey).toBe("helloWorld");
  expect(started.pilot.sequence).toBe(2);
});

describe("complex mechanic authoring contracts", () => {
  it("generates event IDs and required variables from the actual bilingual KDL/TOML sources", () => {
    expect(
      authoringTypes
        .generate(english, korean, [blackHoleKdl, grandCrossKdl, helloWorldKdl])
        .replaceAll(/\s/g, ""),
    ).toBe(generated.replaceAll(/\s/g, ""));
    expect(() =>
      authoringTypes.generate(english, korean.replace("{{direction}}", "{{wrong}}"), [
        blackHoleKdl,
      ]),
    ).toThrow("parameters");
    expect(() => authoringTypes.generate(english, korean, [helloWorldKdl, helloWorldKdl])).toThrow(
      "unique",
    );
    expect(messages.cue(["latent1", "latent4"])).toEqual({
      eventId: ["latent1", "latent4"],
      kind: "timelineCue",
    });
  });

  it("connects both single and multiple typed timeline event IDs to executable bindings", () => {
    const one = final(
        run(top(), [{ atMs: 0, event: { eventId: "helloWorld", kind: "timelineCue" } }]),
      ),
      many = final(
        run(cross(), [{ atMs: 0, event: { eventId: "grandCross2", kind: "timelineCue" } }]),
      );
    expect(one.alerts["hello-world/timeline"]?.messageKey).toBe("helloWorld");
    expect(many.alerts["grand-cross/timeline"]?.messageKey).toBe("raidwide");
  });

  it("generates IDs inside loops and follow-up phases", () => {
    const nested = `timeline 1 "Nested" {
      phase "phase" {
        enter "Ability" id="A"
        event "latent1" 1.0 name="First"
        loop "cycle" start=2.0 every=3.0 {
          until "Ability" id="F" at=10.0
          event "latent2" 1.0 name="Second"
        }
      }
      phase "next" { enter "Ability" id="F" from="phase"; event "latent3" 1.0 name="Third"; }
    }`,
      result = authoringTypes.generate(english, korean, [nested]);
    expect(result).toContain('| "latent1"');
    expect(result).toContain('| "latent2"');
    expect(result).toContain('| "latent3"');
  });

  it.each(["blackHole", "grandCross", "helloWorld"] as const)(
    "replays %s deterministically with immutable earlier frames",
    (name) => {
      // Each module has its own typed state; compare their common serialized replay results here.
      const replay = () => {
          if (name === "blackHole") {
            return run(holes(), fixtures.blackHole);
          }
          if (name === "grandCross") {
            return run(cross(), fixtures.grandCross);
          }
          return run(top(), fixtures.helloWorld);
        },
        first = replay();
      expect(first).toEqual(replay());
      expect(
        first.some((frame) =>
          frame.trace.some(
            (entry) =>
              entry.stage === "error" ||
              entry.stage === "invalid" ||
              entry.stage === "discontinuity",
          ),
        ),
      ).toBe(false);
      expect(Object.isFrozen(first[0]?.data)).toBe(true);
    },
  );

  it("renders every emitted message with complete variables in both languages", async () => {
    const i18n = await content.createI18n("en", { en: english, ko: korean }),
      frames = [
        ...run(holes(), fixtures.blackHole),
        ...run(cross(), fixtures.grandCross),
        ...run(top(), fixtures.helloWorld),
      ];
    for (const frame of frames) {
      for (const change of frame.changes) {
        if (change.alert === undefined) {
          continue;
        }
        for (const language of ["en", "ko"]) {
          expect(
            content.translate(i18n, change.alert.messageKey, {
              language,
              values: change.alert.values,
            }).kind,
          ).toBe("translated");
        }
      }
    }
    const koreanFrames = run(holes("D1", "dsa", "absolute", "ko"), fixtures.blackHole),
      first = koreanFrames
        .flatMap((frame) => frame.changes)
        .find((change) => change.alert?.messageKey === "getTether");
    expect(first?.alert?.values?.direction).toBe("북쪽");
  });
});

describe("Black Hole ten-stage assignment chain", () => {
  it("executes all ten rounds through real counters, actor positions and tether collection", () => {
    const frames = run(holes(), fixtures.blackHole),
      assignments = frames
        .flatMap((frame) => frame.changes)
        .filter(
          (change) => change.id.startsWith("black-hole/assignment/") && change.kind === "upsert",
        )
        .map((change) => change.alert);
    expect(assignments.map((alert) => alert?.values?.round)).toEqual([
      1, 2, 3, 4, 5, 6, 7, 8, 9, 10,
    ]);
    expect(
      assignments.slice(0, 4).map((alert) => [alert?.messageKey, alert?.values?.direction]),
    ).toEqual([
      ["getTether", "North"],
      ["getTether", "North"],
      ["getTether", "North"],
      ["passTether", undefined],
    ]);
    expect(frames.flatMap((frame) => frame.changes).filter((change) => change.sound)).toHaveLength(
      10,
    );
  });

  it.each([
    ["dsa", "D1", 4, "passTether", undefined],
    ["sda", "D1", 4, "keepTether", undefined],
    ["sda", "S2", 4, "getTether", "Clockwise 2"],
    ["sda", "D2", 5, "getTether", "Clockwise 1"],
    ["modified", "D1", 2, "getTether", "Clockwise 1/Clockwise 2"],
    ["modified", "S3", 9, "getTether", "Clockwise 1/Clockwise 2"],
    ["dsa", "S3", 10, "getTether", "Clockwise 1"],
    ["sda", "D3", 10, "getTether", "Clockwise 1"],
    ["dsa", "D3", 6, "middleTether", "Clockwise 1"],
    ["sda", "S3", 6, "middleTether", "Clockwise 2"],
    ["dsa", "S2", 4, "middleTether", "Clockwise 2"],
    ["sda", "D2", 4, "middleTether", "Clockwise 1"],
    ["dsa", "S3", 7, "middleTether", "Clockwise 2"],
    ["sda", "D3", 7, "middleTether", "Clockwise 1"],
    ["dsa", "A1", 3, "getTether", "Clockwise 3"],
    ["sda", "A1", 5, "keepTether", undefined],
    ["sda", "A2", 6, "getTether", "Clockwise 3"],
    ["modified", "A2", 8, "keepTether", undefined],
  ])("%s %s round %i produces %s", (strategy, player, round, key, direction) => {
    const frames = run(holes(player, strategy, "clock"), fixtures.blackHole),
      output = frames
        .flatMap((frame) => frame.changes)
        .find((change) => change.alert?.values?.round === round)?.alert;
    expect(output?.messageKey).toBe(key);
    expect(output?.values?.direction).toBe(direction);
  });

  it("gates personal assignments on full roster invariants and observed geometry", () => {
    const missing = fixtures.blackHole.filter(
        ({ event }) => !(event.kind === "GainsEffect" && event.targetId === "S1"),
      ),
      noHeading = fixtures.blackHole.filter(({ event }) => event.kind !== "ActorSetPos"),
      duplicateSlot = fixtures.blackHole.map((observation) =>
        observation.event.targetId === "S2"
          ? { ...observation, event: { ...observation.event, id: "BBC" } }
          : observation,
      );
    for (const observations of [missing, noHeading, duplicateSlot]) {
      expect(final(run(holes(), observations)).alerts["black-hole/assignment/10"]?.messageKey).toBe(
        "unknown",
      );
    }
  });

  it("does not accept swapped line observations merely because the final roster counts balance", () => {
    const prefix = fixtures.blackHole.filter(({ atMs }) => atMs < 200),
      result = final(
        run(holes(), [
          ...prefix,
          gain(150, "BBD", "D1"),
          gain(150, "BBC", "D2"),
          { atMs: 200, event: { actorId: "hole0", id: "0054", kind: "SpawnNpcExtra" } },
          tick(300),
        ]),
      );
    expect(result.alerts["black-hole/assignment/1"]?.messageKey).toBe("unknown");
  });

  it("deduplicates the two tether representations and BAFC bursts", () => {
    const prefix = fixtures.blackHole.filter(({ atMs }) => atMs < 300),
      observations: readonly Observation[] = [
        ...prefix,
        { atMs: 200, event: { id: "0054", kind: "Tether", sourceId: "hole0" } },
        tick(300),
        { atMs: 1000, event: { id: "BAFC", kind: "Ability", sourceId: "Black Hole" } },
        { atMs: 1001, event: { id: "BAFC", kind: "Ability", sourceId: "Black Hole" } },
        tick(1101),
      ],
      result = final(run(holes(), observations));
    expect(result.data.round).toBe(2);
    expect(result.data.tethers).toEqual([]);
  });

  it("collects an actor arriving after its spawn packet inside the 100ms delay", () => {
    const observations = fixtures.blackHole.filter(
        ({ atMs, event }) => atMs < 300 && event.actorId !== "hole0",
      ),
      result = final(
        run(holes(), [
          ...observations,
          { atMs: 200, event: { actorId: "hole0", id: "0054", kind: "SpawnNpcExtra" } },
          {
            atMs: 250,
            event: { actorId: "hole0", kind: "AddedCombatant", name: "Black Hole", x: 100, y: 80 },
          },
          tick(300),
        ]),
      );
    expect(result.alerts["black-hole/assignment/1"]?.values?.direction).toBe("North");
  });

  it.each(["RemovedCombatant", "AddedCombatant"] as const)(
    "does not use a prior Black Hole position after %s without position",
    (kind) => {
      const prefix = fixtures.blackHole.filter(({ atMs }) => atMs < 200),
        result = final(
          run(holes(), [
            ...prefix,
            { atMs: 199, event: { actorId: "hole0", kind } },
            { atMs: 200, event: { actorId: "hole0", id: "0054", kind: "SpawnNpcExtra" } },
            tick(300),
          ]),
        );
      expect(result.data.actors.hole0).toBeUndefined();
      expect(result.data.tethers).toEqual([]);
    },
  );

  it("recomputes north only from a teleport in the current boss lifetime", () => {
    const teleport = {
        actorId: "boss",
        id: "0197",
        kind: "ActorControlExtra",
        param1: "1E44",
      } as const,
      frames = run(holes(), [
        { atMs: 0, event: { durationMs: 0, id: "BAE5", kind: "StartsUsing", sourceId: "boss" } },
        { atMs: 1, event: { actorId: "boss", heading: 0, kind: "ActorSetPos" } },
        { atMs: 2, event: teleport },
        tick(102),
        { atMs: 200, event: teleport },
        { atMs: 201, event: { actorId: "boss", kind: "AddedCombatant" } },
        { atMs: 202, event: { actorId: "boss", heading: Math.PI / 2, kind: "ActorSetPos" } },
        tick(300),
        { atMs: 301, event: teleport },
        tick(401),
      ]);
    expect(frames[4]?.data.north).toBe(0);
    expect(frames[8]?.data.north).toBeUndefined();
    expect(final(frames).data.north).toBe(3);
  });

  it("does not resolve an old tether against the replacement Black Hole position", () => {
    const prefix = fixtures.blackHole.filter(({ atMs }) => atMs < 200),
      result = final(
        run(holes(), [
          ...prefix,
          { atMs: 200, event: { actorId: "hole0", id: "0054", kind: "SpawnNpcExtra" } },
          { atMs: 201, event: { actorId: "hole0", kind: "RemovedCombatant" } },
          {
            atMs: 202,
            event: { actorId: "hole0", kind: "AddedCombatant", name: "Black Hole", x: 120, y: 100 },
          },
          tick(300),
        ]),
      );
    expect(result.data.actors.hole0).toBe(1);
    expect(result.data.tethers).toEqual([]);
  });

  it("keeps delayed tethers and assignments inside their original round boundary", () => {
    const prefix = fixtures.blackHole.filter(({ atMs }) => atMs < 200),
      frames = run(holes(), [
        ...prefix,
        { atMs: 200, event: { actorId: "hole0", id: "0054", kind: "SpawnNpcExtra" } },
        { atMs: 250, event: { id: "BAFC", kind: "Ability", sourceId: "Black Hole" } },
        { atMs: 250, event: { actorId: "hole1", id: "0054", kind: "SpawnNpcExtra" } },
        tick(300),
        tick(350),
      ]),
      boundary = frames.at(-2);
    expect(boundary?.data.tethers).toEqual([]);
    expect(boundary?.alerts).toEqual({});
    expect(final(frames).data.tethers).toEqual([1]);
  });
});

describe("Grand Cross truth, durations, geometry-free laser decisions and independent timers", () => {
  it("emits each early debuff-set warning once while still collecting later statuses", () => {
    const prefix = fixtures.grandCross.filter(({ atMs }) => atMs <= 3300),
      observations: readonly Observation[] = [
        ...prefix,
        gain(3400, "15AA", "P1", 36_000),
        tick(3500),
        {
          atMs: 5000,
          event: { durationMs: 8700, id: "BB14", kind: "StartsUsing", sourceId: "Neo Exdeath" },
        },
        gain(6000, "15A9", "P1", 76_000),
        tick(6100),
      ],
      frames = run(cross(), observations),
      early = frames
        .flatMap((frame) => frame.changes)
        .filter((change) => change.id === "grand-cross/early-raidwide");
    expect(early).toHaveLength(2);
    expect(final(frames).data.effects.P1?.secondShortBomb).toBe(36_000);
  });

  it("captures which debuff set scheduled an early decision across a counter change", () => {
    const prefix = fixtures.grandCross.filter(({ atMs }) => atMs <= 3100),
      observations: readonly Observation[] = [
        ...prefix,
        gain(4200, "15A8", "P1", 51_000),
        {
          atMs: 4250,
          event: { durationMs: 8700, id: "BB14", kind: "StartsUsing", sourceId: "Neo Exdeath" },
        },
        tick(4300),
      ],
      result = final(run(cross(), observations));
    expect(result.data.count).toBe(2);
    expect(result.alerts["grand-cross/short"]?.values).toEqual({ action: "Spread", order: 1 });
  });
  it.each([
    [36_000, "secondShortBomb"],
    [37_000, "firstShortBomb"],
    [51_000, "firstShortBomb"],
    [52_000, "secondLongBomb"],
    [61_000, "secondLongBomb"],
    [62_000, "firstLongBomb"],
  ])("classifies bomb %ims as %s", (duration, expected) => {
    expect(grandCross.bucket("15AA", duration)).toBe(expected);
  });

  it("resolves short and long truth independently and schedules bombs/gazes/Entropy/Fluid", () => {
    const frames = run(cross(), fixtures.grandCross),
      result = final(frames),
      calls = frames.flatMap((frame) => frame.changes).map((change) => change.alert);
    expect(result.data.truths).toEqual([true, false, false, true]);
    expect(calls).toEqual(
      expect.arrayContaining([
        expect.objectContaining({
          id: "grand-cross/short",
          values: { action: "Spread", order: 1 },
        }),
        expect.objectContaining({ id: "grand-cross/long", values: { action: "Spread", order: 2 } }),
        expect.objectContaining({ id: "grand-cross/bomb", values: { action: "Stop Everything" } }),
        expect.objectContaining({
          id: "grand-cross/shortShriek",
          values: { action: "Look Away from", players: "Gaze1" },
        }),
        expect.objectContaining({
          id: "grand-cross/longShriek",
          values: { action: "Face", players: "Gaze2" },
        }),
        expect.objectContaining({
          id: "grand-cross/chaos",
          values: { action: "Stack for Donuts" },
        }),
        expect.objectContaining({ id: "grand-cross/chaos", values: { action: "Bait Puddles" } }),
      ]),
    );
    expect(result.alerts["grand-cross/laser"]).toBeUndefined();
  });

  it.each(["C392", "C393", "C3A1", "C3A2"])(
    "evaluates %s for both wounds and death/field",
    (castId) => {
      for (const wound of ["white", "black"]) {
        for (const status of ["death", "field"]) {
          const state = { ...grandCross.initial(), effects: { P1: { [status]: 1, [wound]: 1 } } },
            result = grandCross.laser(state, { language: "en", playerId: "P1" }, castId),
            real = ["C392", "C393"].includes(castId),
            blueLeft = ["C393", "C3A2"].includes(castId),
            keep = (status === "death") === real,
            blue = keep ? wound === "black" : wound === "white";
          expect(result.alerts[0]?.values).toEqual({
            color: blue ? "Blue" : "Purple",
            direction: blue === blueLeft ? "Left" : "Right",
          });
        }
      }
    },
  );

  it("does not invent filler, bomb truth, or fake Fluid from missing observations", () => {
    const state = grandCross.initial();
    expect(grandCross.personal(state, { language: "en", playerId: "P1" }, true, 1)).toEqual([]);
    const result = final(
      run(cross(), [gain(0, "15AA", "P1", 36_000), gain(0, "15AC", "Chaos", 20_000), tick(40_000)]),
    );
    expect(result.alerts["grand-cross/bomb"]?.messageKey).toBe("unknown");
    expect(result.alerts["grand-cross/fluid"]).toBeUndefined();
    expect(result.trace.some((entry) => entry.stage === "guard-false")).toBe(true);
  });
});

describe("TOP P3 Hello World", () => {
  it("retains contradictory smell evidence even when another packet restores the initial color", () => {
    const observations = [
        ...fixtures.helloWorld.filter(({ atMs }) => atMs === 0),
        gain(100, "D6F", "P1"),
        gain(200, "D6E", "P1"),
        tick(500),
      ],
      result = final(run(top(), observations));
    expect(result.data.color).toBeUndefined();
    expect(result.alerts["hello-world/color"]?.messageKey).toBe("unknown");
  });

  it("invalidates an inferred color when contradictory evidence arrives after its deadline", () => {
    const observations = [
        ...fixtures.helloWorld.filter(({ atMs }) => atMs <= 500),
        gain(600, "D6F", "P1"),
      ],
      result = final(run(top(), observations));
    expect(result.data.color).toBeUndefined();
    expect(result.alerts["hello-world/color"]?.messageKey).toBe("unknown");
  });
  it("infers color, follows all four latent cycles, and stops pass calls after the third", () => {
    const frames = run(top(), fixtures.helloWorld),
      result = final(frames),
      calls = frames.flatMap((frame) => frame.changes).map((change) => change.alert);
    expect(result.data.color).toBe("red");
    expect(result.data.count).toBe(3);
    expect(calls.filter((alert) => alert?.messageKey === "tower")).toHaveLength(4);
    expect(calls.filter((alert) => alert?.messageKey === "passRot")).toHaveLength(3);
    expect(calls).toContainEqual(
      expect.objectContaining({ messageKey: "betweenTowers", values: { color: "Blue" } }),
    );
    expect(calls.some((alert) => alert?.messageKey === "spread")).toBe(true);
    expect(result.data.rot.P1).toBeUndefined();
    expect(frames[1]?.data.defamation).toEqual(["P1"]);
  });

  it.each([
    ["D71", 23_000, "stackByTower", "Blue"],
    ["DAF", 44_000, "outsideTowers", "Red"],
    ["D71", 65_000, "stackByTower", "Blue"],
    ["DAF", 86_000, "betweenTowers", "Blue"],
  ])("resolves %s duration %i from the current inferred color", (id, duration, key, color) => {
    const observations = [
        ...fixtures.helloWorld.filter(({ atMs }) => atMs <= 500),
        gain(1000, id, "P1", duration),
        tick(1000 + duration - 8750),
      ],
      result = final(run(top(), observations));
    expect(result.alerts["hello-world/tether-tower"]).toMatchObject({
      messageKey: key,
      values: { color },
    });
  });

  it("rejects partial/conflicting colors and deduplicates repeated defamation packets", () => {
    const start = fixtures.helloWorld.filter(({ atMs }) => atMs === 0),
      conflict = [...start, gain(100, "D6F", "P2"), tick(500)],
      partial = [
        ...start.filter(({ event }) => !(event.targetId === "P2" && event.id === "D6E")),
        tick(500),
      ],
      duplicate = [...start, gain(100, "D6D", "P1"), tick(500)];
    for (const observations of [conflict, partial]) {
      expect(final(run(top(), observations)).alerts["hello-world/color"]?.messageKey).toBe(
        "unknown",
      );
    }
    expect(final(run(top(), duplicate)).data.color).toBe("red");
    expect(final(run(top(), duplicate)).data.defamation).toHaveLength(2);
  });

  it.each([0, 1, 2, 3, 4, 5, 6, 7])(
    "reads patch break count %i when the regression timer resolves",
    (count) => {
      const observations: Observation[] = [];
      for (let index = 0; index < count; index += 1) {
        observations.push(
          gain(index * 1100, "DBC", "Party", 960),
          gain(index * 1100 + 1, "DBC", "OtherParty", 960),
        );
      }
      const atMs = count * 1100;
      observations.push(gain(atMs, "DC9"), tick(atMs + 4000));
      const result = final(run(top(), observations));
      expect(result.data.patchCount).toBe(count);
      expect(result.alerts["hello-world/break"] !== undefined).toBe(count % 2 === 1);
    },
  );

  it("allows remote regression only at seven and resets eight after its status duration", () => {
    const observations: Observation[] = [];
    for (let index = 0; index < 7; index += 1) {
      observations.push(gain(index * 1100, "DBC", "Party", 960));
    }
    observations.push(
      gain(8000, "DCA"),
      tick(12_000),
      gain(13_000, "DBC", "Party", 960),
      tick(13_959),
      tick(13_960),
    );
    const frames = run(top(), observations);
    expect(
      frames.find((frame) => frame.nowMs === 12_000)?.alerts["hello-world/break"]?.messageKey,
    ).toBe("breakTether");
    expect(frames.find((frame) => frame.nowMs === 13_959)?.data.patchCount).toBe(8);
    expect(final(frames).data.patchCount).toBe(0);
  });

  it("cancels stale regression/spread decisions after removal or refreshed status", () => {
    const result = final(
      run(top(), [
        gain(0, "DBC", "Other", 960),
        gain(0, "DC9"),
        gain(0, "DC6", "P1", 27_000),
        { atMs: 1000, event: { id: "DC9", kind: "LosesEffect", targetId: "P1" } },
        gain(2000, "DC6", "P1", 27_000),
        tick(24_000),
        tick(26_000),
      ]),
    );
    expect(result.alerts["hello-world/break"]).toBeUndefined();
    expect(result.alerts["hello-world/spread"]?.messageKey).toBe("spread");
    expect(result.changes).toHaveLength(1);
  });

  it("collects remote rot too and reports unavailable absence rather than inventing Get Rot", () => {
    const result = final(
      run(top(), [
        gain(0, "D65", "Other"),
        { atMs: 100, event: { id: "7B60", kind: "Ability", sourceId: "Omega" } },
      ]),
    );
    expect(result.alerts["hello-world/pass/0"]?.messageKey).toBe("getRotUnknown");
    expect(result.data.count).toBe(1);
  });
});

// Compile-time author diagnostics must fail when an ID, key, or required variable drifts.
export const verifyTypes = (): void => {
  // @ts-expect-error Intent: misspelled timeline IDs must not typecheck.
  messages.cue("latent5");
  // @ts-expect-error Intent: a localized alert requires every declared variable.
  messages.spokenAlert("call", "getTether", { round: 1 });
  // @ts-expect-error Intent: invented variables cannot silently bypass catalog validation.
  messages.spokenAlert("call", "getTether", { direction: "North", extra: 1, round: 1 });
  // @ts-expect-error Intent: catalog keys are a finite generated union.
  messages.spokenAlert("call", "missingMessage", {});
};
