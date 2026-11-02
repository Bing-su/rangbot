/* oxlint-disable one-var, max-params, no-continue, no-ternary, unicorn/max-nested-calls, id-length -- Fixture matrices keep expected decisions and packet field names next to their explicit clock boundaries. */
import { describe, expect, it } from "vite-plus/test";

import authoringTypes from "../../../engine/authoring-types";
import content from "../../../engine/content";
import pilot from "../../../engine/mechanic-pilot";
import type { Frame } from "../../../engine/mechanic-pilot";
import blackHole from "./black-hole";
import blackHoleKdl from "./black-hole.kdl?raw";
import english from "./en.toml?raw";
import grandCross from "./grand-cross";
import grandCrossKdl from "./grand-cross.kdl?raw";
import helloWorld from "./hello-world";
import helloWorldKdl from "./hello-world.kdl?raw";
import korean from "./ko.toml?raw";
import messages from "./messages";
// oxlint-disable-next-line import/default -- Vite's raw loader supplies the default string for this type-only module.
import generated from "./messages.generated.ts?raw";
import fixtures from "./replay-fixtures";
import type { Observation } from "./replay-fixtures";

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

  it("generates IDs inside phase/loop/on-exit scopes rather than silently omitting them", () => {
    const nested = `timeline 1 "Nested" {
      phase "phase" {
        enter "Ability" id="A"
        event "latent1" 1.0 name="First"
        loop "cycle" start=2.0 every=3.0 {
          until "Ability" id="F" at=10.0
          event "latent2" 1.0 name="Second"
          on-exit { event "latent3" 1.0 name="Third"; }
        }
      }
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
const verifyTypes = () => {
  // @ts-expect-error Intent: misspelled timeline IDs must not typecheck.
  messages.cue("latent5");
  // @ts-expect-error Intent: a localized alert requires every declared variable.
  messages.alert("call", "getTether", { round: 1 });
  // @ts-expect-error Intent: invented variables cannot silently bypass catalog validation.
  messages.alert("call", "getTether", { direction: "North", extra: 1, round: 1 });
  // @ts-expect-error Intent: catalog keys are a finite generated union.
  messages.alert("call", "missingMessage", {});
};
void verifyTypes;
