import english from "$project/tests/fixtures/timeline-authoring/en.toml?raw";
import korean from "$project/tests/fixtures/timeline-authoring/ko.toml?raw";
import source from "$project/tests/fixtures/timeline-authoring/timeline.kdl?raw";
import { bindings } from "$project/tests/fixtures/timeline-authoring/trigger-bindings";
import { verifyContent } from "$project/tests/helpers/verify-content";
import { compileEncounter } from "$src/content/compile-encounter";
import { content } from "$src/engine/content";
import { readCatalogs } from "$src/engine/content-catalog";
// Verify the published example's authored seconds and bridge milliseconds.
import { describe, expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
import { timelinePlan } from "./timeline-plan";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(source),
  events = timelinePlan.definitions(document),
  englishMessages = content.readCatalog(english).messages,
  koreanMessages = content.readCatalog(korean).messages,
  registration = compileEncounter(
    { id: "docs-timeline", zoneId: "123", triggers: bindings },
    source,
    { en: english, ko: korean },
  );

describe("offline timeline authoring example", () => {
  it("keeps all event IDs and bilingual labels connected to the parsed document", () => {
    expect(events).toHaveLength(14);
    expect(document.phases.find((phase) => phase.id === "recovery/main")?.after).toEqual([
      { from: "cycle/main", atMs: 32000 },
    ]);
    expect(
      document.phases
        .find((phase) => phase.id === "cycle/main")
        ?.enter.map((signal) => signal.from),
    ).toEqual(["opening/main", "recovery/main"]);
    expect(document.phases[0]?.syncs[0]?.signal.fields.id?.values).toEqual(["A004"]);
    for (const event of events.filter((entry) => entry.visible)) {
      expect(content.timelineText(content.readCatalog(english), event.name)).toEqual({
        matched: true,
        text: event.name,
      });
      expect(content.timelineText(content.readCatalog(korean), event.name).matched).toBe(true);
    }
    expect(content.inspectParameters(readCatalogs({ en: english, ko: korean }))).toEqual([]);
  });

  it("links the real cue declarations to existing event IDs, including a hidden anchor", () => {
    for (const binding of bindings) {
      const ids: readonly string[] = [binding.on.eventId].flat(),
        keys = [binding.alert.messageKey];
      for (const id of ids) {
        expect(events.filter((event) => event.id === id)).toHaveLength(1);
      }
      for (const key of keys) {
        expect(englishMessages[key]).toBeTruthy();
        expect(koreanMessages[key]).toBeTruthy();
      }
    }
    expect(events.find((event) => event.id === "opening/main/opening-anchor")?.visible).toBe(false);
    expect(bindings[1]).toMatchObject({
      on: {
        beforeMs: 1000,
        eventId: "cycle/main/loop/pulse-cycle/loop-pulse",
        kind: "timelineCue",
      },
    });
    expect(bindings[3].on).toEqual({
      eventId: [
        "opening/main/cleave-order/left-first/left-cleave",
        "opening/main/cleave-order/right-first/right-cleave",
      ],
      beforeMs: 1000,
      kind: "timelineCue",
    });
  });

  it("prepares the published cues through the production compiler and verifier", async () => {
    expect(await verifyContent.inspect(registration.encounter, registration.catalogs)).toEqual({
      en: [],
      ko: [],
    });
    expect(verifyContent.inspectTimeline(registration.encounter, registration.catalogs)).toEqual({
      en: [],
      ko: [],
    });
  });

  it("renders explicit values in both languages and reports missing parameters", async () => {
    const values = { player: "Example Player" },
      i18n = await content.createI18n("en", readCatalogs({ en: english, ko: korean }));
    expect(content.translate(i18n, "cleaveForPlayer", { language: "en", values }).text).toBe(
      "Example Player: cleave soon",
    );
    expect(content.translate(i18n, "cleaveForPlayer", { language: "ko", values }).text).toBe(
      "Example Player: 곧 휩쓸기",
    );
    expect(content.translate(i18n, "cleaveForPlayer").kind).toBe("missing");
  });

  it("retains distinct cast/execution anchors and parent-relative control windows", () => {
    const [opening, cycle, recovery] = document.phases,
      roar = opening?.events[0],
      loop = cycle?.loops[0];
    expect(roar?.syncs.map((sync) => [sync.kind, sync.atMs])).toEqual([
      ["StartsUsing", 3000],
      ["Ability", 8000],
    ]);
    expect(document.events[0]).toMatchObject({ atMs: 48_000, id: "fight-checkpoint" });
    expect([opening?.branches[0]?.merge?.when[0], loop?.branches[0]?.merge?.when[0]]).toMatchObject(
      [{ atMs: 26_000 }, { atMs: 9000 }],
    );
    expect(cycle?.enter[0]).toMatchObject({ atMs: 30_000, from: "opening/main" });
    expect(loop).toMatchObject({ everyMs: 12_000, startMs: 5000 });
    expect(recovery?.enter[0]).toMatchObject({
      afterMs: 3000,
      atMs: 29_000,
      beforeMs: 2000,
      from: "cycle/main",
    });
    expect(recovery?.events[0]).toMatchObject({ atMs: 2000, id: "recovery/main/cycle-recovery" });
    expect(timelineDocument.unchecked).toContain(
      "Observation-dependent bounds, transitions, clocks and occurrence execution",
    );
  });

  it("anchors the flare schedule to the cast observation", () => {
    expect(document.phases[0]?.sequences[0]).toMatchObject({
      events: [{ atMs: 3000, id: "opening/main/reaction/flare-cast/flare-impact" }],
      id: "opening/main/reaction/flare-cast",
      on: [{ fields: { id: { values: ["A003"] } }, kind: "StartsUsing" }],
    });
  });
});
