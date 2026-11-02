import { describe, expect, it } from "vite-plus/test";
import { z } from "zod";

import timelineDocument from "../../../../../engine/timeline-document";
import runtime from "../../../../../engine/timeline-runtime";
import anthelionCircle from "./fixtures/anthelion-circle.json?raw";
import anthelionParhelion from "./fixtures/anthelion-parhelion.json?raw";
import holyCircle from "./fixtures/holy-circle.json?raw";
import holyParhelion from "./fixtures/holy-parhelion.json?raw";
import source from "./timeline.kdl?raw";

type Frame = ReturnType<typeof runtime.create>;

const timestamp = z.number().int().nonnegative(),
  observation = z.strictObject({
    at_ms: timestamp,
    fields: z.record(z.string(), z.string()),
    type: z.string().nonempty(),
  }),
  fixture = z.strictObject({
    end_ms: timestamp,
    observations: z.array(observation),
    version: z.literal(1),
  }),
  document = timelineDocument.read(source),
  replay = (raw: string) => {
    const input = fixture.parse(JSON.parse(raw)),
      groups = new Map<number, z.infer<typeof observation>[]>(),
      cues: Frame["cues"][number][] = [],
      diagnostics: Frame["diagnostics"][number][] = [];
    for (const event of input.observations) {
      groups.set(event.at_ms, [...(groups.get(event.at_ms) ?? []), event]);
    }
    let frame = runtime.create(document);
    for (const [atMs, signals] of groups) {
      frame = runtime.step(frame, {
        atMs,
        kind: "advance",
        signals: signals.map(({ fields, type }) => ({ fields, kind: type })),
      });
      cues.push(...frame.cues);
      diagnostics.push(...frame.diagnostics);
    }
    frame = runtime.step(frame, { atMs: input.end_ms, kind: "advance", signals: [] });
    return {
      cues: [...cues, ...frame.cues],
      diagnostics: [...diagnostics, ...frame.diagnostics],
      frame,
    };
  };

describe("Hydaelyn synthetic full-timeline replay", () => {
  it.each([
    [holyCircle, "highest-holy-first", "parhelic-circle-first"],
    [holyParhelion, "highest-holy-first", "parhelion-first"],
    [anthelionCircle, "anthelion-first", "parhelic-circle-first"],
    [anthelionParhelion, "anthelion-first", "parhelion-first"],
  ])(
    "executes each authored route without ambiguous control or missing choices",
    (raw, first, second) => {
      const result = replay(raw),
        repeated = replay(raw),
        expectedIds = document.phases
          .flatMap((phase) =>
            [
              phase.events,
              phase.branches.flatMap((branch) =>
                [
                  branch.options
                    .filter((option) => option.id === first || option.id === second)
                    .flatMap((option) => option.events),
                  branch.merge?.events ?? [],
                ].flat(),
              ),
            ].flat(),
          )
          .map((event) => event.id);
      expect(result.diagnostics).toEqual([]);
      expect(result.frame.history.map((choice) => choice.optionId)).toEqual([first, second]);
      expect(result.frame.phaseId).toBe("lightwaves");
      expect(result.cues.at(-1)?.eventId).toBe("lightwaves-merge-heros-s-radiance-enrage-1");
      expect(new Set(result.cues.map((cue) => cue.occurrenceId)).size).toBe(result.cues.length);
      expect(new Set(result.cues.map((cue) => cue.eventId))).toEqual(new Set(expectedIds));
      expect(repeated).toEqual(result);
    },
  );
});
