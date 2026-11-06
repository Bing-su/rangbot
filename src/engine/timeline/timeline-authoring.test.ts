import english from "$project/docs/examples/timeline-authoring/en.toml?raw";
import korean from "$project/docs/examples/timeline-authoring/ko.toml?raw";
import source from "$project/docs/examples/timeline-authoring/timeline.kdl?raw";
import { bindings } from "$project/docs/examples/timeline-authoring/trigger-bindings";
import { content } from "$src/engine/content";
// Verify the published example's authored seconds and bridge milliseconds.
import { describe, expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
import { timelinePlan } from "./timeline-plan";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(source),
  events = timelinePlan.definitions(document),
  englishMessages = content.readCatalog(english).messages,
  koreanMessages = content.readCatalog(korean).messages,
  messageKeys = (binding: (typeof bindings)[number]) => {
    if ("messages" in binding) {
      return binding.messages;
    }
    return [binding.alert.messageKey];
  };

describe("offline timeline authoring example", () => {
  it("keeps all event IDs and bilingual labels connected to the parsed document", () => {
    expect(events).toHaveLength(14);
    for (const event of events.filter((entry) => entry.visible)) {
      expect(content.timelineText(content.readCatalog(english), event.name)).toEqual({
        matched: true,
        text: event.name,
      });
      expect(content.timelineText(content.readCatalog(korean), event.name).matched).toBe(true);
    }
    expect(content.inspectParameters({ en: english, ko: korean })).toEqual([]);
  });

  it("links the proposed warnings to existing event IDs, including a hidden anchor", () => {
    for (const binding of bindings) {
      const ids: readonly string[] = [binding.on.eventId].flat(),
        keys = messageKeys(binding);
      for (const id of ids) {
        expect(events.filter((event) => event.id === id)).toHaveLength(1);
      }
      for (const key of keys) {
        expect(englishMessages[key]).toBeTruthy();
        expect(koreanMessages[key]).toBeTruthy();
      }
    }
    expect(events.find((event) => event.id === "opening-anchor")?.visible).toBe(false);
    expect(bindings[1]).toMatchObject({
      beforeMs: 1000,
      on: { eventId: "loop-pulse", kind: "timelineCue" },
    });
    expect(bindings[3].on).toEqual({
      eventId: ["left-cleave", "right-cleave"],
      kind: ["timelineCue"],
    });
  });

  it("renders explicit resolver values in both languages and preserves unknown identity", async () => {
    // Address the fourth published rule directly instead of three ignored destructuring slots.
    const rule = bindings[3],
      event = { eventId: "left-cleave", kind: "timelineCue" } as const,
      result = rule.resolve({ event, player: { id: "10000001", name: "Example Player" } }),
      [alert] = result.alerts,
      i18n = await content.createI18n("en", { en: english, ko: korean });
    expect(alert?.values).toEqual({ player: "Example Player" });
    expect(
      content.translate(i18n, "cleaveForPlayer", { language: "en", values: alert?.values }).text,
    ).toBe("Example Player: cleave soon");
    expect(
      content.translate(i18n, "cleaveForPlayer", { language: "ko", values: alert?.values }).text,
    ).toBe("Example Player: 곧 휩쓸기");
    expect(rule.resolve({ event, player: undefined })).toEqual({
      alerts: [{ messageKey: "cleaveSoon", severity: "alert" }],
      kind: "resolved",
    });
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
    expect(cycle?.enter[0]).toMatchObject({ atMs: 30_000, from: "opening" });
    expect(loop).toMatchObject({ everyMs: 12_000, startMs: 5000 });
    expect(recovery?.enter[0]).toMatchObject({
      afterMs: 3000,
      atMs: 29_000,
      beforeMs: 2000,
      from: "cycle",
    });
    expect(recovery?.events[0]).toMatchObject({ atMs: 2000, id: "cycle-recovery" });
    expect(timelineDocument.unchecked).toContain(
      "Observation-dependent bounds, transitions, clocks and occurrence execution",
    );
  });

  it("anchors the flare schedule to the cast observation", () => {
    expect(document.phases[0]?.sequences[0]).toMatchObject({
      events: [{ atMs: 3000, id: "flare-impact" }],
      id: "flare-cast",
      on: [{ fields: { id: { values: ["A003"] } }, kind: "StartsUsing" }],
    });
  });
});
