// These authored offsets distinguish actual paths from cactbot's artificial jump coordinates.
import { parse } from "smol-toml";
import { describe, expect, it } from "vite-plus/test";
import { z } from "zod";

import content from "../../../../../engine/content";
import timelineDocument from "../../../../../engine/timeline-document";
import englishSource from "./en.toml?raw";
import koreanSource from "./ko.toml?raw";
import provenanceSource from "./source.toml?raw";
import source from "./timeline.kdl?raw";

const document = timelineDocument.read(source),
  english = content.readCatalog(englishSource).messages,
  korean = content.readCatalog(koreanSource).messages,
  sourceEvent = z.strictObject({
    id: z.string(),
    line: z.number().int().positive(),
    name: z.string(),
    offset_seconds: z.number(),
    origin_seconds: z.number(),
    source_seconds: z.number(),
  }),
  provenance = z
    .object({
      event: z.array(sourceEvent),
      source: z.object({ revision: z.string(), timeline_sha256: z.string().length(64) }),
    })
    .parse(parse(provenanceSource)),
  events = document.phases.flatMap((phase) => [
    ...phase.events,
    ...phase.branches.flatMap((branch) => [
      ...branch.options.flatMap((option) => option.events),
      ...(branch.merge?.events ?? []),
    ]),
  ]),
  [opening] = document.phases,
  first = opening?.branches[0],
  second = document.phases[2]?.branches[0];

describe("Hydaelyn Extreme timeline conversion", () => {
  it("retains every converted source row and catalog binding without artificial jump times", () => {
    expect(events).toHaveLength(137);
    expect(events).toHaveLength(provenance.event.length);
    expect(provenance.source.revision).toBe("e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b");
    for (const event of events) {
      const origin = provenance.event.find((row) => row.id === event.id);
      expect(event.name).toBe(origin?.name);
      expect(event.atMs).toBe(Math.round((origin?.offset_seconds ?? -1) * 1000));
      expect(
        Math.round((origin?.source_seconds ?? -1) * 10) -
          Math.round((origin?.origin_seconds ?? -1) * 10),
      ).toBe(event.atMs / 100);
      expect(english[event.id]).toBe(event.name);
      expect(korean[event.id]).toBeTruthy();
    }
  });

  it("selects the first actual order using the two distinct ability IDs", () => {
    expect(first).toMatchObject({ closeMs: 47_400, id: "crystallize-order", openMs: 42_300 });
    expect(first?.options.map((option) => [option.id, option.when[0]?.fields.id?.values])).toEqual([
      ["highest-holy-first", ["6598"]],
      ["anthelion-first", ["6594"]],
    ]);
    expect(
      first?.options.map((option) =>
        option.events.filter((event) => event.visible).map((event) => event.atMs),
      ),
    ).toEqual([
      [0, 4000, 11_600, 21_800, 30_900, 40_100, 44_100, 52_300],
      [0, 4000, 12_200, 22_400, 33_200, 42_400, 46_300, 54_000],
    ]);
    expect(first?.merge?.when.map((when) => when.atMs)).toEqual([107_300, 109_000]);
  });

  it("preserves both later orders and merges only on Lightwave", () => {
    expect(second?.options.map((option) => option.id)).toEqual([
      "parhelion-first",
      "parhelic-circle-first",
    ]);
    expect(second?.merge?.when[0]).toMatchObject({
      afterMs: 2700,
      atMs: 273_100,
      beforeMs: 2500,
      fields: { id: { kind: "literal", values: ["6693", "6694", "6695"] } },
    });
    expect(second?.options[0]?.events.at(-1)).toMatchObject({
      atMs: 122_300,
      name: "Radiant Halo",
    });
    expect(second?.options[1]?.events.at(-1)).toMatchObject({
      atMs: 122_500,
      name: "Radiant Halo",
    });
  });

  it("retains concurrent events, durations and hidden anchors while keeping display language independent", () => {
    expect(
      events.filter((event) => event.name === "--sync--").every((event) => !event.visible),
    ).toBe(true);
    expect(events.find((event) => event.name === "Infralateral Arc x3")?.durationMs).toBe(3200);
    expect(
      second?.merge?.events.filter((event) => event.atMs === 27_300).map((event) => event.name),
    ).toEqual(["Bright Spectrum", "Dichroic Spectrum"]);
    expect(korean["holy-first-highest-holy-1"]).toBe("지고의 홀리");
    expect(korean["holy-first-aureole-lateral-aureole-1"]).toBe("후광/측면 후광");
    expect(first?.options[0]?.when[0]?.fields.source?.values).toEqual(["Hydaelyn"]);
    expect(document.lifecycle.finish).toEqual([]);
  });
});
